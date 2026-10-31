import {HttpsError} from "firebase-functions/v2/https";
import * as admin from "firebase-admin";

export type RVPlantSpecies =
  "red_rose" | "lily" | "hyacinth" | "sunflower" |
  "carnation" | "red_spider_lily" | "pink_tulip" | "calla_lily";

// 房車家具定義由 Flutter inventory dictionary 管理；後端只保存前端
// 傳入的家具識別字串，不在這裡複製尺寸、分類或佔位規格。
export type RVComponentKind = string;

export type RVSurface = "wall" | "floor";

export type RVPlant = {
  instanceId: string;
  species: RVPlantSpecies;
  growth: number;
  plantedAt: admin.firestore.Timestamp;
  lastWateredAt?: admin.firestore.Timestamp;
  waterDay?: string;
  wateredActors: string[];
  fertilizedActors: string[];
};

export type RVComponent = {
  id: string; kind: RVComponentKind; surface: RVSurface;
  x: number; y: number; records: string[]; plant?: RVPlant; avatarId?: string;
  avatarEffectEnabled?: boolean;
  messageBoardText?: string;
  messageBoardTextAlignment?: "left" | "center" | "right";
};

const functionalComponentKinds = new Set([
  "diary", "turntable", "flowerpot", "message_board", "avatar_projector",
]);

const maturityGrowth: Record<RVPlantSpecies, number> = {
  red_rose: 30,
  lily: 40,
  hyacinth: 80,
  sunflower: 80,
  carnation: 90,
  red_spider_lily: 100,
  pink_tulip: 60,
  calla_lily: 70,
};

function validatePlant(value: unknown): RVPlant {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new HttpsError("invalid-argument", "花盆植物資料不正確。");
  }
  const plant = value as Record<string, unknown>;
  const species = plant.species;
  if ((species !== "red_rose" && species !== "lily" &&
      species !== "hyacinth" && species !== "sunflower" &&
      species !== "carnation" && species !== "red_spider_lily" &&
      species !== "pink_tulip" && species !== "calla_lily") ||
      typeof plant.instanceId !== "string" ||
      !/^[A-Za-z0-9_-]{1,80}$/.test(plant.instanceId) ||
      typeof plant.growth !== "number" ||
      !Number.isSafeInteger(plant.growth) ||
      plant.growth < 0 ||
      !(plant.plantedAt instanceof admin.firestore.Timestamp) ||
      (plant.lastWateredAt !== undefined &&
        !(plant.lastWateredAt instanceof admin.firestore.Timestamp)) ||
      (plant.waterDay !== undefined &&
        (typeof plant.waterDay !== "string" ||
          !/^\d{4}_\d{2}_\d{2}$/.test(plant.waterDay)))) {
    throw new HttpsError("invalid-argument", "花盆植物資料不正確。");
  }
  const wateredActors = plant.wateredActors;
  const fertilizedActors = plant.fertilizedActors;
  if (!Array.isArray(wateredActors) || !Array.isArray(fertilizedActors) ||
      wateredActors.length > 500 || fertilizedActors.length > 200 ||
      wateredActors.some((key) => typeof key !== "string" || !/^[a-f0-9]{64}$/.test(key)) ||
      fertilizedActors.some((key) => typeof key !== "string" || !/^[a-f0-9]{64}$/.test(key))) {
    throw new HttpsError("invalid-argument", "花盆互動資料不正確。");
  }
  return {
    instanceId: plant.instanceId,
    species,
    // 相容早期曾寫入超過成熟門檻的資料；任何後續交易都會把它
    // 正規化回該花種的成熟值，避免舊資料永久鎖住房車互動。
    growth: Math.min(plant.growth, maturityGrowth[species]),
    plantedAt: plant.plantedAt,
    ...(plant.lastWateredAt instanceof admin.firestore.Timestamp ?
      {lastWateredAt: plant.lastWateredAt} : {}),
    ...(typeof plant.waterDay === "string" ? {waterDay: plant.waterDay} : {}),
    wateredActors: [...wateredActors] as string[],
    fertilizedActors: [...fertilizedActors] as string[],
  };
}

function isRVComponentKind(value: unknown): value is RVComponentKind {
  return typeof value === "string" && /^[a-z][a-z0-9_]{1,63}$/.test(value);
}

export function validateRVComponents(value: unknown): RVComponent[] {
  // 前端限制 10 個功能槽與 50 個裝飾；後端只檢查總筆數與資料格式。
  if (!Array.isArray(value) || value.length > 60) {
    throw new HttpsError("invalid-argument", "房車物件數量超過上限。");
  }
  const ids = new Set<string>();
  const items: RVComponent[] = value.map((raw) => {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
      throw new HttpsError("invalid-argument", "房車物件格式不正確。");
    }
    const c = raw as Record<string, unknown>;
    if (typeof c.id !== "string" || !/^[A-Za-z0-9_-]{1,80}$/.test(c.id) ||
        ids.has(c.id) || !isRVComponentKind(c.kind)) {
      throw new HttpsError("invalid-argument", "不支援的房車物件。");
    }
    const kind = c.kind;
    if (c.surface !== "wall" && c.surface !== "floor") {
      throw new HttpsError("invalid-argument", "房車物件表面格式不正確。");
    }
    ids.add(c.id);
    if (typeof c.x !== "number" || !Number.isInteger(c.x) ||
        typeof c.y !== "number" || !Number.isInteger(c.y) ||
        !Number.isSafeInteger(c.x) || !Number.isSafeInteger(c.y)) {
      throw new HttpsError("invalid-argument", "房車物件座標格式不正確。");
    }
    if (!Array.isArray(c.records) || c.records.length > 5 ||
        c.records.some((id) => typeof id !== "string" ||
          !/^[A-Za-z0-9_-]{1,160}$/.test(id)) ||
        (kind !== "turntable" && c.records.length !== 0)) {
      throw new HttpsError("invalid-argument", "每台唱片機最多放入五張黑膠。");
    }
    if (c.plant !== undefined && kind !== "flowerpot") {
      throw new HttpsError("invalid-argument", "此房車物件不能種植植物。");
    }
    if (c.avatarId !== undefined &&
        (kind !== "avatar_projector" || typeof c.avatarId !== "string" ||
          !/^[A-Za-z0-9_-]{1,80}$/.test(c.avatarId))) {
      throw new HttpsError("invalid-argument", "英靈投影資料格式不正確。");
    }
    if (c.avatarEffectEnabled !== undefined &&
        (kind !== "avatar_projector" ||
          typeof c.avatarEffectEnabled !== "boolean")) {
      throw new HttpsError("invalid-argument", "英靈投影特效資料格式不正確。");
    }
    if (c.messageBoardText !== undefined &&
        (kind !== "message_board" ||
          typeof c.messageBoardText !== "string" ||
          c.messageBoardText.length > 5000 ||
          /[\u0000-\u0009\u000B\u000C\u000E-\u001F\u007F]/.test(c.messageBoardText))) {
      throw new HttpsError("invalid-argument", "留言板文字格式不正確。");
    }
    if (c.messageBoardTextAlignment !== undefined &&
        (kind !== "message_board" ||
          (c.messageBoardTextAlignment !== "left" &&
            c.messageBoardTextAlignment !== "center" &&
            c.messageBoardTextAlignment !== "right"))) {
      throw new HttpsError("invalid-argument", "留言板文字對齊格式不正確。");
    }
    const plant = c.plant === undefined ? undefined : validatePlant(c.plant);
    return {
      id: c.id, kind, surface: c.surface, x: c.x, y: c.y,
      records: [...c.records], ...(plant ? {plant} : {}),
      ...(typeof c.avatarId === "string" ? {avatarId: c.avatarId} : {}),
      ...(kind === "avatar_projector" ? {
        avatarEffectEnabled: typeof c.avatarEffectEnabled === "boolean" ?
          c.avatarEffectEnabled : true,
      } : {}),
      ...(typeof c.messageBoardText === "string" ?
        {messageBoardText: c.messageBoardText} : {}),
      ...(typeof c.messageBoardTextAlignment === "string" ?
        {messageBoardTextAlignment: c.messageBoardTextAlignment} : {}),
    };
  });
  return items;
}

/// 以實際保管數量計算差額；收回任何槽位都使用同一路徑歸還內容物。
export function rvRecordDelta(before: RVComponent[], after: RVComponent[]): Map<string, number> {
  const delta = new Map<string, number>();
  for (const [items, sign] of [[before, -1], [after, 1]] as const) {
    for (const c of items) for (const id of c.records) delta.set(id, (delta.get(id) ?? 0) + sign);
  }
  return new Map([...delta].filter(([, amount]) => amount !== 0));
}

/// 正值代表裝飾移入房車，必須從背包扣除；負值代表收回背包。
export function rvDecorationDelta(
  before: RVComponent[],
  after: RVComponent[],
): Map<string, number> {
  const delta = new Map<string, number>();
  for (const [items, sign] of [[before, -1], [after, 1]] as const) {
    for (const component of items) {
      if (functionalComponentKinds.has(component.kind)) continue;
      const inventoryId = "[decoration]" + component.kind;
      delta.set(inventoryId, (delta.get(inventoryId) ?? 0) + sign);
    }
  }
  return new Map([...delta].filter(([, amount]) => amount !== 0));
}
