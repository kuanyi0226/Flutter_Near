import {createHash} from "crypto";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import * as admin from "firebase-admin";

const db = admin.firestore();
const presenceTtlMs = 35 * 60 * 1000;
const matchTtlMs = 5 * 60 * 1000;
const acceptedMatchTtlMs = 24 * 60 * 60 * 1000;
const mediumCooldownMs = 60 * 60 * 1000;
const lowCooldownMs = 24 * 60 * 60 * 1000;
const recentMatchWindowMs = 12 * 60 * 60 * 1000;
const topicRefreshMs = 24 * 60 * 60 * 1000;
const topicBankCacheMs = 5 * 60 * 1000;
const topicBankStoragePath = "resources/interest/station_topic_bank.json";
const maxInterestCategories = 50;

type JsonMap = Record<string, unknown>;

type MatchTopicPreview = {
  questionId: string;
  optionId: string;
  relation: "both_answered" | "shared_interest_discovery" | "other_answer";
};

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

function stateRef(stationId: string) {
  return stationRef(stationId).doc("state");
}

function summaryRef(stationId: string) {
  return stationRef(stationId).doc("summary");
}

function blockListRef(uid: string) {
  return db.collection("users").doc(uid).collection("data").doc("block_list");
}

function matchInboxRef(
  matching: ReturnType<typeof stationRef>,
  uid: string,
) {
  return matching.doc(`inbox_${uid}`);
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

function blockedUidSet(value: unknown): Set<string> {
  if (!Array.isArray(value)) return new Set();
  return new Set(value.filter((item): item is string =>
    typeof item === "string" && item.length > 0 && item.length <= 128,
  ));
}

function answerMap(value: unknown): Record<string, string> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, string> = {};
  for (const [questionId, raw] of Object.entries(value as JsonMap)) {
    const optionId = typeof raw === "string"
      ? raw
      : raw && typeof raw === "object" && !Array.isArray(raw)
        ? (raw as JsonMap).optionId
        : null;
    if (typeof optionId === "string" && questionId.length <= 120) {
      result[questionId] = optionId.slice(0, 80);
    }
  }
  return Object.fromEntries(Object.entries(result).slice(0, 80));
}

function matchTopicPreviews(value: unknown): MatchTopicPreview[] {
  if (!Array.isArray(value)) return [];
  const previews: MatchTopicPreview[] = [];
  for (const raw of value) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) continue;
    const item = raw as JsonMap;
    if (typeof item.questionId !== "string" || typeof item.optionId !== "string") continue;
    previews.push({
      questionId: item.questionId.slice(0, 120),
      optionId: item.optionId.slice(0, 80),
      relation: item.relation === "shared_interest_discovery" || item.relation === "other_answer"
        ? item.relation
        : "both_answered",
    });
    if (previews.length === 3) break;
  }
  return previews;
}

function isLive(data: JsonMap, nowMs: number): boolean {
  const expiresAt = data.expiresAt;
  return expiresAt instanceof admin.firestore.Timestamp && expiresAt.toMillis() > nowMs;
}

function objectMap(value: unknown): Record<string, JsonMap> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, JsonMap> = {};
  for (const [key, raw] of Object.entries(value as JsonMap)) {
    if (raw && typeof raw === "object" && !Array.isArray(raw)) {
      result[key] = raw as JsonMap;
    }
  }
  return result;
}

function timestampMap(value: unknown): Record<string, admin.firestore.Timestamp> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, admin.firestore.Timestamp> = {};
  for (const [key, raw] of Object.entries(value as JsonMap)) {
    if (raw instanceof admin.firestore.Timestamp) result[key] = raw;
  }
  return result;
}

function optionMap(value: unknown): Record<string, string> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, string> = {};
  for (const [key, raw] of Object.entries(value as JsonMap)) {
    if (typeof raw === "string" && raw.length <= 80) result[key] = raw;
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

function categoryCountsFromPresences(
  presences: Record<string, JsonMap>,
): Record<string, number> {
  const counts: Record<string, number> = {};
  for (const presence of Object.values(presences)) {
    for (const categoryId of stringList(presence.categoryIds, maxInterestCategories)) {
      counts[categoryId] = (counts[categoryId] ?? 0) + 1;
    }
  }
  return counts;
}

type MatchingState = {
  presences: Record<string, JsonMap>;
  activeMatches: Record<string, JsonMap>;
  locks: Record<string, JsonMap>;
  recentPairs: Record<string, admin.firestore.Timestamp>;
  topicId: string;
  topicVotes: Record<string, string>;
};

function cleanMatchingState(data: JsonMap, nowMs: number): MatchingState {
  const presences = objectMap(data.presences);
  for (const [presenceId, presence] of Object.entries(presences)) {
    if (!isLive(presence, nowMs)) delete presences[presenceId];
  }

  const activeMatches = objectMap(data.activeMatches);
  for (const [matchId, match] of Object.entries(activeMatches)) {
    if (!isLive(match, nowMs)) delete activeMatches[matchId];
  }

  const locks = objectMap(data.locks);
  for (const [hash, lock] of Object.entries(locks)) {
    const matchId = typeof lock.matchId === "string" ? lock.matchId : "";
    if (!matchId || !isLive(lock, nowMs) || !activeMatches[matchId]) {
      delete locks[hash];
    }
  }

  const recentPairs = timestampMap(data.recentPairs);
  for (const [key, expiresAt] of Object.entries(recentPairs)) {
    if (expiresAt.toMillis() <= nowMs) delete recentPairs[key];
  }

  return {
    presences,
    activeMatches,
    locks,
    recentPairs,
    topicId: typeof data.topicId === "string" ? data.topicId : "",
    topicVotes: optionMap(data.topicVotes),
  };
}

function matchingStateData(state: MatchingState, nowMs: number): JsonMap {
  return {
    recordType: "matching_state",
    presences: state.presences,
    activeMatches: state.activeMatches,
    locks: state.locks,
    recentPairs: state.recentPairs,
    topicId: state.topicId,
    topicVotes: state.topicVotes,
    updatedAt: admin.firestore.Timestamp.fromMillis(nowMs),
  };
}

function publicSummaryData(
  data: JsonMap,
  presences: Record<string, JsonMap>,
  nowMs: number,
): JsonMap {
  return {
    recordType: "public_summary",
    activeCount: Object.keys(presences).length,
    categoryCounts: categoryCountsFromPresences(presences),
    ...(typeof data.topicId === "string" && data.topicId ? {
      topicId: data.topicId,
      topicPrompt: data.topicPrompt,
      topicOptions: data.topicOptions,
      topicCategoryIds: data.topicCategoryIds,
      topicVoteCounts: data.topicVoteCounts,
      topicCreatedAt: data.topicCreatedAt,
      topicExpiresAt: data.topicExpiresAt,
      ...(data.topicUpdatedAt instanceof admin.firestore.Timestamp
        ? {topicUpdatedAt: data.topicUpdatedAt}
        : {}),
      ...(typeof data.topicAnnouncementSent === "boolean"
        ? {topicAnnouncementSent: data.topicAnnouncementSent}
        : {}),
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

function pairKey(leftHash: string, rightHash: string): string {
  return createHash("sha256")
    .update([leftHash, rightHash].sort().join("|"))
    .digest("hex")
    .slice(0, 24);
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
    const [bytes] = await admin.storage().bucket().file(topicBankStoragePath).download();
    const bank = parseTopicBank(bytes.toString("utf8"));
    topicBankCache = {expiresAt: now + topicBankCacheMs, bank};
    return bank;
  } catch (error) {
    console.error("Unable to load station topic bank from Storage", error);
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
  const enabledTopics = bank.topics.filter((topic) => topic.enabled);
  const previousTopic = enabledTopics.find((topic) =>
    previousTopicId === topic.id || previousTopicId.endsWith(`_${topic.id}`),
  );
  const previousCategoryId = previousTopic?.categoryIds[0] ?? "";
  const topicsByCategory = new Map<string, TopicBankItem[]>();
  for (const topic of enabledTopics) {
    const categoryId = topic.categoryIds[0] ?? "__uncategorized__";
    const topics = topicsByCategory.get(categoryId) ?? [];
    topics.push(topic);
    topicsByCategory.set(categoryId, topics);
  }

  const categoryCandidates = [...topicsByCategory.entries()].map(([categoryId, topics]) => {
    const count = categoryCounts[categoryId] ?? 0;
    const share = totalInterest > 0 ? count / totalInterest : 0;
    // 興趣類別是主要權重；沒有共同興趣的類別保留小幅探索權重，
    // 讓站點話題不會長時間鎖在同一種類型。
    const interestWeight = count > 0 ? 1 + share * 8 : 0.08;
    const previousPenalty = categoryId === previousCategoryId && topics.length > 1 ? 0.18 : 1;
    const jitter = 0.9 + stableUnit(`${seedInput}|category|${categoryId}`) * 0.2;
    return {categoryId, topics, weight: interestWeight * previousPenalty * jitter};
  }).filter((candidate) => candidate.weight > 0);

  const categoryWeightTotal = categoryCandidates.reduce(
    (sum, candidate) => sum + candidate.weight,
    0,
  );
  let categoryCursor = stableUnit(`${seedInput}|category-pick`) * categoryWeightTotal;
  const fallbackTopics = enabledTopics.length > 0 ? enabledTopics : bank.topics;
  let selectedCategory = categoryCandidates[categoryCandidates.length - 1] ?? {
    categoryId: "__fallback__",
    topics: fallbackTopics,
    weight: 1,
  };
  for (const candidate of categoryCandidates) {
    categoryCursor -= candidate.weight;
    if (categoryCursor <= 0) {
      selectedCategory = candidate;
      break;
    }
  }

  const topicCandidates = selectedCategory.topics.filter((topic) =>
    !(previousTopic && topic.id === previousTopic.id),
  );
  const selectableTopics = topicCandidates.length > 0 ? topicCandidates : selectedCategory.topics;
  const topicIndex = Math.floor(
    stableUnit(`${seedInput}|topic-pick|${selectedCategory.categoryId}`) * selectableTopics.length,
  );
  const selected = selectableTopics[Math.min(topicIndex, selectableTopics.length - 1)];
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
): {
  score: number;
  reasonIds: string[];
  sharedCategoryIds: string[];
  commonQuestionIds: string[];
} {
  const reasons: string[] = [];
  const rightSet = new Set(rightCategories);
  const shared = leftCategories.filter((category) => rightSet.has(category));
  if (shared.length > 0) reasons.push("shared_category");

  const unionSize = new Set([...leftCategories, ...rightCategories]).size;
  let score = unionSize > 0 ? (shared.length / unionSize) * 40 : 0;
  const commonQuestionIds: string[] = [];
  let sameAnswerCount = 0;
  let oppositeAnswerCount = 0;
  for (const [questionId, optionId] of Object.entries(leftAnswers)) {
    const other = rightAnswers[questionId];
    if (!other) continue;
    commonQuestionIds.push(questionId);
    if (other === optionId) {
      sameAnswerCount += 1;
      score += 8;
      if (!reasons.includes("same_answer")) reasons.push("same_answer");
    } else {
      oppositeAnswerCount += 1;
      score += 3;
      if (!reasons.includes("opposite_answer")) reasons.push("opposite_answer");
    }
  }
  if (sameAnswerCount + oppositeAnswerCount > 0) {
    score += Math.min(commonQuestionIds.length, 3) * 2;
  }
  return {
    score,
    reasonIds: reasons.slice(0, 3),
    // Presence categories are already bounded before scoring. Keep the full
    // intersection so both sides can see every shared interest.
    sharedCategoryIds: shared,
    commonQuestionIds: commonQuestionIds.slice(0, 3),
  };
}

function questionCategoryId(questionId: string): string {
  const separator = questionId.indexOf(".q_");
  return separator > 0 ? questionId.slice(0, separator) : "";
}

function topicPreviewsForViewer(
  sharedCategoryIds: string[],
  viewerAnswers: Record<string, string>,
  otherAnswers: Record<string, string>,
): MatchTopicPreview[] {
  const sharedCategories = new Set(sharedCategoryIds);
  const previews: MatchTopicPreview[] = [];
  const commonQuestionIds = Object.keys(otherAnswers)
    .filter((questionId) => viewerAnswers[questionId] != null)
    .sort((left, right) => {
      const leftSame = viewerAnswers[left] === otherAnswers[left] ? 1 : 0;
      const rightSame = viewerAnswers[right] === otherAnswers[right] ? 1 : 0;
      return rightSame - leftSame || left.localeCompare(right);
    });
  for (const questionId of commonQuestionIds) {
    previews.push({
      questionId,
      optionId: otherAnswers[questionId],
      relation: "both_answered",
    });
    if (previews.length === 3) return previews;
  }
  for (const [questionId, optionId] of Object.entries(otherAnswers)) {
    if (viewerAnswers[questionId] != null) continue;
    if (!sharedCategories.has(questionCategoryId(questionId))) continue;
    previews.push({
      questionId,
      optionId,
      relation: "shared_interest_discovery",
    });
    if (previews.length === 3) break;
  }
  if (previews.length < 3) {
    const selectedQuestionIds = new Set(previews.map((item) => item.questionId));
    for (const [questionId, optionId] of Object.entries(otherAnswers)) {
      if (selectedQuestionIds.has(questionId)) continue;
      previews.push({
        questionId,
        optionId,
        relation: viewerAnswers[questionId] != null ? "both_answered" : "other_answer",
      });
      if (previews.length === 3) break;
    }
  }
  return previews;
}

function weightedTopMatch<T extends {score: number}>(items: T[]): T {
  const ranked = items.slice(0, Math.min(3, items.length));
  const weights = ranked.map((item) => Math.max(item.score, 1));
  const total = weights.reduce((sum, weight) => sum + weight, 0);
  let cursor = Math.random() * total;
  for (let index = 0; index < ranked.length; index += 1) {
    cursor -= weights[index];
    if (cursor <= 0) return ranked[index];
  }
  return ranked[ranked.length - 1];
}

function publicCard(
  userData: JsonMap,
  categoryIds: string[],
  reasonIds: string[],
  commonQuestionIds: string[] = [],
  topicPreviews: MatchTopicPreview[] = [],
): JsonMap {
  return {
    displayName: typeof userData.userName === "string" ? userData.userName.slice(0, 40) : "匿名用戶",
    callSign: typeof userData.callSign === "string" ? userData.callSign.slice(0, 20) : "----",
    avatarUrl: typeof userData.imgUrl === "string" ? userData.imgUrl.slice(0, 500) : null,
    // Keep all shared interests. The caller has already bounded categoryIds
    // to the supported presence limit.
    sharedCategoryIds: categoryIds.slice(0, maxInterestCategories),
    reasonIds: reasonIds.slice(0, 3),
    commonQuestionIds: commonQuestionIds.slice(0, 3),
    topicPreviews: topicPreviews.slice(0, 3),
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
    categoryIds: stringList(data.categoryIds, maxInterestCategories),
    answers: answerMap(data.answers),
  };
}

function cooldownMs(frequency: unknown): number {
  return frequency === "low" ? lowCooldownMs : mediumCooldownMs;
}

function inboxData(
  match: JsonMap,
  ownerUid: string,
  status: string,
  expiresAt: admin.firestore.Timestamp,
  now: admin.firestore.Timestamp,
  cardData: JsonMap = {},
): JsonMap {
  const requesterUid = typeof match.requesterUid === "string" ? match.requesterUid : "";
  const isRequester = ownerUid === requesterUid;
  return {
    recordType: "match_inbox",
    ownerUid,
    matchId: match.matchId,
    role: isRequester ? "requester" : "recipient",
    status,
    requesterConsent: match.requesterConsent === true,
    recipientConsent: match.recipientConsent === true,
    reasonIds: stringList(match.reasonIds, 3),
    sharedCategoryIds: stringList(match.sharedCategoryIds, maxInterestCategories),
    commonQuestionIds: stringList(match.commonQuestionIds, 3),
    topicPreviews: matchTopicPreviews(
      isRequester ? match.requesterTopicPreviews : match.recipientTopicPreviews,
    ),
    cardData,
    expiresAt,
    updatedAt: now,
  };
}

function viewerMatchResult(match: JsonMap, uid: string): JsonMap {
  const isRequester = match.requesterUid === uid;
  return {
    status: match.status,
    matchId: match.matchId,
    requesterConsent: match.requesterConsent === true,
    recipientConsent: match.recipientConsent === true,
    reasonIds: stringList(match.reasonIds, 3),
    sharedCategoryIds: stringList(match.sharedCategoryIds, maxInterestCategories),
    commonQuestionIds: stringList(match.commonQuestionIds, 3),
    topicPreviews: matchTopicPreviews(
      isRequester ? match.requesterTopicPreviews : match.recipientTopicPreviews,
    ),
    expiresAt: match.expiresAt,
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
  const requestedCategoryIds = stringList(
    request.data?.categoryIds,
    maxInterestCategories,
  );
  const profile = {
    categoryIds: includeInterests && requestedCategoryIds.length > 0
      ? requestedCategoryIds
      : firestoreProfile.categoryIds,
    answers: firestoreProfile.answers,
  };
  const frequency = request.data?.frequency;
  if (!["high", "medium", "low"].includes(frequency)) {
    throw new HttpsError("invalid-argument", "matching 頻率不合法。");
  }
  const matchingEnabled = request.data?.matchingEnabled === true;
  const rawLastMatchAttemptMs = request.data?.lastMatchAttemptMs;
  const clientLastMatchAttemptMs = typeof rawLastMatchAttemptMs === "number" &&
    Number.isFinite(rawLastMatchAttemptMs) && rawLastMatchAttemptMs > 0
    ? Math.min(rawLastMatchAttemptMs, Date.now())
    : 0;
  const hash = ownerKey(uid);
  const presenceId = `presence_${hash}`;
  const now = admin.firestore.Timestamp.now();
  const nowMs = now.toMillis();
  const expiresAt = admin.firestore.Timestamp.fromMillis(nowMs + presenceTtlMs);
  const topicBank = await loadTopicBank();
  let resultSummary: JsonMap = {};

  await db.runTransaction(async (transaction) => {
    const [stateSnapshot, summarySnapshot] = await transaction.getAll(
      stateRef(stationId),
      summaryRef(stationId),
    );
    const state = cleanMatchingState(stateSnapshot.data() ?? {}, nowMs);
    const summaryBefore = summarySnapshot.data() ?? {};
    const previousPresence = state.presences[presenceId] ?? {};
    const previousCooldown = previousPresence.cooldownUntil instanceof admin.firestore.Timestamp
      ? previousPresence.cooldownUntil.toMillis()
      : 0;
    const localCooldown = frequency === "high" || clientLastMatchAttemptMs === 0
      ? 0
      : clientLastMatchAttemptMs + cooldownMs(frequency);
    const cooldownUntilMs = Math.max(previousCooldown, localCooldown);
    const receiveUnlimited = matchingEnabled && frequency === "high";
    state.presences[presenceId] = {
      recordType: "presence",
      ownerKey: hash,
      ownerUid: uid,
      presenceId,
      sessionId,
      categoryIds: profile.categoryIds,
      answers: profile.answers,
      matchingEnabled,
      matchingFrequency: frequency,
      receiveUnlimited,
      matchingAvailable: matchingEnabled &&
        (receiveUnlimited || cooldownUntilMs <= nowMs),
      lastMatchAttemptAt: clientLastMatchAttemptMs > 0
        ? admin.firestore.Timestamp.fromMillis(clientLastMatchAttemptMs)
        : null,
      cooldownUntil: cooldownUntilMs > nowMs
        ? admin.firestore.Timestamp.fromMillis(cooldownUntilMs)
        : null,
      expiresAt,
      updatedAt: now,
      matchAttempted: false,
    };

    const categoryCounts = categoryCountsFromPresences(state.presences);
    const oldTopicUpdatedAt = summaryBefore.topicUpdatedAt;
    const topicIsStale = !(oldTopicUpdatedAt instanceof admin.firestore.Timestamp) ||
      nowMs - oldTopicUpdatedAt.toMillis() >= topicRefreshMs;
    const existingTopicId = typeof summaryBefore.topicId === "string"
      ? summaryBefore.topicId
      : "";
    let topicData: JsonMap = summaryBefore;
    // 舊話題原本一小時到期；沿用原 ID 與票數，避免新週期內提早失效。
    if (existingTopicId && !topicIsStale &&
        oldTopicUpdatedAt instanceof admin.firestore.Timestamp) {
      const expiresAtMs = oldTopicUpdatedAt.toMillis() + topicRefreshMs;
      const oldExpiresAt = summaryBefore.topicExpiresAt;
      if (!(oldExpiresAt instanceof admin.firestore.Timestamp) ||
          oldExpiresAt.toMillis() < expiresAtMs) {
        topicData = {
          ...summaryBefore,
          topicExpiresAt: admin.firestore.Timestamp.fromMillis(expiresAtMs),
        };
      }
    }

    if (topicIsStale && Object.keys(categoryCounts).length > 0) {
      const topic = createTopic(stationId, nowMs, categoryCounts, topicBank, existingTopicId);
      const archiveMessageRef = db.collection("stations").doc(stationId)
        .collection("messages").doc(`topic_archive_${existingTopicId || topic.topicId}`);
      const startMessageRef = db.collection("stations").doc(stationId)
        .collection("messages").doc(`topic_start_${topic.topicId}`);
      const [archiveSnapshot, startSnapshot] = await transaction.getAll(
        archiveMessageRef,
        startMessageRef,
      );
      topicData = {
        ...summaryBefore,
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
      state.topicId = typeof topic.topicId === "string" ? topic.topicId : "";
      state.topicVotes = {};
      if (existingTopicId && !archiveSnapshot.exists) {
        transaction.create(archiveMessageRef, {
          messageType: "text",
          text: archiveTopicText(summaryBefore),
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: "https://firebasestorage.googleapis.com/v0/b/near-6dcb3.firebasestorage.app/o/resources%2Fmascot.png?alt=media&token=0fa7238f-53c9-42da-a1ec-ee05ada99182",
          sentTime: now,
          senderTitle: "站點燈塔",
          topicId: topic.topicId,
        });
      }
      if (!startSnapshot.exists) {
        transaction.create(startMessageRef, {
          messageType: "text",
          text: topicAnnouncementText(
            typeof topic.prompt === "string" ? topic.prompt : "今天的站點話題",
          ),
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: "https://firebasestorage.googleapis.com/v0/b/near-6dcb3.firebasestorage.app/o/resources%2Fmascot.png?alt=media&token=0fa7238f-53c9-42da-a1ec-ee05ada99182",
          sentTime: now,
          senderTitle: "站點燈塔",
          topicId: topic.topicId,
        });
      }
    } else if (existingTopicId && summaryBefore.topicAnnouncementSent !== true) {
      const startMessageRef = db.collection("stations").doc(stationId)
        .collection("messages").doc(`topic_start_${existingTopicId}`);
      const startSnapshot = await transaction.get(startMessageRef);
      if (!startSnapshot.exists) {
        transaction.create(startMessageRef, {
          messageType: "text",
          text: topicAnnouncementText(
            typeof summaryBefore.topicPrompt === "string"
              ? summaryBefore.topicPrompt
              : "今天的站點話題",
          ),
          senderId: "system_mascot",
          senderName: "光精靈",
          senderImgUrl: "https://firebasestorage.googleapis.com/v0/b/near-6dcb3.firebasestorage.app/o/resources%2Fmascot.png?alt=media&token=0fa7238f-53c9-42da-a1ec-ee05ada99182",
          sentTime: now,
          senderTitle: "站點燈塔",
          topicId: existingTopicId,
        });
      }
      topicData = {...topicData, topicAnnouncementSent: true};
    }

    if (state.topicId !== (typeof topicData.topicId === "string" ? topicData.topicId : "")) {
      state.topicId = typeof topicData.topicId === "string" ? topicData.topicId : "";
      state.topicVotes = {};
    }
    const nextSummary = publicSummaryData(topicData, state.presences, nowMs);
    const votedOption = state.topicVotes[hash];
    resultSummary = sanitizeSummary(nextSummary, votedOption != null, votedOption);
    transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
    transaction.set(summaryRef(stationId), nextSummary);
  });

  return {
    presenceId,
    expiresAt: expiresAt.toMillis(),
    summary: resultSummary,
    matchResult: {status: "none"},
  };
});

export const refreshStationPresence = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const presenceId = id(request.data?.presenceId, "presenceId");
  const sessionId = id(request.data?.sessionId, "sessionId");
  const now = admin.firestore.Timestamp.now();
  const nowMs = now.toMillis();
  const expiresAt = admin.firestore.Timestamp.fromMillis(nowMs + presenceTtlMs);
  await db.runTransaction(async (transaction) => {
    const [stateSnapshot, summarySnapshot] = await transaction.getAll(
      stateRef(stationId),
      summaryRef(stationId),
    );
    const state = cleanMatchingState(stateSnapshot.data() ?? {}, nowMs);
    const presence = state.presences[presenceId];
    if (!presence || presence.ownerKey !== ownerKey(uid) || presence.sessionId !== sessionId) {
      throw new HttpsError("permission-denied", "presence 不屬於目前使用者。");
    }
    state.presences[presenceId] = {...presence, expiresAt, updatedAt: now};
    transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
    transaction.set(
      summaryRef(stationId),
      publicSummaryData(summarySnapshot.data() ?? {}, state.presences, nowMs),
    );
  });
  return {expiresAt: expiresAt.toMillis()};
});

export const getStationPresenceSummary = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const [stateSnapshot, summarySnapshot] = await db.getAll(
    stateRef(stationId),
    summaryRef(stationId),
  );
  const state = cleanMatchingState(stateSnapshot.data() ?? {}, Date.now());
  const summary = summarySnapshot.data() ?? {};
  const votedOption = state.topicId === summary.topicId
    ? state.topicVotes[ownerKey(uid)]
    : undefined;
  return sanitizeSummary(summary, votedOption != null, votedOption);
});

export const leaveStationPresence = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const presenceId = id(request.data?.presenceId, "presenceId");
  const sessionId = id(request.data?.sessionId, "sessionId");
  const matching = stationRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const nowMs = now.toMillis();
  await db.runTransaction(async (transaction) => {
    const [stateSnapshot, summarySnapshot] = await transaction.getAll(
      stateRef(stationId),
      summaryRef(stationId),
    );
    const state = cleanMatchingState(stateSnapshot.data() ?? {}, nowMs);
    const presence = state.presences[presenceId];
    if (!presence) return;
    if (presence.ownerKey !== ownerKey(uid) || presence.sessionId !== sessionId) {
      throw new HttpsError("permission-denied", "presence 不屬於目前使用者。");
    }
    delete state.presences[presenceId];
    const hash = ownerKey(uid);
    const lock = state.locks[hash];
    const activeMatchId = typeof lock?.matchId === "string" ? lock.matchId : "";
    const activeMatch = activeMatchId ? state.activeMatches[activeMatchId] : undefined;
    if (activeMatch && activeMatch.status === "pending") {
      const requesterUid = typeof activeMatch.requesterUid === "string" ? activeMatch.requesterUid : "";
      const recipientUid = typeof activeMatch.recipientUid === "string" ? activeMatch.recipientUid : "";
      const shortExpiry = admin.firestore.Timestamp.fromMillis(nowMs + matchTtlMs);
      const expiredMatch = {...activeMatch, status: "expired", expiresAt: shortExpiry};
      state.activeMatches[activeMatchId] = expiredMatch;
      delete state.locks[String(activeMatch.requesterUidHash ?? "")];
      delete state.locks[String(activeMatch.recipientUidHash ?? "")];
      if (requesterUid && recipientUid) {
        transaction.set(
          matchInboxRef(matching, requesterUid),
          inboxData(expiredMatch, requesterUid, "expired", shortExpiry, now),
        );
        transaction.set(
          matchInboxRef(matching, recipientUid),
          inboxData(expiredMatch, recipientUid, "expired", shortExpiry, now),
        );
      }
    }
    transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
    transaction.set(
      summaryRef(stationId),
      publicSummaryData(summarySnapshot.data() ?? {}, state.presences, nowMs),
    );
  });
  return {ok: true};
});

export const requestStationMatch = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const presenceId = id(request.data?.presenceId, "presenceId");
  const matching = stationRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const nowMs = now.toMillis();
  const requesterHash = ownerKey(uid);
  return db.runTransaction(async (transaction) => {
    const [stateSnapshot, requesterBlockSnapshot] = await transaction.getAll(
      stateRef(stationId),
      blockListRef(uid),
    );
    const state = cleanMatchingState(stateSnapshot.data() ?? {}, nowMs);
    const requester = state.presences[presenceId];
    if (!requester || requester.ownerKey !== requesterHash || !isLive(requester, nowMs)) {
      throw new HttpsError("failed-precondition", "目前 presence 已失效。");
    }
    if (requester.matchingEnabled !== true || requester.matchingAvailable !== true) {
      return {status: "cooldown"};
    }
    const existingLock = state.locks[requesterHash];
    const existingMatchId = typeof existingLock?.matchId === "string"
      ? existingLock.matchId
      : "";
    const existingMatch = existingMatchId ? state.activeMatches[existingMatchId] : undefined;
    if (existingMatch) return viewerMatchResult(existingMatch, uid);
    const requesterFrequency = requester.matchingFrequency;
    if (requesterFrequency === "high" && requester.matchAttempted === true) {
      return {status: "cooldown"};
    }

    const requesterAnswers = answerMap(requester.answers);
    const requesterBlockedUserIds = blockedUidSet(
      requesterBlockSnapshot.data()?.block_list,
    );
    const requesterCategories = stringList(
      requester.categoryIds,
      maxInterestCategories,
    );
    const candidates = Object.entries(state.presences)
      .filter(([candidateId, candidate]) => {
        if (candidateId === presenceId || candidate.ownerKey === requesterHash) return false;
        if (candidate.matchingEnabled !== true || candidate.matchingAvailable !== true) return false;
        const hash = typeof candidate.ownerKey === "string" ? candidate.ownerKey : "";
        const candidateUid = typeof candidate.ownerUid === "string" ? candidate.ownerUid : "";
        return Boolean(hash) &&
          Boolean(candidateUid) &&
          !requesterBlockedUserIds.has(candidateUid) &&
          !state.locks[hash] &&
          !state.recentPairs[pairKey(requesterHash, hash)];
      })
      .map(([candidateId, candidate]) => {
        const answers = answerMap(candidate.answers);
        const scored = scoreMatch(
          requesterCategories,
          requesterAnswers,
          stringList(candidate.categoryIds, maxInterestCategories),
          answers,
        );
        return {
          presenceId: candidateId,
          presence: candidate,
          answers,
          ...scored,
          requesterTopicPreviews: topicPreviewsForViewer(
            scored.sharedCategoryIds,
            requesterAnswers,
            answers,
          ),
          recipientTopicPreviews: topicPreviewsForViewer(
            scored.sharedCategoryIds,
            answers,
            requesterAnswers,
          ),
        };
      })
      .sort((left, right) => right.score - left.score)
      .slice(0, 8);

    let remainingCandidates = candidates;
    let selected: (typeof candidates)[number] | null = null;
    while (remainingCandidates.length > 0) {
      const proposed = weightedTopMatch(remainingCandidates);
      const proposedUid = typeof proposed.presence.ownerUid === "string" ?
        proposed.presence.ownerUid :
        "";
      if (proposedUid) {
        const candidateBlockSnapshot = await transaction.get(
          blockListRef(proposedUid),
        );
        const candidateBlockedUserIds = blockedUidSet(
          candidateBlockSnapshot.data()?.block_list,
        );
        if (!candidateBlockedUserIds.has(uid)) {
          selected = proposed;
          break;
        }
      }
      remainingCandidates = remainingCandidates.filter(
        (candidate) => candidate.presenceId !== proposed.presenceId,
      );
    }

    requester.matchAttempted = true;
    requester.lastMatchAttemptAt = now;
    if (requesterFrequency !== "high") {
      requester.matchingAvailable = false;
      requester.cooldownUntil = admin.firestore.Timestamp.fromMillis(
        nowMs + cooldownMs(requesterFrequency),
      );
    }
    state.presences[presenceId] = requester;
    if (selected == null) {
      transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
      return {status: "none"};
    }

    const recipientHash = typeof selected.presence.ownerKey === "string"
      ? selected.presence.ownerKey
      : "";
    const recipientUid = typeof selected.presence.ownerUid === "string"
      ? selected.presence.ownerUid
      : "";
    if (!recipientHash || !recipientUid) {
      transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
      return {status: "none"};
    }
    if (selected.presence.matchingFrequency !== "high") {
      selected.presence.matchingAvailable = false;
      selected.presence.lastMatchAttemptAt = now;
      selected.presence.cooldownUntil = admin.firestore.Timestamp.fromMillis(
        nowMs + cooldownMs(selected.presence.matchingFrequency),
      );
      state.presences[selected.presenceId] = selected.presence;
    }

    const matchId = `m_${nowMs}_${requesterHash.slice(0, 10)}`;
    const expiresAt = admin.firestore.Timestamp.fromMillis(nowMs + matchTtlMs);
    const match: JsonMap = {
      recordType: "match",
      matchId,
      requesterUidHash: requesterHash,
      recipientUidHash: recipientHash,
      requesterUid: uid,
      recipientUid,
      participantHashes: [requesterHash, recipientHash],
      requesterPresenceId: presenceId,
      recipientPresenceId: selected.presenceId,
      status: "pending",
      requesterConsent: false,
      recipientConsent: false,
      reasonIds: selected.reasonIds,
      sharedCategoryIds: selected.sharedCategoryIds,
      commonQuestionIds: selected.commonQuestionIds,
      requesterTopicPreviews: selected.requesterTopicPreviews,
      recipientTopicPreviews: selected.recipientTopicPreviews,
      expiresAt,
      createdAt: now,
    };
    state.activeMatches[matchId] = match;
    state.locks[requesterHash] = {matchId, expiresAt};
    state.locks[recipientHash] = {matchId, expiresAt};
    state.recentPairs[pairKey(requesterHash, recipientHash)] =
      admin.firestore.Timestamp.fromMillis(nowMs + recentMatchWindowMs);
    transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
    transaction.set(
      matchInboxRef(matching, uid),
      inboxData(match, uid, "pending", expiresAt, now),
    );
    transaction.set(
      matchInboxRef(matching, recipientUid),
      inboxData(match, recipientUid, "pending", expiresAt, now),
    );
    return viewerMatchResult(match, uid);
  });
});

export const getStationMatchStatus = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const matching = stationRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const inboxSnapshot = await matchInboxRef(matching, uid).get();
  const data = inboxSnapshot.data() ?? {};
  if (inboxSnapshot.exists && isLive(data, now.toMillis())) return data;
  return {status: "none"};
});

export const respondToStationMatch = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const matchId = id(request.data?.matchId, "matchId");
  const accept = request.data?.accept === true;
  const matching = stationRef(stationId);
  const now = admin.firestore.Timestamp.now();
  const nowMs = now.toMillis();
  return db.runTransaction(async (transaction) => {
    const stateSnapshot = await transaction.get(stateRef(stationId));
    const state = cleanMatchingState(stateSnapshot.data() ?? {}, nowMs);
    const match = state.activeMatches[matchId];
    const hash = ownerKey(uid);
    const participantHashes = stringList(match?.participantHashes, 2);
    const requesterUid = typeof match?.requesterUid === "string" ? match.requesterUid : "";
    const recipientUid = typeof match?.recipientUid === "string" ? match.recipientUid : "";
    if (!match || !participantHashes.includes(hash) || !requesterUid || !recipientUid ||
        match.status !== "pending" || !isLive(match, nowMs)) {
      throw new HttpsError("failed-precondition", "邀請已失效。");
    }

    match.requesterConsent = match.requesterUidHash === hash
      ? accept
      : match.requesterConsent === true;
    match.recipientConsent = match.recipientUidHash === hash
      ? accept
      : match.recipientConsent === true;

    if (!accept) {
      const expiresAt = admin.firestore.Timestamp.fromMillis(nowMs + matchTtlMs);
      match.status = "rejected";
      match.expiresAt = expiresAt;
      state.activeMatches[matchId] = match;
      delete state.locks[String(match.requesterUidHash ?? "")];
      delete state.locks[String(match.recipientUidHash ?? "")];
      transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
      transaction.set(
        matchInboxRef(matching, requesterUid),
        inboxData(match, requesterUid, "rejected", expiresAt, now),
      );
      transaction.set(
        matchInboxRef(matching, recipientUid),
        inboxData(match, recipientUid, "rejected", expiresAt, now),
      );
      return {status: "rejected", matchId};
    }

    if (match.requesterConsent !== true || match.recipientConsent !== true) {
      state.activeMatches[matchId] = match;
      const expiresAt = match.expiresAt as admin.firestore.Timestamp;
      transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
      transaction.set(
        matchInboxRef(matching, requesterUid),
        inboxData(match, requesterUid, "pending", expiresAt, now),
      );
      transaction.set(
        matchInboxRef(matching, recipientUid),
        inboxData(match, recipientUid, "pending", expiresAt, now),
      );
      return viewerMatchResult(match, uid);
    }

    const [
      requesterUser,
      recipientUser,
      requesterBlockSnapshot,
      recipientBlockSnapshot,
    ] = await transaction.getAll(
      db.collection("users").doc(requesterUid),
      db.collection("users").doc(recipientUid),
      blockListRef(requesterUid),
      blockListRef(recipientUid),
    );
    const requesterBlockedUserIds = blockedUidSet(
      requesterBlockSnapshot.data()?.block_list,
    );
    const recipientBlockedUserIds = blockedUidSet(
      recipientBlockSnapshot.data()?.block_list,
    );
    if (requesterBlockedUserIds.has(recipientUid) ||
        recipientBlockedUserIds.has(requesterUid)) {
      const expiresAt = admin.firestore.Timestamp.fromMillis(nowMs + matchTtlMs);
      match.status = "rejected";
      match.expiresAt = expiresAt;
      state.activeMatches[matchId] = match;
      delete state.locks[String(match.requesterUidHash ?? "")];
      delete state.locks[String(match.recipientUidHash ?? "")];
      transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
      transaction.set(
        matchInboxRef(matching, requesterUid),
        inboxData(match, requesterUid, "rejected", expiresAt, now),
      );
      transaction.set(
        matchInboxRef(matching, recipientUid),
        inboxData(match, recipientUid, "rejected", expiresAt, now),
      );
      return {status: "rejected", matchId};
    }
    const sharedCategoryIds = stringList(
      match.sharedCategoryIds,
      maxInterestCategories,
    );
    const commonQuestionIds = stringList(match.commonQuestionIds, 3);
    const reasonIds = stringList(match.reasonIds, 3);
    const requesterTopicPreviews = matchTopicPreviews(match.requesterTopicPreviews);
    const recipientTopicPreviews = matchTopicPreviews(match.recipientTopicPreviews);
    const requesterCard = {
      ...publicCard(
        recipientUser.data() ?? {},
        sharedCategoryIds,
        reasonIds,
        commonQuestionIds,
        requesterTopicPreviews,
      ),
      uid: recipientUid,
    };
    const recipientCard = {
      ...publicCard(
        requesterUser.data() ?? {},
        sharedCategoryIds,
        reasonIds,
        commonQuestionIds,
        recipientTopicPreviews,
      ),
      uid: requesterUid,
    };
    const inboxExpiresAt = admin.firestore.Timestamp.fromMillis(nowMs + acceptedMatchTtlMs);
    match.status = "accepted";
    match.expiresAt = admin.firestore.Timestamp.fromMillis(nowMs + matchTtlMs);
    state.activeMatches[matchId] = match;
    delete state.locks[String(match.requesterUidHash ?? "")];
    delete state.locks[String(match.recipientUidHash ?? "")];
    transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
    transaction.set(
      matchInboxRef(matching, requesterUid),
      inboxData(match, requesterUid, "accepted", inboxExpiresAt, now, requesterCard),
    );
    transaction.set(
      matchInboxRef(matching, recipientUid),
      inboxData(match, recipientUid, "accepted", inboxExpiresAt, now, recipientCard),
    );
    return {
      status: "accepted",
      matchId,
      cardData: hash === match.requesterUidHash ? requesterCard : recipientCard,
      reasonIds,
    };
  });
});

export const voteStationTopic = onCall(async (request) => {
  const uid = authUid(request);
  const stationId = id(request.data?.stationId, "stationId");
  const topicId = id(request.data?.topicId, "topicId");
  const option = id(request.data?.option, "option");
  const now = admin.firestore.Timestamp.now();
  const nowMs = now.toMillis();
  const result = await db.runTransaction(async (transaction) => {
    const [stateSnapshot, summarySnapshot] = await transaction.getAll(
      stateRef(stationId),
      summaryRef(stationId),
    );
    const state = cleanMatchingState(stateSnapshot.data() ?? {}, nowMs);
    const summary = summarySnapshot.data() ?? {};
    const activeTopicExpiresAt = summary.topicExpiresAt;
    if (summary.topicId !== topicId ||
        !(activeTopicExpiresAt instanceof admin.firestore.Timestamp) ||
        activeTopicExpiresAt.toMillis() <= nowMs) {
      throw new HttpsError("failed-precondition", "站點話題已更新或已結束。");
    }
    const options = stringList(summary.topicOptions, 3);
    if (!options.includes(option)) {
      throw new HttpsError("invalid-argument", "投票選項不合法。");
    }
    if (state.topicId !== topicId) {
      state.topicId = topicId;
      state.topicVotes = {};
    }
    const hash = ownerKey(uid);
    const counts = summaryCategoryCounts(summary.topicVoteCounts);
    if (!state.topicVotes[hash]) {
      state.topicVotes[hash] = option;
      counts[option] = (counts[option] ?? 0) + 1;
    }
    const nextSummary = {
      ...summary,
      recordType: "public_summary",
      topicVoteCounts: counts,
      updatedAt: now,
    };
    transaction.set(stateRef(stationId), matchingStateData(state, nowMs));
    transaction.set(summaryRef(stationId), nextSummary);
    return {voteCounts: counts, selectedOption: state.topicVotes[hash]};
  });
  return {ok: true, ...result};
});
