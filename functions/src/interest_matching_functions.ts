import {createHash} from "crypto";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import * as admin from "firebase-admin";

const db = admin.firestore();
const presenceTtlMs = 35 * 60 * 1000;
const matchTtlMs = 5 * 60 * 1000;
const acceptedMatchTtlMs = 24 * 60 * 60 * 1000;
const mediumCooldownMs = 60 * 60 * 1000;
const lowCooldownMs = 24 * 60 * 60 * 1000;
const topicRefreshMs = 60 * 60 * 1000;
const topicBankCacheMs = 5 * 60 * 1000;

type JsonMap = Record<string, unknown>;

type TopicBankItem = {
  id: string;
  enabled: boolean;
  categoryIds: string[];
  prompt: string;
  options: string[];
};

type TopicBank = {
  bankVersion: string;
  topics: TopicBankItem[];
};

let topicBankCache: {expiresAt: number; bank: TopicBank} | null = null;

function authUid(request: {auth?: {uid?: string}}): string {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");
  return uid;
}

function id(value: unknown, field: string): string {
  if (typeof value !== "string" || value.length < 1 || value.length > 120 || value.includes("/")) {
    throw new HttpsError("invalid-argument", `${field} 不合法。`);
  }
  return value;
}

function stationRef(stationId: string) {
  return db.collection("stations").doc(stationId).collection("matching");
}

function summaryRef(stationId: string) {
  return stationRef(stationId).doc("summary");
}

function ownerKey(uid: string): string {
  return createHash("sha256").update(uid).digest("hex");
}

function stringList(value: unknown, max: number): string[] {
  if (!Array.isArray(value)) return [];
  return [...new Set(value.filter((item): item is string =>
    typeof item === "string" && item.length > 0 && item.length <= 80,
  ))].slice(0, max);
}

function answerMap(value: unknown): Record<string, string> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, string> = {};
  for (const [questionId, raw] of Object.entries(value as JsonMap)) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) continue;
    const optionId = (raw as JsonMap).optionId;
    if (typeof optionId === "string" && questionId.length <= 120) {
      result[questionId] = optionId.slice(0, 80);
    }
  }
  return Object.fromEntries(Object.entries(result).slice(0, 80));
}

function isLive(data: JsonMap, nowMs: number): boolean {
  const expiresAt = data.expiresAt;
  return expiresAt instanceof admin.firestore.Timestamp && expiresAt.toMillis() > nowMs;
}

function summaryPresenceIds(value: unknown): string[] {
  return stringList(value, 200);
}

function summaryExpiryMap(value: unknown): Record<string, admin.firestore.Timestamp> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, admin.firestore.Timestamp> = {};
  for (const [presenceId, raw] of Object.entries(value as JsonMap)) {
    if (raw instanceof admin.firestore.Timestamp) result[presenceId] = raw;
  }
  return result;
}

function summaryCategoryIdsByPresence(value: unknown): Record<string, string[]> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, string[]> = {};
  for (const [presenceId, raw] of Object.entries(value as JsonMap)) {
    result[presenceId] = stringList(raw, 12);
  }
  return result;
}

function summaryPresenceMap(value: unknown): Record<string, JsonMap> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, JsonMap> = {};
  for (const [presenceId, raw] of Object.entries(value as JsonMap)) {
    if (raw && typeof raw === "object" && !Array.isArray(raw)) {
      result[presenceId] = raw as JsonMap;
    }
  }
  return result;
}

function summaryCategoryCounts(value: unknown): Record<string, number> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, number> = {};
  for (const [categoryId, raw] of Object.entries(value as JsonMap)) {
    if (typeof raw === "number" && raw > 0) result[categoryId] = Math.floor(raw);
  }
  return result;
}

function adjustCategoryCounts(
  value: unknown,
  categoryIds: string[],
  delta: number,
): Record<string, number> {
  const counts = summaryCategoryCounts(value);
  for (const categoryId of categoryIds) {
    const next = (counts[categoryId] ?? 0) + delta;
    if (next > 0) counts[categoryId] = next;
    else delete counts[categoryId];
  }
  return counts;
}

function summaryData(
  data: JsonMap,
  presences: Record<string, JsonMap>,
  presenceIds: string[],
  expiresAtByPresence: Record<string, admin.firestore.Timestamp>,
  categoryIdsByPresence: Record<string, string[]>,
  activeCount: number,
  categoryCounts: Record<string, number>,
  nowMs: number,
): JsonMap {
  return {
    recordType: "summary",
    presences,
    activePresenceIds: presenceIds,
    presenceExpiresAt: expiresAtByPresence,
    presenceCategoryIds: categoryIdsByPresence,
    activeCount,
    categoryCounts,
    ...(data.topicId ? {
      topicId: data.topicId,
      topicPrompt: data.topicPrompt,
      topicOptions: data.topicOptions,
      topicCategoryIds: data.topicCategoryIds,
      topicVoteCounts: data.topicVoteCounts,
      topicCreatedAt: data.topicCreatedAt,
      topicExpiresAt: data.topicExpiresAt,
    } : {}),
    updatedAt: admin.firestore.Timestamp.fromMillis(nowMs),
  };
}

function sanitizeSummary(
  data: JsonMap,
  topicVotedByUser = false,
  topicVotedOption?: string,
): JsonMap {
  return {
    recordType: "summary",
    activeCount: typeof data.activeCount === "number" ? data.activeCount : 0,
    categoryCounts: summaryCategoryCounts(data.categoryCounts),
    ...(data.topicId ? {
      topicId: data.topicId,
      topicPrompt: data.topicPrompt,
      topicOptions: data.topicOptions,
      topicCategoryIds: data.topicCategoryIds,
      topicVoteCounts: data.topicVoteCounts,
      topicCreatedAt: data.topicCreatedAt,
      topicExpiresAt: data.topicExpiresAt,
      topicVotedByUser,
      ...(topicVotedOption ? {topicVotedOption} : {}),
    } : {}),
    updatedAt: data.updatedAt,
  };
}

function topCategoryIds(categoryCounts: Record<string, number>): string[] {
  return Object.entries(categoryCounts)
    .sort((left, right) => right[1] - left[1])
    .slice(0, 5)
    .map(([categoryId]) => categoryId);
}

function emergencyTopic(): TopicBank {
  return {
    bankVersion: "emergency",
    topics: [{
      id: "emergency.chat",
      enabled: true,
      categoryIds: [],
      prompt: "如果現在有一段空檔，你會想聊哪種輕鬆話題？",
      options: ["聊一部作品", "聊一趟旅程"],
    }],
  };
}

function parseTopicBank(raw: unknown): TopicBank {
  if (typeof raw !== "string" || raw.trim().length === 0) {
    throw new Error("empty topic bank");
  }
  const root = JSON.parse(raw) as JsonMap;
  if (!root || typeof root !== "object" || !Array.isArray(root.topics)) {
    throw new Error("invalid topic bank root");
  }
  const topics: TopicBankItem[] = [];
  const ids = new Set<string>();
  for (const rawTopic of root.topics) {
    if (!rawTopic || typeof rawTopic !== "object") continue;
    const topic = rawTopic as JsonMap;
    const topicId = typeof topic.id === "string" ? topic.id.trim() : "";
    const prompt = typeof topic.prompt === "string" ? topic.prompt.trim() : "";
    const options = stringList(topic.options, 2);
    const categoryIds = stringList(topic.categoryIds, 5);
    if (!topicId || !prompt || options.length !== 2 || ids.has(topicId)) continue;
    ids.add(topicId);
    topics.push({
      id: topicId,
      enabled: topic.enabled !== false,
      categoryIds,
      prompt: prompt.slice(0, 200),
      options,
    });
  }
  if (topics.length < 1000) throw new Error("topic bank has fewer than 1000 topics");
  return {
    bankVersion: typeof root.bankVersion === "string" ? root.bankVersion : "unknown",
    topics,
  };
}

async function loadTopicBank(): Promise<TopicBank> {
  const now = Date.now();
  if (topicBankCache && topicBankCache.expiresAt > now) return topicBankCache.bank;
  try {
    const template = await admin.remoteConfig().getTemplate();
    const parameter =
      template.parameters["interest_station_topic_bank_json"] ??
      Object.values(template.parameterGroups ?? {})
        .map((group) => group.parameters["interest_station_topic_bank_json"])
        .find((candidate) => candidate != null);
    const raw = (parameter?.defaultValue as {value?: unknown} | undefined)?.value;
    const bank = parseTopicBank(raw);
    topicBankCache = {expiresAt: now + topicBankCacheMs, bank};
    return bank;
  } catch (error) {
    console.error("Unable to load station topic bank from Remote Config", error);
    const bank = emergencyTopic();
    topicBankCache = {expiresAt: now + topicBankCacheMs, bank};
    return bank;
  }
}

function stableUnit(seedInput: string): number {
  let seed = 2166136261;
  for (let index = 0; index < seedInput.length; index += 1) {
    seed ^= seedInput.charCodeAt(index);
    seed = Math.imul(seed, 16777619);
  }
  return (seed >>> 0) / 4294967296;
}

function createTopic(
  stationId: string,
  nowMs: number,
  categoryCounts: Record<string, number>,
  bank: TopicBank,
  previousTopicId = "",
): JsonMap {
  const topicBucket = Math.floor(nowMs / topicRefreshMs);
  const topCategories = topCategoryIds(categoryCounts);
  const totalInterest = Object.values(categoryCounts).reduce((sum, value) => sum + value, 0);
  const seedInput = `${stationId}|${topicBucket}|${topCategories.join(",")}`;
  const scored = bank.topics
    .filter((topic) => topic.enabled && topic.id !== previousTopicId)
    .map((topic) => {
      const relevance = topic.categoryIds.reduce(
        (sum, categoryId) => sum + (categoryCounts[categoryId] ?? 0),
        0,
      );
      const normalizedRelevance = totalInterest > 0 ? relevance / totalInterest : 0;
      const categoryCoverage = topic.categoryIds.filter((categoryId) =>
        topCategories.includes(categoryId),
      ).length;
      // 主要依照目前站點興趣排序，最後保留小比例的 deterministic jitter，
      // 讓同一個人反覆進入無人站點也不會永遠得到同一題。
      const jitter = stableUnit(`${seedInput}|${topic.id}`);
      const score = normalizedRelevance * 100 + categoryCoverage * 8 + jitter * 12;
      return {topic, score};
    })
    .sort((left, right) => right.score - left.score)
    .slice(0, 24);
  const candidates = scored.length > 0 ? scored : bank.topics.slice(0, 1).map((topic) => ({topic, score: 1}));
  const totalWeight = candidates.reduce((sum, item) => sum + Math.max(1, item.score), 0);
  let cursor = stableUnit(`${seedInput}|pick`) * totalWeight;
  let selected = candidates[candidates.length - 1].topic;
  for (const candidate of candidates) {
    cursor -= Math.max(1, candidate.score);
    if (cursor <= 0) {
      selected = candidate.topic;
      break;
    }
  }
  const topicId = `interest_${stationId}_${topicBucket}_${selected.id}`;
  return {
    topicId,
    prompt: selected.prompt,
    options: selected.options,
    categoryIds: selected.categoryIds.length > 0 ? selected.categoryIds : topCategories,
    createdAt: admin.firestore.Timestamp.fromMillis(nowMs),
    expiresAt: admin.firestore.Timestamp.fromMillis(nowMs + topicRefreshMs),
  };
}

function archiveTopicText(data: JsonMap): string {
  const prompt = typeof data.topicPrompt === "string" ? data.topicPrompt : "上一個站點話題";
  const options = stringList(data.topicOptions, 3);
  const counts = data.topicVoteCounts && typeof data.topicVoteCounts === "object"
    ? data.topicVoteCounts as Record<string, unknown>
    : {};
  const discussion = options.length > 0
    ? options.map((option) => `${option} ${(typeof counts[option] === "number" ? counts[option] : 0)}票`).join("、")
    : "目前沒有投票紀錄";
  return `上一輪站點話題：${prompt}\n討論結果：${discussion}`;
}

function topicAnnouncementText(prompt: string): string {
  return `大家來聊聊這個話題吧！\n${prompt}`;
}

function scoreMatch(
  leftCategories: string[],
  leftAnswers: Record<string, string>,
  rightCategories: string[],
  rightAnswers: Record<string, string>,
): {score: number; reasonIds: string[]; sharedCategoryIds: string[]} {
  const reasons: string[] = [];
  const rightSet = new Set(rightCategories);
  const shared = leftCategories.filter((category) => rightSet.has(category));
  if (shared.length > 0) reasons.push("shared_category");

  let score = shared.length * 4;
  for (const [questionId, optionId] of Object.entries(leftAnswers)) {
    const other = rightAnswers[questionId];
    if (!other) continue;
    if (other === optionId) {
      score += 3;
      if (!reasons.includes("same_answer")) reasons.push("same_answer");
    } else {
      score += 1.5;
      if (!reasons.includes("opposite_answer")) reasons.push("opposite_answer");
    }
  }
  return {
    score,
    reasonIds: reasons.slice(0, 3),
    sharedCategoryIds: shared.slice(0, 5),
  };
}

function publicCard(userData: JsonMap, categoryIds: string[], reasonIds: string[]): JsonMap {
  return {
    displayName: typeof userData.userName === "string" ? userData.userName.slice(0, 40) : "匿名用戶",
    callSign: typeof userData.callSign === "string" ? userData.callSign.slice(0, 20) : "----",
    avatarUrl: typeof userData.imgUrl === "string" ? userData.imgUrl.slice(0, 500) : null,
    sharedCategoryIds: categoryIds.slice(0, 5),
    reasonIds: reasonIds.slice(0, 3),
  };
}

async function profileAnswers(uid: string): Promise<{
  categoryIds: string[];
  answers: Record<string, string>;
}> {
  const snapshot = await db.collection("users").doc(uid)
    .collection("interests").doc("profile").get();
  const data = snapshot.data() ?? {};
  return {
    categoryIds: stringList(data.categoryIds, 12),
    answers: answerMap(data.answers),
  };
}

export const enterStationPresence = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const sessionId = id(request.data?.sessionId, "sessionId");
  const includeInterests = request.data?.includeInterests === true;
  const firestoreProfile = includeInterests
    ? await profileAnswers(uid)
    : {categoryIds: [], answers: {}};
  // 類別以 SQLite 目前選擇結果為準，避免剛選完興趣但 profile 尚未同步時
  // 進站沒有可用的話題依據；回答內容仍只使用伺服器讀取的 profile answers。
  const requestedCategoryIds = stringList(request.data?.categoryIds, 12);
  const profile = {
    categoryIds: includeInterests && requestedCategoryIds.length > 0
      ? requestedCategoryIds
      : firestoreProfile.categoryIds,
    answers: firestoreProfile.answers,
  };
  const matching = stationRef(stationId);
  const hash = ownerKey(uid);
  const frequency = request.data?.frequency;
  if (!["high", "medium", "low"].includes(frequency)) {
    throw new HttpsError("invalid-argument", "matching 頻率不合法。");
  }
  // 同一個使用者在同一站點共用 presence 文件；重入只更新 TTL，不新增人數。
  const presenceId = `presence_${ownerKey(uid)}`;
  const now = admin.firestore.Timestamp.now();
  const expiresAt = admin.firestore.Timestamp.fromMillis(now.toMillis() + presenceTtlMs);
  const summary = summaryRef(stationId);
  const topicArchiveMessageId = `topic_archive_${Math.floor(now.toMillis() / topicRefreshMs)}`;
  const topicArchiveMessageRef = db.collection("stations").doc(stationId)
    .collection("messages").doc(topicArchiveMessageId);
  const topicStartMessageRef = db.collection("stations").doc(stationId)
    .collection("messages").doc(`topic_start_${Math.floor(now.toMillis() / topicRefreshMs)}`);
  // 題庫只在函式 instance 的短期快取失效時讀一次，絕不放進 Firestore
  // transaction，避免 transaction retry 重複打 Remote Config。
  const topicBank = await loadTopicBank();
  let publicSummary: JsonMap = {};
  await db.runTransaction(async (transaction) => {
    const summarySnapshot = await transaction.get(summary);
    const summaryDataBefore = summarySnapshot.data() ?? {};
    const presences = summaryPresenceMap(summaryDataBefore.presences);
    const presenceIds = summaryPresenceIds(summaryDataBefore.activePresenceIds);
    const expiresAtByPresence = summaryExpiryMap(summaryDataBefore.presenceExpiresAt);
    const categoryIdsByPresence = summaryCategoryIdsByPresence(
      summaryDataBefore.presenceCategoryIds,
    );
    let categoryCounts = summaryCategoryCounts(summaryDataBefore.categoryCounts);
    for (const oldPresenceId of presenceIds) {
      const oldExpiresAt = expiresAtByPresence[oldPresenceId];
      if (!oldExpiresAt || oldExpiresAt.toMillis() <= now.toMillis()) {
        categoryCounts = adjustCategoryCounts(
          categoryCounts,
          stringList(presences[oldPresenceId]?.categoryIds, 12).length > 0
            ? stringList(presences[oldPresenceId]?.categoryIds, 12)
            : categoryIdsByPresence[oldPresenceId] ?? [],
          -1,
        );
        delete expiresAtByPresence[oldPresenceId];
        delete categoryIdsByPresence[oldPresenceId];
        delete presences[oldPresenceId];
      }
    }
    const activeIds = presenceIds.filter((id) => expiresAtByPresence[id]);
    const alreadyActive = activeIds.includes(presenceId);
    if (!alreadyActive) activeIds.push(presenceId);
    expiresAtByPresence[presenceId] = expiresAt;
    if (alreadyActive) {
      categoryCounts = adjustCategoryCounts(
        categoryCounts,
        stringList(presences[presenceId]?.categoryIds, 12),
        -1,
      );
    }
    categoryCounts = adjustCategoryCounts(categoryCounts, profile.categoryIds, 1);
    categoryIdsByPresence[presenceId] = profile.categoryIds;
    let nextSummaryData = summaryData(
      summaryDataBefore,
      presences,
      activeIds,
      expiresAtByPresence,
      categoryIdsByPresence,
      activeIds.length,
      categoryCounts,
      now.toMillis(),
    );
    let topicVotedByUser = false;
    let topicVotedOption: string | undefined;
    if (typeof summaryDataBefore.topicId === "string" && summaryDataBefore.topicId) {
      const voteSnapshot = await transaction.get(
        matching.doc(`topic_vote_${summaryDataBefore.topicId}_${hash}`),
      );
      topicVotedByUser = voteSnapshot.exists;
      const voteData = voteSnapshot.data() ?? {};
      if (typeof voteData.option === "string") topicVotedOption = voteData.option;
    }
    const oldTopicUpdatedAt = summaryDataBefore.topicUpdatedAt;
    const topicIsStale = !(oldTopicUpdatedAt instanceof admin.firestore.Timestamp) ||
      now.toMillis() - oldTopicUpdatedAt.toMillis() >= topicRefreshMs;
    const existingTopicId = typeof summaryDataBefore.topicId === "string"
      ? summaryDataBefore.topicId
      : "";
    const shouldBackfillTopicAnnouncement = !topicIsStale &&
      existingTopicId.length > 0 &&
      summaryDataBefore.topicAnnouncementSent !== true;
    if (topicIsStale && activeIds.length >= 1 && Object.keys(categoryCounts).length > 0) {
      const [topicArchiveMessageSnapshot, topicStartMessageSnapshot] = await transaction.getAll(
        topicArchiveMessageRef,
        topicStartMessageRef,
      );
      const topic = createTopic(
        stationId,
        now.toMillis(),
        categoryCounts,
        topicBank,
        existingTopicId,
      );
      nextSummaryData = {
        ...nextSummaryData,
        topicId: topic.topicId,
        topicPrompt: topic.prompt,
        topicOptions: topic.options,
        topicCategoryIds: topic.categoryIds,
        topicVoteCounts: {},
        topicCreatedAt: topic.createdAt,
        topicExpiresAt: topic.expiresAt,
        topicUpdatedAt: now,
        topicAnnouncementSent: true,
      };
      topicVotedByUser = false;
      topicVotedOption = undefined;
      if (!topicArchiveMessageSnapshot.exists && summaryDataBefore.topicId) {
        transaction.create(topicArchiveMessageRef, {
          messageType: "text",
          text: archiveTopicText(summaryDataBefore),
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: null,
          sentTime: now,
          senderTitle: "站點燈塔",
          topicId: topic.topicId,
        });
      }
      if (!topicStartMessageSnapshot.exists) {
        transaction.create(topicStartMessageRef, {
          messageType: "text",
          text: topicAnnouncementText(
            typeof topic.prompt === "string" ? topic.prompt : "今天的站點話題",
          ),
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: null,
          sentTime: now,
          senderTitle: "站點燈塔",
          topicId: topic.topicId,
        });
      }
    }
    if (shouldBackfillTopicAnnouncement) {
      const existingTopicStartMessageRef = db.collection("stations").doc(stationId)
        .collection("messages").doc(`topic_start_${existingTopicId}`);
      const existingTopicStartMessageSnapshot = await transaction.get(
        existingTopicStartMessageRef,
      );
      if (!existingTopicStartMessageSnapshot.exists) {
        transaction.create(existingTopicStartMessageRef, {
          messageType: "text",
          text: topicAnnouncementText(
            typeof summaryDataBefore.topicPrompt === "string"
              ? summaryDataBefore.topicPrompt
              : "今天的站點話題",
          ),
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: null,
          sentTime: now,
          senderTitle: "站點燈塔",
          topicId: existingTopicId,
        });
      }
      nextSummaryData = {
        ...nextSummaryData,
        topicAnnouncementSent: true,
      };
    }
    presences[presenceId] = {
      recordType: "presence",
      available: true,
      ownerKey: hash,
      ownerUid: uid,
      presenceId,
      sessionId,
      categoryIds: profile.categoryIds,
      answers: profile.answers,
      expiresAt,
      updatedAt: now,
      // 每次 enter 都代表新的進站 session；高頻模式可在新 session 再嘗試一次。
      matchAttempted: false,
    };
    nextSummaryData.presences = presences;
    publicSummary = sanitizeSummary(
      nextSummaryData,
      topicVotedByUser,
      topicVotedOption,
    );
    transaction.set(summary, nextSummaryData, {merge: true});
  });
  return {
    presenceId,
    expiresAt: expiresAt.toMillis(),
    summary: publicSummary,
    matchResult: {status: "none"},
  };
});

export const refreshStationPresence = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const presenceId = id(request.data?.presenceId, "presenceId");
  const sessionId = id(request.data?.sessionId, "sessionId");
  const summary = summaryRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const expiresAt = admin.firestore.Timestamp.fromMillis(now.toMillis() + presenceTtlMs);
  await db.runTransaction(async (transaction) => {
    const summarySnapshot = await transaction.get(summary);
    const summaryDataBefore = summarySnapshot.data() ?? {};
    const presenceIds = summaryPresenceIds(summaryDataBefore.activePresenceIds);
    const expiresAtByPresence = summaryExpiryMap(summaryDataBefore.presenceExpiresAt);
    const categoryIdsByPresence = summaryCategoryIdsByPresence(
      summaryDataBefore.presenceCategoryIds,
    );
    const presences = summaryPresenceMap(summaryDataBefore.presences);
    const presenceData = presences[presenceId] ?? {};
    if (!summarySnapshot.exists ||
        presenceData.ownerKey !== ownerKey(uid) || presenceData.sessionId !== sessionId ||
        !presenceIds.includes(presenceId) ||
        !isLive(presenceData, now.toMillis())) {
      throw new HttpsError("permission-denied", "presence 不屬於目前使用者。");
    }
    expiresAtByPresence[presenceId] = expiresAt;
    presences[presenceId] = {
      ...presenceData,
      expiresAt,
      updatedAt: now,
    };
    transaction.set(summary, summaryData(
      summaryDataBefore,
      presences,
      presenceIds,
      expiresAtByPresence,
      categoryIdsByPresence,
      (summaryDataBefore.activeCount as number) ?? presenceIds.length,
      summaryCategoryCounts(summaryDataBefore.categoryCounts),
      now.toMillis(),
    ), {merge: true});
  });
  return {expiresAt: expiresAt.toMillis()};
});

export const getStationPresenceSummary = onCall(async (request) => {
  authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const snapshot = await summaryRef(stationId).get();
  return sanitizeSummary(snapshot.data() ?? {});
});

export const leaveStationPresence = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const presenceId = id(request.data?.presenceId, "presenceId");
  const sessionId = id(request.data?.sessionId, "sessionId");
  await db.runTransaction(async (transaction) => {
    const summary = summaryRef(stationId);
    const [summarySnapshot] = await transaction.getAll(summary);
    const summaryDataBefore = summarySnapshot.data() ?? {};
    const presenceIds = summaryPresenceIds(summaryDataBefore.activePresenceIds);
    const expiresAtByPresence = summaryExpiryMap(summaryDataBefore.presenceExpiresAt);
    const categoryIdsByPresence = summaryCategoryIdsByPresence(
      summaryDataBefore.presenceCategoryIds,
    );
    const presences = summaryPresenceMap(summaryDataBefore.presences);
    const presenceData = presences[presenceId] ?? {};
    if (!summarySnapshot.exists ||
        presenceData.ownerKey !== ownerKey(uid) || presenceData.sessionId !== sessionId ||
        !presenceIds.includes(presenceId)) {
      throw new HttpsError("permission-denied", "presence 不屬於目前使用者。");
    }
    const nextPresenceIds = presenceIds.filter((id) => id !== presenceId);
    delete expiresAtByPresence[presenceId];
    delete categoryIdsByPresence[presenceId];
    delete presences[presenceId];
    const nextCategoryCounts = adjustCategoryCounts(
      summaryDataBefore.categoryCounts,
      stringList(presenceData.categoryIds, 12),
      -1,
    );
    transaction.set(summary, summaryData(
      summaryDataBefore,
      presences,
      nextPresenceIds,
      expiresAtByPresence,
      categoryIdsByPresence,
      Math.max(0, ((summaryDataBefore.activeCount as number) ?? presenceIds.length) - 1),
      nextCategoryCounts,
      Date.now(),
    ), {merge: true});
  });
  return {ok: true};
});

export const requestStationMatch = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const presenceId = id(request.data?.presenceId, "presenceId");
  const frequency = request.data?.frequency;
  if (!["high", "medium", "low"].includes(frequency)) {
    throw new HttpsError("invalid-argument", "matching 頻率不合法。");
  }
  const matching = stationRef(stationId);
  const summary = summaryRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const requesterLock = matching.doc(`lock_${ownerKey(uid)}`);
  return db.runTransaction(async (transaction) => {
    const [summarySnapshot, lockSnapshot, cooldownSnapshot] =
      await transaction.getAll(
        summary,
        requesterLock,
        matching.doc(`cooldown_${ownerKey(uid)}`),
      );
    const summaryDataBefore = summarySnapshot.data() ?? {};
    const presences = summaryPresenceMap(summaryDataBefore.presences);
    const requesterPresence = presences[presenceId] ?? {};
    const presenceIds = summaryPresenceIds(summaryDataBefore.activePresenceIds);
    const expiresAtByPresence = summaryExpiryMap(summaryDataBefore.presenceExpiresAt);
    if (!summarySnapshot.exists ||
        requesterPresence.ownerKey !== ownerKey(uid) ||
        !presenceIds.includes(presenceId) ||
        !expiresAtByPresence[presenceId] ||
        expiresAtByPresence[presenceId].toMillis() <= now.toMillis()) {
      throw new HttpsError("failed-precondition", "目前 presence 已失效。");
    }
    const lock = lockSnapshot.data() ?? {};
    if (lock.matchId && isLive(lock, now.toMillis())) {
      return {status: "pending", matchId: lock.matchId};
    }
    const cooldown = cooldownSnapshot.data() ?? {};
    if (isLive(cooldown, now.toMillis())) return {status: "cooldown"};
    if (frequency === "high" && requesterPresence.matchAttempted === true) {
      return {status: "cooldown"};
    }

    const requesterAnswers = answerMap(requesterPresence.answers);
    const requestedIds = presenceIds
      .filter((candidateId) => candidateId !== presenceId &&
        expiresAtByPresence[candidateId] &&
        expiresAtByPresence[candidateId].toMillis() > now.toMillis())
      .slice(0, 5);
    const candidatePresences = requestedIds.map((candidateId) =>
      presences[candidateId] ?? {});
    const candidateHashes = candidatePresences.map((data) => {
      return typeof data.ownerKey === "string" ? data.ownerKey : "";
    });
    const candidateLockRefs = candidateHashes.map((hash) =>
      matching.doc(`lock_${hash}`));
    const candidateLockSnapshots = candidateLockRefs.length > 0
      ? await transaction.getAll(...candidateLockRefs)
      : [];
    const viable: Array<{
      presenceId: string;
      data: JsonMap;
      answers: Record<string, string>;
      score: number;
      reasonIds: string[];
      sharedCategoryIds: string[];
    }> = [];
    for (let index = 0; index < requestedIds.length; index += 1) {
      const candidateId = requestedIds[index];
      const candidatePresence = candidatePresences[index];
      const lockSnapshot = candidateLockSnapshots[index];
      if (candidatePresence.recordType !== "presence") continue;
      const candidateHash = typeof candidatePresence.ownerKey === "string" ? candidatePresence.ownerKey : "";
      if (!candidateHash) continue;
      if (lockSnapshot.exists && isLive(lockSnapshot.data() ?? {}, now.toMillis())) continue;
      const candidateAnswers = answerMap(candidatePresence.answers);
      const scored = scoreMatch(
        stringList(requesterPresence.categoryIds, 12),
        requesterAnswers,
        stringList(candidatePresence.categoryIds, 12),
        candidateAnswers,
      );
      viable.push({
        presenceId: candidateId,
        data: {
          ownerKey: candidateHash,
          ownerUid: candidatePresence.ownerUid,
          categoryIds: stringList(candidatePresence.categoryIds, 12),
        },
        answers: candidateAnswers,
        score: scored.score,
        reasonIds: scored.reasonIds,
        sharedCategoryIds: scored.sharedCategoryIds,
      });
    }
    transaction.update(summary, {
      [`presences.${presenceId}.matchAttempted`]: true,
    });
    if (frequency !== "high") {
      const cooldownMs = frequency === "low" ? lowCooldownMs : mediumCooldownMs;
      transaction.set(matching.doc(`cooldown_${ownerKey(uid)}`), {
        recordType: "match_cooldown",
        cooldownUntil: admin.firestore.Timestamp.fromMillis(now.toMillis() + cooldownMs),
      });
    }
    if (viable.length === 0) return {status: "none"};
    viable.sort((left, right) => right.score - left.score);
    const selected = viable[0];
    const recipientUidHash = typeof selected.data.ownerKey === "string" ? selected.data.ownerKey : "";
    const recipientUid = typeof selected.data.ownerUid === "string" ? selected.data.ownerUid : "";
    if (!recipientUidHash) return {status: "none"};
    if (!recipientUid) return {status: "none"};
    const matchId = `match_${Date.now()}_${ownerKey(uid).slice(0, 12)}`;
    const expiresAt = admin.firestore.Timestamp.fromMillis(now.toMillis() + matchTtlMs);
    const recipientLock = matching.doc(`lock_${recipientUidHash}`);
    const matchRef = matching.doc(matchId);
    transaction.set(matchRef, {
      recordType: "match",
      matchId,
      requesterUidHash: ownerKey(uid),
      recipientUidHash,
      requesterUid: uid,
      recipientUid,
      participantHashes: [ownerKey(uid), recipientUidHash],
      requesterPresenceId: presenceId,
      recipientPresenceId: selected.presenceId,
      status: "pending",
      requesterConsent: true,
      recipientConsent: false,
      reasonIds: selected.reasonIds,
      sharedCategoryIds: selected.sharedCategoryIds,
      expiresAt,
      createdAt: now,
    });
    transaction.set(requesterLock, {recordType: "match_lock", matchId, expiresAt});
    transaction.set(recipientLock, {recordType: "match_lock", matchId, expiresAt});
    return {status: "pending", matchId};
  });
});

export const getStationMatchStatus = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const matching = stationRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const matches = await matching.where("recordType", "==", "match")
    .where("participantHashes", "array-contains", ownerKey(uid)).limit(5).get();
  for (const match of matches.docs) {
    const data = match.data() as JsonMap;
    if (!isLive(data, now.toMillis())) continue;
    const status = typeof data.status === "string" ? data.status : "none";
    if (status === "pending" || status === "accepted") {
      const cards = data.cardDataByHash && typeof data.cardDataByHash === "object"
        ? data.cardDataByHash as JsonMap
        : {};
      const cardData = cards[ownerKey(uid)] && typeof cards[ownerKey(uid)] === "object"
        ? cards[ownerKey(uid)] as JsonMap
        : {};
      return {
        status,
        matchId: match.id,
        role: data.requesterUidHash === ownerKey(uid) ? "requester" : "recipient",
        reasonIds: stringList(data.reasonIds, 3),
        cardData,
      };
    }
  }
  return {status: "none"};
});

export const respondToStationMatch = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const matchId = id(request.data?.matchId, "matchId");
  const accept = request.data?.accept === true;
  const matching = stationRef(stationId);
  const matchRef = matching.doc(matchId);
  const now = admin.firestore.Timestamp.now();
  return db.runTransaction(async (transaction) => {
    const matchSnapshot = await transaction.get(matchRef);
    const data = matchSnapshot.data() ?? {};
    const hash = ownerKey(uid);
    const participantHashes = stringList(data.participantHashes, 2);
    if (!matchSnapshot.exists || !participantHashes.includes(hash) || data.status !== "pending" || !isLive(data, now.toMillis())) {
      throw new HttpsError("failed-precondition", "邀請已失效。");
    }
    const requesterConsent = data.requesterUidHash === hash ? accept : data.requesterConsent === true;
    const recipientConsent = data.recipientUidHash === hash ? accept : data.recipientConsent === true;
    if (!accept) {
      transaction.update(matchRef, {
        status: "rejected",
        requesterConsent,
        recipientConsent,
      });
      transaction.delete(matching.doc(`lock_${data.requesterUidHash}`));
      transaction.delete(matching.doc(`lock_${data.recipientUidHash}`));
      return {status: "rejected", matchId};
    }
    if (!requesterConsent || !recipientConsent) {
      transaction.update(matchRef, {status: "pending", requesterConsent, recipientConsent});
      return {status: "pending", matchId};
    }

    const [summarySnapshot, requesterUser, recipientUser] = await transaction.getAll(
      summaryRef(stationId),
      db.collection("users").doc(data.requesterUid as string),
      db.collection("users").doc(data.recipientUid as string),
    );
    const summaryData = summarySnapshot.data() ?? {};
    const presences = summaryPresenceMap(summaryData.presences);
    const requesterPresence = presences[data.requesterPresenceId as string];
    const recipientPresence = presences[data.recipientPresenceId as string];
    if (!requesterPresence || !recipientPresence ||
        !isLive(requesterPresence, now.toMillis()) ||
        !isLive(recipientPresence, now.toMillis())) {
      throw new HttpsError("failed-precondition", "其中一方的站點 presence 已失效。");
    }
    const requesterCategories = stringList(requesterPresence.categoryIds, 12);
    const recipientCategories = stringList(recipientPresence.categoryIds, 12);
    const requesterData = requesterUser.data() ?? {};
    const recipientData = recipientUser.data() ?? {};
    const ownData = data.requesterUidHash === hash ? recipientData : requesterData;
    const ownCategories = data.requesterUidHash === hash ? recipientCategories : requesterCategories;
    const sharedCategoryIds = stringList(data.sharedCategoryIds, 5);
    const card = publicCard(ownData, sharedCategoryIds.length > 0 ? sharedCategoryIds : ownCategories, stringList(data.reasonIds, 3));
    transaction.update(matchRef, {
      status: "accepted",
      expiresAt: admin.firestore.Timestamp.fromMillis(now.toMillis() + acceptedMatchTtlMs),
      cardDataByHash: {
      [data.requesterUidHash as string]: publicCard(recipientData, sharedCategoryIds.length > 0 ? sharedCategoryIds : recipientCategories, stringList(data.reasonIds, 3)),
      [data.recipientUidHash as string]: publicCard(requesterData, sharedCategoryIds.length > 0 ? sharedCategoryIds : requesterCategories, stringList(data.reasonIds, 3)),
      },
    });
    transaction.delete(matching.doc(`lock_${data.requesterUidHash}`));
    transaction.delete(matching.doc(`lock_${data.recipientUidHash}`));
    return {status: "accepted", matchId, cardData: card, reasonIds: stringList(data.reasonIds, 3)};
  });
});

export const voteStationTopic = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const topicId = id(request.data?.topicId, "topicId");
  const option = id(request.data?.option, "option");
  const matching = stationRef(stationId);
  const topicRef = matching.doc(`topic_${topicId}`);
  const voteRef = matching.doc(`topic_vote_${topicId}_${ownerKey(uid)}`);
  const summary = summaryRef(stationId);
  const topicExpiresAt = admin.firestore.Timestamp.fromMillis(
    Date.now() + 24 * 60 * 60 * 1000,
  );
  const voteResult = await db.runTransaction(async (transaction) => {
    const [topicSnapshot, voteSnapshot, summarySnapshot] = await transaction.getAll(
      topicRef,
      voteRef,
      summary,
    );
    const summaryDataBefore = summarySnapshot.data() ?? {};
    const activeTopicExpiresAt = summaryDataBefore.topicExpiresAt;
    if (summaryDataBefore.topicId !== topicId ||
        !(activeTopicExpiresAt instanceof admin.firestore.Timestamp) ||
        activeTopicExpiresAt.toMillis() <= Date.now()) {
      throw new HttpsError("failed-precondition", "站點話題已更新或已結束。");
    }
    if (voteSnapshot.exists) {
      const existingCounts = topicSnapshot.data()?.voteCounts;
      return {
        voteCounts: existingCounts && typeof existingCounts === "object"
          ? existingCounts as Record<string, number>
          : {},
      };
    }
    const prompt = typeof summaryDataBefore.topicPrompt === "string"
      ? summaryDataBefore.topicPrompt.slice(0, 200)
      : "今日站點話題";
    const options = stringList(summaryDataBefore.topicOptions, 3);
    const categoryIds = stringList(summaryDataBefore.topicCategoryIds, 5);
    if (!options.includes(option)) {
      throw new HttpsError("invalid-argument", "投票選項不合法。");
    }
    const previous = topicSnapshot.data() ?? {};
    const counts = previous.voteCounts && typeof previous.voteCounts === "object"
      ? {...previous.voteCounts as Record<string, number>}
      : {};
    counts[option] = (typeof counts[option] === "number" ? counts[option] : 0) + 1;
    transaction.set(topicRef, {
      recordType: "topic",
      topicId,
      prompt,
      options,
      categoryIds,
      voteCounts: counts,
      expiresAt: topicExpiresAt,
    }, {merge: true});
    transaction.set(summary, {
      recordType: "summary",
      topicId,
      topicPrompt: prompt,
      topicOptions: options,
      topicCategoryIds: categoryIds,
      topicVoteCounts: counts,
      topicExpiresAt,
      updatedAt: admin.firestore.Timestamp.now(),
    }, {merge: true});
    transaction.create(voteRef, {
      recordType: "topic_vote",
      option,
      createdAt: admin.firestore.Timestamp.now(),
      expiresAt: topicExpiresAt,
    });
    return {voteCounts: counts};
  });
  return {ok: true, voteCounts: voteResult.voteCounts};
});
