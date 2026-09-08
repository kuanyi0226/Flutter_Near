import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

const civilizationEchoDailyLimit = 3;
const retryWindowMs = 90 * 1000;

function requireAuthUid(auth: {uid: string} | undefined): string {
  if (!auth?.uid) {
    throw new HttpsError("unauthenticated", "請先登入再結算。");
  }
  return auth.uid;
}

function requireStationId(value: unknown): string {
  if (
    typeof value !== "string" ||
    !/^[A-Za-z0-9_-]{1,120}$/.test(value)
  ) {
    throw new HttpsError("invalid-argument", "stationId 不合法。");
  }
  return value;
}

function safeObject(value: unknown): Record<string, unknown> {
  if (value == null || typeof value !== "object" || Array.isArray(value)) {
    return {};
  }
  return {...value as Record<string, unknown>};
}

function safeCount(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ?
    Math.max(0, Math.floor(value)) :
    0;
}

function requireExperience(value: unknown): number {
  if (typeof value !== "number" || !Number.isFinite(value)) {
    throw new HttpsError("invalid-argument", "experience 不合法。");
  }

  const experience = Math.floor(value);
  if (experience < 0) {
    throw new HttpsError("invalid-argument", "experience 不可小於 0。");
  }

  return Math.min(experience, 100000);
}

function requireRewards(value: unknown): Record<string, number> {
  const source = safeObject(value);
  const rewards: Record<string, number> = {};

  for (const [itemId, rawAmount] of Object.entries(source)) {
    if (typeof itemId !== "string" || itemId.length === 0 || itemId.length > 150) {
      continue;
    }

    if (typeof rawAmount !== "number" || !Number.isFinite(rawAmount)) {
      continue;
    }

    const amount = Math.floor(rawAmount);
    if (amount <= 0) continue;

    rewards[itemId] = Math.min(amount, 999);
  }

  if (Object.keys(rewards).length === 0) {
    throw new HttpsError("invalid-argument", "沒有可結算的物資。");
  }

  if (Object.keys(rewards).length > 50) {
    throw new HttpsError("invalid-argument", "結算物資種類過多。");
  }

  return rewards;
}

function taipeiDateKey(date: Date): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: "Asia/Taipei",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(date);

  const values = Object.fromEntries(
    parts.map((part) => [part.type, part.value]),
  );

  return `${values.year}-${values.month}-${values.day}`;
}

export const settleCivilizationEcho = onCall(
  {
    timeoutSeconds: 30,
    memory: "256MiB",
    maxInstances: 20,
  },
  async (request) => {
    const uid = requireAuthUid(request.auth ?? undefined);
    const stationId = requireStationId(request.data?.stationId);
    const rewards = requireRewards(request.data?.rewards);
    const experienceAwarded = requireExperience(request.data?.experience);

    const now = admin.firestore.Timestamp.now();
    const dateKey = taipeiDateKey(now.toDate());

    const userRef = db.collection("users").doc(uid);
    const dailyRef = userRef.collection("regional_event").doc(dateKey);

    return db.runTransaction(async (transaction) => {
      const [userSnapshot, dailySnapshot] = await transaction.getAll(
        userRef,
        dailyRef,
      );

      if (!userSnapshot.exists) {
        throw new HttpsError("not-found", "找不到使用者資料。");
      }

      const userData = userSnapshot.data() ?? {};
      const dailyData = dailySnapshot.data() ?? {};
      const echo = safeObject(dailyData.civilizationEcho);
      const completedCount = Math.min(
        civilizationEchoDailyLimit,
        safeCount(echo.completedCount),
      );

      const lastSettlement = safeObject(echo.lastSettlement);
      const lastSettledAt = lastSettlement.settledAt;

      // Android 已成功提交、但沒有收到回應時，短時間內重試只回傳
      // 上一次結果，不會重複寫入 inventory，也不會重複增加每日次數。
      if (
        lastSettlement.stationId === stationId &&
        lastSettledAt instanceof admin.firestore.Timestamp &&
        now.toMillis() - lastSettledAt.toMillis() <= retryWindowMs
      ) {
        return {
          rewards: safeObject(lastSettlement.rewards),
          experienceAwarded: safeCount(lastSettlement.experienceAwarded),
          totalExperience: safeCount(
            safeObject(userData.civilizationEcho).experience,
          ),
          completedCount,
          remainingCount: Math.max(
            0,
            civilizationEchoDailyLimit - completedCount,
          ),
          alreadyClaimed: true,
        };
      }

      if (completedCount >= civilizationEchoDailyLimit) {
        throw new HttpsError(
          "resource-exhausted",
          "今天的三次文明回響都已完成，明天再回應新的文明訊號。",
        );
      }

      // 僅計算本次獎勵的目標 key；其他 inventory 欄位不可被結算覆寫。
      const inventory = safeObject(userData.inventory);
      const nextInventory: Record<string, unknown> = {...inventory};

      for (const [itemId, amount] of Object.entries(rewards)) {
        nextInventory[itemId] = safeCount(inventory[itemId]) + amount;
      }

      const nextCount = completedCount + 1;
      const civilizationEcho = safeObject(userData.civilizationEcho);
      const totalExperience =
        safeCount(civilizationEcho.experience) + experienceAwarded;

      transaction.update(userRef, {
        civilizationEcho: {
          ...civilizationEcho,
          experience: totalExperience,
        },
      });
      const rewardItemIds = Object.keys(rewards);
      if (rewardItemIds.length > 0) {
        const [firstItemId, ...remainingItemIds] = rewardItemIds;
        const remainingFieldsAndValues = remainingItemIds.flatMap((itemId) => [
          new admin.firestore.FieldPath("inventory", itemId),
          nextInventory[itemId],
        ]);
        transaction.update(
          userRef,
          new admin.firestore.FieldPath("inventory", firstItemId),
          nextInventory[firstItemId],
          ...remainingFieldsAndValues,
        );
      }

      transaction.set(
        dailyRef,
        {
          schemaVersion: 7,
          dateKey,
          civilizationEcho: {
            completedCount: nextCount,
            lastSettlement: {
              stationId,
              rewards,
              experienceAwarded,
              settledAt: now,
            },
            updatedAt: now,
          },
          updatedAt: now,
        },
        {merge: true},
      );

      return {
        rewards,
        experienceAwarded,
        totalExperience,
        completedCount: nextCount,
        remainingCount: Math.max(
          0,
          civilizationEchoDailyLimit - nextCount,
        ),
        alreadyClaimed: false,
      };
    });
  },
);
