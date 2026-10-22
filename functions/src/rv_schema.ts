import {HttpsError} from "firebase-functions/v2/https";
import * as admin from "firebase-admin";

export type RVPlantSpecies = "red_rose" | "lily" | "hyacinth" | "sunflower";

export type RVComponentKind =
  "diary" | "turntable" | "flowerpot" | "message_board" |
  "lighthouse_model" | "jack_o_lantern";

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
  x: number; y: number; records: string[]; plant?: RVPlant;
};

type RVComponentSpec = {
  surface: RVSurface;
  width: number;
  depth: number;
  category: "functional" | "decoration";
  placementLimit?: number;
  inventoryId?: string;
};

const componentSpecs: Record<RVComponentKind, RVComponentSpec> = {
  diary: {
    surface: "floor", width: 3, depth: 2,
    category: "functional", placementLimit: 1,
  },
  turntable: {
    surface: "floor", width: 5, depth: 2,
    category: "functional", placementLimit: 1,
  },
  flowerpot: {
    surface: "floor", width: 2, depth: 2,
    category: "functional", placementLimit: 2,
  },
  message_board: {
    // 橫向留言板：橫 5 格、直 3 格。
    surface: "wall", width: 5, depth: 3,
    category: "functional", placementLimit: 1,
  },
  lighthouse_model: {
    surface: "floor", width: 2, depth: 1,
    category: "decoration", inventoryId: "[decoration]lighthouse_model",
  },
  jack_o_lantern: {
    surface: "floor", width: 2, depth: 2,
    category: "decoration", inventoryId: "[decoration]jack_o_lantern",
  },
};

const maturityGrowth: Record<RVPlantSpecies, number> = {
  red_rose: 30,
  lily: 40,
  hyacinth: 80,
  sunflower: 80,
};

function validatePlant(value: unknown): RVPlant {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new HttpsError("invalid-argument", "花盆植物資料不正確。");
  }
  const plant = value as Record<string, unknown>;
  const species = plant.species;
  if ((species !== "red_rose" && species !== "lily" &&
      species !== "hyacinth" && species !== "sunflower") ||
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
  return typeof value === "string" && value in componentSpecs;
}

export function validateRVComponents(value: unknown): RVComponent[] {
  if (!Array.isArray(value) || value.length > 35) {
    throw new HttpsError("invalid-argument", "房車物件數量超過上限。");
  }
  const ids = new Set<string>();
  const kindCounts = new Map<RVComponentKind, number>();
  let functionalCount = 0;
  let decorationCount = 0;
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
    const spec = componentSpecs[kind];
    if (c.surface !== spec.surface) {
      throw new HttpsError("invalid-argument", "房車物件放置表面不正確。");
    }
    ids.add(c.id);
    const nextKindCount = (kindCounts.get(kind) ?? 0) + 1;
    if (spec.placementLimit !== undefined &&
        nextKindCount > spec.placementLimit) {
      throw new HttpsError("invalid-argument", "已達該家具數量上限");
    }
    kindCounts.set(kind, nextKindCount);
    if (spec.category === "functional") functionalCount += 1;
    else decorationCount += 1;
    if (functionalCount > 5) {
      throw new HttpsError("invalid-argument", "最多放置五個功能槽。");
    }
    if (decorationCount > 30) {
      throw new HttpsError("invalid-argument", "房車裝飾最多放置三十個。");
    }
    const rowCount = spec.surface === "wall" ? 9 : 6;
    if (typeof c.x !== "number" || !Number.isInteger(c.x) ||
        c.x < 0 || c.x + spec.width > 24 ||
        typeof c.y !== "number" || !Number.isInteger(c.y) ||
        c.y < 0 || c.y + spec.depth > rowCount) {
      throw new HttpsError("invalid-argument", "家具超出房車範圍。");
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
    const plant = c.plant === undefined ? undefined : validatePlant(c.plant);
    return {
      id: c.id, kind, surface: spec.surface, x: c.x, y: c.y,
      records: [...c.records], ...(plant ? {plant} : {}),
    };
  });
  for (let i = 0; i < items.length; i++) {
    for (let j = i + 1; j < items.length; j++) {
      const a = items[i];
      const b = items[j];
      if (a.surface !== b.surface) continue;
      const aSpec = componentSpecs[a.kind];
      const bSpec = componentSpecs[b.kind];
      if (a.x < b.x + bSpec.width && a.x + aSpec.width > b.x &&
          a.y < b.y + bSpec.depth && a.y + aSpec.depth > b.y) {
        throw new HttpsError("invalid-argument", "同一表面的家具佔格不可重疊。");
      }
    }
  }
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
      const inventoryId = componentSpecs[component.kind].inventoryId;
      if (inventoryId) {
        delta.set(inventoryId, (delta.get(inventoryId) ?? 0) + sign);
      }
    }
  }
  return new Map([...delta].filter(([, amount]) => amount !== 0));
}
