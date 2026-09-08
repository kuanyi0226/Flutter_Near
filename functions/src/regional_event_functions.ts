import { createHash } from "node:crypto";
import * as admin from "firebase-admin";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { regionalEventLimits } from "./generated/regional_event_limits";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

const brokenSistrumItemId = "[material]broken_sistrum";
const mjolnirResidualThunderItemId = "[material]mjolnir_residual_thunder";
const bastetContractItemId = "[item]guardian_summon_bastet";
const bastetShopItemId = "bastet_invocation_contract";
const thorContractItemId = "[item]guardian_summon_thor";
const thorShopItemId = "thor_invocation_contract";
const explorationItemIds = [
  "[material]mechanical_parts",
  "[material]purified_water",
  "[material]circuit_board",
  "[material]polymer_plastic",
  "[material]plant_fiber",
  "[material]raw_timber",
  "[material]natural_dye",
] as const;
const explorationMapIds = new Set([
  "abandoned_warehouse",
  "unmanned_forest",
]);
const explorationDailyLimit = 3;

type ParticipationMode = "daily_once" | "unlimited";
type RegionalEventTemplateConfig = {
  templateId: string;
  eventType: string;
  guardianId: string;
  occurrencePercent: number;
  completionScore: number;
  coinReward: number;
  dropItemId: string;
  dropPercent: number;
  participationMode: ParticipationMode;
  availabilityMode: "recurring" | "scheduled";
};

const regionalEventTemplates: readonly RegionalEventTemplateConfig[] = [
  {
    templateId: "bastet_stardust_rat_disaster",
    eventType: "regional_disaster",
    guardianId: "bastet",
    occurrencePercent: regionalEventLimits.bastetOccurrencePercent,
    completionScore: regionalEventLimits.bastetCompletionScore,
    coinReward: regionalEventLimits.bastetCoinReward,
    dropItemId: brokenSistrumItemId,
    dropPercent: regionalEventLimits.bastetDropPercent,
    participationMode: regionalEventLimits.bastetDailyCompletionLimit === 0 ?
      "unlimited" : "daily_once",
    availabilityMode: "recurring",
  },
  {
    templateId: "thor_storm_outage",
    eventType: "regional_disaster",
    guardianId: "thor",
    occurrencePercent: regionalEventLimits.thorOccurrencePercent,
    completionScore: regionalEventLimits.thorCompletionScore,
    coinReward: regionalEventLimits.thorCoinReward,
    dropItemId: mjolnirResidualThunderItemId,
    dropPercent: regionalEventLimits.thorDropPercent,
    participationMode: regionalEventLimits.thorDailyCompletionLimit === 0 ?
      "unlimited" : "daily_once",
    availabilityMode: "recurring",
  },
];

const regionalEventShopItems = [
  {
    shopItemId: bastetShopItemId,
    costItemId: brokenSistrumItemId,
    costAmount: regionalEventLimits.bastetContractCost,
    rewardItemId: bastetContractItemId,
    rewardAmount: 1,
    unique: regionalEventLimits.bastetContractExchangeLimit === 1,
  },
  {
    shopItemId: thorShopItemId,
    costItemId: mjolnirResidualThunderItemId,
    costAmount: regionalEventLimits.thorContractCost,
    rewardItemId: thorContractItemId,
    rewardAmount: 1,
    unique: regionalEventLimits.thorContractExchangeLimit === 1,
  },
] as const;

const regionalEventInventoryItemIds = [...new Set([
  ...regionalEventTemplates.map((template) => template.dropItemId),
  ...regionalEventShopItems.flatMap((item) => [
    item.costItemId,
    item.rewardItemId,
  ]),
  ...explorationItemIds,
])];

function requireAuthUid(auth: {uid: string} | undefined): string {
  if (!auth?.uid) throw new HttpsError("unauthenticated", "請先登入。");
  return auth.uid;
}

function requireShortId(value: unknown, field: string): string {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,120}$/.test(value)) {
    throw new HttpsError("invalid-argument", `${field} 不合法。`);
  }
  return value;
}

function requireEventId(value: unknown): string {
  if (typeof value !== "string" || value.length > 300 || value.includes("/")) {
    throw new HttpsError("invalid-argument", "eventId 不合法。");
  }
  return value;
}

function requireAttemptId(value: unknown): string {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{8,120}$/.test(value)) {
    throw new HttpsError("invalid-argument", "attemptId 不合法。");
  }
  return value;
}

function safeObject(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" && !Array.isArray(value) ?
    {...value as Record<string, unknown>} : {};
}

function safeCount(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ?
    Math.max(0, Math.floor(value)) : 0;
}

function safeInventory(value: unknown): Record<string, number> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  return Object.fromEntries(
    Object.entries(value as Record<string, unknown>)
      .filter((entry): entry is [string, number] =>
        typeof entry[1] === "number" && Number.isFinite(entry[1]))
      .map(([key, count]) => [key, Math.max(0, Math.floor(count))]),
  );
}

function updateInventoryTargets(
  transaction: admin.firestore.Transaction,
  userRef: admin.firestore.DocumentReference,
  inventory: Record<string, number>,
  itemIds: Iterable<string>,
): void {
  const targets = [...new Set(itemIds)];
  if (targets.length === 0) return;
  const [firstItemId, ...remainingItemIds] = targets;
  const remainingFieldsAndValues = remainingItemIds.flatMap((itemId) => [
    new admin.firestore.FieldPath("inventory", itemId),
    inventory[itemId] ?? 0,
  ]);
  transaction.update(
    userRef,
    new admin.firestore.FieldPath("inventory", firstItemId),
    inventory[firstItemId] ?? 0,
    ...remainingFieldsAndValues,
  );
}

function eventInventoryCounts(
  inventory: Record<string, number>,
): Record<string, number> {
  return Object.fromEntries(
    regionalEventInventoryItemIds.map(
      (itemId) => [itemId, inventory[itemId] ?? 0],
    ),
  );
}

function templateForId(templateId: string): RegionalEventTemplateConfig | undefined {
  return regionalEventTemplates.find((template) => template.templateId === templateId);
}

function taipeiDateKey(date: Date): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: "Asia/Taipei",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(date);
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return `${values.year}-${values.month}-${values.day}`;
}

function stablePercent(seed: string): number {
  return createHash("sha256").update(seed).digest().readUInt32BE(0) % 100;
}

function eventDayBounds(dateKey: string): {
  startsAt: admin.firestore.Timestamp;
  endsAt: admin.firestore.Timestamp;
} {
  const startsAtMs = Date.parse(`${dateKey}T00:00:00+08:00`);
  return {
    startsAt: admin.firestore.Timestamp.fromMillis(startsAtMs),
    endsAt: admin.firestore.Timestamp.fromMillis(startsAtMs + 86400000),
  };
}

function instanceId(dateKey: string, stationId: string, templateId: string): string {
  return `${dateKey}_${stationId}_${templateId}`;
}

function stationEventData(
  stationId: string,
  template: RegionalEventTemplateConfig,
  dateKey: string,
  now: admin.firestore.Timestamp,
): Record<string, unknown> {
  const occurrenceRoll = stablePercent(`${dateKey}|${stationId}|${template.templateId}`);
  const bounds = eventDayBounds(dateKey);
  return {
    eventId: template.templateId,
    instanceId: instanceId(dateKey, stationId, template.templateId),
    stationId,
    templateId: template.templateId,
    eventType: template.eventType,
    guardianId: template.guardianId,
    availabilityMode: template.availabilityMode,
    participationMode: template.participationMode,
    dateKey,
    isOpen: occurrenceRoll < template.occurrencePercent,
    occurrenceRoll,
    startsAt: bounds.startsAt,
    endsAt: bounds.endsAt,
    updatedAt: now,
  };
}

function compactState(source: Record<string, unknown>): Record<string, unknown> {
  const result: Record<string, unknown> = {};
  for (const field of [
    "eventId",
    "stationId",
    "status",
    "currentAttemptId",
    "lastCompletedAttemptId",
  ]) {
    if (typeof source[field] === "string") result[field] = source[field];
  }
  for (const field of ["startedAt", "completedAt"]) {
    if (source[field] instanceof admin.firestore.Timestamp) result[field] = source[field];
  }
  for (const field of ["lastScore", "awardedCoins"]) {
    if (typeof source[field] === "number") result[field] = safeCount(source[field]);
  }
  if (typeof source.receivedDrop === "boolean") {
    result.receivedDrop = source.receivedDrop;
  }
  return result;
}

/**
 * 保留每個模板目前的 attempt 或完成結果。
 */
function normalizedDailyStates(data: Record<string, unknown>): Record<string, unknown> {
  const states: Record<string, unknown> = {};
  const rawEvents = safeObject(data.events);
  for (const [key, value] of Object.entries(rawEvents)) {
    const state = safeObject(value);
    const templateId = templateForId(key) ? key :
      (typeof state.templateId === "string" ? state.templateId : "");
    if (templateForId(templateId)) states[templateId] = compactState(state);
  }
  const limitedTemplates = safeObject(data.limitedTemplates);
  for (const [templateId, value] of Object.entries(limitedTemplates)) {
    if (!templateForId(templateId)) continue;
    const legacy = safeObject(value);
    if (legacy.status !== "completed") continue;
    states[templateId] = {
      ...safeObject(states[templateId]),
      eventId: typeof legacy.eventId === "string" ? legacy.eventId : data.eventId,
      status: "completed",
      completedAt: legacy.completedAt ?? data.completedAt,
      awardedCoins: data.awardedCoins,
      receivedDrop: data.receivedDrop,
    };
  }
  if (data.completed === true) {
    const templateId = typeof data.templateId === "string" ?
      data.templateId : regionalEventTemplates[0]?.templateId;
    if (templateId && templateForId(templateId)) {
      states[templateId] = {
        ...safeObject(states[templateId]),
        eventId: data.eventId,
        stationId: data.stationId,
        status: "completed",
        completedAt: data.completedAt,
        awardedCoins: data.awardedCoins,
        receivedDrop: data.receivedDrop,
      };
    }
  }
  return states;
}

function anomalyData(data: Record<string, unknown>): Record<string, unknown> {
  return safeObject(data.anomaly);
}

function dailyDocument(
  dateKey: string,
  states: Record<string, unknown>,
  now: admin.firestore.Timestamp,
): Record<string, unknown> {
  return {
    schemaVersion: 4,
    dateKey,
    anomaly: {events: states, updatedAt: now},
    updatedAt: now,
  };
}

function resolveIdentity(
  data: Record<string, unknown> | undefined,
  requestedEventId: string,
  now: admin.firestore.Timestamp,
): {
  stationId: string;
  templateId: string;
  template: RegionalEventTemplateConfig;
  dateKey: string;
} {
  let templateId = typeof data?.templateId === "string" ? data.templateId : "";
  if (!templateId) {
    templateId = regionalEventTemplates
      .map((template) => template.templateId)
      .find((candidate) => requestedEventId.endsWith(`_${candidate}`)) ?? "";
  }
  const template = templateForId(templateId);
  if (!template) throw new HttpsError("invalid-argument", "templateId 不合法。");
  const dateKey = requestedEventId.substring(0, 10);
  const suffix = `_${templateId}`;
  const parsedStationId = requestedEventId.substring(11, requestedEventId.length - suffix.length);
  const stationId = typeof data?.stationId === "string" ? data.stationId : parsedStationId;
  requireShortId(stationId, "stationId");
  if (
    dateKey !== taipeiDateKey(now.toDate()) ||
    requestedEventId !== instanceId(dateKey, stationId, templateId)
  ) {
    throw new HttpsError("failed-precondition", "事件日期或站點已改變，請重新整理。");
  }
  return {stationId, templateId, template, dateKey};
}

function assertOpenEvent(
  source: Record<string, unknown>,
  identity: ReturnType<typeof resolveIdentity>,
  now: admin.firestore.Timestamp,
): void {
  const startsAt = source.startsAt;
  const endsAt = source.endsAt;
  if (
    source.dateKey !== identity.dateKey ||
    source.templateId !== identity.templateId ||
    source.stationId !== identity.stationId ||
    source.instanceId !== instanceId(
      identity.dateKey,
      identity.stationId,
      identity.templateId,
    ) ||
    source.isOpen !== true ||
    !(startsAt instanceof admin.firestore.Timestamp) ||
    !(endsAt instanceof admin.firestore.Timestamp) ||
    startsAt.toMillis() > now.toMillis() ||
    endsAt.toMillis() <= now.toMillis()
  ) {
    throw new HttpsError("failed-precondition", "事件今日未開啟或已結束。");
  }
}

export const getRegionalEventOverview = onCall(async (request) => {
  const uid = requireAuthUid(request.auth ?? undefined);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const now = admin.firestore.Timestamp.now();
  const dateKey = taipeiDateKey(now.toDate());
  const userRef = db.collection("users").doc(uid);
  const dailyRef = userRef.collection("regional_event").doc(dateKey);
  const eventRefs = regionalEventTemplates.map((template) =>
    db.collection("stations").doc(stationId).collection("events")
      .doc(`${dateKey}_${template.templateId}`));

  return db.runTransaction(async (transaction) => {
    const snapshots = await transaction.getAll(
      userRef,
      dailyRef,
      ...eventRefs,
    );
    const userSnapshot = snapshots[0];
    const dailySnapshot = snapshots[1];
    if (!userSnapshot.exists) throw new HttpsError("not-found", "找不到使用者資料。");
    const inventory = safeInventory(userSnapshot.data()?.inventory);
    const dailyData = dailySnapshot.data() ?? {};
    const states = normalizedDailyStates(anomalyData(dailyData));
    const exploration = safeObject(dailyData.exploration);
    const responseStates: Record<string, unknown> = {};
    const events: Record<string, unknown>[] = [];

    regionalEventTemplates.forEach((template, index) => {
      const eventSnapshot = snapshots[index + 2];
      const generated = stationEventData(stationId, template, dateKey, now);
      const stored = eventSnapshot.data() ?? {};
      const source = eventSnapshot.exists ? stored : generated;
      if (!eventSnapshot.exists) {
        transaction.create(eventRefs[index], generated);
      }
      if (source.isOpen !== true) return;
      const eventId = instanceId(dateKey, stationId, template.templateId);
      const startsAt = source.startsAt instanceof admin.firestore.Timestamp ?
        source.startsAt : generated.startsAt as admin.firestore.Timestamp;
      const endsAt = source.endsAt instanceof admin.firestore.Timestamp ?
        source.endsAt : generated.endsAt as admin.firestore.Timestamp;
      events.push({
        eventId,
        stationId,
        dateKey,
        templateId: template.templateId,
        availabilityMode: template.availabilityMode,
        status: now.toMillis() < startsAt.toMillis() ? "upcoming" :
          now.toMillis() >= endsAt.toMillis() ? "expired" : "active",
        startsAtMs: startsAt.toMillis(),
        endsAtMs: endsAt.toMillis(),
        updatedAtMs: source.updatedAt instanceof admin.firestore.Timestamp ?
          source.updatedAt.toMillis() : now.toMillis(),
      });
      const state = safeObject(states[template.templateId]);
      if (Object.keys(state).length > 0) {
        responseStates[eventId] = {
          ...state,
          eventId,
          templateId: template.templateId,
          attemptCount: state.status === "completed" ? 1 : 0,
          completionCount: state.status === "completed" ? 1 : 0,
        };
      }
    });

    const completedEntries = regionalEventTemplates
      .map((template) => ({template, state: safeObject(states[template.templateId])}))
      .filter(({template, state}) =>
        template.participationMode === "daily_once" && state.status === "completed");
    return {
      dateKey,
      event: events[0] ?? null,
      events,
      dailyCompleted: completedEntries.length > 0,
      completedEventId: completedEntries
        .map(({state}) => state.eventId)
        .find((value): value is string => typeof value === "string") ?? null,
      hasParticipatedToday: completedEntries.length > 0,
      eventStates: responseStates,
      inventoryCounts: eventInventoryCounts(inventory),
      brokenSistrumCount: inventory[brokenSistrumItemId] ?? 0,
      ownsBastetContract: (inventory[bastetContractItemId] ?? 0) > 0,
      explorationCompletedCount: Math.min(
        explorationDailyLimit,
        safeCount(exploration.completedCount),
      ),
    };
  });
});

export const beginRegionalEvent = onCall(async (request) => {
  const uid = requireAuthUid(request.auth ?? undefined);
  const eventId = requireEventId(request.data?.eventId);
  const attemptId = requireAttemptId(request.data?.attemptId);
  const now = admin.firestore.Timestamp.now();
  const identity = resolveIdentity(request.data, eventId, now);
  const userRef = db.collection("users").doc(uid);
  const dailyRef = userRef.collection("regional_event").doc(identity.dateKey);
  const eventRef = db.collection("stations").doc(identity.stationId)
    .collection("events").doc(`${identity.dateKey}_${identity.templateId}`);

  return db.runTransaction(async (transaction) => {
    const [eventSnapshot, dailySnapshot] = await transaction.getAll(eventRef, dailyRef);
    const dailyData = dailySnapshot.data() ?? {};
    if (!eventSnapshot.exists) throw new HttpsError("not-found", "找不到站點事件資料。");
    assertOpenEvent(eventSnapshot.data() ?? {}, identity, now);
    const states = normalizedDailyStates(anomalyData(dailyData));
    const previous = safeObject(states[identity.templateId]);
    const completedDailyTemplate = regionalEventTemplates.find((template) =>
      template.participationMode === "daily_once" &&
      safeObject(states[template.templateId]).status === "completed");
    if (
      identity.template.participationMode === "daily_once" &&
      completedDailyTemplate
    ) {
      throw new HttpsError("failed-precondition", "今天已完成一次區域事件。");
    }
    if (previous.currentAttemptId === attemptId) {
      return {attemptId, alreadyStarted: true};
    }
    states[identity.templateId] = {
      eventId,
      stationId: identity.stationId,
      status: "in_progress",
      currentAttemptId: attemptId,
      startedAt: now,
    };
    transaction.set(
      dailyRef,
      dailyDocument(identity.dateKey, states, now),
      {merge: true},
    );
    return {attemptId, alreadyStarted: false};
  });
});

export const completeRegionalEvent = onCall(async (request) => {
  const uid = requireAuthUid(request.auth ?? undefined);
  const eventId = requireEventId(request.data?.eventId);
  const attemptId = requireAttemptId(request.data?.attemptId);
  const performanceScore = request.data?.performanceScore;
  if (!Number.isInteger(performanceScore) || performanceScore < 0 || performanceScore > 100) {
    throw new HttpsError("invalid-argument", "performanceScore 不合法。");
  }
  const now = admin.firestore.Timestamp.now();
  const identity = resolveIdentity(request.data, eventId, now);
  const userRef = db.collection("users").doc(uid);
  const dailyRef = userRef.collection("regional_event").doc(identity.dateKey);
  const eventRef = db.collection("stations").doc(identity.stationId)
    .collection("events").doc(`${identity.dateKey}_${identity.templateId}`);

  return db.runTransaction(async (transaction) => {
    const [eventSnapshot, userSnapshot, dailySnapshot] = await transaction.getAll(
      eventRef,
      userRef,
      dailyRef,
    );
    const dailyData = dailySnapshot.data() ?? {};
    if (!eventSnapshot.exists) throw new HttpsError("not-found", "找不到站點事件資料。");
    if (!userSnapshot.exists) throw new HttpsError("not-found", "找不到使用者資料。");
    assertOpenEvent(eventSnapshot.data() ?? {}, identity, now);
    const inventory = safeInventory(userSnapshot.data()?.inventory);
    const currentCoins = safeCount(userSnapshot.data()?.coin);
    const states = normalizedDailyStates(anomalyData(dailyData));
    const state = safeObject(states[identity.templateId]);

    if (
      state.status === "completed" &&
      (state.lastCompletedAttemptId === attemptId ||
        identity.template.participationMode === "daily_once")
    ) {
      return {
        remainingCoins: currentCoins,
        awardedCoins: safeCount(state.awardedCoins) || identity.template.coinReward,
        receivedDrop: state.receivedDrop === true,
        inventoryCounts: eventInventoryCounts(inventory),
        brokenSistrumCount: inventory[brokenSistrumItemId] ?? 0,
        alreadyCompleted: true,
      };
    }
    const completedOtherDailyTemplate = regionalEventTemplates.find((template) =>
      template.templateId !== identity.templateId &&
      template.participationMode === "daily_once" &&
      safeObject(states[template.templateId]).status === "completed");
    if (
      identity.template.participationMode === "daily_once" &&
      completedOtherDailyTemplate
    ) {
      throw new HttpsError("failed-precondition", "今天已完成一次區域事件。");
    }
    if (state.currentAttemptId !== attemptId) {
      throw new HttpsError("failed-precondition", "這次事件嘗試已失效，請重新進入。");
    }
    if (performanceScore < identity.template.completionScore) {
      throw new HttpsError("failed-precondition", "微光仍不穩定，可以再試一次。");
    }

    const receivedDrop = stablePercent(
      `drop|${uid}|${eventId}|${attemptId}|${identity.template.dropItemId}`,
    ) < identity.template.dropPercent;
    const newCoins = currentCoins + identity.template.coinReward;
    if (receivedDrop) {
      inventory[identity.template.dropItemId] =
        (inventory[identity.template.dropItemId] ?? 0) + 1;
    }
    states[identity.templateId] = {
      eventId,
      stationId: identity.stationId,
      status: "completed",
      lastCompletedAttemptId: attemptId,
      completedAt: now,
      lastScore: performanceScore,
      awardedCoins: identity.template.coinReward,
      receivedDrop,
    };
    transaction.update(userRef, {coin: newCoins});
    if (receivedDrop) {
      updateInventoryTargets(
        transaction,
        userRef,
        inventory,
        [identity.template.dropItemId],
      );
    }
    transaction.set(
      dailyRef,
      dailyDocument(identity.dateKey, states, now),
      {merge: true},
    );
    return {
      remainingCoins: newCoins,
      awardedCoins: identity.template.coinReward,
      receivedDrop,
      inventoryCounts: eventInventoryCounts(inventory),
      brokenSistrumCount: inventory[brokenSistrumItemId] ?? 0,
      alreadyCompleted: false,
    };
  });
});

export const completeRegionalExploration = onCall(async (request) => {
  const uid = requireAuthUid(request.auth ?? undefined);
  const runId = requireShortId(request.data?.runId, "runId");
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const mapId = requireShortId(request.data?.mapId, "mapId");
  if (!explorationMapIds.has(mapId)) {
    throw new HttpsError("invalid-argument", "不是有效的探索地圖。");
  }
  const seed = request.data?.seed;
  if (!Number.isInteger(seed) || seed < 0 || seed > 0x7fffffff) {
    throw new HttpsError("invalid-argument", "探索 seed 不合法。");
  }
  const rawRewards = safeObject(request.data?.rewards);
  const rewards: Record<string, number> = {};
  let rewardTotal = 0;
  for (const [itemId, value] of Object.entries(rawRewards)) {
    if (!explorationItemIds.includes(itemId as typeof explorationItemIds[number])) {
      throw new HttpsError("invalid-argument", "探索素材不合法。");
    }
    if (!Number.isInteger(value) || (value as number) <= 0 || (value as number) > 12) {
      throw new HttpsError("invalid-argument", "探索素材數量不合法。");
    }
    rewards[itemId] = value as number;
    rewardTotal += value as number;
  }
  // 每小關只有 30% 掉落率，因此整場可能合法地沒有取得素材。
  if (rewardTotal > 40) {
    throw new HttpsError("invalid-argument", "探索結算內容不合法。");
  }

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
    const dailyData = dailySnapshot.data() ?? {};
    const exploration = safeObject(dailyData.exploration);
    const completedCount = Math.min(
      explorationDailyLimit,
      safeCount(exploration.completedCount),
    );
    const claimedRunIds = Array.isArray(exploration.claimedRunIds) ?
      exploration.claimedRunIds
        .filter((value): value is string => typeof value === "string")
        .slice(-explorationDailyLimit) : [];
    const completedRuns = safeObject(exploration.completedRuns);

    if (claimedRunIds.includes(runId)) {
      const previousRun = safeObject(completedRuns[runId]);
      const previousRewards = safeObject(previousRun.rewards);
      return {
        runId,
        mapId: typeof previousRun.mapId === "string" ? previousRun.mapId : mapId,
        rewards: previousRewards,
        completedCount,
        remainingCount: Math.max(0, explorationDailyLimit - completedCount),
        alreadyClaimed: true,
      };
    }
    if (completedCount >= explorationDailyLimit) {
      throw new HttpsError("failed-precondition", "今天的區域探索次數已用完。");
    }

    const inventory = safeInventory(userSnapshot.data()?.inventory);
    for (const [itemId, amount] of Object.entries(rewards)) {
      inventory[itemId] = (inventory[itemId] ?? 0) + amount;
    }
    const nextCount = completedCount + 1;
    const nextClaimedRunIds = [...claimedRunIds, runId].slice(
      -explorationDailyLimit,
    );
    const nextRuns = {
      ...completedRuns,
      [runId]: {
        runId,
        mapId,
        stationId,
        seed,
        rewards,
        completedAt: now,
      },
    };
    updateInventoryTargets(
      transaction,
      userRef,
      inventory,
      Object.keys(rewards),
    );
    transaction.set(
      dailyRef,
      {
        schemaVersion: 4,
        dateKey,
        exploration: {
          completedCount: nextCount,
          claimedRunIds: nextClaimedRunIds,
          completedRuns: nextRuns,
          updatedAt: now,
        },
        updatedAt: now,
      },
      {merge: true},
    );
    return {
      runId,
      mapId,
      rewards,
      completedCount: nextCount,
      remainingCount: Math.max(0, explorationDailyLimit - nextCount),
      alreadyClaimed: false,
    };
  });
});

export const exchangeRegionalEventShopItem = onCall(async (request) => {
  const uid = requireAuthUid(request.auth ?? undefined);
  const shopItemId = requireShortId(request.data?.shopItemId, "shopItemId");
  const shopItem = regionalEventShopItems.find((item) => item.shopItemId === shopItemId);
  if (!shopItem) throw new HttpsError("invalid-argument", "不是有效的事件兌換品。");
  const userRef = db.collection("users").doc(uid);
  return db.runTransaction(async (transaction) => {
    const userSnapshot = await transaction.get(userRef);
    if (!userSnapshot.exists) throw new HttpsError("not-found", "找不到使用者資料。");
    const inventory = safeInventory(userSnapshot.data()?.inventory);
    if (shopItem.unique && (inventory[shopItem.rewardItemId] ?? 0) > 0) {
      throw new HttpsError("already-exists", "已持有這項限定物品。");
    }
    if ((inventory[shopItem.costItemId] ?? 0) < shopItem.costAmount) {
      throw new HttpsError("resource-exhausted", "事件兌換素材不足。");
    }
    inventory[shopItem.costItemId] -= shopItem.costAmount;
    inventory[shopItem.rewardItemId] =
      (inventory[shopItem.rewardItemId] ?? 0) + shopItem.rewardAmount;
    updateInventoryTargets(
      transaction,
      userRef,
      inventory,
      [shopItem.costItemId, shopItem.rewardItemId],
    );
    return {
      brokenSistrumCount: inventory[brokenSistrumItemId] ?? 0,
      ownsBastetContract: (inventory[bastetContractItemId] ?? 0) > 0,
      inventoryCounts: eventInventoryCounts(inventory),
    };
  });
});
