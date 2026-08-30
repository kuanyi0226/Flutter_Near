import {randomUUID} from "crypto";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import * as admin from "firebase-admin";

import {stationCoordinateForId} from "./station_catalog_service";
import {buildWeatherMessage, loadWeatherContext} from "./weather_service";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();
const weatherCooldownMs = 60 * 60 * 1000;
const weatherLockMs = 2 * 60 * 1000;
const cwaApiKeyCacheMs = 60 * 60 * 1000;
const mascotImageUrl =
  "https://firebasestorage.googleapis.com/v0/b/near-6dcb3.firebasestorage.app/o/" +
  "resources%2Fmascot.png?alt=media&token=0fa7238f-53c9-42da-a1ec-ee05ada99182";

type JsonMap = Record<string, unknown>;

type CwaApiKeyCache = {
  expiresAt: number;
  value: string;
};

let cwaApiKeyCache: CwaApiKeyCache | null = null;
let cwaApiKeyRequest: Promise<string> | null = null;

async function loadCwaApiKey(): Promise<string> {
  const now = Date.now();
  if (cwaApiKeyCache && cwaApiKeyCache.expiresAt > now) {
    return cwaApiKeyCache.value;
  }
  if (cwaApiKeyRequest) return cwaApiKeyRequest;

  const request = (async () => {
    const snapshot = await db.collection("official").doc("data").get();
    const rawValue = snapshot.get("CWA_API_KEY");
    if (typeof rawValue !== "string" || rawValue.trim().length < 8) {
      throw new Error("CWA_API_KEY is missing");
    }
    const value = rawValue.trim();
    cwaApiKeyCache = {
      expiresAt: Date.now() + cwaApiKeyCacheMs,
      value,
    };
    return value;
  })();
  cwaApiKeyRequest = request;
  try {
    return await request;
  } finally {
    if (cwaApiKeyRequest === request) cwaApiKeyRequest = null;
  }
}

function authUid(request: {auth?: {uid?: string}}): string {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");
  return uid;
}

function stationId(value: unknown): string {
  if (
    typeof value !== "string" ||
    value.length < 1 ||
    value.length > 120 ||
    value.includes("/")
  ) {
    throw new HttpsError("invalid-argument", "stationId 不合法。");
  }
  return value;
}

function timestampMs(value: unknown): number | null {
  return value instanceof admin.firestore.Timestamp ? value.toMillis() : null;
}

function lockData(value: unknown): JsonMap {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as JsonMap
    : {};
}

async function releaseWeatherLock(
  statusRef: admin.firestore.DocumentReference,
  token: string,
): Promise<void> {
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(statusRef);
    if (!snapshot.exists) return;
    const currentLock = lockData(snapshot.data()?.weatherMessageLock);
    if (currentLock.token !== token) return;
    transaction.update(statusRef, {
      weatherMessageLock: admin.firestore.FieldValue.delete(),
    });
  });
}

export const triggerStationWeather = onCall(
  {
    timeoutSeconds: 60,
    memory: "512MiB",
    maxInstances: 2,
  },
  async (request) => {
    authUid(request);
    const requestedStationId = stationId(request.data?.stationId);
    const statusRef = db.collection("stations").doc(requestedStationId)
      .collection("station_status").doc("status");
    const token = randomUUID();
    const lockResult = await db.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(statusRef);
      const data = snapshot.data() ?? {};
      const now = admin.firestore.Timestamp.now();
      const nowMs = now.toMillis();
      const lastWeatherMessageAt = timestampMs(data.lastWeatherMessageAt);
      if (
        lastWeatherMessageAt !== null &&
        nowMs - lastWeatherMessageAt < weatherCooldownMs
      ) {
        return "cooldown" as const;
      }

      const currentLock = lockData(data.weatherMessageLock);
      const currentLockExpiresAt = timestampMs(currentLock.expiresAt);
      if (currentLockExpiresAt !== null && currentLockExpiresAt > nowMs) {
        return "locked" as const;
      }

      const nextLock = {
        token,
        acquiredAt: now,
        expiresAt: admin.firestore.Timestamp.fromMillis(nowMs + weatherLockMs),
      };
      if (snapshot.exists) {
        transaction.update(statusRef, {weatherMessageLock: nextLock});
      } else {
        transaction.create(statusRef, {weatherMessageLock: nextLock});
      }
      return "acquired" as const;
    });

    if (lockResult !== "acquired") {
      return {status: "skipped", reason: lockResult};
    }

    try {
      const apiKey = await loadCwaApiKey();
      // 沿用 App 的 Remote Config -> Storage 站點資料來源；不信任 client
      // 傳入座標，也完全不讀取或上傳使用者 GPS。
      const coordinate = await stationCoordinateForId(requestedStationId);
      const context = await loadWeatherContext({
        apiKey,
        latitude: coordinate.latitude,
        longitude: coordinate.longitude,
      });
      const message = buildWeatherMessage(context);
      const sentAt = admin.firestore.Timestamp.now();
      const messageRef = db.collection("stations").doc(requestedStationId)
        .collection("messages").doc(`weather_${sentAt.toMillis()}_${token.slice(0, 8)}`);

      const committed = await db.runTransaction(async (transaction) => {
        const statusSnapshot = await transaction.get(statusRef);
        if (!statusSnapshot.exists) return false;
        const data = statusSnapshot.data() ?? {};
        const currentLock = lockData(data.weatherMessageLock);
        if (currentLock.token !== token) return false;

        const lastWeatherMessageAt = timestampMs(data.lastWeatherMessageAt);
        if (
          lastWeatherMessageAt !== null &&
          sentAt.toMillis() - lastWeatherMessageAt < weatherCooldownMs
        ) {
          transaction.update(statusRef, {
            weatherMessageLock: admin.firestore.FieldValue.delete(),
          });
          return false;
        }

        transaction.create(messageRef, {
          messageType: "weather",
          text: message.text,
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: mascotImageUrl,
          sentTime: sentAt,
          senderTitle: "站點燈塔",
          weatherSource: "CWA Open Data",
          weatherDatasetIds: context.datasetIds,
          weatherEventIds: message.selected.map((item) => item.eventId),
          weatherCategories: message.selected.map((item) => item.category),
          weatherTemplateIds: message.selected.map((item) => item.templateId),
          weatherObservationStation: context.observationStationName,
          weatherForecastLocation: context.forecastLocationName,
          weatherObservedAt: context.observedAt === null
            ? null
            : admin.firestore.Timestamp.fromDate(context.observedAt),
          weatherData: {
            currentTemperatureC: context.temperatureC,
            currentCondition: context.currentCondition,
            currentDescription: context.weatherDescription ?? "",
            isDaytime: context.isDaytime,
            hourly: context.hourlyForecast.map((item) => ({
              at: admin.firestore.Timestamp.fromDate(item.at),
              temperatureC: item.temperatureC,
              condition: item.condition,
              description: item.description ?? "",
              rainProbability: item.rainProbability,
              isDaytime: item.isDaytime,
            })),
            insights: message.selected.map((item) => ({
              category: item.category,
              text: item.text,
            })),
          },
        });
        transaction.update(statusRef, {
          lastWeatherMessageAt: sentAt,
          weatherStatus: {
            isRaining: context.isRaining,
            rainKnown: context.currentRainKnown,
            checkedAt: sentAt,
          },
          weatherMessageLock: admin.firestore.FieldValue.delete(),
        });
        return true;
      });

      return {
        status: committed ? "sent" : "skipped",
        categories: committed
          ? message.selected.map((item) => item.category)
          : [],
      };
    } catch (error) {
      await releaseWeatherLock(statusRef, token).catch(() => undefined);
      console.error("Station weather generation failed", {
        stationId: requestedStationId,
        errorType: error instanceof Error ? error.name : typeof error,
      });
      throw new HttpsError("unavailable", "天氣情報暫時無法取得，請稍後再試。");
    }
  },
);
