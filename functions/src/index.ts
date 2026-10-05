import {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} from "firebase-functions/v2/firestore";
import {onSchedule} from "firebase-functions/v2/scheduler";
import {onTaskDispatched} from "firebase-functions/v2/tasks";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import {getFunctions, TaskQueue} from "firebase-admin/functions";
import {createHash} from "crypto";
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
export {
  executeEconomyTransaction,
} from "./economy_transaction_functions";
export {
  enterStationPresence,
  refreshStationPresence,
  getStationPresenceSummary,
  leaveStationPresence,
  requestStationMatch,
  getStationMatchStatus,
  respondToStationMatch,
  voteStationTopic,
} from "./interest_matching_functions";
export {triggerStationWeather} from "./weather_functions";
export {submitUserReport} from "./report_functions";
export {
  addStationWikiComment,
  createStationWiki,
  deleteStationWiki,
  editStationWiki,
  reactToStationWiki,
  restoreStationWikiRevision,
} from "./wiki_functions";
export {verifyPrivateMailRecipient} from "./mail_recipient_functions";

// 初始化 Admin SDK
if (!admin.apps.length) {
  admin.initializeApp();
}
const db = admin.firestore();

const mailNotificationChannelId = "near_mail";
const systemNotificationChannelId = "near_system";

type OfficialMailReward = {
  coin: number;
  oldWorldGold: number;
  inventory: Record<string, number>;
  title: string | null;
  badge: string | null;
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
    title: optionalOfficialRewardString(reward.title, "稱號", 100),
    badge: optionalOfficialBadge(reward.badge),
  };
}

function optionalOfficialRewardString(
  value: unknown,
  fieldName: string,
  maximumLength: number,
): string | null {
  if (value === undefined || value === null || value === "") return null;
  if (typeof value !== "string") {
    throw new HttpsError(
      "failed-precondition",
      `官方信件${fieldName}必須是字串。`,
    );
  }
  const normalized = value.trim();
  if (normalized.length === 0 || normalized.length > maximumLength) {
    throw new HttpsError(
      "failed-precondition",
      `官方信件${fieldName}長度必須是 1 到 ${maximumLength} 字。`,
    );
  }
  return normalized;
}

function optionalOfficialBadge(value: unknown): string | null {
  const badge = optionalOfficialRewardString(value, "徽章", 140);
  if (badge === null) return null;
  if (!/^[a-z0-9_]{1,120}_\d{8}$/.test(badge)) {
    throw new HttpsError(
      "failed-precondition",
      "官方信件徽章格式必須是 badge_id_YYYYMMDD。",
    );
  }
  return badge;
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
// 防洗版攻擊監控 (30 分鐘內超過 180 則訊息)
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
const CANVAS_SNAPSHOT_INTERVAL = 300;
const CANVAS_GRID_SIZE = 100;
const MAX_HISTORY_SNAPSHOTS_PER_DOCUMENT = 8;

// 100x100 畫布若每一格都和相鄰格不同，RLE 最壞情況是：
// 10,000 * (8 個 hex 字元 + ':' + '1') + 9,999 個逗號 = 109,999 bytes。
// 8 個 snapshot 約 880 KB，低於 Firestore 1 MiB 文件上限，並保留欄位
// 名稱、陣列與 map 編碼的安全空間。這個上限是固定保守值，不依賴目前資料的
// 壓縮效果，避免未來資料形狀改變後意外超過文件大小限制。

export const snapshotCanvasRLE = onDocumentUpdated("stations/{stationId}/canvas/current", async (event) => {
  const change = event.data;
  if (!change) return;

  const afterData = change.after.data();
  const beforeData = change.before.data();

  if (!afterData || !beforeData) return;

  const count = Number(afterData.modificationCount || 0);
  const beforeCount = Number(beforeData.modificationCount || 0);

  // 批量寫入可能一次跨過多個門檻；目前事件只持有寫入後畫布，因此每次
  // 跨過門檻儲存一個「寫入後」快照，避免因批量寫入而完全漏掉歷史紀錄。
  const crossedSnapshotBoundary =
    count > beforeCount &&
    Math.floor(count / CANVAS_SNAPSHOT_INTERVAL) >
      Math.floor(beforeCount / CANVAS_SNAPSHOT_INTERVAL);

  if (crossedSnapshotBoundary) {
    const pixelsMap = afterData.pixels || {};
    const gridSize = CANVAS_GRID_SIZE;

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
      const snapshotSequence = Math.floor(count / CANVAS_SNAPSHOT_INTERVAL) - 1;
      const segmentIndex = Math.floor(
        snapshotSequence / MAX_HISTORY_SNAPSHOTS_PER_DOCUMENT,
      );
      const segmentId = `segment_${segmentIndex.toString().padStart(6, "0")}`;
      const historyRef = db.collection("stations")
        .doc(stationId)
        .collection("canvas_history")
        .doc(segmentId);

      // 使用固定分段序號，並以 arrayUnion 保證 Cloud Functions retry 不會
      // 重複插入同一份快照。createdAt 取自本次 canvas 寫入，保持重試時值一致。
      const rawUpdatedAt = afterData.lastUpdated;
      const createdAt = rawUpdatedAt instanceof admin.firestore.Timestamp
        ? rawUpdatedAt
        : admin.firestore.Timestamp.now();
      await historyRef.set({
        segmentIndex,
        snapshots: admin.firestore.FieldValue.arrayUnion({
          snapshotIndex: count,
          compressedData: rleString,
          createdAt,
        }),
      }, {merge: true});

      console.log(`[Canvas RLE] 站點 ${stationId} 的縮時快照已儲存 (修改次數: ${count}, 分段: ${segmentIndex}).`);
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

// ============================================================================
// 官方信件：排程、收件資格、已讀／領取／刪除狀態
// ============================================================================

type OfficialMailElement = Record<string, unknown>;

function officialMailSendAt(
  mail: OfficialMailElement,
): admin.firestore.Timestamp | null {
  const value = mail.createAt ?? mail.createdAt;
  return value instanceof admin.firestore.Timestamp ? value : null;
}

function officialMailRegisteredBefore(
  mail: OfficialMailElement,
): admin.firestore.Timestamp | null {
  const value = mail.registeredBefore;
  return value instanceof admin.firestore.Timestamp
    ? value
    : officialMailSendAt(mail);
}

function officialMailIdentityHash(type: "uid" | "email", value: string): string {
  const normalized = type === "email"
    ? value.trim().toLowerCase()
    : value.trim();
  return createHash("sha256").update(`${type}:${normalized}`).digest("hex");
}

function officialMailRecipientHashes(mail: OfficialMailElement): Set<string> {
  return new Set(
    stringArray(mail.recipientHashes)
      .filter((value) => /^[a-f0-9]{64}$/.test(value)),
  );
}

type OfficialMailAuthIdentity = {
  uid: string;
  email: string | null;
  createdAtMs: number;
};

function isSpecifiedOfficialMailRecipient(
  mail: OfficialMailElement,
  identity: OfficialMailAuthIdentity,
): boolean {
  if (mail.deliveryMode !== "specified") return true;

  const hashes = officialMailRecipientHashes(mail);
  if (hashes.has(officialMailIdentityHash("uid", identity.uid))) return true;
  return identity.email !== null &&
    hashes.has(officialMailIdentityHash("email", identity.email));
}

function stringArray(value: unknown): string[] {
  return Array.isArray(value)
    ? value.filter((item): item is string => typeof item === "string")
    : [];
}

function addUniqueUid(value: unknown, uid: string): string[] {
  return [...new Set([...stringArray(value), uid])];
}

function requireOfficialMailId(value: unknown): string {
  if (
    typeof value !== "string" ||
    !/^[A-Za-z0-9_-]{1,100}$/.test(value)
  ) {
    throw new HttpsError("invalid-argument", "mailId 不合法。");
  }
  return value;
}

function requireAvailableOfficialMail(
  mail: OfficialMailElement,
  identity: OfficialMailAuthIdentity,
  now: admin.firestore.Timestamp,
): admin.firestore.Timestamp {
  const sendAt = officialMailSendAt(mail);
  if (!sendAt) {
    throw new HttpsError(
      "failed-precondition",
      "官方信件缺少有效的 createAt。",
    );
  }

  if (sendAt.toMillis() > now.toMillis()) {
    throw new HttpsError("failed-precondition", "此官方信件尚未寄送。");
  }

  const registeredBefore = officialMailRegisteredBefore(mail);
  if (!registeredBefore) {
    throw new HttpsError(
      "failed-precondition",
      "官方信件缺少有效的註冊截止時間。",
    );
  }

  // 不需要在 users/{uid} 新增 createdAt 欄位；帳號建立時間以 Auth 為準。
  if (identity.createdAtMs > registeredBefore.toMillis()) {
    throw new HttpsError(
      "permission-denied",
      "此帳號不符合官方信件的註冊時間條件。",
    );
  }

  if (!isSpecifiedOfficialMailRecipient(mail, identity)) {
    throw new HttpsError(
      "permission-denied",
      "此帳號不在官方信件的指定收件名單中。",
    );
  }

  return sendAt;
}

async function officialMailAuthIdentity(
  uid: string,
): Promise<OfficialMailAuthIdentity> {
  const userRecord = await admin.auth().getUser(uid);
  const createdAtMs = Date.parse(userRecord.metadata.creationTime);
  if (!Number.isFinite(createdAtMs)) {
    throw new HttpsError("internal", "無法取得帳號建立時間。");
  }
  return {
    uid,
    email: userRecord.email?.trim().toLowerCase() ?? null,
    createdAtMs,
  };
}

/**
 * 官方信件排程改用 Cloud Tasks。
 *
 * 核心原則：
 * 1. Firestore 中可以提前建立官方信。
 * 2. createAt 是「真正寄出」的時間。
 * 3. Firestore trigger 只在官方信的排程相關欄位真的變動時建立／取消 Task。
 * 4. readBy / claimedBy / deletedBy 更新不會重新排 Task。
 * 5. Task 到點後直接用 payload 發 FCM，不需要再讀 Firestore。
 *
 * 因此不再有「每分鐘 scheduled function + 每分鐘 Firestore read」。
 */
type OfficialMailTaskPayload = {
  mailId: string;
  mailType: string;
  title: string;
  body: string;
  createAtMs: number;
  registeredBeforeMs: number;
  deliveryMode: "global" | "specified";
  recipientHashes: string[];
};

function officialMailTaskPayload(
  mail: OfficialMailElement,
): OfficialMailTaskPayload | null {
  const id = typeof mail.id === "string" ? mail.id : "";
  const createAt = mail.createAt;
  const registeredBefore = officialMailRegisteredBefore(mail);
  const deliveryMode = mail.deliveryMode === "specified"
    ? "specified"
    : "global";
  const recipientHashes = [...officialMailRecipientHashes(mail)].sort();

  // 新版排程只認 createAt，避免舊 createdAt 信件在部署後被重新排程。
  if (
    id.length === 0 ||
    !(createAt instanceof admin.firestore.Timestamp) ||
    registeredBefore === null ||
    (deliveryMode === "specified" && recipientHashes.length === 0) ||
    mail.sendNotification === false
  ) {
    return null;
  }

  return {
    mailId: id,
    mailType: typeof mail.type === "string" ? mail.type : "system",
    title:
      typeof mail.title === "string" && mail.title.length > 0
        ? mail.title
        : "收到官方信件",
    body:
      typeof mail.notificationBody === "string" &&
      mail.notificationBody.length > 0
        ? mail.notificationBody
        : "SHELTER 官方傳來了一則新訊號。",
    createAtMs: createAt.toMillis(),
    registeredBeforeMs: registeredBefore.toMillis(),
    deliveryMode,
    recipientHashes,
  };
}

function officialMailTaskFingerprint(
  payload: OfficialMailTaskPayload,
): string {
  return createHash("sha256")
    .update(JSON.stringify(payload))
    .digest("hex")
    .slice(0, 24);
}

function officialMailTaskId(payload: OfficialMailTaskPayload): string {
  // Cloud Tasks 的 task name 使用固定可重現 ID：
  // 相同內容的重複 Firestore event 不會建立第二個 task；
  // createAt / 標題 / 推播內容若真的改變，fingerprint 會改變。
  const safeMailId = payload.mailId
    .replace(/[^A-Za-z0-9_-]/g, "_")
    .slice(0, 80);

  return `official-mail-${safeMailId}-${officialMailTaskFingerprint(payload)}`;
}

function sameOfficialMailTask(
  left: OfficialMailTaskPayload | null,
  right: OfficialMailTaskPayload | null,
): boolean {
  if (left === null || right === null) return left === right;
  return officialMailTaskFingerprint(left) ===
    officialMailTaskFingerprint(right);
}

function officialMailMap(
  rawList: unknown,
): Map<string, OfficialMailElement> {
  const result = new Map<string, OfficialMailElement>();
  if (!Array.isArray(rawList)) return result;

  for (const rawMail of rawList) {
    const mail = objectValue(rawMail);
    const id = typeof mail.id === "string" ? mail.id : "";
    if (id.length > 0) {
      result.set(id, mail);
    }
  }

  return result;
}

function taskErrorCode(error: unknown): string {
  if (error === null || typeof error !== "object") return "";
  const rawCode = (error as {code?: unknown}).code;
  return typeof rawCode === "string" ? rawCode : "";
}

async function deleteOfficialMailTask(
  queue: TaskQueue<OfficialMailTaskPayload>,
  payload: OfficialMailTaskPayload,
): Promise<void> {
  const taskId = officialMailTaskId(payload);

  try {
    await queue.delete(taskId);
    console.log(
      `[OfficialMail] 已取消舊 Cloud Task mailId=${payload.mailId}, taskId=${taskId}`,
    );
  } catch (error) {
    const code = taskErrorCode(error);

    // Task 已執行、已不存在或已被刪除都不需要視為失敗。
    if (
      code === "not-found" ||
      code === "functions/not-found" ||
      code === "5"
    ) {
      return;
    }

    console.warn(
      `[OfficialMail] 取消 Cloud Task 失敗 mailId=${payload.mailId}, ` +
      `taskId=${taskId}`,
      error,
    );
  }
}

async function enqueueOfficialMailTask(
  queue: TaskQueue<OfficialMailTaskPayload>,
  payload: OfficialMailTaskPayload,
): Promise<void> {
  const nowMs = Date.now();
  const maxScheduleMs = nowMs + 30 * 24 * 60 * 60 * 1000;

  /*
   * Cloud Tasks 的單一 task 最遠只能排到目前時間後 30 天。
   * 為了不引入任何輪詢 read，本版本直接拒絕超過 30 天的推播排程。
   * 信件本身仍會依 Flutter 的 createAt 在正確時間顯示；
   * 只是超過 30 天的推播需要在進入 30 天範圍後重新編輯一次該信件，
   * 讓 Firestore trigger 再建立 task。
   */
  if (payload.createAtMs > maxScheduleMs) {
    console.warn(
      `[OfficialMail] createAt 超過 Cloud Tasks 30 天排程上限，` +
      `暫不建立推播 task。mailId=${payload.mailId}, ` +
      `createAt=${new Date(payload.createAtMs).toISOString()}`,
    );
    return;
  }

  const taskId = officialMailTaskId(payload);
  const scheduleTime = new Date(Math.max(payload.createAtMs, nowMs));

  try {
    await queue.enqueue(
      payload,
      {
        id: taskId,
        scheduleTime,
        dispatchDeadlineSeconds: 300,
      },
    );

    console.log(
      `[OfficialMail] Cloud Task 已建立 mailId=${payload.mailId}, ` +
      `taskId=${taskId}, createAt=${scheduleTime.toISOString()}`,
    );
  } catch (error) {
    const code = taskErrorCode(error);

    // Firestore event 可能重送；相同 task 已存在時直接視為成功。
    if (
      code === "task-already-exists" ||
      code === "functions/task-already-exists" ||
      code === "6"
    ) {
      return;
    }

    console.error(
      `[OfficialMail] 建立 Cloud Task 失敗 mailId=${payload.mailId}, ` +
      `taskId=${taskId}`,
      error,
    );
    throw error;
  }
}

/**
 * 只要 official/official_mail 被建立或更新，就比較「排程相關欄位」。
 *
 * 玩家已讀／領取／刪除只會改 readBy / claimedBy / deletedBy，
 * payload fingerprint 不會變，因此這個 trigger 會立刻 return，
 * 不會建立 Cloud Task，也不會讀其他 Firestore document。
 */
export const scheduleOfficialMailNotification = onDocumentWritten(
  {
    document: "official/official_mail",
    retry: true,
  },
  async (event) => {
    const beforeMap = officialMailMap(event.data?.before.data()?.list);
    const afterMap = officialMailMap(event.data?.after.data()?.list);

    const queue = getFunctions().taskQueue<OfficialMailTaskPayload>(
      "deliverOfficialMailNotification",
    );

    const ids = new Set<string>([
      ...beforeMap.keys(),
      ...afterMap.keys(),
    ]);

    for (const mailId of ids) {
      const beforeMail = beforeMap.get(mailId);
      const afterMail = afterMap.get(mailId);

      const beforePayload = beforeMail
        ? officialMailTaskPayload(beforeMail)
        : null;
      const afterPayload = afterMail
        ? officialMailTaskPayload(afterMail)
        : null;

      // readBy / claimedBy / deletedBy 等狀態改變會走到這裡直接跳過。
      if (sameOfficialMailTask(beforePayload, afterPayload)) {
        continue;
      }

      // 取消舊的未執行 task。
      if (beforePayload !== null) {
        await deleteOfficialMailTask(queue, beforePayload);
      }

      if (afterPayload === null) {
        continue;
      }

      /*
       * 如果這是一封已經寄送時間過去很久的既有信，只因為玩家狀態改動，
       * fingerprint 本來就相同，不會走到這裡。
       *
       * 真正的新信、createAt 改動、或 sendNotification false -> true
       * 才會建立新的 task。
       */
      await enqueueOfficialMailTask(queue, afterPayload);
    }
  },
);

function chunkValues<T>(values: T[], size: number): T[][] {
  const result: T[][] = [];
  for (let index = 0; index < values.length; index += size) {
    result.push(values.slice(index, index + size));
  }
  return result;
}

type SystemNotificationTaskPayload = {
  uid: string;
  notificationType: string;
  title: string;
  body: string;
  scheduledAtMs: number;
};

function requireSystemNotificationText(
  value: unknown,
  fieldName: string,
  maximumLength: number,
): string {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", `${fieldName} 格式不合法。`);
  }
  const normalized = value.trim();
  if (normalized.length === 0 || normalized.length > maximumLength) {
    throw new HttpsError(
      "invalid-argument",
      `${fieldName} 長度必須是 1 到 ${maximumLength} 字。`,
    );
  }
  return normalized;
}

function systemNotificationTaskId(
  payload: SystemNotificationTaskPayload,
): string {
  const fingerprint = createHash("sha256")
    .update(JSON.stringify(payload))
    .digest("hex")
    .slice(0, 40);
  return `system-notification-${fingerprint}`;
}

/**
 * 通用的單一使用者系統通知排程入口。
 *
 * 通知類型、文字與排程時間都由呼叫端提供；收件者固定取登入身分，
 * 不接受 client 傳入 uid，也不建立任何 mailbox 文件。
 */
export const scheduleSystemNotification = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");

  const notificationType = requireSystemNotificationText(
    request.data?.notificationType,
    "notificationType",
    80,
  );
  if (!/^[A-Za-z0-9_-]+$/.test(notificationType)) {
    throw new HttpsError("invalid-argument", "notificationType 格式不合法。");
  }
  const title = requireSystemNotificationText(request.data?.title, "title", 80);
  const body = requireSystemNotificationText(request.data?.body, "body", 240);
  const scheduledAtMs = request.data?.scheduledAtMs;
  const nowMs = Date.now();
  const maxScheduleMs = nowMs + 30 * 24 * 60 * 60 * 1000;
  if (
    typeof scheduledAtMs !== "number" ||
    !Number.isSafeInteger(scheduledAtMs) ||
    scheduledAtMs < nowMs - 5 * 60 * 1000 ||
    scheduledAtMs > maxScheduleMs
  ) {
    throw new HttpsError(
      "invalid-argument",
      "scheduledAtMs 必須是目前時間至 30 天內的時間。",
    );
  }

  const payload: SystemNotificationTaskPayload = {
    uid,
    notificationType,
    title,
    body,
    scheduledAtMs,
  };
  const taskId = systemNotificationTaskId(payload);
  const queue = getFunctions().taskQueue<SystemNotificationTaskPayload>(
    "deliverSystemNotification",
  );

  try {
    await queue.enqueue(payload, {
      id: taskId,
      scheduleTime: new Date(Math.max(scheduledAtMs, nowMs)),
      dispatchDeadlineSeconds: 60,
    });
  } catch (error) {
    const code = taskErrorCode(error);
    if (
      code === "task-already-exists" ||
      code === "functions/task-already-exists" ||
      code === "6"
    ) {
      return {scheduled: true, scheduledAtMs};
    }
    console.error(`[SystemNotification] 建立 Cloud Task 失敗 taskId=${taskId}`, error);
    throw new HttpsError("internal", "無法建立系統通知排程。");
  }

  console.log(
    `[SystemNotification] Cloud Task 已建立 taskId=${taskId}, ` +
    `scheduledAt=${new Date(scheduledAtMs).toISOString()}`,
  );
  return {scheduled: true, scheduledAtMs};
});

/** 到達排程時間後，直接推播至該使用者目前登記的裝置。 */
export const deliverSystemNotification = onTaskDispatched(
  {
    timeoutSeconds: 60,
    retryConfig: {
      maxAttempts: 5,
      minBackoffSeconds: 30,
    },
    rateLimits: {
      maxConcurrentDispatches: 20,
    },
  },
  async (request) => {
    const raw = objectValue(request.data);
    const uid = typeof raw.uid === "string" ? raw.uid : "";
    const notificationType =
      typeof raw.notificationType === "string" ? raw.notificationType : "";
    const title = typeof raw.title === "string" ? raw.title : "";
    const body = typeof raw.body === "string" ? raw.body : "";
    const scheduledAtMs = raw.scheduledAtMs;

    if (
      uid.length === 0 ||
      uid.length > 128 ||
      !/^[A-Za-z0-9_-]{1,80}$/.test(notificationType) ||
      title.length === 0 ||
      title.length > 80 ||
      body.length === 0 ||
      body.length > 240 ||
      typeof scheduledAtMs !== "number" ||
      !Number.isSafeInteger(scheduledAtMs)
    ) {
      console.error("[SystemNotification] Cloud Task payload 不合法");
      return;
    }

    const earlyByMs = scheduledAtMs - Date.now();
    if (earlyByMs > 5000) {
      throw new Error(`Cloud Task 被過早派送：earlyByMs=${earlyByMs}`);
    }

    const userDoc = await db.collection("users").doc(uid).get();
    if (!userDoc.exists) return;
    const userData = userDoc.data() ?? {};
    const tokens = notificationTokens(userData);
    if (tokens.length === 0) return;

    const response = await admin.messaging().sendEachForMulticast({
      notification: {title, body},
      data: {
        kind: "system",
        notificationType,
      },
      android: {
        priority: "high",
        notification: {
          channelId: systemNotificationChannelId,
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
      `[SystemNotification] ${notificationType}: ` +
      `${response.successCount} 成功，${response.failureCount} 失敗`,
    );
  },
);

async function specifiedOfficialMailUsers(
  mailId: string,
): Promise<admin.auth.UserRecord[]> {
  const targetSnap = await db.collection("official")
    .doc("official_mail")
    .collection("targets")
    .doc(mailId)
    .get();
  if (!targetSnap.exists) {
    throw new Error(`指定發送名單不存在：mailId=${mailId}`);
  }

  const recipients = [...new Set(stringArray(targetSnap.data()?.recipients)
    .map((value) => value.trim())
    .filter((value) => value.length > 0))];
  if (recipients.length === 0 || recipients.length > 500) {
    throw new Error(`指定發送名單數量不合法：mailId=${mailId}`);
  }

  const identifiers = recipients.map((value) =>
    value.includes("@") ? {email: value.toLowerCase()} : {uid: value}
  );
  const users: admin.auth.UserRecord[] = [];
  for (const batch of chunkValues(identifiers, 100)) {
    const result = await admin.auth().getUsers(batch);
    users.push(...result.users);
  }
  return users;
}

async function allOfficialMailUsers(): Promise<admin.auth.UserRecord[]> {
  const users: admin.auth.UserRecord[] = [];
  let pageToken: string | undefined;
  do {
    const page = await admin.auth().listUsers(1000, pageToken);
    users.push(...page.users);
    pageToken = page.pageToken;
  } while (pageToken);
  return users;
}

function authUserCreatedAtMs(user: admin.auth.UserRecord): number | null {
  const createdAtMs = Date.parse(user.metadata.creationTime);
  return Number.isFinite(createdAtMs) ? createdAtMs : null;
}

function authUserMatchesHashes(
  user: admin.auth.UserRecord,
  hashes: Set<string>,
): boolean {
  if (hashes.has(officialMailIdentityHash("uid", user.uid))) return true;
  return typeof user.email === "string" &&
    hashes.has(officialMailIdentityHash("email", user.email));
}

async function sendOfficialMailDirectly(
  payload: OfficialMailTaskPayload,
): Promise<number> {
  const authUsers = payload.deliveryMode === "specified"
    ? await specifiedOfficialMailUsers(payload.mailId)
    : await allOfficialMailUsers();
  const hashes = new Set(payload.recipientHashes);
  const latestEligibleCreationMs = Math.min(
    payload.createAtMs,
    payload.registeredBeforeMs,
  );
  const eligibleUsers = authUsers.filter((user) => {
    const createdAtMs = authUserCreatedAtMs(user);
    if (createdAtMs === null || createdAtMs > latestEligibleCreationMs) {
      return false;
    }
    return payload.deliveryMode !== "specified" ||
      authUserMatchesHashes(user, hashes);
  });

  const userSnapshots: admin.firestore.DocumentSnapshot[] = [];
  for (const batch of chunkValues(eligibleUsers, 100)) {
    const snapshots = await db.getAll(
      ...batch.map((user) => db.collection("users").doc(user.uid)),
    );
    userSnapshots.push(...snapshots);
  }

  const tokenOwners = new Map<
    string,
    {uid: string; data: Record<string, unknown>}
  >();
  for (const snapshot of userSnapshots) {
    if (!snapshot.exists) continue;
    const data = snapshot.data() ?? {};
    if (!wantsMailNotification(data)) continue;
    for (const token of notificationTokens(data)) {
      tokenOwners.set(token, {uid: snapshot.id, data});
    }
  }

  const tokens = [...tokenOwners.keys()];
  const invalidByUid = new Map<string, Set<string>>();
  let successCount = 0;
  for (const batch of chunkValues(tokens, 500)) {
    const response = await admin.messaging().sendEachForMulticast({
      notification: {title: payload.title, body: payload.body},
      data: {
        kind: "mail",
        mailId: payload.mailId,
        mailType: payload.mailType,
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
      tokens: batch,
    });
    successCount += response.successCount;

    response.responses.forEach((result, index) => {
      if (
        result.error?.code !== "messaging/registration-token-not-registered" &&
        result.error?.code !== "messaging/invalid-registration-token"
      ) {
        return;
      }
      const token = batch[index];
      const owner = tokenOwners.get(token);
      if (!owner) return;
      const invalid = invalidByUid.get(owner.uid) ?? new Set<string>();
      invalid.add(token);
      invalidByUid.set(owner.uid, invalid);
    });
  }

  await Promise.all([...invalidByUid.entries()].map(async ([uid, invalid]) => {
    const invalidTokens = [...invalid];
    const ownerData = tokenOwners.get(invalidTokens[0])?.data ?? {};
    const update: Record<string, admin.firestore.FieldValue> = {
      fcmTokens: admin.firestore.FieldValue.arrayRemove(...invalidTokens),
    };
    if (
      typeof ownerData.fcmToken === "string" &&
      invalid.has(ownerData.fcmToken)
    ) {
      update.fcmToken = admin.firestore.FieldValue.delete();
    }
    await db.collection("users").doc(uid).update(update);
  }));

  return successCount;
}

/**
 * Cloud Tasks 到 createAt 時只執行這個 function。
 *
 * 所有官方信都精準篩選 Firebase Auth 建立時間與
 * users/{uid}.settings.mailNotification；指定信再加上 UID／email 名單。
 *
 * 成功 return 後 Cloud Tasks 會移除 task。
 * FCM send 失敗則丟出例外，由 Cloud Tasks 依 retryConfig 自動重試。
 */
export const deliverOfficialMailNotification = onTaskDispatched(
  {
    timeoutSeconds: 300,
    retryConfig: {
      maxAttempts: 5,
      minBackoffSeconds: 30,
    },
    rateLimits: {
      maxConcurrentDispatches: 5,
    },
  },
  async (request) => {
    const payload = request.data as Partial<OfficialMailTaskPayload>;

    const mailId =
      typeof payload.mailId === "string" ? payload.mailId : "";
    const title =
      typeof payload.title === "string" && payload.title.length > 0
        ? payload.title
        : "收到官方信件";
    const body =
      typeof payload.body === "string" && payload.body.length > 0
        ? payload.body
        : "SHELTER 官方傳來了一則新訊號。";
    const mailType =
      typeof payload.mailType === "string" ? payload.mailType : "system";
    const createAtMs =
      typeof payload.createAtMs === "number" &&
      Number.isFinite(payload.createAtMs)
        ? payload.createAtMs
        : 0;
    const registeredBeforeMs =
      typeof payload.registeredBeforeMs === "number" &&
      Number.isFinite(payload.registeredBeforeMs)
        ? payload.registeredBeforeMs
        : 0;
    const deliveryMode = payload.deliveryMode === "specified"
      ? "specified"
      : "global";
    const recipientHashes = stringArray(payload.recipientHashes)
      .filter((value) => /^[a-f0-9]{64}$/.test(value));

    if (
      mailId.length === 0 ||
      !/^[A-Za-z0-9_-]{1,100}$/.test(mailId) ||
      createAtMs <= 0 ||
      registeredBeforeMs <= 0 ||
      (deliveryMode === "specified" && recipientHashes.length === 0)
    ) {
      // 無效 payload 不重試。
      console.error("[OfficialMail] Cloud Task payload 不合法", request.data);
      return;
    }

    // 理論上 Cloud Tasks 不會提早派送；這只是額外保護。
    const earlyByMs = createAtMs - Date.now();
    if (earlyByMs > 5000) {
      throw new Error(
        `Cloud Task 被過早派送：mailId=${mailId}, earlyByMs=${earlyByMs}`,
      );
    }

    const normalizedPayload: OfficialMailTaskPayload = {
      mailId,
      mailType,
      title,
      body,
      createAtMs,
      registeredBeforeMs,
      deliveryMode,
      recipientHashes,
    };
    const successCount = await sendOfficialMailDirectly(normalizedPayload);

    console.log(
      `[OfficialMail] Cloud Task 推播完成 mailId=${mailId}, ` +
      `createAt=${new Date(createAtMs).toISOString()}, ` +
      `mode=精準發送 ${successCount} 個裝置`,
    );
  },
);

/** 官方信件已讀狀態直接紀錄在該 mail element 的 readBy。 */
export const markOfficialMailRead = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");

  const mailId = requireOfficialMailId(request.data?.mailId);
  const identity = await officialMailAuthIdentity(uid);
  const officialRef = db.collection("official").doc("official_mail");

  await db.runTransaction(async (transaction) => {
    const officialSnap = await transaction.get(officialRef);
    if (!officialSnap.exists) {
      throw new HttpsError("not-found", "官方信件設定不存在。");
    }

    const rawList = officialSnap.data()?.list;
    if (!Array.isArray(rawList)) {
      throw new HttpsError("not-found", "官方信件不存在。");
    }

    const index = rawList.findIndex(
      (rawMail) => objectValue(rawMail).id === mailId,
    );
    if (index < 0) {
      throw new HttpsError("not-found", "官方信件不存在或已下架。");
    }

    const now = admin.firestore.Timestamp.now();
    const mail = objectValue(rawList[index]);
    requireAvailableOfficialMail(mail, identity, now);

    if (stringArray(mail.deletedBy).includes(uid)) {
      throw new HttpsError("failed-precondition", "此信件已刪除。");
    }

    if (stringArray(mail.readBy).includes(uid)) return;

    const nextList = [...rawList];
    nextList[index] = {
      ...mail,
      readBy: addUniqueUid(mail.readBy, uid),
    };
    transaction.update(officialRef, {list: nextList});
  });

  return {read: true};
});

// 官方獎勵只能由後端 transaction 領取。
// 是否領過直接看該官方信 element 的 claimedBy，不再寫 users.claimedOfficialMails
// 或 users/{uid}/official_mail_claims receipt。
export const claimOfficialMailReward = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");

  const mailId = requireOfficialMailId(request.data?.mailId);
  const identity = await officialMailAuthIdentity(uid);
  const officialRef = db.collection("official").doc("official_mail");
  const userRef = db.collection("users").doc(uid);

  return db.runTransaction(async (transaction) => {
    const [officialSnap, userSnap] = await Promise.all([
      transaction.get(officialRef),
      transaction.get(userRef),
    ]);

    if (!officialSnap.exists) {
      throw new HttpsError("not-found", "官方信件設定不存在。");
    }
    if (!userSnap.exists) {
      throw new HttpsError("not-found", "找不到使用者資料。");
    }

    const rawList = officialSnap.data()?.list;
    if (!Array.isArray(rawList)) {
      throw new HttpsError("not-found", "官方信件不存在。");
    }

    const index = rawList.findIndex(
      (rawMail) => objectValue(rawMail).id === mailId,
    );
    if (index < 0) {
      throw new HttpsError("not-found", "官方信件不存在或已下架。");
    }

    const now = admin.firestore.Timestamp.now();
    const targetMail = objectValue(rawList[index]);
    requireAvailableOfficialMail(targetMail, identity, now);

    if (stringArray(targetMail.deletedBy).includes(uid)) {
      throw new HttpsError("failed-precondition", "此信件已刪除。");
    }
    if (targetMail.type !== "reward") {
      throw new HttpsError("failed-precondition", "這封信沒有可領取附件。");
    }
    if (stringArray(targetMail.claimedBy).includes(uid)) {
      throw new HttpsError("already-exists", "此官方信件附件已經領取。");
    }

    const reward = parseOfficialMailReward(targetMail.reward);
    if (
      reward.coin === 0 &&
      reward.oldWorldGold === 0 &&
      Object.keys(reward.inventory).length === 0 &&
      reward.title === null &&
      reward.badge === null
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
    const currentTitles = stringArray(userData.titles);
    const currentBadges = stringArray(userData.badges);
    const nextTitles = reward.title !== null &&
      !currentTitles.some((value) =>
        value.replace(/^\[selected\]/, "") === reward.title
      )
      ? [...currentTitles, reward.title]
      : currentTitles;
    const nextBadges = reward.badge !== null &&
      !currentBadges.some((value) =>
        value.replace(/^\[selected\]/, "") === reward.badge
      )
      ? [...currentBadges, reward.badge]
      : currentBadges;

    const userUpdates: Record<string, unknown> = {
      coin: nextCoin,
      old_world_gold: nextOldWorldGold,
    };
    if (reward.title !== null) userUpdates.titles = nextTitles;
    if (reward.badge !== null) userUpdates.badges = nextBadges;
    transaction.update(userRef, userUpdates);
    const rewardItemIds = Object.keys(reward.inventory);
    if (rewardItemIds.length > 0) {
      const [firstItemId, ...remainingItemIds] = rewardItemIds;
      const remainingFieldsAndValues = remainingItemIds.flatMap((itemId) => [
        new admin.firestore.FieldPath("inventory", itemId),
        updatedInventory[itemId],
      ]);
      transaction.update(
        userRef,
        new admin.firestore.FieldPath("inventory", firstItemId),
        updatedInventory[firstItemId],
        ...remainingFieldsAndValues,
      );
    }

    const nextList = [...rawList];
    nextList[index] = {
      ...targetMail,
      claimedBy: addUniqueUid(targetMail.claimedBy, uid),
      readBy: addUniqueUid(targetMail.readBy, uid),
    };
    transaction.update(officialRef, {list: nextList});

    return {
      rewards: {
        coin: reward.coin,
        old_world_gold: reward.oldWorldGold,
        inventory: reward.inventory,
        title: reward.title,
        badge: reward.badge,
      },
      balances: {
        coin: nextCoin,
        old_world_gold: nextOldWorldGold,
      },
    };
  });
});

// 官方信件刪除狀態也放在 mail element 的 deletedBy。
// reward 信件必須先出現在 claimedBy 才能刪除。
export const deleteOfficialMail = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");

  const mailId = requireOfficialMailId(request.data?.mailId);
  const identity = await officialMailAuthIdentity(uid);
  const officialRef = db.collection("official").doc("official_mail");

  await db.runTransaction(async (transaction) => {
    const officialSnap = await transaction.get(officialRef);
    if (!officialSnap.exists) {
      throw new HttpsError("not-found", "官方信件設定不存在。");
    }

    const rawList = officialSnap.data()?.list;
    if (!Array.isArray(rawList)) {
      throw new HttpsError("not-found", "官方信件不存在。");
    }

    const index = rawList.findIndex(
      (rawMail) => objectValue(rawMail).id === mailId,
    );
    if (index < 0) {
      throw new HttpsError("not-found", "官方信件不存在或已下架。");
    }

    const now = admin.firestore.Timestamp.now();
    const targetMail = objectValue(rawList[index]);
    requireAvailableOfficialMail(targetMail, identity, now);

    const readBy = stringArray(targetMail.readBy);
    const claimedBy = stringArray(targetMail.claimedBy);
    const deletedBy = stringArray(targetMail.deletedBy);

    if (deletedBy.includes(uid)) return;
    if (!readBy.includes(uid)) {
      throw new HttpsError("failed-precondition", "請先閱讀信件再進行刪除。");
    }
    if (targetMail.type === "reward" && !claimedBy.includes(uid)) {
      throw new HttpsError("failed-precondition", "請先領取官方信件附件。");
    }

    const nextList = [...rawList];
    nextList[index] = {
      ...targetMail,
      deletedBy: addUniqueUid(targetMail.deletedBy, uid),
      readBy: addUniqueUid(targetMail.readBy, uid),
    };
    transaction.update(officialRef, {list: nextList});
  });

  return {deleted: true};
});


// ============================================================================
// 功能五：萬國交易所
// ============================================================================
type MarketSettlement = {
  unsoldItems: Record<string, number>;
  totalSoldAmount: number;
  rawCoins: number;
  finalCoins: number;
};

function nonNegativeMarketCount(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value)
    ? Math.max(0, Math.floor(value))
    : 0;
}

function calculateMarketSettlement(
  stall: Record<string, unknown>,
): MarketSettlement {
  const unsoldItems: Record<string, number> = {};
  let totalSoldAmount = 0;

  for (const [itemId, rawItemData] of Object.entries(
    objectValue(stall.items),
  )) {
    const itemData = objectValue(rawItemData);
    const stock = nonNegativeMarketCount(itemData.stock);
    const soldAmount = nonNegativeMarketCount(itemData.soldAmount);

    totalSoldAmount += soldAmount;
    if (stock > 0) unsoldItems[itemId] = stock;
  }

  const rawCoins = nonNegativeMarketCount(stall.earnedCoins);
  return {
    unsoldItems,
    totalSoldAmount,
    rawCoins,
    finalCoins: Math.floor(rawCoins * 0.9),
  };
}

function marketSettlementMailData(
  stallId: string,
  settlement: MarketSettlement,
  cancelled: boolean,
): Record<string, unknown> {
  const opening = cancelled
    ? "您的攤位已提前取消擺攤。"
    : "您的攤位營業時間已結束。";

  return {
    type: "marketReward",
    stationId: "",
    stationNameZh: "萬國交易所",
    stationNameEn: "Marketplace",
    senderId: "system_market",
    senderName: "萬國交易所管理處",
    title: `攤位 #${stallId} 結算通知`,
    content:
      `${opening}\n` +
      `本次共售出 ${settlement.totalSoldAmount} 件商品。\n` +
      `總銷售額：${settlement.rawCoins} 站緣幣\n` +
      `扣除 10% 手續費後，實際獲得：${settlement.finalCoins} 站緣幣。`,
    attachedCoin: settlement.finalCoins,
    unsoldItems: settlement.unsoldItems,
    isRead: false,
    isClaimed: false,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    envelopeType: "basic",
    sourceStallId: stallId,
  };
}

function marketSettlementMailId(
  stallId: string,
  stall: Record<string, unknown>,
): string {
  const rawSettlementId = stall.settlementId;
  const settlementId =
    typeof rawSettlementId === "string" &&
    /^[A-Za-z0-9_-]{1,128}$/.test(rawSettlementId)
      ? rawSettlementId
      : `legacy_${stallId}`;
  return `market_settlement_${stallId}_${settlementId}`;
}

export const cancelMarketStall = onCall(async (request) => {
  const uid = requireCafeAuthUid(request.auth);
  const stallId = requireShortId(request.data?.stallId, "stallId");
  const stallRef = db.collection("marketplace").doc(stallId);

  const result = await db.runTransaction(async (transaction) => {
    const stallSnapshot = await transaction.get(stallRef);
    if (!stallSnapshot.exists || stallSnapshot.data() == null) {
      throw new HttpsError("not-found", "找不到此攤位。");
    }

    const stall = stallSnapshot.data()!;
    if (stall.sellerId !== uid) {
      throw new HttpsError("permission-denied", "只有攤主可以取消擺攤。");
    }
    if (stall.status !== "selling") {
      throw new HttpsError("failed-precondition", "此攤位目前不是營業中。");
    }

    const settlement = calculateMarketSettlement(stall);
    const mailboxRef = db
      .collection("users")
      .doc(uid)
      .collection("mailbox")
      .doc(marketSettlementMailId(stallId, stall));
    transaction.set(
      mailboxRef,
      marketSettlementMailData(stallId, settlement, true),
    );
    transaction.update(stallRef, {
      status: "empty",
      sellerId: null,
      sellerName: null,
      items: admin.firestore.FieldValue.delete(),
      earnedCoins: 0,
      settlementId: admin.firestore.FieldValue.delete(),
      expiresAt: null,
      prepLockedUntil: null,
    });

    return {
      attachedCoin: settlement.finalCoins,
      returnedItemCount: Object.values(settlement.unsoldItems)
        .reduce((sum, amount) => sum + amount, 0),
    };
  });

  console.log("[Marketplace] 手動取消結算完成", {
    stallId,
    sellerId: uid,
    returnedItemCount: result.returnedItemCount,
    attachedCoin: result.attachedCoin,
  });
  return result;
});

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

        const settlement = calculateMarketSettlement(stall);

        if (stall.sellerId) {
          // 使用本次上架的結算批次 ID，避免重用攤位時覆蓋舊結算信
          const mailboxRef = db
            .collection("users")
            .doc(stall.sellerId)
            .collection("mailbox")
            .doc(marketSettlementMailId(doc.id, stall));

          batch.set(
            mailboxRef,
            marketSettlementMailData(doc.id, settlement, false),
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
          settlementId: admin.firestore.FieldValue.delete(),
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
