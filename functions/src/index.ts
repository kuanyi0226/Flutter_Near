import {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import * as admin from "firebase-admin";
export {
  beginRegionalEvent,
  completeRegionalExploration,
  completeRegionalEvent,
  exchangeRegionalEventShopItem,
  getRegionalEventOverview,
} from "./regional_event_functions";
export {
  settleCivilizationEcho,
} from "./civilization_echo_functions";

// 初始化 Admin SDK
if (!admin.apps.length) {
  admin.initializeApp();
}
const db = admin.firestore();

const officialMailTopic = "official_mail";
const mailNotificationChannelId = "near_mail";

type OfficialMailReward = {
  coin: number;
  oldWorldGold: number;
  inventory: Record<string, number>;
};

function objectValue(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : {};
}

function validRewardInteger(
  value: unknown,
  fieldName: string,
  maximum: number,
): number {
  if (value === undefined || value === null) return 0;
  if (
    typeof value !== "number" ||
    !Number.isSafeInteger(value) ||
    value < 0 ||
    value > maximum
  ) {
    throw new HttpsError(
      "failed-precondition",
      `官方信件 ${fieldName} 必須是 0 到 ${maximum} 的整數。`,
    );
  }
  return value;
}

function parseOfficialMailReward(value: unknown): OfficialMailReward {
  const reward = objectValue(value);
  const inventoryValue = objectValue(reward.inventory);
  const entries = Object.entries(inventoryValue);

  if (entries.length > 50) {
    throw new HttpsError(
      "failed-precondition",
      "單封官方信件最多包含 50 種素材或道具。",
    );
  }

  const inventory: Record<string, number> = {};
  for (const [itemId, rawAmount] of entries) {
    if (!/^\[(material|item)\][a-z0-9_]{1,100}$/.test(itemId)) {
      throw new HttpsError(
        "failed-precondition",
        `官方信件包含不合法的 inventory id：${itemId}`,
      );
    }
    const amount = validRewardInteger(
      rawAmount,
      `reward.inventory.${itemId}`,
      9999,
    );
    if (amount > 0) inventory[itemId] = amount;
  }

  return {
    coin: validRewardInteger(reward.coin, "reward.coin", 1000000),
    oldWorldGold: validRewardInteger(
      reward.old_world_gold,
      "reward.old_world_gold",
      100000,
    ),
    inventory,
  };
}

function notificationTokens(userData: Record<string, unknown>): string[] {
  const tokens = Array.isArray(userData.fcmTokens)
    ? userData.fcmTokens.filter(
      (token): token is string =>
        typeof token === "string" && token.length > 0,
    )
    : [];
  if (typeof userData.fcmToken === "string" && userData.fcmToken.length > 0) {
    tokens.push(userData.fcmToken);
  }
  return [...new Set(tokens)].slice(0, 500);
}

function wantsMailNotification(
  userData: Record<string, unknown>,
): boolean {
  return objectValue(userData.settings).mailNotification === true;
}

const cafeMenu = {
  ember_caramel_pudding: {
    nameZh: "餘燼焦糖布丁",
    price: 2,
    seatMinutes: 15,
  },
  stardust_canele: {
    nameZh: "星塵可麗露",
    price: 3,
    seatMinutes: 15,
  },
  glimmer_basque: {
    nameZh: "微光巴斯克",
    price: 4,
    seatMinutes: 20,
  },
  wasteland_apple_pie: {
    nameZh: "荒原蘋果派",
    price: 4,
    seatMinutes: 20,
  },
} as const;

const cafeSeatIds = [
  "table_1_a",
  "table_1_b",
  "table_2_a",
  "table_2_b",
  "table_3_a",
  "table_3_b",
  "table_4_a",
  "table_4_b",
] as const;

const cafeInteractionActions = new Set(["wave", "nod", "smile", "toast"]);

type CafeSeatId = typeof cafeSeatIds[number];
type CafeSeatData = {
  uid?: string;
  expiresAt?: admin.firestore.Timestamp | null;
  actionAt?: admin.firestore.Timestamp | null;
  [key: string]: unknown;
};

type CafeTopicTableData = {
  roundId?: string;
  sessionSeed?: number;
  sequence?: number;
  participantUids?: string[];
  completedUids?: string[];
  appearsAt?: admin.firestore.Timestamp | null;
  expiresAt?: admin.firestore.Timestamp | null;
  advanceAfter?: admin.firestore.Timestamp | null;
  revealReady?: boolean;
  [key: string]: unknown;
};

type CafeTopicResponseData = {
  userName?: string;
  answer?: string | null;
  skipped?: boolean;
  completedAt?: admin.firestore.Timestamp | null;
};

const cafeTopicAnswerWindowMs = 2 * 60 * 1000;

function requireCafeAuthUid(auth: { uid: string } | undefined): string {
  if (!auth?.uid) throw new HttpsError("unauthenticated", "請先登入。");
  return auth.uid;
}

function requireShortId(value: unknown, fieldName: string): string {
  if (
    typeof value !== "string" ||
    value.length < 1 ||
    value.length > 128 ||
    value.includes("/")
  ) {
    throw new HttpsError("invalid-argument", `${fieldName} 不合法。`);
  }
  return value;
}

function isActiveCafeSeat(
  seat: CafeSeatData | undefined,
  now: admin.firestore.Timestamp,
): boolean {
  return Boolean(
    seat?.uid &&
    seat.expiresAt instanceof admin.firestore.Timestamp &&
    seat.expiresAt.toMillis() > now.toMillis(),
  );
}

function findActiveCafeSeat(
  seats: Record<string, CafeSeatData>,
  uid: string,
  now: admin.firestore.Timestamp,
): [string, CafeSeatData] | undefined {
  return Object.entries(seats).find(
    ([seatId, seat]) =>
      cafeSeatIds.includes(seatId as CafeSeatId) &&
      seat.uid === uid &&
      isActiveCafeSeat(seat, now),
  );
}

function cafePartnerSeatId(seatId: string): string {
  return seatId.endsWith("_a")
    ? `${seatId.slice(0, -1)}b`
    : `${seatId.slice(0, -1)}a`;
}

function cafeTableIdForSeat(seatId: string): string {
  return seatId.split("_").slice(0, 2).join("_");
}

function cafeTopicTables(
  roomData: Record<string, unknown>,
): Record<string, CafeTopicTableData> {
  return roomData.topicTables && typeof roomData.topicTables === "object"
    ? {...roomData.topicTables as Record<string, CafeTopicTableData>}
    : {};
}

function randomInt(min: number, max: number): number {
  return Math.floor(Math.random() * (max - min + 1)) + min;
}

function newCafeTopicState(options: {
  roundId: string;
  sessionSeed: number;
  sequence: number;
  participantUids: string[];
  now: admin.firestore.Timestamp;
  appearanceDelayMs: number;
}): CafeTopicTableData {
  const appearsAt = admin.firestore.Timestamp.fromMillis(
    options.now.toMillis() + options.appearanceDelayMs,
  );
  return {
    roundId: options.roundId,
    sessionSeed: options.sessionSeed,
    sequence: options.sequence,
    participantUids: [...options.participantUids].sort(),
    completedUids: [],
    appearsAt,
    expiresAt: admin.firestore.Timestamp.fromMillis(
      appearsAt.toMillis() + cafeTopicAnswerWindowMs,
    ),
    advanceAfter: null,
    revealReady: false,
  };
}

function topicParticipantUids(topic: CafeTopicTableData): string[] {
  return Array.isArray(topic.participantUids)
    ? topic.participantUids
      .filter((value): value is string => typeof value === "string")
      .slice(0, 2)
      .sort()
    : [];
}

function sameParticipants(left: string[], right: string[]): boolean {
  const normalizedLeft = [...left].sort();
  const normalizedRight = [...right].sort();
  return normalizedLeft.length === 2 &&
    normalizedRight.length === 2 &&
    normalizedLeft[0] === normalizedRight[0] &&
    normalizedLeft[1] === normalizedRight[1];
}

// 咖啡廳用餐區的所有 client 寫入都經由 callable functions。
// 固定菜單價格、扣幣與單人單席在同一個 transaction 內完成。
export const occupyCafeSeat = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const seatId = requireShortId(request.data?.seatId, "seatId");
  const menuItemId = requireShortId(request.data?.menuItemId, "menuItemId");

  if (!cafeSeatIds.includes(seatId as CafeSeatId)) {
    throw new HttpsError("invalid-argument", "不是有效座位。");
  }
  const menuItem = cafeMenu[menuItemId as keyof typeof cafeMenu];
  if (!menuItem) {
    throw new HttpsError("invalid-argument", "不是有效餐點。");
  }

  const userRef = db.collection("users").doc(uid);
  const roomRef = db
    .collection("stations")
    .doc(stationId)
    .collection("cafe")
    .doc("dining_room");
  const topicRoundId = roomRef.collection("topic_rounds").doc().id;
  const topicSessionSeed = randomInt(0, 0x7fffffff);
  const topicAppearanceDelayMs = randomInt(10, 25) * 1000;

  return db.runTransaction(async (transaction) => {
    const [userSnapshot, roomSnapshot] = await transaction.getAll(
      userRef,
      roomRef,
    );
    if (!userSnapshot.exists) {
      throw new HttpsError("not-found", "找不到使用者資料。");
    }

    const now = admin.firestore.Timestamp.now();
    const userData = userSnapshot.data() ?? {};
    const currentCoin =
      typeof userData.coin === "number" ? Math.trunc(userData.coin) : 0;
    if (currentCoin < menuItem.price) {
      throw new HttpsError("resource-exhausted", "站緣幣不足。");
    }

    const roomData = roomSnapshot.data() ?? {};
    const rawSeats =
      roomData.seats && typeof roomData.seats === "object"
        ? roomData.seats as Record<string, CafeSeatData>
        : {};
    const seats = {...rawSeats};
    const topicTables = cafeTopicTables(roomData);
    const existingSeat = findActiveCafeSeat(seats, uid, now);
    if (existingSeat) {
      throw new HttpsError(
        "already-exists",
        existingSeat[0] === seatId
          ? "你已經坐在這個位置。"
          : "同一站點只能占用一個座位。",
      );
    }
    if (isActiveCafeSeat(seats[seatId], now)) {
      throw new HttpsError("aborted", "座位剛被其他過客選走。");
    }

    const expiresAt = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + menuItem.seatMinutes * 60 * 1000,
    );
    seats[seatId] = {
      uid,
      userName:
        typeof userData.userName === "string" && userData.userName.length > 0
          ? userData.userName.slice(0, 40)
          : "過客",
      avatarId:
        typeof userData.avatarId === "string" ? userData.avatarId : null,
      avatarUrl:
        typeof userData.imgUrl === "string" ? userData.imgUrl : null,
      menuItemId,
      menuItemName: menuItem.nameZh,
      occupiedAt: now,
      expiresAt,
      lastAction: null,
      actionAt: null,
    };

    const tableId = cafeTableIdForSeat(seatId);
    const previousTopic = topicTables[tableId];
    if (typeof previousTopic?.roundId === "string") {
      transaction.delete(
        roomRef.collection("topic_rounds").doc(previousTopic.roundId),
      );
    }
    const partner = seats[cafePartnerSeatId(seatId)];
    if (isActiveCafeSeat(partner, now) && typeof partner.uid === "string") {
      topicTables[tableId] = newCafeTopicState({
        roundId: topicRoundId,
        sessionSeed: topicSessionSeed,
        sequence: 0,
        participantUids: [uid, partner.uid],
        now,
        appearanceDelayMs: topicAppearanceDelayMs,
      });
    } else {
      delete topicTables[tableId];
    }

    const remainingCoins = currentCoin - menuItem.price;
    transaction.update(userRef, {coin: remainingCoins});
    if (roomSnapshot.exists) {
      transaction.update(roomRef, {seats, topicTables, updatedAt: now});
    } else {
      transaction.set(roomRef, {seats, topicTables, updatedAt: now});
    }
    return {remainingCoins, expiresAt: expiresAt.toMillis()};
  });
});

export const leaveCafeSeat = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const roomRef = db
    .collection("stations")
    .doc(stationId)
    .collection("cafe")
    .doc("dining_room");

  const released = await db.runTransaction(async (transaction) => {
    const roomSnapshot = await transaction.get(roomRef);
    if (!roomSnapshot.exists) return false;
    const now = admin.firestore.Timestamp.now();
    const roomData = roomSnapshot.data() ?? {};
    const rawSeats =
      roomData.seats && typeof roomData.seats === "object"
        ? roomData.seats as Record<string, CafeSeatData>
        : {};
    const seats = {...rawSeats};
    const topicTables = cafeTopicTables(roomData);
    const existingSeat = findActiveCafeSeat(seats, uid, now);
    if (!existingSeat) return false;
    const tableId = cafeTableIdForSeat(existingSeat[0]);
    const currentTopic = topicTables[tableId];
    if (typeof currentTopic?.roundId === "string") {
      transaction.delete(
        roomRef.collection("topic_rounds").doc(currentTopic.roundId),
      );
    }
    delete topicTables[tableId];
    delete seats[existingSeat[0]];
    // update 會直接替換 seats/topicTables 欄位；set merge 會保留被刪除的 map key。
    transaction.update(roomRef, {seats, topicTables, updatedAt: now});
    return true;
  });
  return {released};
});

export const interactAtCafeTable = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const action = request.data?.action;
  if (typeof action !== "string" || !cafeInteractionActions.has(action)) {
    throw new HttpsError("invalid-argument", "不是有效互動。");
  }
  const roomRef = db
    .collection("stations")
    .doc(stationId)
    .collection("cafe")
    .doc("dining_room");

  await db.runTransaction(async (transaction) => {
    const roomSnapshot = await transaction.get(roomRef);
    const now = admin.firestore.Timestamp.now();
    const roomData = roomSnapshot.data() ?? {};
    const rawSeats =
      roomData.seats && typeof roomData.seats === "object"
        ? roomData.seats as Record<string, CafeSeatData>
        : {};
    const seats = {...rawSeats};
    const existingSeat = findActiveCafeSeat(seats, uid, now);
    if (!existingSeat) {
      throw new HttpsError("failed-precondition", "你目前沒有座位。");
    }
    const [seatId, ownSeat] = existingSeat;
    const partner = seats[cafePartnerSeatId(seatId)];
    if (!isActiveCafeSeat(partner, now)) {
      throw new HttpsError("failed-precondition", "同桌尚無其他過客。");
    }
    if (
      ownSeat.actionAt instanceof admin.firestore.Timestamp &&
      now.toMillis() - ownSeat.actionAt.toMillis() < 5000
    ) {
      throw new HttpsError("failed-precondition", "請稍候 5 秒再互動。");
    }

    const menuItemId =
      typeof ownSeat.menuItemId === "string" ? ownSeat.menuItemId : "";
    const seatMinutes =
      cafeMenu[menuItemId as keyof typeof cafeMenu]?.seatMinutes ?? 15;
    seats[seatId] = {
      ...ownSeat,
      lastAction: action,
      actionAt: now,
      expiresAt: admin.firestore.Timestamp.fromMillis(
        now.toMillis() + seatMinutes * 60 * 1000,
      ),
    };
    transaction.set(roomRef, {seats, updatedAt: now}, {merge: true});
  });
  return {sent: true};
});

export const submitCafeTopicResponse = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const roundId = requireShortId(request.data?.roundId, "roundId");
  const skipped = request.data?.skipped === true;
  const rawAnswer = request.data?.answer;
  const answer = typeof rawAnswer === "string" ? rawAnswer.trim() : "";
  if ((!skipped && answer.length < 1) || answer.length > 80) {
    throw new HttpsError("invalid-argument", "回答需為 1 至 80 個字。");
  }
  if (skipped && answer.length > 0) {
    throw new HttpsError("invalid-argument", "跳過時不應附帶回答。");
  }

  const roomRef = db
    .collection("stations")
    .doc(stationId)
    .collection("cafe")
    .doc("dining_room");
  const responseRef = roomRef.collection("topic_rounds").doc(roundId);
  const revealDelayMs = randomInt(45, 70) * 1000;

  return db.runTransaction(async (transaction) => {
    const [roomSnapshot, responseSnapshot] = await transaction.getAll(
      roomRef,
      responseRef,
    );
    const now = admin.firestore.Timestamp.now();
    const roomData = roomSnapshot.data() ?? {};
    const rawSeats =
      roomData.seats && typeof roomData.seats === "object"
        ? roomData.seats as Record<string, CafeSeatData>
        : {};
    const seats = {...rawSeats};
    const existingSeat = findActiveCafeSeat(seats, uid, now);
    if (!existingSeat) {
      throw new HttpsError("failed-precondition", "你目前沒有座位。");
    }
    const [seatId, ownSeat] = existingSeat;
    const partner = seats[cafePartnerSeatId(seatId)];
    if (!isActiveCafeSeat(partner, now) || typeof partner.uid !== "string") {
      throw new HttpsError("failed-precondition", "同桌尚無其他過客。");
    }

    const tableId = cafeTableIdForSeat(seatId);
    const topicTables = cafeTopicTables(roomData);
    const topic = topicTables[tableId];
    const participants = topicParticipantUids(topic ?? {});
    const activeParticipants = [uid, partner.uid].sort();
    if (
      topic?.roundId !== roundId ||
      !sameParticipants(participants, activeParticipants)
    ) {
      throw new HttpsError("failed-precondition", "這張話題卡已經離開桌面。");
    }
    if (
      !(topic.appearsAt instanceof admin.firestore.Timestamp) ||
      topic.appearsAt.toMillis() > now.toMillis()
    ) {
      throw new HttpsError("failed-precondition", "話題卡還沒有浮現。");
    }
    if (
      !(topic.expiresAt instanceof admin.firestore.Timestamp) ||
      topic.expiresAt.toMillis() <= now.toMillis()
    ) {
      throw new HttpsError("failed-precondition", "這張話題卡已經收起來了。");
    }

    const responseData = responseSnapshot.data() ?? {};
    const rawResponses =
      responseData.responses && typeof responseData.responses === "object"
        ? responseData.responses as Record<string, CafeTopicResponseData>
        : {};
    if (rawResponses[uid]) {
      return {completed: true, revealReady: topic.revealReady === true};
    }

    const responses = {
      ...rawResponses,
      [uid]: {
        userName:
          typeof ownSeat.userName === "string" && ownSeat.userName.length > 0
            ? ownSeat.userName.slice(0, 40)
            : "過客",
        answer: skipped ? null : answer,
        skipped,
        completedAt: now,
      },
    };
    const completedUids = participants.filter(
      (participantUid) => responses[participantUid] != null,
    );
    const revealReady = completedUids.length === 2;
    topicTables[tableId] = {
      ...topic,
      completedUids,
      revealReady,
      advanceAfter: revealReady
        ? admin.firestore.Timestamp.fromMillis(now.toMillis() + revealDelayMs)
        : null,
    };
    transaction.set(
      responseRef,
      {responses, updatedAt: now},
      {merge: true},
    );
    transaction.update(roomRef, {topicTables, updatedAt: now});
    return {completed: true, revealReady};
  });
});

export const getCafeTopicReveal = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const roundId = requireShortId(request.data?.roundId, "roundId");
  const roomRef = db
    .collection("stations")
    .doc(stationId)
    .collection("cafe")
    .doc("dining_room");
  const responseRef = roomRef.collection("topic_rounds").doc(roundId);
  const [roomSnapshot, responseSnapshot] = await db.getAll(
    roomRef,
    responseRef,
  );
  const now = admin.firestore.Timestamp.now();
  const roomData = roomSnapshot.data() ?? {};
  const rawSeats =
    roomData.seats && typeof roomData.seats === "object"
      ? roomData.seats as Record<string, CafeSeatData>
      : {};
  const seats = {...rawSeats};
  const existingSeat = findActiveCafeSeat(seats, uid, now);
  if (!existingSeat) {
    throw new HttpsError("failed-precondition", "你目前沒有座位。");
  }
  const [seatId] = existingSeat;
  const partner = seats[cafePartnerSeatId(seatId)];
  if (!isActiveCafeSeat(partner, now) || typeof partner.uid !== "string") {
    throw new HttpsError("failed-precondition", "同桌尚無其他過客。");
  }
  const tableId = cafeTableIdForSeat(seatId);
  const topic = cafeTopicTables(roomData)[tableId];
  const participants = topicParticipantUids(topic ?? {});
  if (
    topic?.roundId !== roundId ||
    topic.revealReady !== true ||
    !sameParticipants(participants, [uid, partner.uid])
  ) {
    throw new HttpsError("failed-precondition", "答案尚未揭露。");
  }

  const responseData = responseSnapshot.data() ?? {};
  const rawResponses =
    responseData.responses && typeof responseData.responses === "object"
      ? responseData.responses as Record<string, CafeTopicResponseData>
      : {};
  const answers = participants.map((participantUid) => {
    const response = rawResponses[participantUid] ?? {};
    return {
      userName:
        typeof response.userName === "string" && response.userName.length > 0
          ? response.userName.slice(0, 40)
          : "過客",
      answer:
        typeof response.answer === "string"
          ? response.answer.slice(0, 80)
          : null,
      skipped: response.skipped === true,
      isMine: participantUid === uid,
    };
  });
  return {roundId, answers};
});

export const advanceCafeTopic = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stationId = requireShortId(request.data?.stationId, "stationId");
  const roundId = requireShortId(request.data?.roundId, "roundId");
  const roomRef = db
    .collection("stations")
    .doc(stationId)
    .collection("cafe")
    .doc("dining_room");
  const nextRoundId = roomRef.collection("topic_rounds").doc().id;
  const nextSessionSeed = randomInt(0, 0x7fffffff);
  const nextAppearanceDelayMs = randomInt(12, 28) * 1000;

  return db.runTransaction(async (transaction) => {
    const roomSnapshot = await transaction.get(roomRef);
    const now = admin.firestore.Timestamp.now();
    const roomData = roomSnapshot.data() ?? {};
    const rawSeats =
      roomData.seats && typeof roomData.seats === "object"
        ? roomData.seats as Record<string, CafeSeatData>
        : {};
    const seats = {...rawSeats};
    const existingSeat = findActiveCafeSeat(seats, uid, now);
    if (!existingSeat) {
      throw new HttpsError("failed-precondition", "你目前沒有座位。");
    }
    const [seatId] = existingSeat;
    const tableId = cafeTableIdForSeat(seatId);
    const topicTables = cafeTopicTables(roomData);
    const topic = topicTables[tableId];
    if (topic?.roundId !== roundId) return {advanced: true};

    const transitionAt = topic.revealReady === true
      ? topic.advanceAfter
      : topic.expiresAt;
    if (
      !(transitionAt instanceof admin.firestore.Timestamp) ||
      transitionAt.toMillis() > now.toMillis()
    ) {
      return {advanced: false};
    }

    transaction.delete(roomRef.collection("topic_rounds").doc(roundId));
    const partner = seats[cafePartnerSeatId(seatId)];
    if (!isActiveCafeSeat(partner, now) || typeof partner.uid !== "string") {
      delete topicTables[tableId];
    } else {
      const activeParticipants = [uid, partner.uid].sort();
      const previousParticipants = topicParticipantUids(topic);
      const keepSession = sameParticipants(
        activeParticipants,
        previousParticipants,
      );
      topicTables[tableId] = newCafeTopicState({
        roundId: nextRoundId,
        sessionSeed: keepSession && typeof topic.sessionSeed === "number"
          ? Math.trunc(topic.sessionSeed)
          : nextSessionSeed,
        sequence: keepSession && typeof topic.sequence === "number"
          ? Math.trunc(topic.sequence) + 1
          : 0,
        participantUids: activeParticipants,
        now,
        appearanceDelayMs: nextAppearanceDelayMs,
      });
    }
    transaction.update(roomRef, {topicTables, updatedAt: now});
    return {advanced: true};
  });
});

// ============================================================================
// 功能一：檢舉達標自動封鎖 (防禦惡意玩家)
// ============================================================================
export const checkAutoBanThreshold = onDocumentCreated("reports/{reportId}", async (event) => {
  const snap = event.data;
  if (!snap) return;

  const newReport = snap.data();
  const reportedUserId = newReport.reportedUserId;
  
  if (!reportedUserId) return;

  try {
    const now = new Date();
    // 抓取過去 24 小時的時間點
    const oneDayAgo = new Date(now.getTime() - (24 * 60 * 60 * 1000));

    const reportsSnapshot = await db.collection("reports")
      .where("reportedUserId", "==", reportedUserId)
      .where("timestamp", ">=", oneDayAgo)
      .get();

    const uniqueReporters = new Set<string>();
    
    reportsSnapshot.docs.forEach((doc) => {
      const data = doc.data();
      if (data.reporterId) {
        uniqueReporters.add(data.reporterId);
      }
    });

    const threshold = 3;
    if (uniqueReporters.size >= threshold) {
      await db.collection("users").doc(reportedUserId).update({
        isBanned: true,
        bannedAt: admin.firestore.FieldValue.serverTimestamp(),
        banReason: `系統自動封鎖：24小時內遭 ${uniqueReporters.size} 名不同使用者檢舉`,
      });
      console.log(`[Auto-Ban] 用戶 ${reportedUserId} 已被自動封鎖。`);
    }

  } catch (error) {
    console.error("執行自動封鎖檢查時發生錯誤:", error);
  }
});

// ============================================================================
// 功能二：防洗版攻擊監控 (30 分鐘內超過 180 則訊息)
// ============================================================================
export const checkSpamBehavior = onDocumentCreated("stations/{stationId}/messages/{messageId}", async (event) => {
  const snap = event.data;
  if (!snap) return;

  const messageData = snap.data();
  const senderId = messageData.senderId;
  
  if (!senderId) return;

  try {
    const now = new Date();
    const thirtyMinsAgo = new Date(now.getTime() - (30 * 60 * 1000));

    // 跨站點查詢該用戶在過去 30 分鐘內發送的訊息總數
    const spamQuery = db.collectionGroup("messages")
      .where("senderId", "==", senderId)
      .where("timestamp", ">=", thirtyMinsAgo);

    // 使用 count() 聚合查詢 (節省讀取費用)
    const aggregateSnapshot = await spamQuery.count().get();
    const messageCount = aggregateSnapshot.data().count;

    const threshold = 180;
    if (messageCount > threshold) {
      await db.collection("users").doc(senderId).update({
        isBanned: true,
        bannedAt: admin.firestore.FieldValue.serverTimestamp(),
        banReason: `系統自動封鎖：30分鐘內發布超過 ${threshold} 則訊息 (洗版攻擊)`,
      });
      console.log(`[Anti-Spam] 用戶 ${senderId} 已被系統自動封鎖。30分鐘內發送了 ${messageCount} 則訊息。`);
    }

  } catch (error) {
    console.error("執行洗版防護檢查時發生錯誤:", error);
  }
});

// ============================================================================
// 功能三：圖騰畫布歷史快照 (RLE 像素壓縮演算法)
// ============================================================================
export const snapshotCanvasRLE = onDocumentUpdated("stations/{stationId}/canvas/current", async (event) => {
  const change = event.data;
  if (!change) return;

  const afterData = change.after.data();
  const beforeData = change.before.data();

  if (!afterData || !beforeData) return;

  const count = afterData.modificationCount || 0;
  const beforeCount = beforeData.modificationCount || 0;

  // 當修改次數突破 300 的倍數，且確定有實際增長時，觸發壓縮
  if (count > 0 && count % 300 === 0 && count !== beforeCount) {
    const pixelsMap = afterData.pixels || {};
    const gridSize = 100; // 固定 100x100 畫布

    let rleArray: string[] = [];
    let currentColor: string | null = null;
    let currentLength = 0;

    // 二維陣列巡覽，最大化壓縮連續同色區塊
    for (let y = 0; y < gridSize; y++) {
      for (let x = 0; x < gridSize; x++) {
        const key = `${x}_${y}`;
        // '00000000' 代表預設未填色的透明狀態
        const pixelColor = pixelsMap[key] || "00000000"; 

        if (pixelColor === currentColor) {
          currentLength++;
        } else {
          if (currentColor !== null) {
            rleArray.push(`${currentColor}:${currentLength}`);
          }
          currentColor = pixelColor;
          currentLength = 1;
        }
      }
    }
    
    // 推入迴圈結束後的最後一筆資料
    if (currentColor !== null) {
      rleArray.push(`${currentColor}:${currentLength}`);
    }

    // 將陣列轉化為單一逗號分隔字串，極致減少 Firestore Document 存儲體積
    const rleString = rleArray.join(',');
    const stationId = event.params.stationId; // v2 取得 param 的方式
    
    try {
      // 存入專屬的 canvas_history 子集合中
      await db.collection("stations")
        .doc(stationId)
        .collection("canvas_history")
        .add({
          snapshotIndex: count,
          compressedData: rleString,
          createdAt: admin.firestore.FieldValue.serverTimestamp()
        });

      console.log(`[Canvas RLE] 站點 ${stationId} 的縮時快照已儲存 (修改次數: ${count}).`);
    } catch (error) {
      console.error(`[Canvas RLE] 儲存站點 ${stationId} 快照時發生錯誤:`, error);
    }
  }
});

// ============================================================================
// 功能四：信件 FCM 推播通知
// ============================================================================
export const sendMailNotification = onDocumentCreated("users/{userId}/mailbox/{mailId}", async (event) => {
  const snap = event.data;
  if (!snap) return;

  const mailData = snap.data();
  // 在 Firebase v2 中，透過 event.params 取得路徑變數
  const userId = event.params.userId;

  try {
    // 1. 獲取收件者的 User Document (一次讀取，由伺服器端執行最安全)
    const userDoc = await db.collection("users").doc(userId).get();
    if (!userDoc.exists) return;

    const userData = userDoc.data();
    if (!userData) return;
    
    // 2. 檢查設定與裝置 token。相容舊版單一 fcmToken。
    const wantsMailNotif = wantsMailNotification(userData);
    const tokens = notificationTokens(userData);

    if (wantsMailNotif && tokens.length > 0) {
      // 3. 根據信件類型設定通知內容
      let notifTitle = "收到新信件";
      let notifBody = "有人傳送了一則訊號給你。";

      if (mailData.type === "coffeeThank") {
        notifTitle = "收到咖啡感謝信 ☕";
        notifBody = `${mailData.senderName || '過客'} 喝了你的咖啡並留下感謝！`;
      } else if (mailData.type === "userMsg") {
        notifTitle = `來自 ${mailData.senderName || '過客'} 的信件`;
        notifBody = mailData.title || "點擊查看信件內容";
      } else if (mailData.type === "marketReward") {
        notifTitle = "交易所結算信已送達";
        notifBody = mailData.title || "請回到信箱領取結算附件。";
      }

      // 4. Notification payload 供背景／關閉狀態由系統顯示；前景由 App 顯示。
      const response = await admin.messaging().sendEachForMulticast({
        notification: {
          title: notifTitle,
          body: notifBody,
        },
        data: {
          kind: "mail",
          mailId: event.params.mailId,
          mailType: typeof mailData.type === "string" ? mailData.type : "",
        },
        android: {
          priority: "high",
          notification: {
            channelId: mailNotificationChannelId,
            sound: "default",
          },
        },
        apns: {
          headers: {"apns-priority": "10"},
          payload: {aps: {sound: "default"}},
        },
        tokens,
      });

      const invalidTokens = response.responses
        .map((result, index) => ({result, token: tokens[index]}))
        .filter(({result}) =>
          result.error?.code === "messaging/registration-token-not-registered" ||
          result.error?.code === "messaging/invalid-registration-token"
        )
        .map(({token}) => token);

      if (invalidTokens.length > 0) {
        const cleanup: Record<string, admin.firestore.FieldValue> = {
          fcmTokens: admin.firestore.FieldValue.arrayRemove(...invalidTokens),
        };
        if (
          typeof userData.fcmToken === "string" &&
          invalidTokens.includes(userData.fcmToken)
        ) {
          cleanup.fcmToken = admin.firestore.FieldValue.delete();
        }
        await userDoc.ref.update(cleanup);
      }

      console.log(
        `[Notification] 信件通知 ${userId}: ${response.successCount} 成功，` +
        `${response.failureCount} 失敗`,
      );
    } else {
      console.log(`[Notification] 用戶 ${userId} 未開啟通知或無 Token，跳過推播。`);
    }

  } catch (error) {
    console.error(`[Notification] 發送 FCM 失敗給用戶 ${userId}:`, error);
  }
});

/// official/official_mail.list 新增 element 時，以 topic 推播給已開啟信箱通知的裝置。
/// 不為每位使用者建立 mailbox 副本，也不逐一讀取 users，控制 Firestore 用量。
export const sendOfficialMailNotification = onDocumentWritten(
  "official/official_mail",
  async (event) => {
    const beforeList = event.data?.before.data()?.list;
    const afterList = event.data?.after.data()?.list;
    const beforeIds = new Set(
      (Array.isArray(beforeList) ? beforeList : [])
        .map((mail) => objectValue(mail).id)
        .filter((id): id is string => typeof id === "string" && id.length > 0),
    );
    const newMails = (Array.isArray(afterList) ? afterList : [])
      .map(objectValue)
      .filter((mail) =>
        typeof mail.id === "string" &&
        mail.id.length > 0 &&
        !beforeIds.has(mail.id) &&
        mail.sendNotification !== false
      )
      .slice(0, 20);

    if (newMails.length === 0) return;

    await Promise.all(newMails.map((mail) => {
      const title = typeof mail.title === "string" && mail.title.length > 0
        ? mail.title
        : "收到官方信件";
      const body = typeof mail.notificationBody === "string" &&
        mail.notificationBody.length > 0
        ? mail.notificationBody
        : "SHELTER 官方傳來了一則新訊號。";

      return admin.messaging().send({
        topic: officialMailTopic,
        notification: {title, body},
        data: {
          kind: "mail",
          mailId: mail.id as string,
          mailType: typeof mail.type === "string" ? mail.type : "system",
        },
        android: {
          priority: "high",
          notification: {
            channelId: mailNotificationChannelId,
            sound: "default",
          },
        },
        apns: {
          headers: {"apns-priority": "10"},
          payload: {aps: {sound: "default"}},
        },
      });
    }));
  },
);

// 官方獎勵只能由後端 transaction 領取，避免多裝置重複領取。
export const claimOfficialMailReward = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");

  const mailId = request.data?.mailId;
  if (
    typeof mailId !== "string" ||
    !/^[A-Za-z0-9_-]{1,100}$/.test(mailId)
  ) {
    throw new HttpsError("invalid-argument", "mailId 不合法。");
  }

  const officialRef = db.collection("official").doc("official_mail");
  const userRef = db.collection("users").doc(uid);
  const receiptRef = userRef.collection("official_mail_claims").doc(mailId);

  return db.runTransaction(async (transaction) => {
    const [officialSnap, userSnap, receiptSnap] = await Promise.all([
      transaction.get(officialRef),
      transaction.get(userRef),
      transaction.get(receiptRef),
    ]);

    if (!officialSnap.exists) {
      throw new HttpsError("not-found", "官方信件設定不存在。");
    }
    if (!userSnap.exists) {
      throw new HttpsError("not-found", "找不到使用者資料。");
    }
    if (receiptSnap.exists) {
      throw new HttpsError("already-exists", "此官方信件附件已經領取。");
    }

    const officialList = officialSnap.data()?.list;
    const targetMail = (Array.isArray(officialList) ? officialList : [])
      .map(objectValue)
      .find((mail) => mail.id === mailId);
    if (!targetMail) {
      throw new HttpsError("not-found", "官方信件不存在或已下架。");
    }
    if (targetMail.type !== "reward") {
      throw new HttpsError("failed-precondition", "這封信沒有可領取附件。");
    }

    const reward = parseOfficialMailReward(targetMail.reward);
    if (
      reward.coin === 0 &&
      reward.oldWorldGold === 0 &&
      Object.keys(reward.inventory).length === 0
    ) {
      throw new HttpsError("failed-precondition", "這封信的獎勵內容為空。");
    }

    const userData = userSnap.data() ?? {};
    const currentCoin = typeof userData.coin === "number"
      ? Math.max(0, Math.floor(userData.coin))
      : 0;
    const currentOldWorldGold = typeof userData.old_world_gold === "number"
      ? Math.max(0, Math.floor(userData.old_world_gold))
      : 0;
    const inventory = objectValue(userData.inventory);
    const updatedInventory: Record<string, unknown> = {...inventory};

    for (const [itemId, amount] of Object.entries(reward.inventory)) {
      const rawCurrentAmount = updatedInventory[itemId];
      const currentAmount = typeof rawCurrentAmount === "number" &&
        Number.isFinite(rawCurrentAmount)
        ? Math.max(0, Math.floor(rawCurrentAmount))
        : 0;
      updatedInventory[itemId] = currentAmount + amount;
    }

    const nextCoin = currentCoin + reward.coin;
    const nextOldWorldGold = currentOldWorldGold + reward.oldWorldGold;

    transaction.set(userRef, {
      coin: nextCoin,
      old_world_gold: nextOldWorldGold,
      inventory: updatedInventory,
      claimedOfficialMails: admin.firestore.FieldValue.arrayUnion(mailId),
      readGlobalMails: admin.firestore.FieldValue.arrayUnion(mailId),
    }, {merge: true});
    transaction.set(receiptRef, {
      mailId,
      reward: {
        coin: reward.coin,
        old_world_gold: reward.oldWorldGold,
        inventory: reward.inventory,
      },
      claimedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {
      rewards: {
        coin: reward.coin,
        old_world_gold: reward.oldWorldGold,
        inventory: reward.inventory,
      },
      balances: {
        coin: nextCoin,
        old_world_gold: nextOldWorldGold,
      },
    };
  });
});

// 官方信件的「刪除」只會寫入使用者自己的隱藏清單，不會刪除官方原始信件。
// reward 信件必須存在永久 receipt 才能刪除，避免客戶端偽造已領取狀態。
export const deleteOfficialMail = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");

  const mailId = request.data?.mailId;
  if (
    typeof mailId !== "string" ||
    !/^[A-Za-z0-9_-]{1,100}$/.test(mailId)
  ) {
    throw new HttpsError("invalid-argument", "mailId 不合法。");
  }

  const officialRef = db.collection("official").doc("official_mail");
  const userRef = db.collection("users").doc(uid);
  const receiptRef = userRef.collection("official_mail_claims").doc(mailId);

  await db.runTransaction(async (transaction) => {
    const [officialSnap, userSnap, receiptSnap] = await Promise.all([
      transaction.get(officialRef),
      transaction.get(userRef),
      transaction.get(receiptRef),
    ]);

    if (!officialSnap.exists) {
      throw new HttpsError("not-found", "官方信件設定不存在。");
    }
    if (!userSnap.exists) {
      throw new HttpsError("not-found", "找不到使用者資料。");
    }

    const officialList = officialSnap.data()?.list;
    const targetMail = (Array.isArray(officialList) ? officialList : [])
      .map(objectValue)
      .find((mail) => mail.id === mailId);

    if (!targetMail) {
      throw new HttpsError("not-found", "官方信件不存在或已下架。");
    }
    if (targetMail.type === "reward" && !receiptSnap.exists) {
      throw new HttpsError("failed-precondition", "請先領取官方信件附件。");
    }

    transaction.set(userRef, {
      deletedGlobalMails: admin.firestore.FieldValue.arrayUnion(mailId),
      readGlobalMails: admin.firestore.FieldValue.arrayUnion(mailId),
    }, {merge: true});
  });

  return {deleted: true};
});


// ============================================================================
// 功能五：萬國交易所
// ============================================================================
import { onSchedule } from "firebase-functions/v2/scheduler";

export const processExpiredMarketStalls = onSchedule(
  "every 5 minutes",
  async () => {
    const stallsRef = db.collection("marketplace");
    const now = admin.firestore.Timestamp.now();

    console.log("[Marketplace] 排程開始", {
      serverNow: now.toDate().toISOString(),
      projectId: process.env.GCLOUD_PROJECT,
    });

    try {
      const expiredSellingStalls = await stallsRef
        .where("status", "==", "selling")
        .where("expiresAt", "<=", now)
        .get();

      console.log("[Marketplace] 過期營業攤位查詢完成", {
        count: expiredSellingStalls.size,
      });

      const ghostPrepStalls = await stallsRef
        .where("status", "==", "preparing")
        .where("prepLockedUntil", "<=", now)
        .get();

      console.log("[Marketplace] 過期準備攤位查詢完成", {
        count: ghostPrepStalls.size,
      });

      // 額外掃描所有攤位，找出為什麼查詢沒有命中
      const allStallsSnapshot = await stallsRef.get();

      for (const doc of allStallsSnapshot.docs) {
        const data = doc.data();

        if (
          data.status !== "selling" &&
          data.status !== "preparing"
        ) {
          continue;
        }

        const expiresAt = data.expiresAt;
        const prepLockedUntil = data.prepLockedUntil;

        console.log(`[Marketplace] 攤位 ${doc.id} 原始資料`, {
          status: data.status,
          sellerId: data.sellerId ?? null,

          expiresAtValue: expiresAt ?? null,
          expiresAtIsTimestamp:
            expiresAt instanceof admin.firestore.Timestamp,
          expiresAtISO:
            expiresAt instanceof admin.firestore.Timestamp
              ? expiresAt.toDate().toISOString()
              : null,

          prepLockedUntilValue: prepLockedUntil ?? null,
          prepLockedUntilIsTimestamp:
            prepLockedUntil instanceof admin.firestore.Timestamp,
          prepLockedUntilISO:
            prepLockedUntil instanceof admin.firestore.Timestamp
              ? prepLockedUntil.toDate().toISOString()
              : null,

          serverNow: now.toDate().toISOString(),
        });
      }

      if (
        expiredSellingStalls.empty &&
        ghostPrepStalls.empty
      ) {
        console.log(
          "[Marketplace] 本次沒有查詢到需要結算或清理的攤位",
        );
        return;
      }

      const batch = db.batch();

      for (const doc of expiredSellingStalls.docs) {
        const stall = doc.data();

        console.log(`[Marketplace] 開始結算攤位 ${doc.id}`, {
          sellerId: stall.sellerId ?? null,
          expiresAt:
            stall.expiresAt instanceof admin.firestore.Timestamp
              ? stall.expiresAt.toDate().toISOString()
              : stall.expiresAt,
          earnedCoins: stall.earnedCoins ?? 0,
        });

        const items = stall.items ?? {};
        const unsoldItems: Record<string, number> = {};
        let totalSoldAmount = 0;

        for (const [itemId, rawItemData] of Object.entries(items)) {
          const itemData = rawItemData as {
            stock?: number;
            soldAmount?: number;
          };

          const stock =
            typeof itemData.stock === "number"
              ? itemData.stock
              : 0;

          const soldAmount =
            typeof itemData.soldAmount === "number"
              ? itemData.soldAmount
              : 0;

          totalSoldAmount += soldAmount;

          if (stock > 0) {
            unsoldItems[itemId] = stock;
          }
        }

        if (stall.sellerId) {
          // 使用固定信件 ID，避免重複排程造成重複結算信
          const mailboxRef = db
            .collection("users")
            .doc(stall.sellerId)
            .collection("mailbox")
            .doc(`market_settlement_${doc.id}`);

          const rawCoins =
            typeof stall.earnedCoins === "number"
              ? stall.earnedCoins
              : 0;

          const finalCoins = Math.floor(rawCoins * 0.9);

          batch.set(
            mailboxRef,
            {
              type: "marketReward",
              senderId: "system_market",
              senderName: "萬國交易所管理處",
              title: `攤位 #${doc.id} 結算通知`,
              content:
                `您的攤位營業時間已結束。\n` +
                `本次共售出 ${totalSoldAmount} 件商品。\n` +
                `總銷售額：${rawCoins} 站緣幣\n` +
                `扣除 10% 手續費後，實際獲得：${finalCoins} 站緣幣。`,
              attachedCoin: finalCoins,
              unsoldItems,
              isRead: false,
              isClaimed: false,
              createdAt:
                admin.firestore.FieldValue.serverTimestamp(),
              envelopeType: "basic",
              sourceStallId: doc.id,
            },
            { merge: true },
          );
        } else {
          console.warn(
            `[Marketplace] 攤位 ${doc.id} 沒有 sellerId，將清空但無法寄信`,
          );
        }

        batch.update(doc.ref, {
          status: "empty",
          sellerId: null,
          sellerName: null,
          items: admin.firestore.FieldValue.delete(),
          earnedCoins: 0,
          expiresAt: null,
          prepLockedUntil: null,
        });
      }

      for (const doc of ghostPrepStalls.docs) {
        console.log(
          `[Marketplace] 清理過期準備攤位 ${doc.id}`,
        );

        batch.update(doc.ref, {
          status: "empty",
          sellerId: null,
          sellerName: null,
          prepLockedUntil: null,
          expiresAt: null,
          items: admin.firestore.FieldValue.delete(),
          earnedCoins: 0,
        });
      }

      console.log("[Marketplace] 準備提交 batch", {
        expiredSellingCount: expiredSellingStalls.size,
        expiredPreparingCount: ghostPrepStalls.size,
      });

      await batch.commit();

      console.log("[Marketplace] batch.commit 成功", {
        settled: expiredSellingStalls.size,
        cleanedPreparing: ghostPrepStalls.size,
      });
    } catch (error) {
      console.error(
        "[Marketplace] 結算函式執行失敗",
        error,
      );

      // 一定要重新 throw，讓 Cloud Console 將這次執行標記為失敗
      throw error;
    }
  },
);

// ============================================================================
// 功能六：站點法律－紀念章條例通過後套用
// ============================================================================
//
// Flutter 端在投票結算時，會把通過的紀念章提案狀態改為：
// approved_pending_finalize
//
// 此 Function 負責：
// 1. 把 Storage 的 stamps/voting/... 搬到 stamps/decided/...
// 2. 更新 stations/{stationId}/laws/stamp
// 3. 將提案狀態改為 stamp_applied
//
// 這樣紀念章條例不會進入一般法律的 active／執行中清單。
export const finalizeApprovedStationStamp = onDocumentUpdated(
  "stations/{stationId}/laws/registry",
  async (event) => {
    const change = event.data;
    if (!change) return;

    const stationId = event.params.stationId;
    const beforeLaws = (change.before.data()?.laws ?? {}) as Record<string, any>;
    const afterLaws = (change.after.data()?.laws ?? {}) as Record<string, any>;

    const pendingEntries = Object.entries(afterLaws).filter(
      ([proposalId, proposal]) => {
        const beforeStatus = beforeLaws[proposalId]?.status;
        return (
          proposal?.proposalType === "stamp_amendment" &&
          proposal?.status === "approved_pending_finalize" &&
          beforeStatus !== "approved_pending_finalize"
        );
      },
    );

    if (pendingEntries.length === 0) return;

    const bucket = admin.storage().bucket();

    for (const [proposalId, proposal] of pendingEntries) {
      const stamp = proposal.stamp ?? {};
      const votingPath = stamp.votingStoragePath as string | undefined;

      if (!votingPath || !votingPath.startsWith("stamps/voting/")) {
        console.error(
          `[StationStamp] ${stationId}/${proposalId} 缺少合法 votingStoragePath`,
        );
        continue;
      }

      const destinationPath =
        `stamps/decided/${stationId}_${proposalId}.png`;

      const sourceFile = bucket.file(votingPath);
      const destinationFile = bucket.file(destinationPath);

      try {
        const [destinationExists] = await destinationFile.exists();

        if (!destinationExists) {
          const [sourceExists] = await sourceFile.exists();
          if (!sourceExists) {
            throw new Error(`找不到來源圖片：${votingPath}`);
          }

          await sourceFile.copy(destinationFile);
        }

        const batch = db.batch();

        const stampDocRef = db
          .collection("stations")
          .doc(stationId)
          .collection("laws")
          .doc("stamp");

        const registryRef = db
          .collection("stations")
          .doc(stationId)
          .collection("laws")
          .doc("registry");

        batch.set(
          stampDocRef,
          {
            imagePath: destinationPath,
            themeColor: stamp.themeColor ?? null,
            stationNameZh: stamp.stationNameZh ?? stationId,
            sourceProposalId: proposalId,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          {merge: true},
        );

        batch.set(
          registryRef,
          {
            laws: {
              [proposalId]: {
                status: "stamp_applied",
                stamp: {
                  decidedStoragePath: destinationPath,
                  appliedAt:
                    admin.firestore.FieldValue.serverTimestamp(),
                },
              },
            },
          },
          {merge: true},
        );

        await batch.commit();

        try {
          await sourceFile.delete();
        } catch (deleteError) {
          console.warn(
            `[StationStamp] 已套用但無法刪除 voting 圖片 ${votingPath}`,
            deleteError,
          );
        }

        console.log(
          `[StationStamp] ${stationId}/${proposalId} 已套用至 ${destinationPath}`,
        );
      } catch (error) {
        console.error(
          `[StationStamp] 套用 ${stationId}/${proposalId} 失敗`,
          error,
        );
      }
    }
  },
);

// ============================================================================
// 功能：永久刪除目前使用者帳號
// ============================================================================
//
// 刪除順序：
// 1. 遞迴刪除 users/{uid} 底下所有子集合與文件
// 2. 刪除 users/{uid} 本身
// 3. 刪除 Firebase Authentication 帳號
//
// 這段使用 Admin SDK，不受客戶端 Firestore Security Rules 限制。
// Flutter 端只能刪除「目前登入者自己」，uid 直接取自 request.auth。
export const deleteCurrentAccount = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "請先登入。");
  }

  const userRef = db.collection("users").doc(uid);
  const bucket = admin.storage().bucket();

  try {
    // 先刪除使用者頭像。檔案不存在時 ignoreNotFound 不會拋錯。
    await bucket.file(`userImg/${uid}.jpg`).delete({
      ignoreNotFound: true,
    });

    // recursiveDelete 會刪除 users/{uid} 以及其下所有層級的子集合。
    await db.recursiveDelete(userRef);

    // 最後才移除 Firebase Authentication 帳號。
    await admin.auth().deleteUser(uid);

    console.log(`[AccountDeletion] 使用者 ${uid} 已永久刪除。`);
    return {deleted: true};
  } catch (error) {
    console.error(`[AccountDeletion] 刪除使用者 ${uid} 失敗：`, error);
    throw new HttpsError(
      "internal",
      "帳號刪除失敗，請稍後再試。",
    );
  }
});
