import * as admin from "firebase-admin";

type JsonMap = Record<string, unknown>;

export type StationCoordinate = {
  latitude: number;
  longitude: number;
};

type StationCatalogCache = {
  expiresAt: number;
  stations: Map<string, StationCoordinate>;
};

const stationCatalogCacheMs = 6 * 60 * 60 * 1000;
let stationCatalogCache: StationCatalogCache | null = null;
let stationCatalogRequest: Promise<Map<string, StationCoordinate>> | null = null;

function objectValue(value: unknown): JsonMap {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as JsonMap
    : {};
}

function validNumber(value: unknown): number | null {
  const parsed = typeof value === "number" ? value :
    typeof value === "string" && value.trim() !== "" ? Number(value) : Number.NaN;
  return Number.isFinite(parsed) ? parsed : null;
}

function remoteConfigString(value: unknown): string | null {
  const parameter = objectValue(value);
  const defaultValue = objectValue(parameter.defaultValue);
  if (typeof defaultValue.value === "string" && defaultValue.value.trim() !== "") {
    return defaultValue.value;
  }
  for (const conditionalValue of Object.values(objectValue(parameter.conditionalValues))) {
    const raw = objectValue(conditionalValue).value;
    if (typeof raw === "string" && raw.trim() !== "") return raw;
  }
  return null;
}

function regionPaths(rawConfig: string): string[] {
  const decoded: unknown = JSON.parse(rawConfig);
  const items: unknown[] = [];
  if (Array.isArray(decoded)) {
    items.push(...decoded);
  } else {
    const root = objectValue(decoded);
    const nested = root.regions ?? root.items;
    if (Array.isArray(nested)) {
      items.push(...nested);
    } else {
      items.push(...Object.values(root));
    }
  }
  return [...new Set(items
    .map((item) => objectValue(item).jsonPath)
    .filter((value): value is string =>
      typeof value === "string" && value.trim() !== "",
    )
    .map((value) => value.trim()))];
}

async function downloadStationJson(jsonPath: string): Promise<string> {
  if (jsonPath.startsWith("https://") || jsonPath.startsWith("http://")) {
    const response = await fetch(jsonPath);
    if (!response.ok) throw new Error(`Station catalog HTTP ${response.status}`);
    return response.text();
  }

  let bucket = admin.storage().bucket();
  let objectPath = jsonPath.replace(/^\/+/, "");
  if (jsonPath.startsWith("gs://")) {
    const withoutScheme = jsonPath.slice("gs://".length);
    const separator = withoutScheme.indexOf("/");
    if (separator < 1) throw new Error("Invalid station catalog gs path");
    bucket = admin.storage().bucket(withoutScheme.slice(0, separator));
    objectPath = withoutScheme.slice(separator + 1);
  }
  const [bytes] = await bucket.file(objectPath).download();
  return bytes.toString("utf8");
}

function parseStations(raw: string, result: Map<string, StationCoordinate>): void {
  const decoded: unknown = JSON.parse(raw);
  const items = Array.isArray(decoded) ? decoded : [decoded];
  for (const item of items) {
    const station = objectValue(item);
    const id = typeof station.id === "string" ? station.id.trim() : "";
    const latitude = validNumber(station.lat);
    const longitude = validNumber(station.lon);
    if (
      id === "" ||
      latitude === null ||
      longitude === null ||
      latitude < 20 ||
      latitude > 27 ||
      longitude < 118 ||
      longitude > 123
    ) {
      continue;
    }
    result.set(id, {latitude, longitude});
  }
}

async function loadStationCatalog(): Promise<Map<string, StationCoordinate>> {
  const now = Date.now();
  if (stationCatalogCache && stationCatalogCache.expiresAt > now) {
    return stationCatalogCache.stations;
  }
  if (stationCatalogRequest) return stationCatalogRequest;

  const request = (async () => {
    const template = await admin.remoteConfig().getTemplate();
    const parameter = template.parameters["all_stations"] ??
      Object.values(template.parameterGroups ?? {})
        .map((group) => group.parameters["all_stations"])
        .find((value) => value !== undefined);
    const rawConfig = remoteConfigString(parameter);
    if (!rawConfig) throw new Error("Remote Config all_stations is empty");
    const paths = regionPaths(rawConfig);
    if (paths.length === 0) throw new Error("Remote Config all_stations has no jsonPath");

    const payloads = await Promise.all(paths.map(downloadStationJson));
    const stations = new Map<string, StationCoordinate>();
    for (const payload of payloads) parseStations(payload, stations);
    if (stations.size === 0) throw new Error("Station catalog contained no valid station");
    stationCatalogCache = {
      expiresAt: Date.now() + stationCatalogCacheMs,
      stations,
    };
    return stations;
  })();
  stationCatalogRequest = request;
  try {
    return await request;
  } finally {
    if (stationCatalogRequest === request) stationCatalogRequest = null;
  }
}

export async function stationCoordinateForId(
  stationId: string,
): Promise<StationCoordinate> {
  const coordinate = (await loadStationCatalog()).get(stationId);
  if (!coordinate) throw new Error("Station id was not found in authoritative catalog");
  return coordinate;
}
