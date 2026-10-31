import {randomInt, randomUUID} from "node:crypto";
import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {achievementRewards} from "./generated/achievement_rewards";
import {
  RVPlantSpecies,
  validateRVComponents,
  rvDecorationDelta,
  rvRecordDelta,
} from "./rv_schema";
import {createHash} from "node:crypto";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

type Data = Record<string, unknown>;
type Inventory = Record<string, unknown>;

const changedInventoryKeys = new WeakMap<Inventory, Set<string>>();

type OfficialMarketCurrency = "coin" | "old_world_gold";
type OfficialMarketItem = {
  itemId: string;
  price: number;
  currency: OfficialMarketCurrency;
};

const officialMarketRemoteConfigKey = "official_market";
const officialMarketCacheMs = 15 * 60 * 1000;
let officialMarketCache: {
  expiresAt: number;
  items: Map<string, OfficialMarketItem>;
} | null = null;
let officialMarketRequest: Promise<Map<string, OfficialMarketItem>> | null =
  null;

type HalloweenShopItem = {
  itemId: string;
  price: number;
  purchaseOnce: boolean;
};
type HalloweenRuntimeConfig = {
  startAt: Date;
  endAt: Date;
  graceEndAt: Date;
  dailyCandy: number;
  badgeCandyRequired: number;
  fireEnergyStep: number;
  shopItems: Map<string, HalloweenShopItem>;
};

const halloweenEventId = "2026_halloween";
const halloweenRedCandyId = "[material]red_candy";
const halloweenWispId = "[material]halloween_wisp";
const halloweenBadgeId = "2026_halloween";
const halloweenConfigCacheMs = 15 * 60 * 1000;
let halloweenConfigCache: {
  expiresAt: number;
  config: HalloweenRuntimeConfig;
} | null = null;
let halloweenConfigRequest: Promise<HalloweenRuntimeConfig> | null = null;

type CampusExplorationCampus = {
  id: string;
  parentId: string;
  rewardItemId: string;
  stationJsonPath: string;
};
type CampusExplorationRuntimeConfig = {
  startAt: Date;
  endAt: Date;
  graceEndAt: Date;
  requiredProgressPercent: number;
  campuses: Map<string, CampusExplorationCampus>;
};

const campusExplorationEventId = "campus_exploration";
const campusExplorationConfigCacheMs = 15 * 60 * 1000;
const campusExplorationAllowedRewards: Record<string, string> = {
  NTU: "[decoration]ntu_fu_bell",
  NCKU: "[decoration]ncku_rongyuan",
};
let campusExplorationConfigCache: {
  expiresAt: number;
  config: CampusExplorationRuntimeConfig;
} | null = null;
let campusExplorationConfigRequest:
  Promise<CampusExplorationRuntimeConfig> | null = null;
const campusStationIdsCache = new Map<string, {
  expiresAt: number;
  stationIds: Set<string>;
}>();
const campusStationIdsRequests = new Map<string, Promise<Set<string>>>();

type FirstBrewRuntimeConfig = {
  eventId: string;
  startAt: Date;
  endAt: Date;
  graceEndAt: Date;
  claimWindowHours: number;
};
const firstBrewConfigCacheMs = 15 * 60 * 1000;
const firstBrewConfigCache = new Map<string, {
  expiresAt: number;
  config: FirstBrewRuntimeConfig;
}>();

const protectedInventoryItemPattern =
  /^\[(material|item|decoration|avatar_memory|collectable)\][A-Za-z0-9_-]{1,180}$/;

function requireAuthUid(auth: {uid: string} | undefined): string {
  if (!auth?.uid) throw new HttpsError("unauthenticated", "請先登入。");
  return auth.uid;
}

function asObject(value: unknown): Data {
  return value !== null && typeof value === "object" && !Array.isArray(value) ?
    {...value as Data} :
    {};
}

function asInventory(value: unknown): Inventory {
  const changedKeys = new Set<string>();
  const inventory = new Proxy(asObject(value), {
    set(target, property, nextValue): boolean {
      if (typeof property === "string") changedKeys.add(property);
      return Reflect.set(target, property, nextValue);
    },
    deleteProperty(target, property): boolean {
      if (typeof property === "string") changedKeys.add(property);
      return Reflect.deleteProperty(target, property);
    },
  });
  changedInventoryKeys.set(inventory, changedKeys);
  return inventory;
}

function safeInt(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ?
    Math.floor(value) :
    0;
}

function requireInt(
  value: unknown,
  field: string,
  minimum: number,
  maximum: number,
): number {
  const parsed = safeInt(value);
  if (
    typeof value !== "number" ||
    !Number.isSafeInteger(value) ||
    parsed < minimum ||
    parsed > maximum
  ) {
    throw new HttpsError(
      "invalid-argument",
      `${field} 必須介於 ${minimum} 到 ${maximum}。`,
    );
  }
  return parsed;
}

function requireString(
  value: unknown,
  field: string,
  maximumLength: number,
): string {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", `${field} 格式不合法。`);
  }
  const normalized = value.trim();
  if (normalized.length === 0 || normalized.length > maximumLength) {
    throw new HttpsError("invalid-argument", `${field} 格式不合法。`);
  }
  return normalized;
}

function requireId(value: unknown, field: string, maximumLength = 160): string {
  const id = requireString(value, field, maximumLength);
  if (!/^[A-Za-z0-9_-]+$/.test(id)) {
    throw new HttpsError("invalid-argument", `${field} 格式不合法。`);
  }
  return id;
}

function requireInventoryId(value: unknown, field = "itemId"): string {
  const itemId = requireString(value, field, 200);
  if (!protectedInventoryItemPattern.test(itemId)) {
    throw new HttpsError("invalid-argument", `${field} 格式不合法。`);
  }
  return itemId;
}

function parseOfficialMarket(raw: string): Map<string, OfficialMarketItem> {
  const decoded: unknown = JSON.parse(raw);
  const root = asObject(decoded);
  if (!Array.isArray(root.items) || root.items.length === 0) {
    throw new Error("official_market items is empty");
  }

  const items = new Map<string, OfficialMarketItem>();
  for (const rawItem of root.items) {
    const item = asObject(rawItem);
    const itemId = requireInventoryId(item.itemId);
    const price = requireInt(item.price, "price", 1, 100000000);
    const currency = item.currency;
    if (currency !== "coin" && currency !== "old_world_gold") {
      throw new Error("official_market currency is invalid");
    }
    if (items.has(itemId)) {
      throw new Error("official_market item id is duplicated");
    }
    items.set(itemId, {itemId, price, currency});
  }
  return items;
}

function remoteConfigDefaultString(value: unknown): string | null {
  const parameter = asObject(value);
  const defaultValue = asObject(parameter.defaultValue);
  const raw = defaultValue.value;
  return typeof raw === "string" && raw.trim() !== "" ? raw : null;
}

async function loadOfficialMarket(): Promise<Map<string, OfficialMarketItem>> {
  const now = Date.now();
  if (officialMarketCache && officialMarketCache.expiresAt > now) {
    return officialMarketCache.items;
  }
  if (officialMarketRequest) return officialMarketRequest;

  const request = (async () => {
    const template = await admin.remoteConfig().getTemplate();
    const parameter =
      template.parameterGroups?.init_data?.parameters[
        officialMarketRemoteConfigKey
      ] ??
      template.parameters[officialMarketRemoteConfigKey] ??
      Object.values(template.parameterGroups ?? {})
        .map((group) => group.parameters[officialMarketRemoteConfigKey])
        .find((value) => value !== undefined);
    const raw = remoteConfigDefaultString(parameter);
    if (!raw) throw new Error("Remote Config official_market is empty");
    const items = parseOfficialMarket(raw);
    officialMarketCache = {
      expiresAt: Date.now() + officialMarketCacheMs,
      items,
    };
    return items;
  })();
  officialMarketRequest = request;
  try {
    return await request;
  } finally {
    if (officialMarketRequest === request) officialMarketRequest = null;
  }
}

function parseHalloweenConfig(raw: string): HalloweenRuntimeConfig {
  const root = asObject(JSON.parse(raw));
  const events = Array.isArray(root.events) ? root.events : [];
  const event = events.map(asObject).find((item) => item.id === halloweenEventId);
  if (!event || event.type !== "halloween" || event.enabled !== true) {
    throw new HttpsError("failed-precondition", "萬聖狂歡目前未開放。");
  }
  const startAt = new Date(requireString(event.startAt, "startAt", 80));
  const endAt = new Date(requireString(event.endAt, "endAt", 80));
  const graceEndAt = new Date(requireString(
    event.graceEndAt ?? event.endAt,
    "graceEndAt",
    80,
  ));
  if (
    !Number.isFinite(startAt.getTime()) ||
    !Number.isFinite(endAt.getTime()) ||
    !Number.isFinite(graceEndAt.getTime()) ||
    graceEndAt < endAt
  ) {
    throw new Error("Halloween date config is invalid");
  }
  const config = asObject(event.config);
  const rawShopItems = Array.isArray(config.shopItems) ? config.shopItems : [];
  const shopItems = new Map<string, HalloweenShopItem>();
  for (const rawItem of rawShopItems) {
    const item = asObject(rawItem);
    const itemId = requireInventoryId(item.itemId);
    if (![
      "[item]guardian_summon_hecate",
      "[decoration]lighthouse_model",
      "[decoration]jack_o_lantern",
    ].includes(itemId)) {
      throw new Error("Halloween shop item is not allowed");
    }
    if (shopItems.has(itemId)) throw new Error("Halloween shop item duplicated");
    shopItems.set(itemId, {
      itemId,
      price: requireInt(item.price, "price", 1, 10000),
      purchaseOnce: item.purchaseOnce === true,
    });
  }
  return {
    startAt,
    endAt,
    graceEndAt,
    dailyCandy: requireInt(config.dailyCandy ?? 5, "dailyCandy", 1, 100),
    badgeCandyRequired: requireInt(
      config.badgeCandyRequired ?? 15,
      "badgeCandyRequired",
      1,
      100000,
    ),
    fireEnergyStep: requireInt(
      config.fireEnergyStep ?? 20,
      "fireEnergyStep",
      1,
      10000,
    ),
    shopItems,
  };
}

async function loadHalloweenConfig(): Promise<HalloweenRuntimeConfig> {
  const now = Date.now();
  if (halloweenConfigCache && halloweenConfigCache.expiresAt > now) {
    return halloweenConfigCache.config;
  }
  if (halloweenConfigRequest) return halloweenConfigRequest;
  const request = (async () => {
    const template = await admin.remoteConfig().getTemplate();
    const parameter = template.parameterGroups?.init_data?.parameters
      .limited_time_events ?? template.parameters.limited_time_events;
    const raw = remoteConfigDefaultString(parameter);
    if (!raw) throw new Error("Remote Config limited_time_events is empty");
    const config = parseHalloweenConfig(raw);
    halloweenConfigCache = {
      expiresAt: Date.now() + halloweenConfigCacheMs,
      config,
    };
    return config;
  })();
  halloweenConfigRequest = request;
  try {
    return await request;
  } finally {
    if (halloweenConfigRequest === request) halloweenConfigRequest = null;
  }
}

function parseCampusExplorationConfig(
  limitedTimeEventsRaw: string,
  allStationsRaw: string,
): CampusExplorationRuntimeConfig {
  const root = asObject(JSON.parse(limitedTimeEventsRaw));
  const events = Array.isArray(root.events) ? root.events : [];
  const event = events.map(asObject).find(
    (item) => item.id === campusExplorationEventId,
  );
  if (
    !event ||
    event.type !== "campus_exploration" ||
    event.enabled !== true
  ) {
    throw new HttpsError("failed-precondition", "校園巡禮目前未開放。");
  }

  const startAt = new Date(requireString(event.startAt, "startAt", 80));
  const endAt = new Date(requireString(event.endAt, "endAt", 80));
  const graceEndAt = new Date(requireString(
    event.graceEndAt ?? event.endAt,
    "graceEndAt",
    80,
  ));
  if (
    !Number.isFinite(startAt.getTime()) ||
    !Number.isFinite(endAt.getTime()) ||
    !Number.isFinite(graceEndAt.getTime()) ||
    graceEndAt < endAt
  ) {
    throw new Error("Campus Exploration date config is invalid");
  }

  const stationRegions = JSON.parse(allStationsRaw) as unknown;
  if (!Array.isArray(stationRegions)) {
    throw new Error("Remote Config all_stations is invalid");
  }
  const stationJsonPaths = new Map<string, string>();
  for (const rawRegion of stationRegions) {
    const region = asObject(rawRegion);
    const id = typeof region.id === "string" ? region.id.trim() : "";
    const jsonPath = typeof region.jsonPath === "string" ?
      region.jsonPath.trim() : "";
    if (id && jsonPath) stationJsonPaths.set(id, jsonPath);
  }

  const config = asObject(event.config);
  const rawCampuses = Array.isArray(config.campuses) ? config.campuses : [];
  const campuses = new Map<string, CampusExplorationCampus>();
  for (const rawCampus of rawCampuses) {
    const campus = asObject(rawCampus);
    const id = requireId(campus.id, "campus.id", 40);
    const parentId = requireId(campus.parentId, "campus.parentId", 40);
    const rewardItemId = requireInventoryId(
      campus.rewardItemId,
      "campus.rewardItemId",
    );
    if (
      campusExplorationAllowedRewards[id] !== rewardItemId ||
      parentId !== id
    ) {
      throw new Error("Campus Exploration reward config is invalid");
    }
    const stationJsonPath = stationJsonPaths.get(parentId);
    if (!stationJsonPath) {
      throw new Error(`Campus Exploration station region missing: ${parentId}`);
    }
    if (campuses.has(id)) {
      throw new Error(`Campus Exploration campus duplicated: ${id}`);
    }
    campuses.set(id, {id, parentId, rewardItemId, stationJsonPath});
  }
  if (campuses.size === 0) {
    throw new Error("Campus Exploration campuses is empty");
  }

  return {
    startAt,
    endAt,
    graceEndAt,
    requiredProgressPercent: requireInt(
      config.requiredProgressPercent ?? 80,
      "requiredProgressPercent",
      1,
      100,
    ),
    campuses,
  };
}

async function loadCampusExplorationConfig():
Promise<CampusExplorationRuntimeConfig> {
  const now = Date.now();
  if (
    campusExplorationConfigCache &&
    campusExplorationConfigCache.expiresAt > now
  ) {
    return campusExplorationConfigCache.config;
  }
  if (campusExplorationConfigRequest) return campusExplorationConfigRequest;

  const request = (async () => {
    const template = await admin.remoteConfig().getTemplate();
    const limitedTimeEventsParameter =
      template.parameterGroups?.init_data?.parameters.limited_time_events ??
      template.parameters.limited_time_events;
    const allStationsParameter =
      template.parameterGroups?.init_data?.parameters.all_stations ??
      template.parameters.all_stations;
    const limitedTimeEventsRaw = remoteConfigDefaultString(
      limitedTimeEventsParameter,
    );
    const allStationsRaw = remoteConfigDefaultString(allStationsParameter);
    if (!limitedTimeEventsRaw || !allStationsRaw) {
      throw new Error("Campus Exploration Remote Config is empty");
    }
    const parsed = parseCampusExplorationConfig(
      limitedTimeEventsRaw,
      allStationsRaw,
    );
    campusExplorationConfigCache = {
      expiresAt: Date.now() + campusExplorationConfigCacheMs,
      config: parsed,
    };
    return parsed;
  })();
  campusExplorationConfigRequest = request;
  try {
    return await request;
  } finally {
    if (campusExplorationConfigRequest === request) {
      campusExplorationConfigRequest = null;
    }
  }
}

function requireCampusExplorationActive(
  config: CampusExplorationRuntimeConfig,
  now: Date,
): void {
  if (now < config.startAt || now > config.endAt) {
    throw new HttpsError("failed-precondition", "校園巡禮目前未開放。");
  }
}

function requireCampusExplorationAvailable(
  config: CampusExplorationRuntimeConfig,
  now: Date,
): void {
  if (now < config.startAt || now > config.graceEndAt) {
    throw new HttpsError("failed-precondition", "校園巡禮已結束。");
  }
}

async function loadCampusStationIds(
  campus: CampusExplorationCampus,
): Promise<Set<string>> {
  const cached = campusStationIdsCache.get(campus.id);
  if (cached && cached.expiresAt > Date.now()) return cached.stationIds;
  const pending = campusStationIdsRequests.get(campus.id);
  if (pending) return pending;

  const request = (async () => {
    const [bytes] = await admin.storage().bucket()
      .file(campus.stationJsonPath).download();
    const decoded = JSON.parse(bytes.toString("utf8")) as unknown;
    if (!Array.isArray(decoded)) {
      throw new Error(`Campus station JSON is invalid: ${campus.id}`);
    }
    const stationIds = new Set<string>();
    for (const rawStation of decoded) {
      const station = asObject(rawStation);
      if (station.parentId !== campus.parentId) continue;
      const id = typeof station.id === "string" ? station.id.trim() : "";
      if (/^[A-Za-z0-9_-]{1,160}$/.test(id)) stationIds.add(id);
    }
    if (stationIds.size === 0) {
      throw new Error(`Campus station JSON is empty: ${campus.id}`);
    }
    campusStationIdsCache.set(campus.id, {
      expiresAt: Date.now() + campusExplorationConfigCacheMs,
      stationIds,
    });
    return stationIds;
  })();
  campusStationIdsRequests.set(campus.id, request);
  try {
    return await request;
  } finally {
    if (campusStationIdsRequests.get(campus.id) === request) {
      campusStationIdsRequests.delete(campus.id);
    }
  }
}

function stationHistoryIds(value: unknown): Set<string> {
  const data = asObject(value);
  const result = new Set<string>();
  for (const rawList of [data.station_list, data["station list of map"]]) {
    if (!Array.isArray(rawList)) continue;
    for (const rawItem of rawList) {
      const item = asObject(rawItem);
      const id = typeof item.id === "string" ? item.id.trim() : "";
      if (id) result.add(id);
    }
  }
  return result;
}

function campusExplorationRef(): admin.firestore.DocumentReference {
  return db.collection("limited_time_events").doc(campusExplorationEventId);
}

function claimedCampusUids(value: unknown, campusId: string): string[] {
  const raw = asObject(value)[campusId];
  if (!Array.isArray(raw)) return [];
  return raw.filter((item): item is string =>
    typeof item === "string" && item.length > 0 && item.length <= 128,
  );
}

function requireHalloweenActive(config: HalloweenRuntimeConfig, now: Date): void {
  if (now < config.startAt || now > config.endAt) {
    throw new HttpsError("failed-precondition", "萬聖狂歡目前未開放。");
  }
}

function requireHalloweenAvailable(
  config: HalloweenRuntimeConfig,
  now: Date,
): void {
  if (now < config.startAt || now > config.graceEndAt) {
    throw new HttpsError("failed-precondition", "萬聖狂歡已結束。");
  }
}

async function loadFirstBrewRuntimeConfig(
  eventId: string,
): Promise<FirstBrewRuntimeConfig> {
  const cached = firstBrewConfigCache.get(eventId);
  if (cached && cached.expiresAt > Date.now()) return cached.config;

  const template = await admin.remoteConfig().getTemplate();
  const parameter = template.parameterGroups?.init_data?.parameters
    .limited_time_events ?? template.parameters.limited_time_events;
  const raw = remoteConfigDefaultString(parameter);
  if (!raw) throw new Error("Remote Config limited_time_events is empty");
  const root = asObject(JSON.parse(raw));
  const events = Array.isArray(root.events) ? root.events : [];
  const event = events.map(asObject).find((item) => item.id === eventId);
  if (!event || event.type !== "first_brew" || event.enabled !== true) {
    throw new HttpsError("failed-precondition", "初釀祭目前未開放。");
  }
  const startAt = new Date(requireString(event.startAt, "startAt", 80));
  const endAt = new Date(requireString(event.endAt, "endAt", 80));
  const graceEndAt = new Date(requireString(
    event.graceEndAt ?? event.endAt,
    "graceEndAt",
    80,
  ));
  if (
    !Number.isFinite(startAt.getTime()) ||
    !Number.isFinite(endAt.getTime()) ||
    !Number.isFinite(graceEndAt.getTime()) ||
    graceEndAt < endAt
  ) {
    throw new Error("First Brew date config is invalid");
  }
  const config = asObject(event.config);
  const result: FirstBrewRuntimeConfig = {
    eventId,
    startAt,
    endAt,
    graceEndAt,
    claimWindowHours: requireInt(
      config.claimWindowHours ?? 24,
      "claimWindowHours",
      1,
      168,
    ),
  };
  firstBrewConfigCache.set(eventId, {
    expiresAt: Date.now() + firstBrewConfigCacheMs,
    config: result,
  });
  return result;
}

function requireFirstBrewActive(
  config: FirstBrewRuntimeConfig,
  now: Date,
): void {
  if (now < config.startAt || now > config.endAt) {
    throw new HttpsError("failed-precondition", "初釀祭目前未開放。");
  }
}

function requireFirstBrewAvailable(
  config: FirstBrewRuntimeConfig,
  now: Date,
): void {
  if (now < config.startAt || now > config.graceEndAt) {
    throw new HttpsError("failed-precondition", "初釀祭收取期間已結束。");
  }
}

function halloweenPlayerRef(uid: string): admin.firestore.DocumentReference {
  return db.collection("limited_time_events").doc(halloweenEventId)
    .collection("players").doc(uid);
}

function halloweenPlayerData(value: unknown): Data {
  const source = asObject(value);
  return {
    blueCandyReceived: Math.max(0, safeInt(source.blueCandyReceived)),
    halloweenEnergy: Math.max(0, safeInt(source.halloweenEnergy)),
    claimedFireLevels: Math.max(0, safeInt(source.claimedFireLevels)),
    pumpkinBadgeClaimed: source.pumpkinBadgeClaimed === true,
    purchasedOnceItems: Array.isArray(source.purchasedOnceItems) ?
      source.purchasedOnceItems.filter((item): item is string =>
        typeof item === "string") : [],
    dailyActions: asObject(source.dailyActions),
  };
}

function halloweenActionPoints(action: string): number {
  const points: Record<string, number> = {
    daily_check_in: 5,
    station_enter: 3,
    chat_message: 3,
    candy_response: 10,
    coffee_leave: 5,
    mirage_note_leave: 10,
    regional_anomaly: 5,
    civilization_echo: 5,
  };
  const value = points[action];
  if (value === undefined) {
    throw new HttpsError("invalid-argument", "萬聖能量行為不合法。");
  }
  return value;
}

function halloweenActionToken(action: string, stationId: string | null): string {
  const stationScoped = new Set(["chat_message", "coffee_leave", "mirage_note_leave"]);
  if (stationScoped.has(action)) {
    if (!stationId) throw new HttpsError("invalid-argument", "缺少站點資料。");
    return `${action}:${stationId}`;
  }
  return action;
}

function applyHalloweenEnergy(
  rawPlayer: unknown,
  action: string,
  stationId: string | null,
  now: Date,
): {player: Data; addedEnergy: number; alreadyRecorded: boolean} {
  const player = halloweenPlayerData(rawPlayer);
  const dayKey = taipeiDateKey(now);
  const token = halloweenActionToken(action, stationId);
  const dailyActions = asObject(player.dailyActions);
  const actions = Array.isArray(dailyActions[dayKey]) ?
    (dailyActions[dayKey] as unknown[]).filter(
      (item): item is string => typeof item === "string",
    ) : [];
  if (actions.includes(token)) {
    return {player, addedEnergy: 0, alreadyRecorded: true};
  }
  const addedEnergy = halloweenActionPoints(action);
  return {
    player: {
      ...player,
      halloweenEnergy: safeInt(player.halloweenEnergy) + addedEnergy,
      dailyActions: {[dayKey]: [...actions, token]},
    },
    addedEnergy,
    alreadyRecorded: false,
  };
}

function writeHalloweenPlayer(
  transaction: admin.firestore.Transaction,
  ref: admin.firestore.DocumentReference,
  exists: boolean,
  player: Data,
): void {
  const value = {
    ...player,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (exists) transaction.update(ref, value);
  else transaction.set(ref, value);
}

function halloweenStatusPayload(player: Data, inventory: Inventory): Data {
  return {
    blueCandyReceived: Math.max(0, safeInt(player.blueCandyReceived)),
    halloweenEnergy: Math.max(0, safeInt(player.halloweenEnergy)),
    claimedFireLevels: Math.max(0, safeInt(player.claimedFireLevels)),
    pumpkinBadgeClaimed: player.pumpkinBadgeClaimed === true,
    purchasedOnceItems: Array.isArray(player.purchasedOnceItems) ?
      player.purchasedOnceItems : [],
    redCandy: countInInventory(inventory, halloweenRedCandyId),
    halloweenWisps: countInInventory(inventory, halloweenWispId),
  };
}

function halloweenResponseMap(value: unknown): Data {
  const source = asObject(value);
  const result: Data = {};
  for (const [uid, rawResponse] of Object.entries(source)) {
    const response = asObject(rawResponse);
    if (
      uid.length > 0 &&
      (response.type === "give" || response.type === "trick")
    ) {
      result[uid] = response;
    }
  }
  return result;
}

function countInInventory(inventory: Inventory, itemId: string): number {
  return Math.max(0, safeInt(inventory[itemId]));
}

function decrementInventory(
  inventory: Inventory,
  itemId: string,
  amount: number,
  errorMessage: string,
): number {
  const current = countInInventory(inventory, itemId);
  if (current < amount) {
    throw new HttpsError("failed-precondition", errorMessage);
  }
  const next = current - amount;
  if (next === 0) delete inventory[itemId];
  else inventory[itemId] = next;
  return next;
}

function incrementInventory(
  inventory: Inventory,
  itemId: string,
  amount: number,
): number {
  const next = countInInventory(inventory, itemId) + amount;
  inventory[itemId] = next;
  return next;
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
  return `${values.year}${values.month}${values.day}`;
}

function taipeiDateString(date: Date): string {
  const dateKey = taipeiDateKey(date);
  return `${dateKey.substring(0, 4)}-${dateKey.substring(4, 6)}-${dateKey.substring(6, 8)}`;
}

function timestampToDate(value: unknown): Date | null {
  return value instanceof admin.firestore.Timestamp ? value.toDate() : null;
}

function userRef(uid: string): admin.firestore.DocumentReference {
  return db.collection("users").doc(uid);
}

function blockListRef(uid: string): admin.firestore.DocumentReference {
  return userRef(uid).collection("data").doc("block_list");
}

function blockedUidSet(value: unknown): Set<string> {
  if (!Array.isArray(value)) return new Set();
  return new Set(value.filter((item): item is string =>
    typeof item === "string" && item.length > 0 && item.length <= 128,
  ));
}

function userData(
  snapshot: admin.firestore.DocumentSnapshot,
): Data {
  if (!snapshot.exists) {
    throw new HttpsError("not-found", "找不到使用者資料。");
  }
  return snapshot.data() ?? {};
}

function writeUserEconomy(
  transaction: admin.firestore.Transaction,
  ref: admin.firestore.DocumentReference,
  values: {
    coin?: number;
    oldWorldGold?: number;
    inventory?: Inventory;
    extra?: Data;
  },
): void {
  const update: Data = {...values.extra};
  if (values.coin !== undefined) update.coin = values.coin;
  if (values.oldWorldGold !== undefined) {
    update.old_world_gold = values.oldWorldGold;
  }
  if (Object.keys(update).length > 0) transaction.update(ref, update);
  if (values.inventory === undefined) return;

  const targetKeys = changedInventoryKeys.get(values.inventory);
  if (targetKeys === undefined) {
    throw new Error("inventory must be created by asInventory");
  }
  const targets = [...targetKeys];
  if (targets.length === 0) return;
  const valueFor = (itemId: string): unknown =>
    Object.prototype.hasOwnProperty.call(values.inventory, itemId) ?
      values.inventory?.[itemId] :
      admin.firestore.FieldValue.delete();
  const [firstItemId, ...remainingItemIds] = targets;
  const remainingFieldsAndValues = remainingItemIds.flatMap((itemId) => [
    new admin.firestore.FieldPath("inventory", itemId),
    valueFor(itemId),
  ]);
  transaction.update(
    ref,
    new admin.firestore.FieldPath("inventory", firstItemId),
    valueFor(firstItemId),
    ...remainingFieldsAndValues,
  );
}

async function exchangePaintBottle(
  uid: string,
  data: Data,
): Promise<Data> {
  const quantity = requireInt(data.quantity, "quantity", 1, 1000);
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    const remainingBottles = decrementInventory(
      inventory,
      "[item]paint_bottle",
      quantity,
      "顏料瓶不足。",
    );
    const paintDrops = Math.max(0, safeInt(current.paintDrops)) + quantity * 10;
    writeUserEconomy(transaction, ref, {
      inventory,
      extra: {paintDrops},
    });
    return {remainingBottles, paintDrops};
  });
}

async function dailyCheckIn(uid: string): Promise<Data> {
  const now = admin.firestore.Timestamp.now();
  const dateKey = taipeiDateKey(now.toDate());
  const dailyRef = db.collection("official").doc("daily_check_in");
  const ref = userRef(uid);

  return db.runTransaction(async (transaction) => {
    const [dailySnapshot, snapshot] = await transaction.getAll(dailyRef, ref);
    const current = userData(snapshot);
    const existing = dailySnapshot.data()?.[dateKey];
    const checkedUsers = Array.isArray(existing) ?
      existing.filter((value): value is string => typeof value === "string") :
      [];
    const coin = Math.max(0, safeInt(current.coin));
    if (checkedUsers.includes(uid)) {
      return {isNewlyCheckedIn: false, coin, dateKey};
    }
    checkedUsers.push(uid);
    if (dailySnapshot.exists) {
      transaction.update(dailyRef, {[dateKey]: checkedUsers});
    } else {
      transaction.set(dailyRef, {[dateKey]: checkedUsers});
    }
    const nextCoin = coin + 1;
    writeUserEconomy(transaction, ref, {coin: nextCoin});
    return {isNewlyCheckedIn: true, coin: nextCoin, dateKey};
  });
}

async function rewardMascotFeedCoin(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const today = taipeiDateString(new Date());
  const rawEmotions = asObject(data.emotions);
  const emotionColors = [
    "blue",
    "red",
    "yellow",
    "green",
    "white",
    "purple",
  ] as const;
  const emotions: Record<typeof emotionColors[number], number> = {
    blue: 0,
    red: 0,
    yellow: 0,
    green: 0,
    white: 0,
    purple: 0,
  };
  for (const color of emotionColors) {
    emotions[color] = requireInt(rawEmotions[color], `emotions.${color}`, 0, 10);
  }
  if (
    Object.values(emotions).reduce((sum, value) => sum + value, 0) !== 10 ||
    Object.values(emotions).filter((value) => value > 0).length !== 1
  ) {
    throw new HttpsError("invalid-argument", "光精靈注入情緒不合法。");
  }
  const mascotRef = db.collection("stations").doc(stationId)
    .collection("mascot").doc("current");
  const ref = userRef(uid);

  return db.runTransaction(async (transaction) => {
    const [mascotSnapshot, snapshot] =
      await transaction.getAll(mascotRef, ref);
    const current = userData(snapshot);
    const coin = Math.max(0, safeInt(current.coin));
    const mascot = mascotSnapshot.data() ?? {};
    const isSameDay = mascot.lastFeedDate === today;
    const fedUsers = Array.isArray(mascot.fedUsers) ?
      mascot.fedUsers.filter(
        (value): value is string => typeof value === "string",
      ) :
      [];
    const dailyFeeds = isSameDay ?
      Math.max(0, safeInt(mascot.dailyFeeds)) :
      0;
    if (isSameDay && fedUsers.includes(uid)) {
      return {coin, awarded: false, dailyFeeds};
    }

    const nextDailyFeeds = dailyFeeds + 1;
    const nextMascot: Data = {
      totalFeeds: Math.max(0, safeInt(mascot.totalFeeds)) + 1,
      dailyFeeds: nextDailyFeeds,
      lastFeedDate: today,
      fedUsers: isSameDay ? [...fedUsers, uid] : [uid],
      fedHistory: {
        ...asObject(mascot.fedHistory),
        [uid]: Math.max(0, safeInt(asObject(mascot.fedHistory)[uid])) + 1,
      },
    };
    for (const color of emotionColors) {
      const currentEmotion = typeof mascot[`emo_${color}`] === "number" &&
        Number.isFinite(mascot[`emo_${color}`]) ?
        mascot[`emo_${color}`] as number :
        0;
      const addedEmotion = emotions[color];
      nextMascot[`emo_${color}`] = mascotSnapshot.exists ?
        currentEmotion * 0.95 + addedEmotion :
        addedEmotion;
    }

    if (mascotSnapshot.exists) transaction.update(mascotRef, nextMascot);
    else transaction.set(mascotRef, nextMascot);
    const nextCoin = coin + 1;
    writeUserEconomy(transaction, ref, {coin: nextCoin});
    return {coin: nextCoin, awarded: true, dailyFeeds: nextDailyFeeds};
  });
}

async function tuneRadio(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const ref = userRef(uid);
  const today = taipeiDateString(new Date());
  const tuneRef = ref.collection("radio_tunes").doc(stationId);
  const roll = randomInt(0, 100);
  const signalType = roll < 25 ? "memory" : roll < 40 ? "official" : "stations";
  const avatarIds = [
    "basketball_boy",
    "ballerina",
    "dame",
    "supreme_empress",
  ];
  const avatarId = signalType === "memory" ?
    avatarIds[randomInt(0, avatarIds.length)] :
    null;
  const fragmentIndex = signalType === "memory" ? randomInt(1, 51) : null;
  return db.runTransaction(async (transaction) => {
    const tuneSnapshot = await transaction.get(tuneRef);
    const currentCount = tuneSnapshot.data()?.lastTuneDate === today ?
      Math.max(0, safeInt(tuneSnapshot.data()?.tuneCount)) :
      0;
    if (currentCount >= 10) return {canTune: false};
    let fragmentCount: number | null = null;
    if (avatarId !== null && fragmentIndex !== null) {
      const snapshot = await transaction.get(ref);
      const current = userData(snapshot);
      const inventory = asInventory(current.inventory);
      const key = `[avatar_memory]${avatarId}`;
      const fragments = Array.isArray(inventory[key]) ?
        inventory[key].filter(
          (value): value is number =>
            typeof value === "number" && Number.isSafeInteger(value),
        ) :
        [];
      if (!fragments.includes(fragmentIndex)) fragments.push(fragmentIndex);
      fragments.sort((a, b) => a - b);
      inventory[key] = fragments.slice(0, 50);
      fragmentCount = fragments.length;
      writeUserEconomy(transaction, ref, {inventory});
    }
    const tuneRecord = {
      lastTuneDate: today,
      tuneCount: currentCount + 1,
    };
    if (tuneSnapshot.exists) transaction.update(tuneRef, tuneRecord);
    else transaction.set(tuneRef, tuneRecord);
    return {
      canTune: true,
      signalType,
      avatarId,
      fragmentIndex,
      fragmentCount,
    };
  });
}

async function deductCoffeeCoin(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const price = requireInt(data.price, "price", 1, 100);
  if (price !== 2) {
    throw new HttpsError("failed-precondition", "咖啡價格設定不合法。");
  }
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const coin = Math.max(0, safeInt(current.coin));
    if (coin < price) {
      throw new HttpsError(
        "failed-precondition",
        "站緣幣不足！快去餵食光精靈吧",
      );
    }
    const nextCoin = coin - price;
    writeUserEconomy(transaction, ref, {coin: nextCoin});
    return {coin: nextCoin, stationId};
  });
}

async function consumeGameResources(uid: string, data: Data): Promise<Data> {
  const coinCost = requireInt(data.coinCost, "coinCost", 0, 1000000);
  const energyCost = requireInt(data.energyCost, "energyCost", 0, 100);
  const rawItems = asObject(data.requiredItems);
  if (Object.keys(rawItems).length > 30) {
    throw new HttpsError("invalid-argument", "原料種類過多。");
  }
  const requiredItems: Record<string, number> = {};
  for (const [itemId, rawAmount] of Object.entries(rawItems)) {
    const validItemId = requireInventoryId(itemId, "requiredItems.itemId");
    requiredItems[validItemId] = requireInt(
      rawAmount,
      `requiredItems.${validItemId}`,
      1,
      1000000,
    );
  }
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const coin = Math.max(0, safeInt(current.coin));
    if (coin < coinCost) {
      throw new HttpsError("failed-precondition", "站緣幣不足。");
    }
    const today = taipeiDateKey(new Date());
    const energyData = asObject(current.energy);
    const currentEnergy = energyData.lastUpdated === today ?
      Math.max(0, safeInt(energyData.current)) :
      100;
    if (currentEnergy < energyCost) {
      throw new HttpsError("failed-precondition", "防護服能源不足。");
    }
    const inventory = asInventory(current.inventory);
    for (const [itemId, amount] of Object.entries(requiredItems)) {
      decrementInventory(inventory, itemId, amount, "原料不足，無法啟動共鳴爐。");
    }
    const nextCoin = coin - coinCost;
    const nextEnergy = currentEnergy - energyCost;
    writeUserEconomy(transaction, ref, {
      coin: nextCoin,
      inventory: Object.keys(requiredItems).length > 0 ? inventory : undefined,
      extra: {energy: {current: nextEnergy, lastUpdated: today}},
    });
    return {coin: nextCoin, energy: nextEnergy, dateKey: today, inventory};
  });
}

async function buyHouse(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const nameZh = requireString(data.nameZh, "nameZh", 120);
  const nameEn = requireString(data.nameEn, "nameEn", 120);
  const ref = userRef(uid);
  const houseRef = db.collection("stations").doc(stationId)
    .collection("houses").doc(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    decrementInventory(
      inventory,
      "[item]starfire_home_seed",
      1,
      "星火屋種不足！請先在個人工作坊製作。",
    );
    const houses = Array.isArray(current.houses) ? [...current.houses] : [];
    houses.push({stationId, nameZh, nameEn});
    writeUserEconomy(transaction, ref, {
      inventory,
      extra: {houses},
    });
    const userName = typeof current.userName === "string" ?
      current.userName :
      "過客";
    transaction.set(houseRef, {
      ownerId: uid,
      ownerName: `${userName}的星火小屋`,
      purchaseDate: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {inventory};
  });
}

async function claimGuardianToken(uid: string, data: Data): Promise<Data> {
  const guardianId = requireId(data.guardianId, "guardianId", 100);
  const ref = userRef(uid);
  const guardianRef = ref.collection("guardian").doc("guardian_list");
  return db.runTransaction(async (transaction) => {
    const [snapshot, guardianSnapshot] =
      await transaction.getAll(ref, guardianRef);
    const current = userData(snapshot);
    if (!guardianSnapshot.exists) {
      throw new HttpsError("not-found", "守護神資料不存在。");
    }
    const guardianData = guardianSnapshot.data() ?? {};
    const ids = Array.isArray(guardianData.guardian_ids) ?
      guardianData.guardian_ids.filter(
        (value): value is string => typeof value === "string",
      ) :
      [];
    const selected = ids.find((id) => id.startsWith("[selected]"))
      ?.substring("[selected]".length);
    if (selected !== guardianId) {
      throw new HttpsError("failed-precondition", "目前陪伴的守護神已變更。");
    }
    const nextAt = timestampToDate(guardianData.next_token_at);
    const now = new Date();
    if (nextAt !== null && now < nextAt) {
      throw new HttpsError("failed-precondition", "信物尚未生成。");
    }
    const tokenItemId = `[item]guardian_token_${guardianId}`;
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, tokenItemId, 1);
    const nextTokenAt = admin.firestore.Timestamp.fromDate(
      new Date(now.getTime() + 24 * 60 * 60 * 1000),
    );
    writeUserEconomy(transaction, ref, {inventory});
    transaction.update(guardianRef, {
      next_token_at: nextTokenAt,
      token_guardian_id: guardianId,
      last_token_claimed_at: admin.firestore.FieldValue.serverTimestamp(),
      updated_at: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {inventory, nextTokenAt: nextTokenAt.toMillis()};
  });
}

async function summonGuardian(uid: string, data: Data): Promise<Data> {
  const guardianId = requireId(data.guardianId, "guardianId", 100);
  const summonItemId = requireInventoryId(data.summonItemId, "summonItemId");
  if (summonItemId !== `[item]guardian_summon_${guardianId}`) {
    throw new HttpsError("invalid-argument", "迎神契與守護神不相符。");
  }
  const ref = userRef(uid);
  const guardianRef = ref.collection("guardian").doc("guardian_list");
  return db.runTransaction(async (transaction) => {
    const [snapshot, guardianSnapshot] =
      await transaction.getAll(ref, guardianRef);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    const guardianIds = Array.isArray(guardianSnapshot.data()?.guardian_ids) ?
      (guardianSnapshot.data()?.guardian_ids as unknown[]).filter(
        (value): value is string => typeof value === "string",
      ) :
      [];
    if (
      guardianIds.some(
        (id) => id.replace(/^\[selected\]/, "") === guardianId,
      )
    ) {
      throw new HttpsError("already-exists", "已經擁有此守護神。");
    }
    decrementInventory(inventory, summonItemId, 1, "迎神契數量不足。");
    guardianIds.push(guardianId);
    writeUserEconomy(transaction, ref, {inventory});
    const guardianUpdate = {
      guardian_ids: guardianIds,
      updated_at: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (guardianSnapshot.exists) transaction.update(guardianRef, guardianUpdate);
    else transaction.set(guardianRef, guardianUpdate);
    return {inventory, guardianIds};
  });
}

async function changeCivilizationCharacter(
  uid: string,
  data: Data,
): Promise<Data> {
  const characterId = requireId(data.characterId, "characterId", 100);
  const allowed = new Set(["sakura_miko", "dawn_priest"]);
  if (!allowed.has(characterId)) {
    throw new HttpsError("invalid-argument", "文明英靈不合法。");
  }
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const stored = typeof current.civilization_echo_character === "string" ?
      current.civilization_echo_character :
      null;
    if (stored === null) {
      throw new HttpsError("failed-precondition", "目前尚未選擇文明英靈。");
    }
    if (stored === characterId) {
      throw new HttpsError("failed-precondition", "不能更換成目前使用的英靈。");
    }
    const inventory = asInventory(current.inventory);
    decrementInventory(
      inventory,
      "[item]key_of_reheritage",
      1,
      "傳承之鑰數量不足。",
    );
    writeUserEconomy(transaction, ref, {
      inventory,
      extra: {civilization_echo_character: characterId},
    });
    return {inventory, characterId};
  });
}

async function claimRedeemCode(uid: string, data: Data): Promise<Data> {
  const code = requireString(data.code, "code", 64).toUpperCase();
  if (!/^[A-Z0-9]+(?:-[A-Z0-9]+)*$/.test(code)) {
    throw new HttpsError("invalid-argument", "兌換碼格式不合法。");
  }
  const codeRef = db.collection("official").doc("redeem_id")
    .collection("codes").doc(code);
  const ref = userRef(uid);

  return db.runTransaction(async (transaction) => {
    const codeSnapshot = await transaction.get(codeRef);
    if (!codeSnapshot.exists) {
      throw new HttpsError("not-found", "兌換碼無效或不存在。");
    }
    const codeData = codeSnapshot.data() ?? {};
    const deadline = timestampToDate(codeData.deadline);
    if (deadline !== null && deadline < new Date()) {
      throw new HttpsError("deadline-exceeded", "此兌換碼已經過期囉。");
    }
    const usedBy = Array.isArray(codeData.used_by) ?
      codeData.used_by.filter(
        (value): value is string => typeof value === "string",
      ) :
      [];
    const maxUsage = Math.max(0, safeInt(codeData.max_usage));
    if (maxUsage > 0 && usedBy.length >= maxUsage) {
      throw new HttpsError("resource-exhausted", "此兌換碼已被兌換完畢。");
    }
    if (usedBy.includes(uid)) {
      throw new HttpsError("already-exists", "您已經兌換過這個序號了。");
    }
    const coinReward = Math.max(0, safeInt(codeData.coin));
    const oldWorldGoldReward = Math.max(0, safeInt(codeData.old_world_gold));
    const itemRewards = asObject(codeData.items);
    if (
      coinReward === 0 &&
      oldWorldGoldReward === 0 &&
      Object.keys(itemRewards).length === 0
    ) {
      throw new HttpsError("failed-precondition", "此兌換碼內沒有任何獎勵。");
    }

    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    const grantedItems: Record<string, number> = {};
    for (const [rawItemId, rawAmount] of Object.entries(itemRewards)) {
      const itemId = requireInventoryId(rawItemId);
      const amount = requireInt(rawAmount, `items.${itemId}`, 1, 9999);
      grantedItems[itemId] = amount;
      incrementInventory(inventory, itemId, amount);
    }
    const coin = Math.max(0, safeInt(current.coin)) + coinReward;
    const oldWorldGold =
      Math.max(0, safeInt(current.old_world_gold)) + oldWorldGoldReward;
    writeUserEconomy(transaction, ref, {coin, oldWorldGold, inventory});
    transaction.update(codeRef, {used_by: [...usedBy, uid]});
    return {
      coin: coinReward,
      old_world_gold: oldWorldGoldReward,
      items: grantedItems,
      balances: {coin, old_world_gold: oldWorldGold},
      inventory,
    };
  });
}

async function claimAchievementReward(uid: string, data: Data): Promise<Data> {
  const achievementId = requireId(data.achievementId, "achievementId", 100);
  const tiers = achievementRewards[achievementId];
  if (tiers === undefined) {
    throw new HttpsError("invalid-argument", "未知的成就。");
  }
  const ref = userRef(uid);
  const achievementRef = ref.collection("achievements").doc(achievementId);
  return db.runTransaction(async (transaction) => {
    const [snapshot, achievementSnapshot] =
      await transaction.getAll(ref, achievementRef);
    const current = userData(snapshot);
    if (!achievementSnapshot.exists) {
      throw new HttpsError("not-found", "Achievement not started");
    }
    const achievement = achievementSnapshot.data() ?? {};
    const tierIndex = safeInt(achievement.currentTierIndex);
    const tier = tiers[tierIndex];
    if (tier === undefined) {
      throw new HttpsError("failed-precondition", "成就階級資料錯誤。");
    }
    const progress = Math.max(0, safeInt(achievement.currentProgress));
    if (achievement.isUnlocked !== true || progress < tier.target) {
      throw new HttpsError("failed-precondition", "Achievement not met");
    }
    if (achievement.hasClaimedReward === true) {
      throw new HttpsError("already-exists", "Reward already claimed");
    }
    const coin = Math.max(0, safeInt(current.coin)) + tier.coin;
    const titles = Array.isArray(current.titles) ?
      current.titles.filter(
        (value): value is string => typeof value === "string",
      ) :
      [];
    if (!titles.includes(tier.title)) titles.push(tier.title);
    writeUserEconomy(transaction, ref, {
      coin,
      extra: {titles},
    });
    if (tierIndex >= tiers.length - 1) {
      transaction.update(achievementRef, {hasClaimedReward: true});
    } else {
      const nextTierIndex = tierIndex + 1;
      transaction.update(achievementRef, {
        currentTierIndex: nextTierIndex,
        isUnlocked: progress >= tiers[nextTierIndex].target,
        hasClaimedReward: false,
      });
    }
    return {coin, awardedCoin: tier.coin, awardedTitle: tier.title};
  });
}

async function sendPrivateMail(uid: string, data: Data): Promise<Data> {
  const targetUserId = requireId(data.targetUserId, "targetUserId", 128);
  if (targetUserId === uid) {
    throw new HttpsError("failed-precondition", "不能寄信給自己。");
  }
  const title = requireString(data.title, "title", 120);
  const content = requireString(data.content, "content", 3000);
  const envelopeItemId = requireInventoryId(
    data.envelopeItemId,
    "envelopeItemId",
  );
  const allowedEnvelopes = new Set([
    "[item]plain_envelope",
    "[item]heart_envelope",
  ]);
  if (!allowedEnvelopes.has(envelopeItemId)) {
    throw new HttpsError("invalid-argument", "信封類型不合法。");
  }
  const envelopeType = envelopeItemId === "[item]heart_envelope" ?
    "heart" :
    "plain";
  const ref = userRef(uid);
  const targetRef = userRef(targetUserId);
  const senderBlockListRef = blockListRef(uid);
  const recipientBlockListRef = blockListRef(targetUserId);
  const mailRef = targetRef.collection("mailbox").doc();
  return db.runTransaction(async (transaction) => {
    const [
      snapshot,
      targetSnapshot,
      senderBlockListSnapshot,
      recipientBlockListSnapshot,
    ] = await transaction.getAll(
      ref,
      targetRef,
      senderBlockListRef,
      recipientBlockListRef,
    );
    const current = userData(snapshot);
    if (!targetSnapshot.exists) {
      throw new HttpsError("not-found", "找不到收件者。");
    }
    const senderBlockedUserIds = blockedUidSet(
      senderBlockListSnapshot.data()?.block_list,
    );
    const recipientBlockedUserIds = blockedUidSet(
      recipientBlockListSnapshot.data()?.block_list,
    );
    if (senderBlockedUserIds.has(targetUserId) ||
        recipientBlockedUserIds.has(uid)) {
      throw new HttpsError("permission-denied", "目前無法寄送信件給此使用者。");
    }
    const inventory = asInventory(current.inventory);
    const remainingAmount = decrementInventory(
      inventory,
      envelopeItemId,
      1,
      "信封不足，請先至個人工作坊製作。",
    );
    writeUserEconomy(transaction, ref, {inventory});
    transaction.set(mailRef, {
      type: "userMsg",
      // 僅供信件來源顯示，不作為定位或權限驗證依據；相容舊版寄件端。
      stationId: typeof data.stationId === "string" ? data.stationId.trim().slice(0, 120) : "",
      stationNameZh: typeof data.stationNameZh === "string" ? data.stationNameZh.trim().slice(0, 120) : "",
      stationNameEn: typeof data.stationNameEn === "string" ? data.stationNameEn.trim().slice(0, 120) : "",
      senderId: uid,
      senderName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      title,
      content,
      envelopeType,
      envelopeItemId,
      isRead: false,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {remainingAmount};
  });
}

function parseMarketMailItems(mailData: Data): Record<string, number> {
  const result: Record<string, number> = {};
  const raw = asObject(mailData.unsoldItems);
  for (const [rawItemId, rawAmount] of Object.entries(raw)) {
    const itemId = requireInventoryId(rawItemId);
    const amount = Math.max(0, safeInt(rawAmount));
    if (amount > 0) result[itemId] = amount;
  }
  if (Object.keys(result).length === 0) {
    const oldItemId = typeof mailData.unsoldItemId === "string" ?
      mailData.unsoldItemId :
      "";
    const oldAmount = Math.max(0, safeInt(mailData.unsoldAmount));
    if (oldItemId.length > 0 && oldAmount > 0) {
      result[requireInventoryId(oldItemId)] = oldAmount;
    }
  }
  return result;
}

async function claimMarketReward(uid: string, data: Data): Promise<Data> {
  const mailId = requireId(data.mailId, "mailId", 180);
  const ref = userRef(uid);
  const mailRef = ref.collection("mailbox").doc(mailId);
  return db.runTransaction(async (transaction) => {
    const [mailSnapshot, snapshot] = await transaction.getAll(mailRef, ref);
    const current = userData(snapshot);
    if (!mailSnapshot.exists) {
      throw new HttpsError("not-found", "信件不存在。");
    }
    const mail = mailSnapshot.data() ?? {};
    if (mail.type !== "marketReward") {
      throw new HttpsError("failed-precondition", "這不是交易所結算信件。");
    }
    if (mail.isClaimed === true) {
      throw new HttpsError("already-exists", "附件已經領取。");
    }
    const attachedCoin = Math.max(0, safeInt(mail.attachedCoin));
    const returnedItems = parseMarketMailItems(mail);
    const inventory = asInventory(current.inventory);
    for (const [itemId, amount] of Object.entries(returnedItems)) {
      incrementInventory(inventory, itemId, amount);
    }
    const coin = Math.max(0, safeInt(current.coin)) + attachedCoin;
    writeUserEconomy(transaction, ref, {coin, inventory});
    transaction.update(mailRef, {
      isClaimed: true,
      isRead: true,
      claimedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {coin, claimedCoins: attachedCoin, returnedItems, inventory};
  });
}

function currentEnergy(user: Data, dateKey: string): number {
  const energy = asObject(user.energy);
  return energy.lastUpdated === dateKey ?
    Math.max(0, safeInt(energy.current)) :
    100;
}

async function startGathering(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const slotIndex = requireInt(data.slotIndex, "slotIndex", 0, 30);
  const quantity = requireInt(data.quantity, "quantity", 1, 20);
  const ref = userRef(uid);
  const gatheringRef = db.collection("stations").doc(stationId)
    .collection("gatherings").doc("shared_field");
  const dateKey = taipeiDateKey(new Date());

  return db.runTransaction(async (transaction) => {
    const [snapshot, gatheringSnapshot] =
      await transaction.getAll(ref, gatheringRef);
    const current = userData(snapshot);
    const gathering = gatheringSnapshot.data() ?? {};
    const slots = asObject(gathering.slots);
    const rawSlot = asObject(slots[slotIndex.toString()]);
    // 採收或過期後槽位欄位仍會保留，不能用欄位是否存在判斷占用。
    const slotStartTime = timestampToDate(rawSlot.startTime);
    const slotQuantity = safeInt(rawSlot.qty);
    const slotExpireTime = slotStartTime === null ? null : new Date(
      slotStartTime.getTime() +
      (slotQuantity * 2 + 24) * 60 * 60 * 1000,
    );
    const slotIsInUse =
      rawSlot.state !== "empty" &&
      slotStartTime !== null &&
      slotExpireTime !== null &&
      new Date() <= slotExpireTime;
    if (slotIsInUse) {
      throw new HttpsError("failed-precondition", "這個採集槽目前正在使用。");
    }
    const coin = Math.max(0, safeInt(current.coin));
    const energy = currentEnergy(current, dateKey);
    const energyCost = quantity * 5;
    if (coin < 15) {
      throw new HttpsError("failed-precondition", "站緣幣不足。");
    }
    if (energy < energyCost) {
      throw new HttpsError("failed-precondition", "精力不足。");
    }
    const nextCoin = coin - 15;
    const nextEnergy = energy - energyCost;
    writeUserEconomy(transaction, ref, {
      coin: nextCoin,
      extra: {
        energy: {current: nextEnergy, lastUpdated: dateKey},
      },
    });
    const slot = {
      state: "gathering",
      qty: quantity,
      startTime: admin.firestore.FieldValue.serverTimestamp(),
      ownerId: uid,
    };
    if (gatheringSnapshot.exists) {
      transaction.update(gatheringRef, {
        [`slots.${slotIndex}`]: slot,
      });
    } else {
      transaction.set(gatheringRef, {
        slots: {[slotIndex.toString()]: slot},
      });
    }
    return {coin: nextCoin, energy: nextEnergy, dateKey};
  });
}

async function harvestGathering(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const slotIndex = requireInt(data.slotIndex, "slotIndex", 0, 30);
  const ref = userRef(uid);
  const gatheringRef = db.collection("stations").doc(stationId)
    .collection("gatherings").doc("shared_field");

  return db.runTransaction(async (transaction) => {
    const gatheringSnapshot = await transaction.get(gatheringRef);
    if (!gatheringSnapshot.exists) {
      throw new HttpsError("not-found", "找不到採集資料。");
    }
    const slots = asObject(gatheringSnapshot.data()?.slots);
    const slot = asObject(slots[slotIndex.toString()]);
    if (slot.ownerId !== uid || slot.state !== "gathering") {
      throw new HttpsError("permission-denied", "這不是您的採集項目。");
    }
    const quantity = requireInt(slot.qty, "qty", 1, 20);
    const startTime = timestampToDate(slot.startTime);
    if (startTime === null) {
      throw new HttpsError("failed-precondition", "採集時間尚未同步。");
    }
    const finishTime = new Date(
      startTime.getTime() + quantity * 2 * 60 * 60 * 1000,
    );
    const expireTime = new Date(
      finishTime.getTime() + 24 * 60 * 60 * 1000,
    );
    const now = new Date();
    if (now < finishTime) {
      throw new HttpsError("failed-precondition", "採集尚未結束。");
    }
    if (now > expireTime) {
      transaction.update(gatheringRef, {
        [`slots.${slotIndex}`]: {state: "empty"},
      });
      return {expired: true};
    }
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, "[material]lumen_sand", quantity);
    writeUserEconomy(transaction, ref, {inventory});
    transaction.update(gatheringRef, {
      [`slots.${slotIndex}`]: {state: "empty"},
    });
    return {expired: false, quantity, inventory};
  });
}

type WorkshopRecipe = {
  requiredItems: Record<string, number>;
  energyCostPerUnit: number;
  hoursPerUnit: number;
  coinCost: number;
  outputItemId?: string;
  phaseOutput?: boolean;
};

const workshopRecipes: Record<string, WorkshopRecipe> = {
  process_lumen_sand: {
    requiredItems: {"[material]lumen_sand": 5},
    energyCostPerUnit: 10,
    hoursPerUnit: 4,
    coinCost: 10,
    phaseOutput: true,
  },
  craft_resonance_proposal: {
    requiredItems: {
      "[material]stasis_amber": 1,
      "[material]astral_essence": 1,
    },
    energyCostPerUnit: 10,
    hoursPerUnit: 8,
    coinCost: 5,
    outputItemId: "[item]resonance_proposal",
  },
  craft_paint_bottle: {
    requiredItems: {
      "[material]purified_water": 1,
      "[material]natural_dye": 1,
    },
    energyCostPerUnit: 3,
    hoursPerUnit: 1,
    coinCost: 0,
    outputItemId: "[item]paint_bottle",
  },
  craft_plain_envelope: {
    requiredItems: {"[material]plant_fiber": 2},
    energyCostPerUnit: 2,
    hoursPerUnit: 1,
    coinCost: 0,
    outputItemId: "[item]plain_envelope",
  },
  craft_heart_envelope: {
    requiredItems: {
      "[material]plant_fiber": 2,
      "[material]natural_dye": 1,
    },
    energyCostPerUnit: 2,
    hoursPerUnit: 1,
    coinCost: 0,
    outputItemId: "[item]heart_envelope",
  },
  craft_prayer_talisman: {
    requiredItems: {
      "[material]genesis_core": 1,
      "[material]valhalla_echo": 1,
    },
    energyCostPerUnit: 5,
    hoursPerUnit: 1,
    coinCost: 5,
    outputItemId: "[item]prayer_talisman",
  },
  craft_key_of_reheritage: {
    requiredItems: {
      "[material]aurora_breath": 1,
      "[material]stasis_amber": 1,
    },
    energyCostPerUnit: 10,
    hoursPerUnit: 3,
    coinCost: 8,
    outputItemId: "[item]key_of_reheritage",
  },
  craft_starfire_home_seed: {
    requiredItems: {
      "[material]stasis_amber": 5,
      "[material]astral_essence": 5,
      "[material]polymer_plastic": 3,
      "[material]circuit_board": 10,
      "[material]mechanical_parts": 5,
      "[material]raw_timber": 20,
    },
    energyCostPerUnit: 30,
    hoursPerUnit: 48,
    coinCost: 10,
    outputItemId: "[item]starfire_home_seed",
  },
  craft_xylophone: {
    requiredItems: {
      "[material]mechanical_parts": 5,
      "[material]raw_timber": 10,
      "[material]plant_fiber": 5,
    },
    energyCostPerUnit: 15,
    hoursPerUnit: 10,
    coinCost: 0,
    outputItemId: "[item]xylophone",
  },
};

function requireFinite(
  value: unknown,
  field: string,
  minimum: number,
  maximum: number,
): number {
  if (
    typeof value !== "number" ||
    !Number.isFinite(value) ||
    value < minimum ||
    value > maximum
  ) {
    throw new HttpsError("invalid-argument", `${field} 不合法。`);
  }
  return value;
}

function workshopPhaseOutput(t: number, p: number): string {
  if (t > 300 && p > 1300) return "[material]wasteland_slag";
  if (Math.abs(t - 65) <= 5 && Math.abs(p - 358) <= 50) {
    return "[material]genesis_core";
  }
  if (t < 65) {
    const solidGasP = 0.04 * Math.pow(t + 30, 2);
    return p > solidGasP ?
      "[material]stasis_amber" :
      "[material]aurora_breath";
  }
  const solidLiquidP = 100 * (t - 61);
  const liquidGasP = 100 + 4 * t;
  if (p > solidLiquidP) return "[material]stasis_amber";
  if (p > liquidGasP) return "[material]astral_essence";
  return "[material]aurora_breath";
}

async function startWorkshopCrafting(uid: string, data: Data): Promise<Data> {
  const slotIndex = requireInt(data.slotIndex, "slotIndex", 0, 20);
  const recipeId = requireId(data.recipeId, "recipeId", 100);
  const quantity = requireInt(data.quantity, "quantity", 1, 20);
  const t = requireFinite(data.t, "t", -1000, 10000);
  const p = requireFinite(data.p, "p", -1000, 100000);
  const recipe = workshopRecipes[recipeId];
  if (recipe === undefined) {
    throw new HttpsError("invalid-argument", "未知的配方。");
  }
  const ref = userRef(uid);
  const slotsRef = ref.collection("workshop").doc("slots");
  const dateKey = taipeiDateKey(new Date());

  return db.runTransaction(async (transaction) => {
    const [snapshot, slotsSnapshot] = await transaction.getAll(ref, slotsRef);
    const current = userData(snapshot);
    const slots = slotsSnapshot.data() ?? {};
    if (slots[slotIndex.toString()] !== undefined) {
      throw new HttpsError("failed-precondition", "這座共鳴爐目前正在運作。");
    }
    const coin = Math.max(0, safeInt(current.coin));
    const energy = currentEnergy(current, dateKey);
    const totalEnergy = recipe.energyCostPerUnit * quantity;
    if (coin < recipe.coinCost) {
      throw new HttpsError("failed-precondition", "站緣幣不足。");
    }
    if (energy < totalEnergy) {
      throw new HttpsError("failed-precondition", "精力不足。");
    }
    const inventory = asInventory(current.inventory);
    for (const [itemId, amountPerUnit] of
      Object.entries(recipe.requiredItems)) {
      decrementInventory(
        inventory,
        itemId,
        amountPerUnit * quantity,
        `${itemId}不足。`,
      );
    }
    const nextCoin = coin - recipe.coinCost;
    const nextEnergy = energy - totalEnergy;
    writeUserEconomy(transaction, ref, {
      coin: nextCoin,
      inventory,
      extra: {
        energy: {current: nextEnergy, lastUpdated: dateKey},
      },
    });
    const slot = {
      state: "crafting",
      recipeId,
      qty: quantity,
      t,
      p,
      startTime: admin.firestore.FieldValue.serverTimestamp(),
      hoursPerUnit: recipe.hoursPerUnit,
    };
    if (slotsSnapshot.exists) {
      transaction.update(slotsRef, {[slotIndex.toString()]: slot});
    } else {
      transaction.set(slotsRef, {[slotIndex.toString()]: slot});
    }
    return {
      coin: nextCoin,
      energy: nextEnergy,
      dateKey,
      inventory,
    };
  });
}

async function harvestWorkshopSlot(uid: string, data: Data): Promise<Data> {
  const slotIndex = requireInt(data.slotIndex, "slotIndex", 0, 20);
  const ref = userRef(uid);
  const slotsRef = ref.collection("workshop").doc("slots");
  return db.runTransaction(async (transaction) => {
    const [snapshot, slotsSnapshot] = await transaction.getAll(ref, slotsRef);
    const current = userData(snapshot);
    const slot = asObject(slotsSnapshot.data()?.[slotIndex.toString()]);
    if (Object.keys(slot).length === 0) {
      throw new HttpsError("not-found", "這個製作項目已經收成。");
    }
    const recipeId = typeof slot.recipeId === "string" ?
      slot.recipeId :
      "process_lumen_sand";
    const recipe = workshopRecipes[recipeId];
    if (recipe === undefined) {
      throw new HttpsError("failed-precondition", "未知的配方。");
    }
    const startTime = timestampToDate(slot.startTime);
    if (startTime === null) {
      throw new HttpsError("failed-precondition", "製作時間尚未同步。");
    }
    const quantity = requireInt(slot.qty, "qty", 1, 20);
    const hours = requireInt(
      slot.hoursPerUnit ?? recipe.hoursPerUnit,
      "hoursPerUnit",
      1,
      168,
    );
    const finishTime = new Date(
      startTime.getTime() + quantity * hours * 60 * 60 * 1000,
    );
    if (new Date() < finishTime) {
      throw new HttpsError("failed-precondition", "加工尚未完成。");
    }
    const t = typeof slot.t === "number" ? slot.t : 0;
    const p = typeof slot.p === "number" ? slot.p : 0;
    const itemId = recipe.phaseOutput ?
      workshopPhaseOutput(t, p) :
      recipe.outputItemId;
    if (itemId === undefined) {
      throw new HttpsError("failed-precondition", "配方產物不存在。");
    }
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, itemId, quantity);
    writeUserEconomy(transaction, ref, {inventory});
    transaction.update(slotsRef, {
      [slotIndex.toString()]: admin.firestore.FieldValue.delete(),
    });
    return {itemId, quantity, inventory};
  });
}

type MarketListing = {itemId: string; amount: number; price: number};

function requireMarketListings(value: unknown): MarketListing[] {
  if (!Array.isArray(value) || value.length === 0 || value.length > 50) {
    throw new HttpsError("invalid-argument", "商品清單不合法。");
  }
  const seen = new Set<string>();
  return value.map((raw) => {
    const map = asObject(raw);
    const itemId = requireInventoryId(map.itemId);
    if (itemId.startsWith("[item]guardian_token_")) {
      throw new HttpsError(
        "failed-precondition",
        "守護神信物不可在交易所販售。",
      );
    }
    if (seen.has(itemId)) {
      throw new HttpsError("invalid-argument", "商品清單包含重複品項。");
    }
    seen.add(itemId);
    return {
      itemId,
      amount: requireInt(map.amount, "amount", 1, 9999),
      price: requireInt(map.price, "price", 1, 9999),
    };
  });
}

async function startMarketSelling(uid: string, data: Data): Promise<Data> {
  const stallId = requireId(data.stallId, "stallId", 100);
  const listings = requireMarketListings(data.items ?? data.listingItems);
  const ref = userRef(uid);
  const stallRef = db.collection("marketplace").doc(stallId);
  const settlementId = randomUUID().replace(/-/g, "");

  return db.runTransaction(async (transaction) => {
    const [snapshot, stallSnapshot] = await transaction.getAll(ref, stallRef);
    const current = userData(snapshot);
    if (!stallSnapshot.exists || stallSnapshot.data()?.sellerId !== uid) {
      throw new HttpsError("permission-denied", "您失去了此攤位的控制權。");
    }
    const stall = stallSnapshot.data() ?? {};
    if (stall.status !== "preparing") {
      throw new HttpsError("failed-precondition", "此攤位目前無法開始營業。");
    }
    const lockedUntil = timestampToDate(stall.prepLockedUntil);
    if (lockedUntil !== null && lockedUntil <= new Date()) {
      throw new HttpsError("deadline-exceeded", "攤位準備時間已經到期。");
    }
    const inventory = asInventory(current.inventory);
    const stallItems: Data = {};
    for (const listing of listings) {
      decrementInventory(
        inventory,
        listing.itemId,
        listing.amount,
        `${listing.itemId} 數量不足。`,
      );
      stallItems[listing.itemId] = {
        stock: listing.amount,
        price: listing.price,
        soldAmount: 0,
      };
    }
    writeUserEconomy(transaction, ref, {inventory});
    transaction.update(stallRef, {
      status: "selling",
      items: stallItems,
      earnedCoins: 0,
      settlementId,
      sellerName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      prepLockedUntil: null,
      expiresAt: admin.firestore.Timestamp.fromDate(
        new Date(Date.now() + 24 * 60 * 60 * 1000),
      ),
      itemId: admin.firestore.FieldValue.delete(),
      stock: admin.firestore.FieldValue.delete(),
      price: admin.firestore.FieldValue.delete(),
      soldAmount: admin.firestore.FieldValue.delete(),
    });
    return {inventory, settlementId};
  });
}

async function buyMarketItem(uid: string, data: Data): Promise<Data> {
  const stallId = requireId(data.stallId, "stallId", 100);
  const itemId = requireInventoryId(data.itemId);
  const buyAmount = requireInt(
    data.amount ?? data.buyAmount,
    "amount",
    1,
    9999,
  );
  const ref = userRef(uid);
  const stallRef = db.collection("marketplace").doc(stallId);
  return db.runTransaction(async (transaction) => {
    const [snapshot, stallSnapshot] = await transaction.getAll(ref, stallRef);
    const current = userData(snapshot);
    if (!stallSnapshot.exists) {
      throw new HttpsError("not-found", "找不到此攤位。");
    }
    const stall = stallSnapshot.data() ?? {};
    if (stall.status !== "selling") {
      throw new HttpsError("failed-precondition", "該攤位已打烊。");
    }
    if (stall.sellerId === uid) {
      throw new HttpsError("failed-precondition", "不能購買自己的商品！");
    }
    const expiresAt = timestampToDate(stall.expiresAt);
    if (expiresAt === null || expiresAt <= new Date()) {
      throw new HttpsError("deadline-exceeded", "該攤位已經到期。");
    }
    const items = asObject(stall.items);
    const item = asObject(items[itemId]);
    if (Object.keys(item).length === 0) {
      throw new HttpsError("not-found", "該商品不存在或已經下架。");
    }
    const stock = Math.max(0, safeInt(item.stock));
    const price = Math.max(0, safeInt(item.price));
    const soldAmount = Math.max(0, safeInt(item.soldAmount));
    if (stock < buyAmount) {
      throw new HttpsError(
        "failed-precondition",
        `庫存不足，目前只剩 ${stock} 個。`,
      );
    }
    if (price <= 0 || price > 9999) {
      throw new HttpsError("failed-precondition", "商品價格資料錯誤。");
    }
    const totalCost = price * buyAmount;
    const coin = Math.max(0, safeInt(current.coin));
    if (coin < totalCost) {
      throw new HttpsError("failed-precondition", "站緣幣不足！");
    }
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, itemId, buyAmount);
    const nextCoin = coin - totalCost;
    items[itemId] = {
      ...item,
      stock: stock - buyAmount,
      soldAmount: soldAmount + buyAmount,
    };
    writeUserEconomy(transaction, ref, {coin: nextCoin, inventory});
    transaction.update(stallRef, {
      items,
      earnedCoins: Math.max(0, safeInt(stall.earnedCoins)) + totalCost,
    });
    return {coin: nextCoin, inventory};
  });
}

async function createStationProposal(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const rawProposal = asObject(data.proposal);
  const proposalId = requireId(rawProposal.id, "proposal.id", 180);
  const proposalType = requireString(
    rawProposal.proposalType,
    "proposal.proposalType",
    40,
  );
  if (!new Set([
    "general_law",
    "stamp_amendment",
    "repeal_law",
  ]).has(proposalType)) {
    throw new HttpsError("invalid-argument", "提案類型不合法。");
  }
  if (rawProposal.proposerId !== uid || rawProposal.status !== "pending") {
    throw new HttpsError("permission-denied", "提案者或提案狀態不合法。");
  }
  const title = requireString(rawProposal.title, "proposal.title", 120);
  const content = requireString(rawProposal.content, "proposal.content", 3000);
  const targetLawId = typeof rawProposal.targetLawId === "string" ?
    rawProposal.targetLawId.trim() :
    "";
  if (targetLawId.length > 180 || targetLawId.includes("/")) {
    throw new HttpsError("invalid-argument", "目標條例 ID 不合法。");
  }
  const ref = userRef(uid);
  const registryRef = db.collection("stations").doc(stationId)
    .collection("laws").doc("registry");
  return db.runTransaction(async (transaction) => {
    const [snapshot, registrySnapshot] =
      await transaction.getAll(ref, registryRef);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    decrementInventory(
      inventory,
      "[item]resonance_proposal",
      1,
      "缺乏道具 [共鳴議案]，無法進行提案。",
    );
    const now = admin.firestore.Timestamp.now();
    const proposal: Data = {
      id: proposalId,
      proposalType,
      title,
      content,
      proposerId: uid,
      proposerName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      isRepeal: proposalType === "repeal_law",
      targetLawId,
      status: "pending",
      proposeTime: now,
      noticeEndTime: admin.firestore.Timestamp.fromMillis(
        now.toMillis() + 7 * 24 * 60 * 60 * 1000,
      ),
      votingEndTime: admin.firestore.Timestamp.fromMillis(
        now.toMillis() + 10 * 24 * 60 * 60 * 1000,
      ),
      supportVotes: 0,
      opposeVotes: 0,
      votedUsers: [],
      minimumVotesRequired: 5,
    };
    if (proposalType === "stamp_amendment") {
      const stamp = asObject(rawProposal.stamp);
      const votingStoragePath = requireString(
        stamp.votingStoragePath,
        "stamp.votingStoragePath",
        300,
      );
      if (
        !votingStoragePath.startsWith(
          `stamps/voting/${stationId}_${proposalId}`,
        )
      ) {
        throw new HttpsError("invalid-argument", "紀念章圖片路徑不合法。");
      }
      proposal.stamp = {
        votingStoragePath,
        themeColor: requireInt(
          stamp.themeColor,
          "stamp.themeColor",
          0,
          0xffffffff,
        ),
        stationNameZh: requireString(
          stamp.stationNameZh,
          "stamp.stationNameZh",
          120,
        ),
        exampleDate: "20260901",
        width: 256,
        height: 256,
        binaryProcessed: stamp.binaryProcessed === true,
        threshold: requireInt(stamp.threshold, "stamp.threshold", 1, 254),
      };
    }
    writeUserEconomy(transaction, ref, {inventory});
    if (registrySnapshot.exists) {
      transaction.update(registryRef, {
        [`laws.${proposalId}`]: proposal,
      });
    } else {
      transaction.set(registryRef, {laws: {[proposalId]: proposal}});
    }
    return {inventory, proposalId};
  });
}

function optionalString(value: unknown, maximumLength: number): string | null {
  if (value === null || value === undefined || value === "") return null;
  return requireString(value, "optional", maximumLength);
}

function selectedProfileValue(
  value: unknown,
  maximumLength: number,
): string | null {
  if (!Array.isArray(value)) return null;
  const selected = value.find(
    (item): item is string =>
      typeof item === "string" && item.startsWith("[selected]"),
  );
  if (selected === undefined) return null;
  return optionalString(selected.substring("[selected]".length).trim(), maximumLength);
}

async function createGuardianBlessing(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const guardianId = requireId(data.guardianId, "guardianId", 100);
  const tokenItemId = requireInventoryId(data.tokenItemId, "tokenItemId");
  if (tokenItemId !== `[item]guardian_token_${guardianId}`) {
    throw new HttpsError("invalid-argument", "守護神信物不相符。");
  }
  const blessingText = requireString(
    data.blessingText,
    "blessingText",
    500,
  );
  const ref = userRef(uid);
  const messageRef = db.collection("stations").doc(stationId)
    .collection("messages")
    .doc(`${Date.now()}_${randomUUID().replace(/-/g, "").substring(0, 8)}`);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    decrementInventory(
      inventory,
      tokenItemId,
      1,
      "守護神信物不足。",
    );
    writeUserEconomy(transaction, ref, {inventory});
    transaction.set(messageRef, {
      messageId: messageRef.id,
      messageType: "guardian_blessing",
      text: "守護神祝福",
      senderId: uid,
      senderName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      senderImgUrl: optionalString(current.imgUrl, 2000),
      senderTitle: optionalString(data.senderTitle, 120),
      senderAvatar: optionalString(data.senderAvatar, 120),
      senderBadge: optionalString(data.senderBadge, 140),
      guardianId,
      tokenItemId,
      blessingText,
      claimedBy: null,
      sentTime: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {inventory, messageId: messageRef.id};
  });
}

async function createChatFeast(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const collectableKey = requireInventoryId(
    data.collectableKey,
    "collectableKey",
  );
  const match = /^\[collectable\]brew_([A-Za-z0-9_-]{1,180})$/
    .exec(collectableKey);
  if (match === null) {
    throw new HttpsError(
      "invalid-argument",
      "只有釀造酒可以舉行星釀宴會。",
    );
  }
  const artifactId = match[1];
  const ref = userRef(uid);
  const artifactRef = db.collection("artifacts").doc(artifactId);
  const stationRef = db.collection("stations").doc(stationId);
  const statusRef = stationRef.collection("station_status").doc("status");
  const messageRef = stationRef.collection("messages")
    .doc(`${Date.now()}_${randomUUID().replace(/-/g, "").substring(0, 8)}`);

  return db.runTransaction(async (transaction) => {
    const [statusSnapshot, snapshot, artifactSnapshot] =
      await transaction.getAll(statusRef, ref, artifactRef);
    const current = userData(snapshot);
    const currentFeast = asObject(
      statusSnapshot.data()?.chat_room_feast,
    );
    const currentEnd = timestampToDate(currentFeast.endTime);
    if (currentEnd !== null && currentEnd > new Date()) {
      throw new HttpsError(
        "failed-precondition",
        "等待目前的宴會結束才能舉辦。",
      );
    }
    if (!artifactSnapshot.exists) {
      throw new HttpsError("not-found", "找不到這件釀造酒的製品資料。");
    }
    const artifact = artifactSnapshot.data() ?? {};
    if (artifact.craftType !== "brew") {
      throw new HttpsError("permission-denied", "這件收藏品不屬於您。");
    }
    const inventory = asInventory(current.inventory);
    decrementInventory(
      inventory,
      collectableKey,
      1,
      "這件釀造酒已不在你的收藏中。",
    );
    const now = admin.firestore.Timestamp.now();
    const feastEndsAt = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + 2 * 60 * 60 * 1000,
    );
    const senderName = typeof current.userName === "string" ?
      current.userName :
      "過客";
    const craftData = asObject(artifact.craftData);
    const feast = {
      messageId: messageRef.id,
      senderId: uid,
      senderName,
      collectableKey,
      brewColorHex: typeof craftData.colorHex === "string" ?
        craftData.colorHex :
        null,
      startedAt: now,
      endTime: feastEndsAt,
      cheerCount: 0,
      cheeredBy: [],
    };
    writeUserEconomy(transaction, ref, {inventory});
    transaction.delete(artifactRef);
    if (statusSnapshot.exists) {
      transaction.update(statusRef, {chat_room_feast: feast});
    } else {
      transaction.set(statusRef, {chat_room_feast: feast});
    }
    transaction.set(messageRef, {
      messageId: messageRef.id,
      messageType: "feast",
      text: `${senderName}\n在此站點舉行了星釀宴會`,
      senderId: uid,
      senderName,
      senderImgUrl: optionalString(current.imgUrl, 2000),
      senderTitle: optionalString(data.senderTitle, 120),
      senderAvatar: optionalString(data.senderAvatar, 120),
      senderBadge: optionalString(data.senderBadge, 140),
      sentTime: now,
      collectableKey,
      collectableData: {
        ...artifact,
        createdAt: timestampToDate(artifact.createdAt)?.toISOString() ?? null,
      },
      feastEndsAt,
    });
    return {
      inventory,
      artifact: {
        ...artifact,
        id: artifactId,
        createdAt: timestampToDate(artifact.createdAt)?.toISOString() ?? null,
      },
    };
  });
}

async function finalizeVinyl(uid: string, data: Data): Promise<Data> {
  const stationId = requireId(data.stationId, "stationId", 120);
  const name = requireString(data.name, "name", 80);
  const stationName = requireString(data.stationName, "stationName", 120);
  const craftData = asObject(data.craftData);
  const serialized = JSON.stringify(craftData);
  if (serialized.length > 250000) {
    throw new HttpsError("invalid-argument", "黑膠資料過大。");
  }
  const tracks = craftData.tracks;
  if (!Array.isArray(tracks) || tracks.length === 0 || tracks.length > 16) {
    throw new HttpsError("invalid-argument", "黑膠音軌資料不合法。");
  }
  const ref = userRef(uid);
  const artifactRef = db.collection("artifacts").doc();
  const collectableKey = `[collectable]vinyl_${artifactRef.id}`;
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    const remainingMiniVinyl = decrementInventory(
      inventory,
      "[item]mini_vinyl",
      1,
      "迷你黑膠數量不足。",
    );
    inventory[collectableKey] = 1;
    const artifact = {
      id: artifactRef.id,
      craftType: "vinyl",
      name,
      creatorId: uid,
      creatorName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      stationId,
      stationName,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      craftData,
    };
    writeUserEconomy(transaction, ref, {inventory});
    transaction.set(artifactRef, artifact);
    return {
      inventory,
      collectableKey,
      remainingMiniVinyl,
      artifact: {
        ...artifact,
        createdAt: new Date().toISOString(),
      },
    };
  });
}

const firstBrewMaterialIds = new Set([
  "[material]star_dew_fruit",
  "[material]first_bloom",
  "[material]wasteland_berry",
  "[material]september_wheat",
  "[material]twilight_spice",
  "[material]oak_barrel",
]);

async function grantFirstBrewMaterial(uid: string, data: Data): Promise<Data> {
  const eventId = requireId(data.eventId, "eventId", 120);
  const runtimeConfig = await loadFirstBrewRuntimeConfig(eventId);
  requireFirstBrewActive(runtimeConfig, new Date());
  const itemId = requireInventoryId(data.itemId);
  if (!firstBrewMaterialIds.has(itemId)) {
    throw new HttpsError("invalid-argument", "初釀祭素材不合法。");
  }
  const amount = requireInt(data.amount, "amount", 1, 1);
  const requestedDropRate = requireFinite(data.dropRate, "dropRate", 0, 1);
  const maximumDropRates: Record<string, number> = {
    "[material]star_dew_fruit": 1,
    "[material]first_bloom": 0.4,
    "[material]wasteland_berry": 0.6,
    "[material]september_wheat": 0.5,
    "[material]twilight_spice": 0.7,
    "[material]oak_barrel": 1,
  };
  const dropRate = Math.min(
    requestedDropRate,
    maximumDropRates[itemId] ?? 0,
  );
  if (dropRate <= 0 || randomInt(0, 1000000) >= dropRate * 1000000) {
    return {grantedAmount: 0};
  }
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = userData(snapshot);
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, itemId, amount);
    writeUserEconomy(transaction, ref, {inventory});
    return {grantedAmount: amount, inventory};
  });
}

function requireIngredients(value: unknown, maximum: number): Record<string, number> {
  const raw = asObject(value);
  const result: Record<string, number> = {};
  let total = 0;
  for (const [itemId, rawAmount] of Object.entries(raw)) {
    if (!firstBrewMaterialIds.has(itemId) || itemId === "[material]oak_barrel") {
      throw new HttpsError("invalid-argument", "釀造素材不合法。");
    }
    const amount = requireInt(rawAmount, `ingredients.${itemId}`, 1, maximum);
    total += amount;
    result[itemId] = amount;
  }
  if (total <= 0 || total > maximum) {
    throw new HttpsError("invalid-argument", "投入素材總量不合法。");
  }
  return result;
}

const firstBrewAttributeByItem: Record<string, string> = {
  "[material]star_dew_fruit": "sweetness",
  "[material]first_bloom": "aroma",
  "[material]wasteland_berry": "acidity",
  "[material]september_wheat": "body",
  "[material]twilight_spice": "tannin",
};

const firstBrewBaseColors: Record<string, string> = {
  sweetness: "#D76B86",
  aroma: "#8E67C7",
  acidity: "#4BA6B8",
  body: "#C58A43",
  tannin: "#8B3945",
};

function firstBrewColorHex(attribute: string, intensity: number): string {
  const hex = firstBrewBaseColors[attribute] ?? "#D76B86";
  const red = parseInt(hex.substring(1, 3), 16) / 255;
  const green = parseInt(hex.substring(3, 5), 16) / 255;
  const blue = parseInt(hex.substring(5, 7), 16) / 255;
  const maximum = Math.max(red, green, blue);
  const minimum = Math.min(red, green, blue);
  let hue = 0;
  let saturation = 0;
  let lightness = (maximum + minimum) / 2;
  const difference = maximum - minimum;
  if (difference !== 0) {
    saturation = difference /
      (1 - Math.abs(2 * lightness - 1));
    if (maximum === red) hue = 60 * (((green - blue) / difference) % 6);
    else if (maximum === green) hue = 60 * ((blue - red) / difference + 2);
    else hue = 60 * ((red - green) / difference + 4);
    if (hue < 0) hue += 360;
  }
  const delta = Math.max(1, Math.min(5, intensity)) - 3;
  lightness = Math.max(0.16, Math.min(0.80, lightness - delta * 0.065));
  saturation = Math.max(0.30, Math.min(0.95, saturation + delta * 0.035));
  const chroma = (1 - Math.abs(2 * lightness - 1)) * saturation;
  const x = chroma * (1 - Math.abs(((hue / 60) % 2) - 1));
  const offset = lightness - chroma / 2;
  let rgb: [number, number, number];
  if (hue < 60) rgb = [chroma, x, 0];
  else if (hue < 120) rgb = [x, chroma, 0];
  else if (hue < 180) rgb = [0, chroma, x];
  else if (hue < 240) rgb = [0, x, chroma];
  else if (hue < 300) rgb = [x, 0, chroma];
  else rgb = [chroma, 0, x];
  return `#${rgb.map((value) => Math.round((value + offset) * 255)
    .toString(16).padStart(2, "0")).join("").toUpperCase()}`;
}

async function startFirstBrew(uid: string, data: Data): Promise<Data> {
  const eventId = requireId(data.eventId, "eventId", 120);
  const runtimeConfig = await loadFirstBrewRuntimeConfig(eventId);
  const requestStartedAt = new Date();
  requireFirstBrewActive(runtimeConfig, requestStartedAt);
  const stationId = requireId(data.stationId, "stationId", 120);
  const slotIndex = requireInt(data.slotIndex, "slotIndex", 0, 19);
  const brewHours = requireInt(data.brewHours, "brewHours", 1, 168);
  const intensity = requireInt(data.intensity, "intensity", 1, 5);
  const claimWindowHours = requireInt(
    data.claimWindowHours,
    "claimWindowHours",
    1,
    168,
  );
  if (claimWindowHours !== runtimeConfig.claimWindowHours) {
    throw new HttpsError("invalid-argument", "初釀祭收取期限設定不合法。");
  }
  const claimDeadline = new Date(
    requestStartedAt.getTime() +
      (brewHours + runtimeConfig.claimWindowHours) * 60 * 60 * 1000,
  );
  if (claimDeadline > runtimeConfig.graceEndAt) {
    throw new HttpsError(
      "failed-precondition",
      "距離初釀祭收取期限不足，請選擇較短的釀造時間。",
    );
  }
  const maxIngredients = requireInt(
    data.maxIngredientUnits,
    "maxIngredientUnits",
    1,
    100,
  );
  const ingredients = requireIngredients(data.ingredients, maxIngredients);
  const ref = userRef(uid);
  const eventRef = db.collection("stations").doc(stationId)
    .collection("limited_time_event").doc(eventId);
  return db.runTransaction(async (transaction) => {
    const [eventSnapshot, snapshot] = await transaction.getAll(eventRef, ref);
    const current = userData(snapshot);
    const event = eventSnapshot.data() ?? {};
    const slots = {...asObject(event.slots)};
    const nowDate = new Date();
    for (const [key, value] of Object.entries(slots)) {
      const deadline = timestampToDate(asObject(value).claimDeadlineAt);
      if (deadline !== null && nowDate > deadline) slots[key] = null;
    }
    const rawSlot = asObject(slots[slotIndex.toString()]);
    if (
      Object.keys(rawSlot).length > 0 &&
      typeof rawSlot.userId === "string" &&
      rawSlot.userId.length > 0
    ) {
      throw new HttpsError(
        "failed-precondition",
        "這個釀酒槽剛被其他人使用了。",
      );
    }
    if (
      Object.values(slots).some(
        (value) => asObject(value).userId === uid,
      )
    ) {
      throw new HttpsError(
        "failed-precondition",
        "同一時間只能使用一個釀酒槽。",
      );
    }
    const inventory = asInventory(current.inventory);
    decrementInventory(
      inventory,
      "[material]oak_barrel",
      1,
      "橡木桶不足。",
    );
    for (const [itemId, amount] of Object.entries(ingredients)) {
      decrementInventory(inventory, itemId, amount, `${itemId}數量不足。`);
    }
    const now = admin.firestore.Timestamp.now();
    const readyAt = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + brewHours * 60 * 60 * 1000,
    );
    const claimDeadlineAt = admin.firestore.Timestamp.fromMillis(
      readyAt.toMillis() + claimWindowHours * 60 * 60 * 1000,
    );
    const attributes: Record<string, number> = {
      sweetness: 0,
      aroma: 0,
      acidity: 0,
      body: 0,
      tannin: 0,
    };
    for (const [itemId, key] of Object.entries(firstBrewAttributeByItem)) {
      const amount = ingredients[itemId] ?? 0;
      attributes[key] = Math.max(
        0,
        Math.min(100, amount * 5 + randomInt(-3, 4)),
      );
    }
    const dominantAttribute = Object.keys(attributes).reduce(
      (best, key) => attributes[key] > attributes[best] ? key : best,
      "sweetness",
    );
    const slot = {
      userId: uid,
      userName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      startedAt: now,
      readyAt,
      claimDeadlineAt,
      ingredients,
      brewHours,
      intensity,
      attributes,
      dominantAttribute,
      colorHex: firstBrewColorHex(dominantAttribute, intensity),
      state: "brewing",
    };
    writeUserEconomy(transaction, ref, {inventory});
    if (eventSnapshot.exists) {
      transaction.update(eventRef, {
        schemaVersion: 1,
        slots: {...slots, [slotIndex.toString()]: slot},
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    } else {
      transaction.set(eventRef, {
        schemaVersion: 1,
        slots: {[slotIndex.toString()]: slot},
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    return {
      inventory,
      slot: {
        ...slot,
        startedAt: now.toMillis(),
        readyAt: readyAt.toMillis(),
        claimDeadlineAt: claimDeadlineAt.toMillis(),
      },
    };
  });
}

async function claimFirstBrew(uid: string, data: Data): Promise<Data> {
  const eventId = requireId(data.eventId, "eventId", 120);
  const runtimeConfig = await loadFirstBrewRuntimeConfig(eventId);
  requireFirstBrewAvailable(runtimeConfig, new Date());
  const stationId = requireId(data.stationId, "stationId", 120);
  const stationName = requireString(data.stationName, "stationName", 120);
  const slotIndex = requireInt(data.slotIndex, "slotIndex", 0, 19);
  const brewName = requireString(data.brewName, "brewName", 24);
  const ref = userRef(uid);
  const eventRef = db.collection("stations").doc(stationId)
    .collection("limited_time_event").doc(eventId);
  const artifactRef = db.collection("artifacts").doc();
  const collectableKey = `[collectable]brew_${artifactRef.id}`;
  return db.runTransaction(async (transaction) => {
    const [eventSnapshot, snapshot] = await transaction.getAll(eventRef, ref);
    const current = userData(snapshot);
    if (!eventSnapshot.exists) {
      throw new HttpsError("not-found", "找不到這個釀酒槽。");
    }
    const slots = asObject(eventSnapshot.data()?.slots);
    const slot = asObject(slots[slotIndex.toString()]);
    if (slot.userId !== uid) {
      throw new HttpsError("permission-denied", "只能收取自己釀造的成品。");
    }
    const readyAt = timestampToDate(slot.readyAt);
    const deadline = timestampToDate(slot.claimDeadlineAt);
    const now = new Date();
    if (readyAt === null || now < readyAt) {
      throw new HttpsError("failed-precondition", "這支酒還在釀造中。");
    }
    if (deadline === null || now > deadline) {
      transaction.update(eventRef, {
        [`slots.${slotIndex}`]: null,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {expired: true};
    }
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, collectableKey, 1);
    const attributes = asObject(slot.attributes);
    const craftData = {
      schemaVersion: 1,
      sourceLimitedTimeEvent: eventId,
      sourceLimitedTimeEventType: "first_brew",
      ingredients: asObject(slot.ingredients),
      ...attributes,
      dominantAttribute: typeof slot.dominantAttribute === "string" ?
        slot.dominantAttribute :
        "sweetness",
      brewHours: Math.max(1, safeInt(slot.brewHours)),
      intensity: Math.max(1, safeInt(slot.intensity)),
      colorHex: typeof slot.colorHex === "string" ?
        slot.colorHex :
        "#D76B86",
    };
    const createdAt = admin.firestore.Timestamp.now();
    const artifact = {
      id: artifactRef.id,
      craftType: "brew",
      name: brewName,
      creatorId: uid,
      creatorName: typeof current.userName === "string" ?
        current.userName :
        "過客",
      stationId,
      stationName,
      createdAt,
      craftData,
    };
    writeUserEconomy(transaction, ref, {inventory});
    transaction.set(artifactRef, artifact);
    transaction.update(eventRef, {
      [`slots.${slotIndex}`]: null,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {
      expired: false,
      inventory,
      collectableKey,
      artifact: {
        ...artifact,
        createdAt: createdAt.toDate().toISOString(),
      },
    };
  });
}

function validStringIds(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return [...new Set(
    value
      .filter((entry): entry is string => typeof entry === "string")
      .map((entry) => entry.trim())
      .filter((entry) => /^[A-Za-z0-9_-]{1,100}$/.test(entry)),
  )];
}

function taipeiYear(date: Date): number {
  const year = new Intl.DateTimeFormat("en-US", {
    timeZone: "Asia/Taipei",
    year: "numeric",
  }).format(date);
  return Number(year);
}

function oldWorldGoldRecordRef(
  uid: string,
  year: number,
): admin.firestore.DocumentReference {
  return db.collection("official").doc("transaction_record")
    .collection("old_world_gold").doc(`${uid}_${year}`);
}

function appendOldWorldGoldRecord(
  transaction: admin.firestore.Transaction,
  snapshot: admin.firestore.DocumentSnapshot,
  ref: admin.firestore.DocumentReference,
  values: {
    uid: string;
    year: number;
    category: string;
    amount: number;
    metadata: Data;
  },
): void {
  const current = snapshot.data() ?? {};
  const transactions = Array.isArray(current.transactions) ?
    [...current.transactions] :
    [];
  transactions.push({
    transaction_id: randomUUID(),
    category: values.category,
    uid: values.uid,
    amount: values.amount,
    spent_at: admin.firestore.Timestamp.now(),
    metadata: values.metadata,
  });
  const document = {
    uid: values.uid,
    year: values.year,
    transactions,
    updated_at: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (snapshot.exists) transaction.update(ref, document);
  else transaction.set(ref, document);
}

async function buyOfficialMarketItem(uid: string, data: Data): Promise<Data> {
  const itemId = requireInventoryId(data.itemId);
  const amount = requireInt(data.amount, "amount", 1, 99);
  const item = (await loadOfficialMarket()).get(itemId);
  if (!item) {
    throw new HttpsError("not-found", "官方商棧沒有這項商品。");
  }

  const totalCost = item.price * amount;
  if (!Number.isSafeInteger(totalCost)) {
    throw new HttpsError("invalid-argument", "購買金額不合法。");
  }
  const ref = userRef(uid);
  const year = taipeiYear(new Date());
  const recordRef = oldWorldGoldRecordRef(uid, year);

  return db.runTransaction(async (transaction) => {
    const snapshots = item.currency === "old_world_gold" ?
      await transaction.getAll(ref, recordRef) :
      [await transaction.get(ref)];
    const snapshot = snapshots[0];
    const user = userData(snapshot);
    const inventory = asInventory(user.inventory);
    incrementInventory(inventory, item.itemId, amount);

    let nextCoin = safeInt(user.coin);
    let nextGold = safeInt(user.old_world_gold);
    if (item.currency === "old_world_gold") {
      if (nextGold < totalCost) {
        throw new HttpsError(
          "failed-precondition",
          `舊世金不足，需要 ${totalCost} 枚。`,
        );
      }
      nextGold -= totalCost;
      writeUserEconomy(transaction, ref, {
        oldWorldGold: nextGold,
        inventory,
      });
      appendOldWorldGoldRecord(
        transaction,
        snapshots[1],
        recordRef,
        {
          uid,
          year,
          category: "official_market_purchase",
          amount: totalCost,
          metadata: {
            item_id: item.itemId,
            item_count: amount,
            unit_price: item.price,
          },
        },
      );
    } else {
      if (nextCoin < totalCost) {
        throw new HttpsError(
          "failed-precondition",
          `站緣幣不足，需要 ${totalCost} 枚。`,
        );
      }
      nextCoin -= totalCost;
      writeUserEconomy(transaction, ref, {coin: nextCoin, inventory});
    }

    return {
      coin: nextCoin,
      old_world_gold: nextGold,
      inventory,
      item_id: item.itemId,
      amount,
      currency: item.currency,
    };
  });
}

type ValhallaBanner = {
  id: string;
  name: string;
  isLimited: boolean;
  limitedIds: string[];
  standardIds: string[];
};

function activeValhallaBanner(
  bannerId: string,
  official: Data,
): ValhallaBanner {
  if (bannerId === "standard_banner_01") {
    return {
      id: bannerId,
      name: "歲月長河",
      isLimited: false,
      limitedIds: [],
      standardIds: ["basketball_boy", "ballerina", "dame"],
    };
  }
  const now = new Date();
  const banners = Array.isArray(official.active_banners) ?
    official.active_banners :
    [];
  for (const raw of banners) {
    const map = asObject(raw);
    if (map.id !== bannerId) continue;
    const startsAt = timestampToDate(map.start_time);
    const endsAt = timestampToDate(map.end_time);
    if (
      startsAt === null ||
      endsAt === null ||
      now < startsAt ||
      now >= endsAt
    ) {
      break;
    }
    const limitedIds = validStringIds(map.limited_ids);
    const standardIds = validStringIds(map.standard_ids);
    if (limitedIds.length === 0 && standardIds.length === 0) break;
    return {
      id: bannerId,
      name: typeof map.name === "string" ? map.name : "限定祈願",
      isLimited: true,
      limitedIds,
      standardIds,
    };
  }
  throw new HttpsError("failed-precondition", "此卡池目前不可使用。");
}

async function performValhallaGacha(uid: string, data: Data): Promise<Data> {
  const bannerId = requireId(data.bannerId, "bannerId", 120);
  const pulls = requireInt(data.pulls, "pulls", 1, 10);
  if (pulls !== 1 && pulls !== 10) {
    throw new HttpsError("invalid-argument", "只允許單抽或十連抽。");
  }
  const now = new Date();
  const year = taipeiYear(now);
  const ref = userRef(uid);
  const historyRef = ref.collection("valhalla_record").doc(bannerId);
  const officialRef = db.collection("official").doc("valhalla");
  const recordRef = oldWorldGoldRecordRef(uid, year);
  return db.runTransaction(async (transaction) => {
    const [snapshot, historySnapshot, officialSnapshot, recordSnapshot] =
      await transaction.getAll(ref, historyRef, officialRef, recordRef);
    const current = userData(snapshot);
    const banner = activeValhallaBanner(
      bannerId,
      officialSnapshot.data() ?? {},
    );
    const totalCost = pulls * 5;
    const oldWorldGold = Math.max(0, safeInt(current.old_world_gold));
    if (oldWorldGold < totalCost) {
      throw new HttpsError(
        "failed-precondition",
        "Insufficient Old World Gold!",
      );
    }
    const inventory = asInventory(current.inventory);
    const ownedFragments: Record<string, Set<number>> = {};
    for (const avatarId of [...banner.limitedIds, ...banner.standardIds]) {
      const raw = inventory[`[avatar_memory]${avatarId}`];
      ownedFragments[avatarId] = new Set(
        Array.isArray(raw) ?
          raw.filter(
            (value): value is number =>
              typeof value === "number" &&
              Number.isSafeInteger(value) &&
              value >= 1 &&
              value <= 50,
          ) :
          [],
      );
    }
    let pityCounter = Math.max(
      0,
      safeInt(historySnapshot.data()?.pity_counter),
    );
    const results: Data[] = [];
    for (let index = 0; index < pulls; index += 1) {
      pityCounter += 1;
      const pityPool = banner.isLimited ?
        banner.limitedIds :
        banner.standardIds;
      let avatarId: string;
      let fragmentIndex: number;
      let isEpic = false;
      let isPity = false;
      if (pityCounter >= 5 && pityPool.length > 0) {
        isPity = true;
        isEpic = banner.isLimited;
        const candidates = pityPool.filter(
          (id) => (ownedFragments[id]?.size ?? 0) < 50,
        );
        const pool = candidates.length > 0 ? candidates : pityPool;
        avatarId = pool[randomInt(0, pool.length)];
        const owned = ownedFragments[avatarId] ?? new Set<number>();
        const missing = Array.from(
          {length: 50},
          (_, value) => value + 1,
        ).filter((value) => !owned.has(value));
        fragmentIndex = missing.length > 0 ?
          missing[randomInt(0, missing.length)] :
          randomInt(1, 51);
        pityCounter = 0;
      } else {
        const useLimited =
          banner.isLimited &&
          banner.limitedIds.length > 0 &&
          randomInt(0, 1000000) < 500000;
        const pool = useLimited ?
          banner.limitedIds :
          banner.standardIds;
        if (pool.length === 0) {
          throw new HttpsError("failed-precondition", "卡池沒有可抽取項目。");
        }
        avatarId = pool[randomInt(0, pool.length)];
        fragmentIndex = randomInt(1, 51);
        isEpic = useLimited;
      }
      const key = `[avatar_memory]${avatarId}`;
      const owned = ownedFragments[avatarId] ?? new Set<number>();
      const duplicate = owned.has(fragmentIndex);
      if (duplicate) {
        incrementInventory(inventory, "[material]valhalla_echo", 1);
      } else {
        owned.add(fragmentIndex);
        ownedFragments[avatarId] = owned;
        inventory[key] = [...owned].sort((a, b) => a - b);
      }
      results.push({
        avatarId,
        fragmentId: fragmentIndex,
        isEpic,
        isPity,
        isDuplicate: duplicate,
        convertedItemId: duplicate ? "[material]valhalla_echo" : null,
        timestamp: now.toISOString(),
      });
    }
    const nextGold = oldWorldGold - totalCost;
    writeUserEconomy(transaction, ref, {
      oldWorldGold: nextGold,
      inventory,
    });
    appendOldWorldGoldRecord(transaction, recordSnapshot, recordRef, {
      uid,
      year,
      category: "valhalla_gacha",
      amount: totalCost,
      metadata: {banner_id: banner.id, banner_name: banner.name, pulls},
    });
    const history = {
      pity_counter: pityCounter,
      last_pull_time: admin.firestore.FieldValue.serverTimestamp(),
      pull_logs: admin.firestore.FieldValue.arrayUnion(...results),
    };
    if (historySnapshot.exists) transaction.update(historyRef, history);
    else transaction.set(historyRef, history);
    return {results, old_world_gold: nextGold, inventory};
  });
}

type GuardianBanner = {
  id: string;
  name: string;
  limited: boolean;
  featuredIds: string[];
  standardIds: string[];
};

function activeGuardianBanner(
  bannerId: string,
  official: Data,
): GuardianBanner {
  if (bannerId === "guardian_standard_01") {
    return {
      id: bannerId,
      name: "眾神低語",
      limited: false,
      featuredIds: [],
      standardIds: ["konohanasakuya_hime", "caishen"],
    };
  }
  const now = new Date();
  const banners = Array.isArray(official.active_banners) ?
    official.active_banners :
    [];
  for (const raw of banners) {
    const map = asObject(raw);
    if (map.id !== bannerId) continue;
    const startsAt = timestampToDate(map.start_time);
    const endsAt = timestampToDate(map.end_time);
    if (
      startsAt === null ||
      endsAt === null ||
      now < startsAt ||
      now >= endsAt
    ) {
      break;
    }
    const featuredIds = validStringIds(map.limited_ids);
    const standardIds = validStringIds(map.standard_ids)
      .filter((id) => !featuredIds.includes(id));
    if (featuredIds.length === 0 && standardIds.length === 0) break;
    return {
      id: bannerId,
      name: typeof map.name === "string" ? map.name : "神聖祈願",
      limited: true,
      featuredIds,
      standardIds,
    };
  }
  throw new HttpsError("failed-precondition", "此卡池目前不可使用。");
}

async function performGuardianGacha(uid: string, data: Data): Promise<Data> {
  const bannerId = requireId(data.bannerId, "bannerId", 120);
  const pulls = requireInt(data.pulls, "pulls", 1, 10);
  if (pulls !== 1 && pulls !== 10) {
    throw new HttpsError("invalid-argument", "只允許單抽或十連抽。");
  }
  const year = taipeiYear(new Date());
  const ref = userRef(uid);
  const historyRef = ref.collection("guardian").doc(bannerId);
  const officialRef = db.collection("official").doc("guardian");
  const recordRef = oldWorldGoldRecordRef(uid, year);
  return db.runTransaction(async (transaction) => {
    const [snapshot, historySnapshot, officialSnapshot, recordSnapshot] =
      await transaction.getAll(ref, historyRef, officialRef, recordRef);
    const current = userData(snapshot);
    const banner = activeGuardianBanner(
      bannerId,
      officialSnapshot.data() ?? {},
    );
    const inventory = asInventory(current.inventory);
    let nextGold = Math.max(0, safeInt(current.old_world_gold));
    if (banner.limited) {
      const cost = 10 * pulls;
      if (nextGold < cost) {
        throw new HttpsError(
          "failed-precondition",
          `舊世金不足，需要 ${cost} 枚。`,
        );
      }
      nextGold -= cost;
    } else {
      decrementInventory(
        inventory,
        "[item]prayer_talisman",
        pulls,
        `祈願符不足，需要 ${pulls} 枚。`,
      );
    }
    let pityCounter = Math.max(
      0,
      safeInt(historySnapshot.data()?.pity_counter),
    );
    const results: Data[] = [];
    for (let index = 0; index < pulls; index += 1) {
      pityCounter += 1;
      const isPity = pityCounter >= 80;
      const winsGuardian =
        isPity || randomInt(0, 1000000) < 10000;
      if (!winsGuardian) {
        incrementInventory(inventory, "[item]charm", 1);
        results.push({
          type: "item",
          item_id: "[item]charm",
          amount: 1,
          timestamp: new Date().toISOString(),
        });
        continue;
      }
      let pool: string[];
      if (!banner.limited) {
        pool = banner.standardIds;
      } else if (isPity) {
        if (banner.featuredIds.length === 0) {
          throw new HttpsError(
            "failed-precondition",
            "限定卡池沒有機率 UP 守護神。",
          );
        }
        pool = banner.featuredIds;
      } else if (banner.featuredIds.length === 0) {
        pool = banner.standardIds;
      } else if (banner.standardIds.length === 0) {
        pool = banner.featuredIds;
      } else {
        pool = randomInt(0, 1000000) < 700000 ?
          banner.featuredIds :
          banner.standardIds;
      }
      if (pool.length === 0) {
        throw new HttpsError("failed-precondition", "守護神卡池為空。");
      }
      const guardianId = pool[randomInt(0, pool.length)];
      const summonItemId = `[item]guardian_summon_${guardianId}`;
      const isFeatured = banner.featuredIds.includes(guardianId);
      incrementInventory(inventory, summonItemId, 1);
      results.push({
        type: "guardian_summon",
        guardian_id: guardianId,
        item_id: summonItemId,
        is_pity: isPity,
        is_featured: isFeatured,
        timestamp: new Date().toISOString(),
      });
      if (!banner.limited || isFeatured) pityCounter = 0;
    }
    writeUserEconomy(transaction, ref, {
      oldWorldGold: banner.limited ? nextGold : undefined,
      inventory,
    });
    if (banner.limited) {
      appendOldWorldGoldRecord(transaction, recordSnapshot, recordRef, {
        uid,
        year,
        category: "guardian_gacha",
        amount: 10 * pulls,
        metadata: {banner_id: banner.id, banner_name: banner.name, pulls},
      });
    }
    const historyData = historySnapshot.data() ?? {};
    const existingPullLogs = Array.isArray(historyData.pull_logs)
      ? historyData.pull_logs
      : Array.isArray(historyData.last_results)
      ? historyData.last_results
      : [];
    const history = {
      banner_id: banner.id,
      banner_name: banner.name,
      pity_counter: pityCounter,
      total_pulls: admin.firestore.FieldValue.increment(pulls),
      last_pull_at: admin.firestore.FieldValue.serverTimestamp(),
      last_results: results,
      pull_logs: [...existingPullLogs, ...results],
    };
    if (historySnapshot.exists) transaction.update(historyRef, history);
    else transaction.set(historyRef, {...history, total_pulls: pulls});
    return {results, old_world_gold: nextGold, inventory};
  });
}

async function updateRV(uid: string, data: Data): Promise<Data> {
  const requestedComponents = validateRVComponents(data.components);
  const baseRevision = requireInt(data.baseRevision, "baseRevision", 0, Number.MAX_SAFE_INTEGER - 1);
  const mutationId = requireId(data.mutationId, "mutationId", 80);
  const digest = createHash("sha256").update(JSON.stringify({
    baseRevision,
    components: requestedComponents,
  })).digest("hex");
  const rvRef = userRef(uid).collection("rv").doc("status");
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(rvRef);
    const current = snapshot.data();
    if (current && (current.schemaVersion !== 1 || !Number.isSafeInteger(current.revision))) {
      throw new HttpsError("failed-precondition", "房車版本不相容，請更新 App。");
    }
    if (current?.lastMutationId === mutationId) {
      if (current.lastMutationDigest !== digest) throw new HttpsError("invalid-argument", "交易識別碼已使用。");
      return {status: current};
    }
    if ((current?.revision ?? 0) !== baseRevision) {
      throw new HttpsError("aborted", "房車已在另一裝置更新，請重新載入後再編輯。");
    }
    // 無法辨識的舊內容必須拒絕修改，不能默默丟棄保管中的資源。
    const previous = current ? validateRVComponents(current.components) : [];
    const previousById = new Map(previous.map((component) => [component.id, component]));
    // 佈置交易不能直接改寫成長值；同一花盆保留後端目前植物狀態。
    const components = requestedComponents.map((component) => {
      const previousComponent = previousById.get(component.id);
      if (component.kind === "flowerpot") {
        const {plant: _submittedPlant, ...layout} = component;
        return previousComponent?.kind === "flowerpot" && previousComponent.plant ?
          {...layout, plant: previousComponent.plant} : layout;
      }
      // 舊版 App 不會提交留言板文字；保留後端現值，避免舊裝置
      // 編輯其他家具時意外清空主人已設定的黑板內容。
      if (component.kind === "message_board" &&
          previousComponent?.kind === "message_board") {
        return {
          ...component,
          ...(component.messageBoardText === undefined &&
            typeof previousComponent.messageBoardText === "string" ?
            {messageBoardText: previousComponent.messageBoardText} : {}),
          ...(component.messageBoardTextAlignment === undefined &&
            previousComponent.messageBoardTextAlignment !== undefined ?
            {messageBoardTextAlignment: previousComponent.messageBoardTextAlignment} : {}),
        };
      }
      return component;
    });
    const delta = rvRecordDelta(previous, components);
    const decorationDelta = rvDecorationDelta(previous, components);
    let inventory: Inventory | undefined;
    let ownerName = current?.ownerName;
    {
      const user = await transaction.get(userRef(uid));
      const owner = userData(user);
      ownerName = typeof owner.userName === "string" ? owner.userName : "旅人";
      if (owner.isBanned === true && (!timestampToDate(owner.banExpiresAt) || timestampToDate(owner.banExpiresAt)!.getTime() > Date.now())) {
        throw new HttpsError("permission-denied", "目前無法編輯房車。");
      }
      inventory = asInventory(owner.inventory);
      const ownedAvatarIds = new Set(
        (Array.isArray(owner.avatars) ? owner.avatars : [])
          .filter((value): value is string => typeof value === "string")
          .map((value) => value.replace(/^\[selected\]/, "")),
      );
      for (const component of components) {
        if (component.kind === "avatar_projector" && component.avatarId &&
            !ownedAvatarIds.has(component.avatarId)) {
          throw new HttpsError("failed-precondition", "尚未擁有這個英靈投影。");
        }
      }
      const addedIds = [...delta].filter(([, amount]) => amount > 0).map(([id]) => id);
      const artifacts = addedIds.length ? await transaction.getAll(...addedIds.map((id) => db.collection("artifacts").doc(id))) : [];
      for (const artifact of artifacts) {
        if (!artifact.exists || artifact.data()?.craftType !== "vinyl") {
          throw new HttpsError("failed-precondition", "找不到這張黑膠，未變更背包。");
        }
      }
      for (const [id, amount] of delta) {
        const key = `[collectable]vinyl_${id}`;
        if (amount > 0) decrementInventory(inventory, key, amount, "背包中的黑膠數量不足。");
        else incrementInventory(inventory, key, -amount);
      }
      for (const [inventoryId, amount] of decorationDelta) {
        if (amount > 0) {
          decrementInventory(inventory, inventoryId, amount, "背包中的裝飾數量不足。");
        } else {
          incrementInventory(inventory, inventoryId, -amount);
        }
      }
    }
    const status = {
      schemaVersion: 1, revision: baseRevision + 1, components, ownerName,
      wallStyle: typeof current?.wallStyle === "string" ? current.wallStyle : "muted_green_wall_v1",
      floorStyle: typeof current?.floorStyle === "string" ? current.floorStyle : "aged_wood_floor_v1",
      lastMutationId: mutationId, lastMutationDigest: digest,
      updatedAt: admin.firestore.Timestamp.now(),
    };
    if (inventory && (delta.size > 0 || decorationDelta.size > 0)) {
      writeUserEconomy(transaction, userRef(uid), {inventory});
    }
    transaction.set(rvRef, status);
    return {status};
  });
}

const rvPlantDefinitions: Record<RVPlantSpecies, {
  maturity: number; seedId: string; materialId: string;
}> = {
  red_rose: {
    maturity: 30,
    seedId: "[item]red_rose_seed",
    materialId: "[material]red_rose",
  },
  lily: {
    maturity: 40,
    seedId: "[item]lily_seed",
    materialId: "[material]lily",
  },
  hyacinth: {
    maturity: 80,
    seedId: "[item]hyacinth_seed",
    materialId: "[material]hyacinth",
  },
  sunflower: {
    maturity: 80,
    seedId: "[item]sunflower_seed",
    materialId: "[material]sunflower",
  },
  carnation: {
    maturity: 90,
    seedId: "[item]carnation_seed",
    materialId: "[material]carnation",
  },
  red_spider_lily: {
    maturity: 100,
    seedId: "[item]red_spider_lily_seed",
    materialId: "[material]red_spider_lily",
  },
  pink_tulip: {
    maturity: 60,
    seedId: "[item]pink_tulip_seed",
    materialId: "[material]pink_tulip",
  },
  calla_lily: {
    maturity: 70,
    seedId: "[item]calla_lily_seed",
    materialId: "[material]calla_lily",
  },
};

function requireRVPlantSpecies(value: unknown): RVPlantSpecies {
  if (value === "red_rose" || value === "lily" ||
      value === "hyacinth" || value === "sunflower" ||
      value === "carnation" || value === "red_spider_lily" ||
      value === "pink_tulip" || value === "calla_lily") return value;
  throw new HttpsError("invalid-argument", "不支援的植物種類。");
}

function rvHalfYearKey(date: Date): string {
  const taipei = new Date(date.getTime() + 8 * 60 * 60 * 1000);
  const year = taipei.getUTCFullYear();
  const half = taipei.getUTCMonth() < 6 ? "01" : "07";
  return `${year}_${half}`;
}

function rvPlantActorKey(instanceId: string, uid: string): string {
  return createHash("sha256").update(`${instanceId}:${uid}`).digest("hex");
}

function rvPlantIsDead(
  plant: {plantedAt: admin.firestore.Timestamp; lastWateredAt?: admin.firestore.Timestamp},
  now: Date,
): boolean {
  const lastCare = plant.lastWateredAt ?? plant.plantedAt;
  return now.getTime() >= lastCare.toMillis() + 7 * 24 * 60 * 60 * 1000;
}

function rvUserIsBanned(data: Data, now: Date): boolean {
  if (data.isBanned !== true) return false;
  const expiresAt = timestampToDate(data.banExpiresAt);
  return expiresAt === null || expiresAt.getTime() > now.getTime();
}

function rvActorName(data: Data): string {
  const value = data.userName;
  if (typeof value !== "string" || value.trim().length === 0) return "旅人";
  return value.trim().slice(0, 120);
}

async function rvVisit(uid: string, data: Data): Promise<Data> {
  const ownerUid = requireId(data.ownerUid, "ownerUid", 128);
  if (uid === ownerUid) return {recorded: false};
  const rvRef = userRef(ownerUid).collection("rv").doc("status");
  const actorRef = userRef(uid);
  const ownerRef = userRef(ownerUid);
  const ownerBlockRef = blockListRef(ownerUid);
  const actorBlockRef = blockListRef(uid);
  const now = new Date();
  const nowTimestamp = admin.firestore.Timestamp.fromDate(now);
  const bucket = rvHalfYearKey(now);
  const dayKey = taipeiDateKey(now);
  const historyRef = userRef(ownerUid)
    .collection("rv")
    .doc("history")
    .collection("guest_interactions")
    .doc(bucket);

  return db.runTransaction(async (transaction) => {
    const [rvSnapshot, actorSnapshot, ownerSnapshot, ownerBlockSnapshot,
      actorBlockSnapshot, historySnapshot] = await transaction.getAll(
      rvRef, actorRef, ownerRef, ownerBlockRef, actorBlockRef, historyRef,
    );
    const rvData = rvSnapshot.data();
    if (!rvData || rvData.schemaVersion !== 1) {
      throw new HttpsError("failed-precondition", "找不到可訪問的房車。");
    }
    const actorData = userData(actorSnapshot);
    const ownerData = userData(ownerSnapshot);
    if (rvUserIsBanned(actorData, now) || rvUserIsBanned(ownerData, now)) {
      throw new HttpsError("permission-denied", "目前無法訪問這間房車。");
    }
    if (blockedUidSet(ownerBlockSnapshot.data()?.block_list).has(uid) ||
        blockedUidSet(actorBlockSnapshot.data()?.block_list).has(ownerUid)) {
      throw new HttpsError("permission-denied", "無法訪問這間房車。");
    }

    const historyData = historySnapshot.data() ?? {};
    const visitActorKeys = historyData.visitDay === dayKey &&
      Array.isArray(historyData.visitActorKeys) ?
      historyData.visitActorKeys.filter((value): value is string =>
        typeof value === "string") : [];
    const actorKey = createHash("sha256")
      .update(`${dayKey}:${uid}`)
      .digest("hex");
    if (visitActorKeys.includes(actorKey)) return {recorded: false};
    const events = Array.isArray(historyData.events) ? historyData.events : [];
    const nextHistory = {
      ownerUid,
      bucket,
      visitDay: dayKey,
      visitActorKeys: [...visitActorKeys, actorKey].slice(-1000),
      events: [...events, {
        actorUid: uid,
        actorName: rvActorName(actorData),
        type: "visit",
        at: nowTimestamp,
      }].slice(-1000),
      updatedAt: nowTimestamp,
    };
    if (historySnapshot.exists) transaction.update(historyRef, nextHistory);
    else transaction.set(historyRef, nextHistory);
    return {recorded: true};
  });
}

async function rvPlantAction(uid: string, data: Data): Promise<Data> {
  const ownerUid = requireId(data.ownerUid, "ownerUid", 128);
  const componentId = requireId(data.componentId, "componentId", 80);
  const mutationId = requireId(data.mutationId, "mutationId", 80);
  const action = requireString(data.action, "action", 20);
  if (!["plant", "water", "fertilize", "harvest", "remove"].includes(action)) {
    throw new HttpsError("invalid-argument", "不支援的花盆操作。");
  }
  const rvRef = userRef(ownerUid).collection("rv").doc("status");
  const actorRef = userRef(uid);
  const ownerRef = userRef(ownerUid);
  const ownerBlockRef = blockListRef(ownerUid);
  const actorBlockRef = blockListRef(uid);
  const now = new Date();
  const nowTimestamp = admin.firestore.Timestamp.fromDate(now);
  const historyRef = userRef(ownerUid)
    .collection("rv")
    .doc("history")
    .collection("guest_interactions")
    .doc(rvHalfYearKey(now));

  return db.runTransaction(async (transaction) => {
    const refs = uid === ownerUid ?
      [rvRef, ownerRef, ownerBlockRef] :
      [rvRef, actorRef, ownerRef, ownerBlockRef, actorBlockRef];
    const snapshots = await transaction.getAll(...refs);
    const rvSnapshot = snapshots[0];
    const actorSnapshot = snapshots[1];
    const ownerSnapshot = uid === ownerUid ? snapshots[1] : snapshots[2];
    const ownerBlockSnapshot = uid === ownerUid ? snapshots[2] : snapshots[3];
    const actorBlockSnapshot = uid === ownerUid ? null : snapshots[4];
    const historySnapshot = uid !== ownerUid &&
      (action === "water" || action === "fertilize") ?
      await transaction.get(historyRef) : null;
    const current = rvSnapshot.data();
    if (!current || current.schemaVersion !== 1 ||
        !Number.isSafeInteger(current.revision)) {
      throw new HttpsError("failed-precondition", "找不到可互動的房車。");
    }
    const recentMutations = Array.isArray(current.recentPlantMutations) ?
      current.recentPlantMutations.filter((value): value is string =>
        typeof value === "string") : [];
    if (recentMutations.includes(mutationId)) return {status: current};

    const actorData = userData(actorSnapshot);
    const ownerData = userData(ownerSnapshot);
    if (rvUserIsBanned(actorData, now) || rvUserIsBanned(ownerData, now)) {
      throw new HttpsError("permission-denied", "目前無法使用花盆。");
    }
    if (uid !== ownerUid &&
        (blockedUidSet(ownerBlockSnapshot.data()?.block_list).has(uid) ||
          blockedUidSet(actorBlockSnapshot?.data()?.block_list).has(ownerUid))) {
      throw new HttpsError("permission-denied", "無法與這間房車互動。");
    }

    const components = validateRVComponents(current.components);
    const componentIndex = components.findIndex((component) =>
      component.id === componentId && component.kind === "flowerpot");
    if (componentIndex < 0) {
      throw new HttpsError("not-found", "找不到這個花盆。");
    }
    const component = components[componentIndex];
    let plant = component.plant;
    const ownerOnly = action === "plant" || action === "harvest" ||
      action === "remove";
    if (ownerOnly && uid !== ownerUid) {
      throw new HttpsError("permission-denied", "只有房車主人可以進行這個操作。");
    }

    let actorInventory: Inventory | null = null;
    let ownerInventory: Inventory | null = null;
    let interactionType: "water" | "fertilize" | null = null;
    if (action === "plant") {
      if (plant) throw new HttpsError("failed-precondition", "花盆已經有植物。");
      const species = requireRVPlantSpecies(data.species);
      const definition = rvPlantDefinitions[species];
      ownerInventory = asInventory(ownerData.inventory);
      decrementInventory(ownerInventory, definition.seedId, 1, "背包中沒有這種種子。");
      plant = {
        instanceId: randomUUID().replace(/-/g, ""),
        species,
        growth: 0,
        plantedAt: nowTimestamp,
        wateredActors: [],
        fertilizedActors: [],
      };
    } else {
      if (!plant) throw new HttpsError("failed-precondition", "花盆目前沒有植物。");
      const definition = rvPlantDefinitions[plant.species];
      const isDead = rvPlantIsDead(plant, now);
      const isMature = plant.growth >= definition.maturity;
      const actorKey = rvPlantActorKey(plant.instanceId, uid);
      const dayKey = taipeiDateKey(now).replace(
        /^(\d{4})(\d{2})(\d{2})$/,
        "$1_$2_$3",
      );
      if (action === "water") {
        if (isDead || isMature) {
          throw new HttpsError("failed-precondition", "這株植物目前不能澆水。");
        }
        const wateredActors = plant.waterDay === dayKey ?
          [...plant.wateredActors] : [];
        if (wateredActors.includes(actorKey)) {
          throw new HttpsError("already-exists", "今天已經澆過水了。");
        }
        wateredActors.push(actorKey);
        plant = {
          ...plant,
          growth: Math.min(definition.maturity, plant.growth + 1),
          lastWateredAt: nowTimestamp,
          waterDay: dayKey,
          wateredActors,
        };
        interactionType = "water";
      } else if (action === "fertilize") {
        if (isDead || isMature) {
          throw new HttpsError("failed-precondition", "這株植物目前不能施肥。");
        }
        if (plant.waterDay !== dayKey || !plant.wateredActors.includes(actorKey)) {
          throw new HttpsError("failed-precondition", "請先在今天替植物澆水。");
        }
        if (plant.fertilizedActors.includes(actorKey)) {
          throw new HttpsError("already-exists", "你已經替這株植物施過肥了。");
        }
        actorInventory = asInventory(actorData.inventory);
        decrementInventory(actorInventory, "[item]fertilizer", 1, "背包中沒有肥料。");
        plant = {
          ...plant,
          growth: Math.min(definition.maturity, plant.growth + 10),
          fertilizedActors: [...plant.fertilizedActors, actorKey],
        };
        interactionType = "fertilize";
      } else if (action === "harvest") {
        // 成熟值是採收的唯一條件。成熟後不再因最後澆水時間而阻擋採收，
        // 避免前端顯示可採收、後端卻將同一株成熟植物判為枯萎。
        if (!isMature) {
          throw new HttpsError("failed-precondition", "這株植物還不能採收。");
        }
        ownerInventory = asInventory(ownerData.inventory);
        incrementInventory(ownerInventory, definition.materialId, 1);
        plant = undefined;
      } else if (action === "remove") {
        if (!isDead) {
          throw new HttpsError("failed-precondition", "只有枯萎植物可以剷除。");
        }
        plant = undefined;
      }
    }

    components[componentIndex] = {
      ...component,
      ...(plant ? {plant} : {}),
    };
    if (!plant) delete components[componentIndex].plant;
    const status = {
      ...current,
      revision: (current.revision as number) + 1,
      components,
      recentPlantMutations: [...recentMutations, mutationId].slice(-100),
      updatedAt: nowTimestamp,
    };
    if (ownerInventory) {
      writeUserEconomy(transaction, ownerRef, {inventory: ownerInventory});
    }
    if (actorInventory) {
      writeUserEconomy(transaction, actorRef, {inventory: actorInventory});
    }
    if (interactionType && uid !== ownerUid) {
      const historyData = historySnapshot?.data() ?? {};
      const events = Array.isArray(historyData.events) ? historyData.events : [];
      const nextHistory = {
        ownerUid,
        bucket: rvHalfYearKey(now),
        events: [...events, {
          actorUid: uid,
          actorName: rvActorName(actorData),
          componentId,
          plantInstanceId: component.plant?.instanceId ?? plant?.instanceId,
          targetItemId: rvPlantDefinitions[component.plant!.species].materialId,
          type: interactionType,
          at: nowTimestamp,
        }].slice(-1000),
        updatedAt: nowTimestamp,
      };
      if (historySnapshot?.exists) transaction.update(historyRef, nextHistory);
      else transaction.set(historyRef, nextHistory);
    }
    transaction.set(rvRef, status);
    return {status};
  });
}

async function rvMessageBoardPost(uid: string, data: Data): Promise<Data> {
  const ownerUid = requireId(data.ownerUid, "ownerUid", 128);
  if (uid === ownerUid) {
    throw new HttpsError("permission-denied", "留言板只開放訪客留言。");
  }
  const text = requireString(data.text, "text", 120);
  if (text.length === 0 ||
      /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/.test(text)) {
    throw new HttpsError("invalid-argument", "留言內容不正確。");
  }
  const now = new Date();
  const nowTimestamp = admin.firestore.Timestamp.fromDate(now);
  const dayKey = taipeiDateKey(now);
  const year = dayKey.substring(0, 4);
  const rvRef = userRef(ownerUid).collection("rv").doc("status");
  const actorRef = userRef(uid);
  const ownerRef = userRef(ownerUid);
  const ownerBlockRef = blockListRef(ownerUid);
  const actorBlockRef = blockListRef(uid);
  const historyRef = userRef(ownerUid)
    .collection("rv")
    .doc("history")
    .collection("message_board")
    .doc(year);

  return db.runTransaction(async (transaction) => {
    const [rvSnapshot, actorSnapshot, ownerSnapshot, ownerBlockSnapshot,
      actorBlockSnapshot, historySnapshot] = await transaction.getAll(
      rvRef, actorRef, ownerRef, ownerBlockRef, actorBlockRef, historyRef,
    );
    const rvData = rvSnapshot.data();
    if (!rvData || rvData.schemaVersion !== 1) {
      throw new HttpsError("failed-precondition", "找不到可留言的房車。");
    }
    const components = validateRVComponents(rvData.components);
    if (!components.some((component) => component.kind === "message_board")) {
      throw new HttpsError("failed-precondition", "房車目前沒有留言板。");
    }
    const actorData = userData(actorSnapshot);
    const ownerData = userData(ownerSnapshot);
    if (rvUserIsBanned(actorData, now) || rvUserIsBanned(ownerData, now)) {
      throw new HttpsError("permission-denied", "目前無法使用留言板。");
    }
    if (blockedUidSet(ownerBlockSnapshot.data()?.block_list).has(uid) ||
        blockedUidSet(actorBlockSnapshot.data()?.block_list).has(ownerUid)) {
      throw new HttpsError("permission-denied", "無法在這間房車留言。");
    }
    const history = historySnapshot.data() ?? {};
    const dailyActorKeys = history.messageDay === dayKey &&
      Array.isArray(history.dailyActorKeys) ?
      history.dailyActorKeys.filter((value): value is string =>
        typeof value === "string") : [];
    const actorDayKey = createHash("sha256")
      .update(`${dayKey}:${uid}`)
      .digest("hex");
    if (dailyActorKeys.includes(actorDayKey)) {
      throw new HttpsError("already-exists", "今天已經在這塊留言板留過言了。");
    }
    const message = {
      id: randomUUID().replace(/-/g, ""),
      actorUid: uid,
      actorName: rvActorName(actorData),
      text,
      at: nowTimestamp,
    };
    const messages = Array.isArray(history.messages) ? history.messages : [];
    const nextHistory = {
      ownerUid,
      year,
      messageDay: dayKey,
      dailyActorKeys: [...dailyActorKeys, actorDayKey].slice(-1000),
      messages: [...messages, message].slice(-1000),
      updatedAt: nowTimestamp,
    };
    if (historySnapshot.exists) transaction.update(historyRef, nextHistory);
    else transaction.set(historyRef, nextHistory);
    return {message};
  });
}

async function halloweenStatus(uid: string): Promise<Data> {
  const config = await loadHalloweenConfig();
  requireHalloweenAvailable(config, new Date());
  const [userSnapshot, playerSnapshot] = await Promise.all([
    userRef(uid).get(),
    halloweenPlayerRef(uid).get(),
  ]);
  const inventory = asInventory(userData(userSnapshot).inventory);
  return halloweenStatusPayload(
    halloweenPlayerData(playerSnapshot.data()),
    inventory,
  );
}

async function campusExplorationStatus(uid: string): Promise<Data> {
  const config = await loadCampusExplorationConfig();
  requireCampusExplorationAvailable(config, new Date());
  const snapshot = await campusExplorationRef().get();
  const claimedCampusIds = [...config.campuses.keys()].filter((campusId) =>
    claimedCampusUids(snapshot.data(), campusId).includes(uid),
  );
  return {claimedCampusIds};
}

async function claimCampusExplorationReward(
  uid: string,
  data: Data,
): Promise<Data> {
  const config = await loadCampusExplorationConfig();
  requireCampusExplorationActive(config, new Date());
  const campusId = requireId(data.campusId, "campusId", 40);
  const campus = config.campuses.get(campusId);
  if (!campus) {
    throw new HttpsError("invalid-argument", "校園資料不合法。");
  }

  const campusStationIds = await loadCampusStationIds(campus);
  const ref = userRef(uid);
  const historyRef = ref.collection("history").doc("station_history");
  const eventRef = campusExplorationRef();

  return db.runTransaction(async (transaction) => {
    const [userSnapshot, historySnapshot, eventSnapshot] =
      await transaction.getAll(ref, historyRef, eventRef);
    const claimedUids = claimedCampusUids(eventSnapshot.data(), campusId);
    if (claimedUids.includes(uid)) {
      throw new HttpsError("already-exists", "這個校園的獎勵已經領取過了。");
    }

    const visitedIds = stationHistoryIds(historySnapshot.data());
    let visitedCount = 0;
    for (const stationId of campusStationIds) {
      if (visitedIds.has(stationId)) visitedCount += 1;
    }
    const requiredCount = Math.ceil(
      campusStationIds.size * config.requiredProgressPercent / 100,
    );
    if (visitedCount < requiredCount) {
      throw new HttpsError(
        "failed-precondition",
        `探索進度尚未達 ${config.requiredProgressPercent}%。`,
      );
    }

    const current = userData(userSnapshot);
    const inventory = asInventory(current.inventory);
    incrementInventory(inventory, campus.rewardItemId, 1);
    writeUserEconomy(transaction, ref, {inventory});

    const claimUpdate = {
      [campusId]: admin.firestore.FieldValue.arrayUnion(uid),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (eventSnapshot.exists) transaction.update(eventRef, claimUpdate);
    else transaction.set(eventRef, {schemaVersion: 1, ...claimUpdate});

    return {
      campusId,
      rewardItemId: campus.rewardItemId,
      visitedCount,
      totalCount: campusStationIds.size,
    };
  });
}

async function halloweenRecordAction(uid: string, data: Data): Promise<Data> {
  const config = await loadHalloweenConfig();
  const now = new Date();
  requireHalloweenActive(config, now);
  const action = requireId(data.action, "action", 80);
  const stationId = data.stationId === undefined ? null :
    requireId(data.stationId, "stationId", 120);
  const playerRef = halloweenPlayerRef(uid);
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const [userSnapshot, playerSnapshot] = await transaction.getAll(ref, playerRef);
    const current = userData(userSnapshot);
    const inventory = asInventory(current.inventory);
    const result = applyHalloweenEnergy(
      playerSnapshot.data(),
      action,
      stationId,
      now,
    );
    let grantedCandy = 0;
    if (!result.alreadyRecorded && action === "daily_check_in") {
      grantedCandy = config.dailyCandy;
      incrementInventory(inventory, halloweenRedCandyId, grantedCandy);
      writeUserEconomy(transaction, ref, {inventory});
    }
    if (!result.alreadyRecorded) {
      writeHalloweenPlayer(
        transaction,
        playerRef,
        playerSnapshot.exists,
        result.player,
      );
    }
    return {
      ...halloweenStatusPayload(result.player, inventory),
      addedEnergy: result.addedEnergy,
      alreadyRecorded: result.alreadyRecorded,
      grantedCandy,
    };
  });
}

async function halloweenClaimFires(uid: string): Promise<Data> {
  const config = await loadHalloweenConfig();
  const now = new Date();
  requireHalloweenAvailable(config, now);
  const playerRef = halloweenPlayerRef(uid);
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const [userSnapshot, playerSnapshot] = await transaction.getAll(ref, playerRef);
    const current = userData(userSnapshot);
    const inventory = asInventory(current.inventory);
    const player = halloweenPlayerData(playerSnapshot.data());
    const earnedLevels = Math.floor(
      safeInt(player.halloweenEnergy) / config.fireEnergyStep,
    );
    const claimedLevels = safeInt(player.claimedFireLevels);
    const claimable = Math.max(0, earnedLevels - claimedLevels);
    if (claimable <= 0) {
      throw new HttpsError("failed-precondition", "目前沒有可領取的萬聖鬼火。");
    }
    incrementInventory(inventory, halloweenWispId, claimable);
    const nextPlayer = {...player, claimedFireLevels: earnedLevels};
    writeUserEconomy(transaction, ref, {inventory});
    writeHalloweenPlayer(transaction, playerRef, playerSnapshot.exists, nextPlayer);
    return halloweenStatusPayload(nextPlayer, inventory);
  });
}

async function halloweenClaimBadge(uid: string): Promise<Data> {
  const config = await loadHalloweenConfig();
  const now = new Date();
  requireHalloweenAvailable(config, now);
  const playerRef = halloweenPlayerRef(uid);
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const [userSnapshot, playerSnapshot] = await transaction.getAll(ref, playerRef);
    const current = userData(userSnapshot);
    const inventory = asInventory(current.inventory);
    const player = halloweenPlayerData(playerSnapshot.data());
    if (player.pumpkinBadgeClaimed === true) {
      throw new HttpsError("already-exists", "南瓜徽章已經領取過了。");
    }
    if (safeInt(player.blueCandyReceived) < config.badgeCandyRequired) {
      throw new HttpsError("failed-precondition", "收到的糖果數量尚未達成。");
    }
    const badges = Array.isArray(current.badges) ?
      current.badges.filter((item): item is string => typeof item === "string") : [];
    const badgeValue = `${halloweenBadgeId}_${taipeiDateKey(now)}`;
    if (!badges.some((value) =>
      value.replace(/^\[selected\]/, "").startsWith(`${halloweenBadgeId}_`)
    )) {
      transaction.update(ref, {badges: [...badges, badgeValue]});
    }
    const nextPlayer = {...player, pumpkinBadgeClaimed: true};
    writeHalloweenPlayer(transaction, playerRef, playerSnapshot.exists, nextPlayer);
    return halloweenStatusPayload(nextPlayer, inventory);
  });
}

async function halloweenBuyItem(uid: string, data: Data): Promise<Data> {
  const config = await loadHalloweenConfig();
  const now = new Date();
  requireHalloweenAvailable(config, now);
  const itemId = requireInventoryId(data.itemId);
  const shopItem = config.shopItems.get(itemId);
  if (!shopItem) throw new HttpsError("invalid-argument", "活動商店沒有這項物品。");
  const playerRef = halloweenPlayerRef(uid);
  const ref = userRef(uid);
  return db.runTransaction(async (transaction) => {
    const [userSnapshot, playerSnapshot] = await transaction.getAll(ref, playerRef);
    const current = userData(userSnapshot);
    const inventory = asInventory(current.inventory);
    const player = halloweenPlayerData(playerSnapshot.data());
    const purchased = Array.isArray(player.purchasedOnceItems) ?
      player.purchasedOnceItems.filter((value): value is string =>
        typeof value === "string") : [];
    if (shopItem.purchaseOnce && purchased.includes(itemId)) {
      throw new HttpsError("already-exists", "這項限定物品已經兌換過了。");
    }
    decrementInventory(inventory, halloweenWispId, shopItem.price, "萬聖鬼火不足。");
    incrementInventory(inventory, itemId, 1);
    const nextPlayer = {
      ...player,
      purchasedOnceItems: shopItem.purchaseOnce ? [...purchased, itemId] : purchased,
    };
    writeUserEconomy(transaction, ref, {inventory});
    writeHalloweenPlayer(transaction, playerRef, playerSnapshot.exists, nextPlayer);
    return halloweenStatusPayload(nextPlayer, inventory);
  });
}

async function halloweenCreateMessage(uid: string, data: Data): Promise<Data> {
  const config = await loadHalloweenConfig();
  const now = new Date();
  requireHalloweenActive(config, now);
  const stationId = requireId(data.stationId, "stationId", 120);
  const ref = userRef(uid);
  const playerRef = halloweenPlayerRef(uid);
  const messageRef = db.collection("stations").doc(stationId)
    .collection("messages")
    .doc(`${Date.now()}_${randomUUID().replace(/-/g, "").substring(0, 8)}`);
  return db.runTransaction(async (transaction) => {
    const [snapshot, playerSnapshot] = await transaction.getAll(ref, playerRef);
    const current = userData(snapshot);
    const player = halloweenPlayerData(playerSnapshot.data());
    const dayKey = taipeiDateKey(now);
    const dailyActions = asObject(player.dailyActions);
    const actions = Array.isArray(dailyActions[dayKey])
      ? (dailyActions[dayKey] as unknown[]).filter(
        (item): item is string => typeof item === "string",
      )
      : [];
    const messageToken = `halloween_trick_or_treat_message:${stationId}`;
    if (actions.includes(messageToken)) {
      throw new HttpsError(
        "already-exists",
        "今天已經在這個站點發送過不給糖就搗蛋了。",
      );
    }
    const energy = applyHalloweenEnergy(player, "chat_message", stationId, now);
    const energyActions = asObject(energy.player.dailyActions);
    const nextActions = Array.isArray(energyActions[dayKey])
      ? (energyActions[dayKey] as unknown[]).filter(
        (item): item is string => typeof item === "string",
      )
      : [];
    const nextPlayer = {
      ...energy.player,
      dailyActions: {
        [dayKey]: [...nextActions, messageToken],
      },
    };
    writeHalloweenPlayer(
      transaction,
      playerRef,
      playerSnapshot.exists,
      nextPlayer,
    );
    transaction.set(messageRef, {
      messageId: messageRef.id,
      messageType: "halloween_trick_or_treat",
      text: "不給糖就搗蛋",
      senderId: uid,
      senderName: typeof current.userName === "string" ? current.userName : "過客",
      senderImgUrl: optionalString(current.imgUrl, 2000),
      senderTitle: selectedProfileValue(current.titles, 120),
      senderAvatar: selectedProfileValue(current.avatars, 120),
      senderBadge: selectedProfileValue(current.badges, 140),
      sentTime: admin.firestore.FieldValue.serverTimestamp(),
      halloweenResponses: {},
    });
    return {messageId: messageRef.id, addedEnergy: energy.addedEnergy};
  });
}

async function halloweenRespond(uid: string, data: Data): Promise<Data> {
  const config = await loadHalloweenConfig();
  const now = new Date();
  requireHalloweenActive(config, now);
  const stationId = requireId(data.stationId, "stationId", 120);
  const messageId = requireString(data.messageId, "messageId", 180);
  const response = requireId(data.response, "response", 20);
  if (response !== "give" && response !== "trick") {
    throw new HttpsError("invalid-argument", "回應不合法。");
  }
  const stationRef = db.collection("stations").doc(stationId);
  const messageRef = stationRef.collection("messages").doc(messageId);
  const responderRef = userRef(uid);
  const responderPlayerRef = halloweenPlayerRef(uid);
  const statusRef = stationRef.collection("station_status").doc("status");
  return db.runTransaction(async (transaction) => {
    const messageSnapshot = await transaction.get(messageRef);
    const message = messageSnapshot.data();
    if (!message || message.messageType !== "halloween_trick_or_treat") {
      throw new HttpsError("not-found", "找不到這則不給糖就搗蛋訊息。");
    }
    const authorUid = requireId(message.senderId, "senderId", 128);
    if (authorUid === uid) {
      throw new HttpsError("permission-denied", "不能回應自己發出的訊息。");
    }
    const responses = halloweenResponseMap(message.halloweenResponses);
    const legacyResponse = asObject(message.halloweenResponse);
    const legacyResponderUid = legacyResponse.responderUid;
    const legacyResponseType = legacyResponse.type;
    if (
      typeof legacyResponderUid === "string" &&
      (legacyResponseType === "give" || legacyResponseType === "trick") &&
      responses[legacyResponderUid] === undefined
    ) {
      responses[legacyResponderUid] = legacyResponse;
    }
    if (responses[uid] !== undefined) {
      throw new HttpsError("already-exists", "你已經回應過這則訊息了。");
    }
    const authorPlayerRef = halloweenPlayerRef(authorUid);
    const [responderSnapshot, responderPlayerSnapshot, authorPlayerSnapshot,
      statusSnapshot] = await transaction.getAll(
      responderRef,
      responderPlayerRef,
      authorPlayerRef,
      statusRef,
    );
    const responder = userData(responderSnapshot);
    const inventory = asInventory(responder.inventory);
    let authorPlayer = halloweenPlayerData(authorPlayerSnapshot.data());
    if (response === "give") {
      decrementInventory(inventory, halloweenRedCandyId, 1, "紅色糖果不足。");
      authorPlayer = {
        ...authorPlayer,
        blueCandyReceived: safeInt(authorPlayer.blueCandyReceived) + 1,
      };
      writeUserEconomy(transaction, responderRef, {inventory});
      writeHalloweenPlayer(
        transaction,
        authorPlayerRef,
        authorPlayerSnapshot.exists,
        authorPlayer,
      );
    }
    const energy = applyHalloweenEnergy(
      responderPlayerSnapshot.data(),
      "candy_response",
      null,
      now,
    );
    if (!energy.alreadyRecorded) {
      writeHalloweenPlayer(
        transaction,
        responderPlayerRef,
        responderPlayerSnapshot.exists,
        energy.player,
      );
    }
    let effectEndsAt: admin.firestore.Timestamp | null = null;
    if (response === "trick") {
      const status = statusSnapshot.data() ?? {};
      const events = asObject(status.events);
      const currentEvent = asObject(events[halloweenEventId]);
      const currentEnd = timestampToDate(currentEvent.effectEndsAt);
      const base = currentEnd && currentEnd > now ? currentEnd : now;
      effectEndsAt = admin.firestore.Timestamp.fromMillis(
        base.getTime() + 10 * 60 * 1000,
      );
      const update = {
        [`events.${halloweenEventId}`]: {
          effectEndsAt,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
      };
      if (statusSnapshot.exists) transaction.update(statusRef, update);
      else transaction.set(statusRef, {events: {[halloweenEventId]: update[`events.${halloweenEventId}`]}});
    }
    transaction.update(messageRef, {
      halloweenResponses: {
        ...responses,
        [uid]: {
          type: response,
          responderUid: uid,
          respondedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
      },
    });
    return {
      response,
      effectEndsAt: effectEndsAt?.toMillis(),
      blueCandyReceived: safeInt(authorPlayer.blueCandyReceived),
      redCandy: countInInventory(inventory, halloweenRedCandyId),
      addedEnergy: energy.addedEnergy,
    };
  });
}

export const executeEconomyTransaction = onCall(
  {
    timeoutSeconds: 60,
    memory: "256MiB",
    maxInstances: 10,
  },
  async (request) => {
    const uid = requireAuthUid(request.auth ?? undefined);
    const data = asObject(request.data);
    const operation = requireString(data.operation, "operation", 100);

    switch (operation) {
      case "campus_exploration_status":
        return campusExplorationStatus(uid);
      case "campus_exploration_claim":
        return claimCampusExplorationReward(uid, data);
      case "halloween_status":
        return halloweenStatus(uid);
      case "halloween_record_action":
        return halloweenRecordAction(uid, data);
      case "halloween_claim_fires":
        return halloweenClaimFires(uid);
      case "halloween_claim_badge":
        return halloweenClaimBadge(uid);
      case "halloween_buy_item":
        return halloweenBuyItem(uid, data);
      case "halloween_create_message":
        return halloweenCreateMessage(uid, data);
      case "halloween_respond":
        return halloweenRespond(uid, data);
      case "rv_update":
        return updateRV(uid, data);
      case "rv_owner_name": {
        const ownerId = requireId(data.ownerUid, "ownerUid", 128);
        const [owner, blockedByOwner, blockedByViewer] = await Promise.all([
          userRef(ownerId).get(), blockListRef(ownerId).get(), blockListRef(uid).get(),
        ]);
        if (blockedUidSet(blockedByOwner.data()?.block_list).has(uid) ||
            blockedUidSet(blockedByViewer.data()?.block_list).has(ownerId)) {
          throw new HttpsError("permission-denied", "無法查看這間房車。");
        }
        const name = userData(owner).userName;
        return {ownerName: typeof name === "string" ? name : "旅人"};
      }
      case "rv_plant_action":
        return rvPlantAction(uid, data);
      case "rv_visit":
        return rvVisit(uid, data);
      case "rv_message_board_post":
        return rvMessageBoardPost(uid, data);
      case "exchange_paint_bottle":
        return exchangePaintBottle(uid, data);
      case "daily_check_in":
        return dailyCheckIn(uid);
      case "reward_mascot_feed_coin":
        return rewardMascotFeedCoin(uid, data);
      case "tune_radio":
        return tuneRadio(uid, data);
      case "deduct_coffee_coin":
        return deductCoffeeCoin(uid, data);
      case "consume_game_resources":
        return consumeGameResources(uid, data);
      case "buy_house":
        return buyHouse(uid, data);
      case "claim_guardian_token":
        return claimGuardianToken(uid, data);
      case "summon_guardian":
        return summonGuardian(uid, data);
      case "change_civilization_character":
        return changeCivilizationCharacter(uid, data);
      case "claim_redeem_code":
        return claimRedeemCode(uid, data);
      case "claim_achievement_reward":
        return claimAchievementReward(uid, data);
      case "send_private_mail":
        return sendPrivateMail(uid, data);
      case "claim_market_reward":
        return claimMarketReward(uid, data);
      case "start_gathering":
        return startGathering(uid, data);
      case "harvest_gathering":
        return harvestGathering(uid, data);
      case "start_workshop_crafting":
        return startWorkshopCrafting(uid, data);
      case "harvest_workshop_slot":
        return harvestWorkshopSlot(uid, data);
      case "start_market_selling":
        return startMarketSelling(uid, data);
      case "buy_market_item":
        return buyMarketItem(uid, data);
      case "buy_official_market_item":
        return buyOfficialMarketItem(uid, data);
      case "create_station_proposal":
        return createStationProposal(uid, data);
      case "create_guardian_blessing":
        return createGuardianBlessing(uid, data);
      case "create_chat_feast":
        return createChatFeast(uid, data);
      case "finalize_vinyl":
        return finalizeVinyl(uid, data);
      case "grant_first_brew_material":
        return grantFirstBrewMaterial(uid, data);
      case "start_first_brew":
        return startFirstBrew(uid, data);
      case "claim_first_brew":
        return claimFirstBrew(uid, data);
      case "perform_valhalla_gacha":
        return performValhallaGacha(uid, data);
      case "perform_guardian_gacha":
        return performGuardianGacha(uid, data);
      default:
        throw new HttpsError("invalid-argument", "不支援的交易操作。");
    }
  },
);
