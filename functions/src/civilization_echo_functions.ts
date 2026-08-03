import {createHash} from "node:crypto";
import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

const civilizationEchoDailyLimit = 3;
const retryWindowMs = 90 * 1000;

type RewardMap = Record<string, number>;

type RewardRule = {
  itemId: string;
  chancePercent: number;
  minQuantity: number;
  maxQuantity: number;
};

const forestRules: readonly RewardRule[] = [
  {
    itemId: "[material]plant_fiber",
    chancePercent: 72,
    minQuantity: 1,
    maxQuantity: 4,
  },
  {
    itemId: "[material]raw_timber",
    chancePercent: 62,
    minQuantity: 1,
    maxQuantity: 4,
  },
  {
    itemId: "[material]natural_dye",
    chancePercent: 38,
    minQuantity: 1,
    maxQuantity: 2,
  },
];

const factoryRules: readonly RewardRule[] = [
  {
    itemId: "[material]mechanical_parts",
    chancePercent: 82,
    minQuantity: 1,
    maxQuantity: 5,
  },
  {
    itemId: "[material]purified_water",
    chancePercent: 62,
    minQuantity: 1,
    maxQuantity: 4,
  },
  {
    itemId: "[material]circuit_board",
    chancePercent: 48,
    minQuantity: 1,
    maxQuantity: 3,
  },
  {
    itemId: "[material]polymer_plastic",
    chancePercent: 52,
    minQuantity: 1,
    maxQuantity: 3,
  },
];

function requireAuthUid(
  auth: {uid: string} | undefined,
): string {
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
  return value &&
      typeof value === "object" &&
      !Array.isArray(value) ?
    {...value as Record<string, unknown>} :
    {};
}

function safeCount(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ?
    Math.max(0, Math.floor(value)) :
    0;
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

function hashUInt32(value: string, offset = 0): number {
  const digest = createHash("sha256").update(value).digest();
  return digest.readUInt32BE(offset % 28);
}

function assignedDungeonId(stationId: string): "forest" | "factory" {
  // 與 Flutter CivilizationEchoCatalog.forStationId 相同：
  // stationId 最後一個 UTF-16 code unit 對 2 取餘數。
  const lastCodeUnit = stationId.charCodeAt(stationId.length - 1);
  return lastCodeUnit % 2 === 0 ? "forest" : "factory";
}

function deterministicRewards(options: {
  uid: string;
  dateKey: string;
  stationId: string;
  completedCount: number;
  dungeonId: "forest" | "factory";
}): RewardMap {
  const rules = options.dungeonId === "forest" ?
    forestRules :
    factoryRules;

  const baseSeed = [
    "civilization_echo",
    options.uid,
    options.dateKey,
    options.stationId,
    options.completedCount.toString(),
    options.dungeonId,
  ].join("|");

  const rewards: RewardMap = {};

  rules.forEach((rule, index) => {
    const roll = hashUInt32(`${baseSeed}|roll|${rule.itemId}`, index) % 100;
    if (roll >= rule.chancePercent) return;

    const quantityRange = rule.maxQuantity - rule.minQuantity + 1;
    const quantity =
      rule.minQuantity +
      hashUInt32(`${baseSeed}|quantity|${rule.itemId}`, index + 7) %
      quantityRange;

    rewards[rule.itemId] = quantity;
  });

  // 避免合法通關後完全沒有素材。
  if (Object.keys(rewards).length === 0) {
    const fallback = rules[
      hashUInt32(`${baseSeed}|fallback`) % rules.length
    ];
    rewards[fallback.itemId] = fallback.minQuantity;
  }

  return rewards;
}

function safeRewardMap(value: unknown): RewardMap {
  const source = safeObject(value);
  const result: RewardMap = {};

  for (const [itemId, amount] of Object.entries(source)) {
    if (
      typeof amount === "number" &&
      Number.isFinite(amount) &&
      amount > 0
    ) {
      result[itemId] = Math.floor(amount);
    }
  }

  return result;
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

    const now = admin.firestore.Timestamp.now();
    const dateKey = taipeiDateKey(now.toDate());
    const dungeonId = assignedDungeonId(stationId);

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

      // Callable 已成功提交但 Android 沒收到回應時，短時間重試直接回傳
      // 上一次結果，不再次扣每日次數或發放素材。
      if (
        lastSettlement.stationId === stationId &&
        lastSettledAt instanceof admin.firestore.Timestamp &&
        now.toMillis() - lastSettledAt.toMillis() <= retryWindowMs
      ) {
        return {
          rewards: safeRewardMap(lastSettlement.rewards),
          experienceAwarded: safeCount(
            lastSettlement.experienceAwarded,
          ),
          totalExperience: safeCount(
            lastSettlement.totalExperience,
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

      const rewards = deterministicRewards({
        uid,
        dateKey,
        stationId,
        completedCount,
        dungeonId,
      });

      // 經驗由伺服器固定決定，不接收客戶端 experience。
      const experienceAwarded = dungeonId === "forest" ? 120 : 150;
      const civilization = safeObject(userData.civilizationEcho);
      const previousExperience = safeCount(civilization.experience);
      const totalExperience = previousExperience + experienceAwarded;
      const nextCount = completedCount + 1;

      const userUpdates: Record<string, unknown> = {
        "civilizationEcho.experience": totalExperience,
        "civilizationEcho.lastDungeonId":
          dungeonId === "forest" ?
            "forest_after_storm" :
            "abandoned_factory",
        "civilizationEcho.updatedAt":
          admin.firestore.FieldValue.serverTimestamp(),
      };

      // 使用欄位增量，不讀寫整份 inventory map，降低 payload，
      // 也避免覆蓋其他背包欄位。
      for (const [itemId, amount] of Object.entries(rewards)) {
        userUpdates[`inventory.${itemId}`] =
          admin.firestore.FieldValue.increment(amount);
      }

      transaction.update(userRef, userUpdates);

      transaction.set(
        dailyRef,
        {
          schemaVersion: 6,
          dateKey,
          civilizationEcho: {
            completedCount: nextCount,
            lastSettlement: {
              stationId,
              dungeonId,
              rewards,
              experienceAwarded,
              totalExperience,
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
