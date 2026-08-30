type JsonMap = Record<string, unknown>;

export type WeatherCategory =
  | "temperature"
  | "precipitation"
  | "sky"
  | "humidity"
  | "wind"
  | "uv"
  | "stargazing"
  | "solar"
  | "visibility";

type SkyState = "clear" | "cloudy" | "overcast" | "unknown";
type StargazingState = "good" | "poor" | "unknown";
type SolarViewingState = "good" | "mixed" | "poor" | "unknown";
type SolarEvent = {
  type: "sunrise" | "sunset";
  at: Date;
  viewing: SolarViewingState;
};
export type WeatherConditionCode =
  | "clear"
  | "partlyCloudy"
  | "cloudy"
  | "overcast"
  | "rain"
  | "thunderstorm"
  | "fog"
  | "snow"
  | "hail"
  | "unknown";

export type HourlyWeatherForecast = {
  at: Date;
  temperatureC: number | null;
  condition: WeatherConditionCode;
  description: string | null;
  rainProbability: number | null;
  isDaytime: boolean;
};

export type WeatherContext = {
  datasetIds: string[];
  observedAt: Date | null;
  observationStationName: string | null;
  forecastLocationName: string | null;
  temperatureC: number | null;
  apparentTemperatureC: number | null;
  humidityPercent: number | null;
  windSpeedMs: number | null;
  futureWindSpeedMs: number | null;
  rainPast10MinMm: number | null;
  isRaining: boolean;
  currentRainKnown: boolean;
  nextRainProbability: number | null;
  maxRainProbability6h: number | null;
  weatherDescription: string | null;
  currentCondition: WeatherConditionCode;
  isDaytime: boolean;
  hourlyForecast: HourlyWeatherForecast[];
  skyState: SkyState;
  uvIndex: number | null;
  localHour: number;
  tonightTemperatureDropC: number | null;
  next24HourTemperatureRangeC: number | null;
  tonightWeatherDescription: string | null;
  tonightSkyState: SkyState;
  tonightRainProbability: number | null;
  tonightHumidityPercent: number | null;
  stargazing: StargazingState;
  solarEvent: SolarEvent | null;
  hasThunderRisk: boolean;
  hasFogRisk: boolean;
};

export type WeatherTemplate = {
  id: string;
  render: (context: WeatherContext) => string;
};

export type WeatherEvent = {
  id: string;
  category: WeatherCategory;
  priority: number;
  isBase: boolean;
  condition: (context: WeatherContext) => boolean;
  templates: readonly WeatherTemplate[];
};

export type SelectedWeatherEvent = {
  eventId: string;
  category: WeatherCategory;
  priority: number;
  templateId: string;
  text: string;
};

type CwaCacheEntry = {
  data?: JsonMap;
  etag?: string;
  expiresAt: number;
  inFlight?: Promise<JsonMap>;
};

type Positioned = {
  latitude: number;
  longitude: number;
};

type Observation = Positioned & {
  stationName: string | null;
  countyName: string | null;
  observedAt: Date | null;
  weather: string | null;
  temperatureC: number | null;
  humidityPercent: number | null;
  windSpeedMs: number | null;
};

type RainObservation = Positioned & {
  countyName: string | null;
  observedAt: Date | null;
  rainPast10MinMm: number | null;
};

type ForecastValue = {
  start: Date;
  end: Date | null;
  value: number | string;
};

type ForecastLocation = Positioned & {
  name: string | null;
  series: Map<string, ForecastValue[]>;
};

const cwaApiBase = "https://opendata.cwa.gov.tw/api/v1/rest/datastore";
const observationCacheMs = 45 * 60 * 1000;
const rainCacheMs = 10 * 60 * 1000;
const forecastCacheMs = 3 * 60 * 60 * 1000;
const cwaCaches = new Map<string, CwaCacheEntry>();
const countyForecastDataIds = new Map<string, {threeDay: string; oneWeek: string}>([
  ["宜蘭縣", {threeDay: "F-D0047-001", oneWeek: "F-D0047-003"}],
  ["桃園市", {threeDay: "F-D0047-005", oneWeek: "F-D0047-007"}],
  ["新竹縣", {threeDay: "F-D0047-009", oneWeek: "F-D0047-011"}],
  ["苗栗縣", {threeDay: "F-D0047-013", oneWeek: "F-D0047-015"}],
  ["彰化縣", {threeDay: "F-D0047-017", oneWeek: "F-D0047-019"}],
  ["南投縣", {threeDay: "F-D0047-021", oneWeek: "F-D0047-023"}],
  ["雲林縣", {threeDay: "F-D0047-025", oneWeek: "F-D0047-027"}],
  ["嘉義縣", {threeDay: "F-D0047-029", oneWeek: "F-D0047-031"}],
  ["屏東縣", {threeDay: "F-D0047-033", oneWeek: "F-D0047-035"}],
  ["臺東縣", {threeDay: "F-D0047-037", oneWeek: "F-D0047-039"}],
  ["花蓮縣", {threeDay: "F-D0047-041", oneWeek: "F-D0047-043"}],
  ["澎湖縣", {threeDay: "F-D0047-045", oneWeek: "F-D0047-047"}],
  ["基隆市", {threeDay: "F-D0047-049", oneWeek: "F-D0047-051"}],
  ["新竹市", {threeDay: "F-D0047-053", oneWeek: "F-D0047-055"}],
  ["嘉義市", {threeDay: "F-D0047-057", oneWeek: "F-D0047-059"}],
  ["臺北市", {threeDay: "F-D0047-061", oneWeek: "F-D0047-063"}],
  ["高雄市", {threeDay: "F-D0047-065", oneWeek: "F-D0047-067"}],
  ["新北市", {threeDay: "F-D0047-069", oneWeek: "F-D0047-071"}],
  ["臺中市", {threeDay: "F-D0047-073", oneWeek: "F-D0047-075"}],
  ["臺南市", {threeDay: "F-D0047-077", oneWeek: "F-D0047-079"}],
  ["連江縣", {threeDay: "F-D0047-081", oneWeek: "F-D0047-083"}],
  ["金門縣", {threeDay: "F-D0047-085", oneWeek: "F-D0047-087"}],
]);

function objectValue(value: unknown): JsonMap {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as JsonMap
    : {};
}

function arrayValue(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function validNumber(value: unknown): number | null {
  const parsed = typeof value === "number" ? value :
    typeof value === "string" && value.trim() !== "" ? Number(value) : Number.NaN;
  return Number.isFinite(parsed) && parsed > -90 ? parsed : null;
}

function precipitationNumber(value: unknown): number | null {
  if (typeof value === "string" && value.trim().toUpperCase() === "T") return 0.01;
  return validNumber(value);
}

function validText(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const text = value.trim();
  return text !== "" && text !== "-99" && text.toUpperCase() !== "X" ? text : null;
}

function validDate(value: unknown): Date | null {
  if (typeof value !== "string") return null;
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

async function fetchCwaDataset(
  dataId: string,
  apiKey: string,
  cacheMs: number,
): Promise<JsonMap> {
  const nowMs = Date.now();
  const current = cwaCaches.get(dataId);
  if (current?.data && current.expiresAt > nowMs) return current.data;
  if (current?.inFlight) return current.inFlight;

  const request = (async () => {
    const url = new URL(`${cwaApiBase}/${dataId}`);
    url.searchParams.set("format", "JSON");
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 20_000);
    try {
      const response = await fetch(url, {
        headers: {
          "Authorization": apiKey,
          ...(current?.etag ? {"If-None-Match": current.etag} : {}),
        },
        signal: controller.signal,
      });
      if (response.status === 304 && current?.data) {
        current.expiresAt = Date.now() + cacheMs;
        return current.data;
      }
      if (!response.ok) {
        throw new Error(`CWA ${dataId} HTTP ${response.status}`);
      }
      const raw: unknown = await response.json();
      const data = objectValue(raw);
      if (data.success !== true && data.success !== "true") {
        throw new Error(`CWA ${dataId} returned unsuccessful response`);
      }
      cwaCaches.set(dataId, {
        data,
        etag: response.headers.get("etag") ?? undefined,
        expiresAt: Date.now() + cacheMs,
      });
      return data;
    } finally {
      clearTimeout(timeout);
    }
  })();

  cwaCaches.set(dataId, {
    ...current,
    expiresAt: current?.expiresAt ?? 0,
    inFlight: request,
  });
  try {
    return await request;
  } finally {
    const latest = cwaCaches.get(dataId);
    if (latest?.inFlight === request) delete latest.inFlight;
  }
}

function wgs84Position(raw: JsonMap): Positioned | null {
  const geo = objectValue(raw.GeoInfo ?? raw.geoInfo);
  const coordinates = arrayValue(geo.Coordinates ?? geo.coordinates)
    .map(objectValue);
  const coordinate = coordinates.find((item) =>
    validText(item.CoordinateName ?? item.coordinateName)?.toUpperCase() === "WGS84",
  ) ?? coordinates[0] ?? {};
  const latitude = validNumber(
    coordinate.StationLatitude ?? coordinate.stationLatitude ?? raw.Latitude ?? raw.latitude,
  );
  const longitude = validNumber(
    coordinate.StationLongitude ?? coordinate.stationLongitude ?? raw.Longitude ?? raw.longitude,
  );
  return latitude === null || longitude === null ? null : {latitude, longitude};
}

function stationCountyName(raw: JsonMap): string | null {
  const geo = objectValue(raw.GeoInfo ?? raw.geoInfo);
  const value = validText(geo.CountyName ?? geo.countyName);
  return value?.replace(/^台/, "臺") ?? null;
}

function parseObservations(data: JsonMap): Observation[] {
  const records = objectValue(data.records);
  const rawStations = arrayValue(
    records.Station ?? records.station ?? records.Location ?? records.location,
  );
  const result: Observation[] = [];
  for (const rawStation of rawStations) {
    const station = objectValue(rawStation);
    const position = wgs84Position(station);
    if (!position) continue;
    const element = objectValue(station.WeatherElement ?? station.weatherElement);
    const obsTime = objectValue(station.ObsTime ?? station.obsTime);
    result.push({
      ...position,
      stationName: validText(station.StationName ?? station.stationName),
      countyName: stationCountyName(station),
      observedAt: validDate(obsTime.DateTime ?? obsTime.dateTime),
      weather: validText(element.Weather ?? element.weather),
      temperatureC: validNumber(element.AirTemperature ?? element.airTemperature),
      humidityPercent: validNumber(element.RelativeHumidity ?? element.relativeHumidity),
      windSpeedMs: validNumber(element.WindSpeed ?? element.windSpeed),
    });
  }
  return result;
}

function parseRainObservations(data: JsonMap): RainObservation[] {
  const records = objectValue(data.records);
  const rawStations = arrayValue(
    records.Station ?? records.station ?? records.Location ?? records.location,
  );
  const result: RainObservation[] = [];
  for (const rawStation of rawStations) {
    const station = objectValue(rawStation);
    const position = wgs84Position(station);
    if (!position) continue;
    const rainfall = objectValue(station.RainfallElement ?? station.rainfallElement);
    const past10 = objectValue(rainfall.Past10Min ?? rainfall.past10Min);
    const now = objectValue(rainfall.Now ?? rainfall.now);
    const obsTime = objectValue(station.ObsTime ?? station.obsTime);
    result.push({
      ...position,
      countyName: stationCountyName(station),
      observedAt: validDate(obsTime.DateTime ?? obsTime.dateTime),
      rainPast10MinMm: precipitationNumber(
        past10.Precipitation ?? past10.precipitation ??
          now.Precipitation ?? now.precipitation,
      ),
    });
  }
  return result;
}

function forecastElementKey(value: unknown): string | null {
  const name = validText(value);
  if (!name) return null;
  if (name === "T" || name === "溫度") return "temperature";
  if (name === "AT" || name.includes("體感溫度")) return "apparentTemperature";
  if (name === "RH" || name.includes("相對濕度")) return "humidity";
  if (name === "Wind" || name === "風速" || name.includes("風向風速")) return "wind";
  if (name.startsWith("PoP") || name.includes("降雨機率")) return "rainProbability";
  if (name === "Wx" || name === "天氣現象") return "weather";
  if (name === "UVI" || name.includes("紫外線")) return "uv";
  return null;
}

function forecastElementValue(key: string, raw: JsonMap): number | string | null {
  const values = arrayValue(raw.ElementValue ?? raw.elementValue).map(objectValue);
  const value = values[0] ?? {};
  switch (key) {
  case "temperature":
    return validNumber(value.Temperature ?? value.temperature);
  case "apparentTemperature":
    return validNumber(value.ApparentTemperature ?? value.apparentTemperature);
  case "humidity":
    return validNumber(value.RelativeHumidity ?? value.relativeHumidity);
  case "wind":
    return validNumber(value.WindSpeed ?? value.windSpeed);
  case "rainProbability":
    return validNumber(
      value.ProbabilityOfPrecipitation ?? value.probabilityOfPrecipitation,
    );
  case "weather":
    return validText(value.Weather ?? value.weather);
  case "uv":
    return validNumber(value.UVIndex ?? value.uvIndex);
  default:
    return null;
  }
}

function parseForecastLocations(data: JsonMap): ForecastLocation[] {
  const records = objectValue(data.records);
  const containers = arrayValue(records.Locations ?? records.locations);
  const rawLocations = containers.flatMap((raw) => {
    const container = objectValue(raw);
    return arrayValue(container.Location ?? container.location);
  });
  if (rawLocations.length === 0) {
    rawLocations.push(...arrayValue(records.Location ?? records.location));
  }

  const result: ForecastLocation[] = [];
  for (const rawLocation of rawLocations) {
    const location = objectValue(rawLocation);
    const latitude = validNumber(location.Latitude ?? location.latitude);
    const longitude = validNumber(location.Longitude ?? location.longitude);
    if (latitude === null || longitude === null) continue;
    const series = new Map<string, ForecastValue[]>();
    for (const rawElement of arrayValue(
      location.WeatherElement ?? location.weatherElement,
    )) {
      const element = objectValue(rawElement);
      const key = forecastElementKey(element.ElementName ?? element.elementName);
      if (!key) continue;
      const entries: ForecastValue[] = [];
      for (const rawTime of arrayValue(element.Time ?? element.time)) {
        const time = objectValue(rawTime);
        const start = validDate(
          time.DataTime ?? time.dataTime ?? time.StartTime ?? time.startTime,
        );
        const value = forecastElementValue(key, time);
        if (!start || value === null) continue;
        entries.push({
          start,
          end: validDate(time.EndTime ?? time.endTime),
          value,
        });
      }
      entries.sort((left, right) => left.start.getTime() - right.start.getTime());
      if (entries.length > 0) series.set(key, entries);
    }
    result.push({
      latitude,
      longitude,
      name: validText(location.LocationName ?? location.locationName),
      series,
    });
  }
  return result;
}

function radians(value: number): number {
  return value * Math.PI / 180;
}

function distanceKm(left: Positioned, right: Positioned): number {
  const earthRadiusKm = 6371;
  const dLat = radians(right.latitude - left.latitude);
  const dLon = radians(right.longitude - left.longitude);
  const a = Math.sin(dLat / 2) ** 2 +
    Math.cos(radians(left.latitude)) * Math.cos(radians(right.latitude)) *
    Math.sin(dLon / 2) ** 2;
  return earthRadiusKm * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function nearest<T extends Positioned>(
  values: readonly T[],
  target: Positioned,
  maximumDistanceKm = 100,
): T | null {
  let selected: T | null = null;
  let selectedDistance = Number.POSITIVE_INFINITY;
  for (const value of values) {
    const distance = distanceKm(value, target);
    if (distance < selectedDistance) {
      selected = value;
      selectedDistance = distance;
    }
  }
  return selectedDistance <= maximumDistanceKm ? selected : null;
}

function activeOrNext(
  values: readonly ForecastValue[],
  at: Date,
): ForecastValue | null {
  const atMs = at.getTime();
  return values.find((value) =>
    value.start.getTime() <= atMs &&
      (value.end === null || value.end.getTime() > atMs),
  ) ?? values.find((value) => value.start.getTime() >= atMs) ?? null;
}

function currentOrNearby(
  values: readonly ForecastValue[],
  at: Date,
): ForecastValue | null {
  const atMs = at.getTime();
  const active = values.find((value) =>
    value.start.getTime() <= atMs &&
      value.end !== null && value.end.getTime() > atMs,
  );
  if (active) return active;

  const maximumGapMs = 2 * 60 * 60 * 1000;
  let selected: ForecastValue | null = null;
  let selectedGapMs = Number.POSITIVE_INFINITY;
  for (const value of values) {
    const gapMs = Math.abs(value.start.getTime() - atMs);
    if (gapMs <= maximumGapMs && gapMs < selectedGapMs) {
      selected = value;
      selectedGapMs = gapMs;
    }
  }
  return selected;
}

function isRecentObservation(value: Date | null, now: Date): boolean {
  if (value === null) return false;
  const ageMs = now.getTime() - value.getTime();
  return ageMs >= -30 * 60 * 1000 && ageMs <= 2 * 60 * 60 * 1000;
}

function valuesInWindow(
  values: readonly ForecastValue[],
  start: Date,
  end: Date,
): ForecastValue[] {
  const startMs = start.getTime();
  const endMs = end.getTime();
  return values.filter((value) => {
    const valueStart = value.start.getTime();
    const valueEnd = value.end?.getTime() ?? valueStart;
    return valueStart < endMs && valueEnd >= startMs;
  });
}

function numericValues(values: readonly ForecastValue[]): number[] {
  return values
    .map((value) => typeof value.value === "number" ? value.value : Number.NaN)
    .filter(Number.isFinite);
}

function numericValue(value: ForecastValue | null): number | null {
  return value && typeof value.value === "number" ? value.value : null;
}

function textValue(value: ForecastValue | null): string | null {
  return value && typeof value.value === "string" ? value.value : null;
}

function skyState(description: string | null): SkyState {
  if (!description) return "unknown";
  if (description.startsWith("晴")) return "clear";
  if (description.startsWith("陰") || description.includes("陰天")) return "overcast";
  if (description.includes("多雲")) return "cloudy";
  if (description.includes("晴")) return "clear";
  if (description.includes("陰")) return "overcast";
  return "unknown";
}

function mentionsRain(description: string | null): boolean {
  return description !== null && /雨|雷雨|雪|雹/.test(description);
}

function weatherCondition(
  description: string | null,
  raining = false,
): WeatherConditionCode {
  if (description?.includes("雷") === true) return "thunderstorm";
  if (description?.includes("雹") === true) return "hail";
  if (description?.includes("雪") === true) return "snow";
  if (/霧|靄/.test(description ?? "")) return "fog";
  if (raining || description?.includes("雨") === true) return "rain";
  if (
    description?.includes("晴") === true &&
    /雲|陰/.test(description)
  ) return "partlyCloudy";
  if (description?.startsWith("晴") === true) return "clear";
  if (description?.includes("多雲") === true) return "cloudy";
  if (description?.includes("陰") === true) return "overcast";
  return "unknown";
}

function taipeiHour(value: Date): number {
  return new Date(value.getTime() + 8 * 60 * 60 * 1000).getUTCHours();
}

function dayOfYear(year: number, month: number, day: number): number {
  const start = Date.UTC(year, 0, 0);
  return Math.floor((Date.UTC(year, month, day) - start) / (24 * 60 * 60 * 1000));
}

function solarTimesForTaipeiDate(
  year: number,
  month: number,
  day: number,
  latitude: number,
  longitude: number,
): {sunrise: Date; sunset: Date} | null {
  const daysInYear = new Date(Date.UTC(year, 1, 29)).getUTCMonth() === 1
    ? 366
    : 365;
  const gamma = 2 * Math.PI / daysInYear *
    (dayOfYear(year, month, day) - 1);
  const equationOfTime = 229.18 * (
    0.000075 + 0.001868 * Math.cos(gamma) -
    0.032077 * Math.sin(gamma) - 0.014615 * Math.cos(2 * gamma) -
    0.040849 * Math.sin(2 * gamma)
  );
  const declination = 0.006918 - 0.399912 * Math.cos(gamma) +
    0.070257 * Math.sin(gamma) - 0.006758 * Math.cos(2 * gamma) +
    0.000907 * Math.sin(2 * gamma) - 0.002697 * Math.cos(3 * gamma) +
    0.00148 * Math.sin(3 * gamma);
  const latitudeRadians = radians(latitude);
  const zenithRadians = radians(90.833);
  const cosineHourAngle = Math.cos(zenithRadians) /
    (Math.cos(latitudeRadians) * Math.cos(declination)) -
    Math.tan(latitudeRadians) * Math.tan(declination);
  if (cosineHourAngle < -1 || cosineHourAngle > 1) return null;
  const hourAngle = Math.acos(cosineHourAngle) * 180 / Math.PI;
  const sunriseMinutesUtc = 720 - 4 * (longitude + hourAngle) - equationOfTime;
  const sunsetMinutesUtc = 720 - 4 * (longitude - hourAngle) - equationOfTime;
  const baseUtc = Date.UTC(year, month, day);
  return {
    sunrise: new Date(baseUtc + sunriseMinutesUtc * 60 * 1000),
    sunset: new Date(baseUtc + sunsetMinutesUtc * 60 * 1000),
  };
}

function isDaytimeAt(
  value: Date,
  latitude: number,
  longitude: number,
): boolean {
  const shifted = new Date(value.getTime() + 8 * 60 * 60 * 1000);
  const times = solarTimesForTaipeiDate(
    shifted.getUTCFullYear(),
    shifted.getUTCMonth(),
    shifted.getUTCDate(),
    latitude,
    longitude,
  );
  if (!times) {
    const hour = taipeiHour(value);
    return hour >= 6 && hour < 18;
  }
  return value.getTime() >= times.sunrise.getTime() &&
    value.getTime() < times.sunset.getTime();
}

function solarViewingAt(
  series: Map<string, ForecastValue[]>,
  at: Date,
): SolarViewingState {
  const description = textValue(forecastValueAt(
    series.get("weather") ?? [],
    at,
  ));
  const rainProbability = numericValue(forecastValueAt(
    series.get("rainProbability") ?? [],
    at,
  ));
  const condition = weatherCondition(description);
  if (
    rainProbability !== null && rainProbability >= 50 ||
    ["overcast", "rain", "thunderstorm", "fog", "snow", "hail"]
      .includes(condition)
  ) return "poor";
  if (
    condition === "clear" || condition === "partlyCloudy"
  ) {
    return rainProbability === null || rainProbability <= 20 ? "good" : "mixed";
  }
  if (condition === "cloudy" || (rainProbability ?? 0) >= 30) return "mixed";
  return "unknown";
}

function nextSolarEvent(
  now: Date,
  latitude: number,
  longitude: number,
  series: Map<string, ForecastValue[]>,
): SolarEvent | null {
  const shifted = new Date(now.getTime() + 8 * 60 * 60 * 1000);
  const year = shifted.getUTCFullYear();
  const month = shifted.getUTCMonth();
  const day = shifted.getUTCDate();
  const candidates: Array<{type: "sunrise" | "sunset"; at: Date}> = [];
  for (let offset = 0; offset <= 1; offset += 1) {
    const localDate = new Date(Date.UTC(year, month, day + offset));
    const times = solarTimesForTaipeiDate(
      localDate.getUTCFullYear(),
      localDate.getUTCMonth(),
      localDate.getUTCDate(),
      latitude,
      longitude,
    );
    if (!times) continue;
    candidates.push(
      {type: "sunrise", at: times.sunrise},
      {type: "sunset", at: times.sunset},
    );
  }
  const threeHoursMs = 3 * 60 * 60 * 1000;
  const selected = candidates
    .filter((event) => {
      const untilMs = event.at.getTime() - now.getTime();
      return untilMs >= 0 && untilMs <= threeHoursMs;
    })
    .sort((left, right) => left.at.getTime() - right.at.getTime())[0];
  return selected ? {
    ...selected,
    viewing: solarViewingAt(series, selected.at),
  } : null;
}

function taipeiTimeText(value: Date): string {
  const shifted = new Date(value.getTime() + 8 * 60 * 60 * 1000);
  return `${shifted.getUTCHours().toString().padStart(2, "0")}:` +
    shifted.getUTCMinutes().toString().padStart(2, "0");
}

function forecastValueAt(
  values: readonly ForecastValue[],
  at: Date,
): ForecastValue | null {
  const atMs = at.getTime();
  return values.find((value) =>
    value.start.getTime() <= atMs &&
      value.end !== null && value.end.getTime() > atMs,
  ) ?? values.find((value) => value.start.getTime() === atMs) ?? null;
}

function buildHourlyForecast(
  series: Map<string, ForecastValue[]>,
  now: Date,
  latitude: number,
  longitude: number,
): HourlyWeatherForecast[] {
  const hourMs = 60 * 60 * 1000;
  const firstHourMs = Math.floor(now.getTime() / hourMs) * hourMs + hourMs;
  return Array.from({length: 5}, (_, index) => {
    const at = new Date(firstHourMs + index * hourMs);
    const temperatureC = numericValue(forecastValueAt(
      series.get("temperature") ?? [],
      at,
    ));
    const description = textValue(forecastValueAt(
      series.get("weather") ?? [],
      at,
    ));
    const rainProbability = numericValue(forecastValueAt(
      series.get("rainProbability") ?? [],
      at,
    ));
    return {
      at,
      temperatureC,
      condition: weatherCondition(description),
      description,
      rainProbability,
      isDaytime: isDaytimeAt(at, latitude, longitude),
    };
  });
}

function tonightWindow(now: Date): {start: Date; end: Date} {
  const shifted = new Date(now.getTime() + 8 * 60 * 60 * 1000);
  const year = shifted.getUTCFullYear();
  const month = shifted.getUTCMonth();
  const day = shifted.getUTCDate();
  const hour = shifted.getUTCHours();
  const localStart = hour < 6
    ? Date.UTC(year, month, day - 1, 18)
    : Date.UTC(year, month, day, 18);
  const localEnd = hour < 6
    ? Date.UTC(year, month, day, 6)
    : Date.UTC(year, month, day + 1, 6);
  const offset = 8 * 60 * 60 * 1000;
  return {start: new Date(localStart - offset), end: new Date(localEnd - offset)};
}

function maximum(values: readonly number[]): number | null {
  return values.length === 0 ? null : Math.max(...values);
}

function minimum(values: readonly number[]): number | null {
  return values.length === 0 ? null : Math.min(...values);
}

async function fetchForecastDataset(
  preferredId: string,
  fallbackId: string,
  apiKey: string,
): Promise<{id: string; data: JsonMap}> {
  try {
    return {
      id: preferredId,
      data: await fetchCwaDataset(preferredId, apiKey, forecastCacheMs),
    };
  } catch (error) {
    if (preferredId === fallbackId) throw error;
    return {
      id: fallbackId,
      data: await fetchCwaDataset(fallbackId, apiKey, forecastCacheMs),
    };
  }
}

export async function loadWeatherContext(args: {
  apiKey: string;
  latitude: number;
  longitude: number;
  now?: Date;
}): Promise<WeatherContext> {
  const now = args.now ?? new Date();
  const target = {latitude: args.latitude, longitude: args.longitude};
  const observationResults = await Promise.allSettled([
    fetchCwaDataset("O-A0001-001", args.apiKey, observationCacheMs),
    fetchCwaDataset("O-A0002-001", args.apiKey, rainCacheMs),
  ]);

  const observations = observationResults[0].status === "fulfilled"
    ? parseObservations(observationResults[0].value) : [];
  const rainObservations = observationResults[1].status === "fulfilled"
    ? parseRainObservations(observationResults[1].value) : [];
  const observation = nearest(
    observations.filter((item) => isRecentObservation(item.observedAt, now)),
    target,
  );
  const rainObservation = nearest(
    rainObservations.filter((item) => isRecentObservation(item.observedAt, now)),
    target,
  );
  const countyName = observation?.countyName ?? rainObservation?.countyName;
  const forecastIds = countyName === null || countyName === undefined
    ? null
    : countyForecastDataIds.get(countyName.replace(/^台/, "臺")) ?? null;
  const requestedThreeDayId = forecastIds?.threeDay ?? "F-D0047-089";
  const requestedOneWeekId = forecastIds?.oneWeek ?? "F-D0047-091";
  const forecastResults = await Promise.allSettled([
    fetchForecastDataset(
      requestedThreeDayId,
      "F-D0047-089",
      args.apiKey,
    ),
    fetchForecastDataset(
      requestedOneWeekId,
      "F-D0047-091",
      args.apiKey,
    ),
  ]);
  const forecastLocations = forecastResults[0].status === "fulfilled"
    ? parseForecastLocations(forecastResults[0].value.data) : [];
  const weeklyForecastLocations = forecastResults[1].status === "fulfilled"
    ? parseForecastLocations(forecastResults[1].value.data) : [];
  const forecast = nearest(forecastLocations, target);
  const weeklyForecast = nearest(weeklyForecastLocations, target);
  if (!observation && !rainObservation && !forecast && !weeklyForecast) {
    throw new Error("CWA datasets contained no usable location");
  }

  const series = forecast?.series ?? new Map<string, ForecastValue[]>();
  const weeklySeries = weeklyForecast?.series ??
    new Map<string, ForecastValue[]>();
  const currentTemperature = numericValue(
    currentOrNearby(series.get("temperature") ?? [], now),
  );
  const currentApparent = numericValue(
    currentOrNearby(series.get("apparentTemperature") ?? [], now),
  );
  const currentHumidity = numericValue(
    currentOrNearby(series.get("humidity") ?? [], now),
  );
  const currentWind = numericValue(
    currentOrNearby(series.get("wind") ?? [], now),
  );
  const currentWeather = textValue(
    currentOrNearby(series.get("weather") ?? [], now),
  );
  const currentUv = numericValue(
    currentOrNearby(weeklySeries.get("uv") ?? [], now),
  );
  const weatherDescription = observation?.weather ?? currentWeather;
  const rainPast10MinMm = rainObservation?.rainPast10MinMm ?? null;
  const currentRainKnown = rainPast10MinMm !== null ||
    (observation?.weather ?? null) !== null;
  const isRaining = (rainPast10MinMm !== null && rainPast10MinMm > 0) ||
    mentionsRain(observation?.weather ?? null);

  const next6Hours = new Date(now.getTime() + 6 * 60 * 60 * 1000);
  const next24Hours = new Date(now.getTime() + 24 * 60 * 60 * 1000);
  const rainNext6 = numericValues(valuesInWindow(
    series.get("rainProbability") ?? [], now, next6Hours,
  ));
  const nextRainProbability = numericValue(
    activeOrNext(series.get("rainProbability") ?? [], now),
  );
  const futureWind = numericValues(valuesInWindow(
    series.get("wind") ?? [], now, next6Hours,
  ));
  const next24Temperatures = numericValues(valuesInWindow(
    series.get("temperature") ?? [], now, next24Hours,
  ));
  const next6WeatherValues = valuesInWindow(
    series.get("weather") ?? [], now, next6Hours,
  );
  const next6WeatherDescriptions = next6WeatherValues
    .map((value) => typeof value.value === "string" ? value.value : null)
    .filter((value): value is string => value !== null);

  const tonight = tonightWindow(now);
  const tonightAnalysisStart = now.getTime() > tonight.start.getTime()
    ? now
    : tonight.start;
  const tonightTemperatures = numericValues(valuesInWindow(
    series.get("temperature") ?? [], tonightAnalysisStart, tonight.end,
  ));
  const tonightRain = numericValues(valuesInWindow(
    series.get("rainProbability") ?? [], tonightAnalysisStart, tonight.end,
  ));
  const tonightHumidity = numericValues(valuesInWindow(
    series.get("humidity") ?? [], tonightAnalysisStart, tonight.end,
  ));
  const tonightWeatherValues = valuesInWindow(
    series.get("weather") ?? [], tonightAnalysisStart, tonight.end,
  );
  const tonightWeatherDescription = textValue(
    tonightWeatherValues.find((value) => typeof value.value === "string") ?? null,
  );
  const tonightSky = skyState(tonightWeatherDescription);
  const tonightWeatherDescriptions = tonightWeatherValues
    .map((value) => typeof value.value === "string" ? value.value : null)
    .filter((value): value is string => value !== null);
  const tonightSkyStates = tonightWeatherDescriptions
    .map(skyState)
    .filter((state) => state !== "unknown");
  const tonightRainProbability = maximum(tonightRain);
  const tonightHumidityPercent = maximum(tonightHumidity);
  const tonightThunder = tonightWeatherDescriptions.some((value) =>
    value.includes("雷"),
  );
  const tonightMentionsRain = tonightWeatherDescriptions.some(mentionsRain);
  const tonightAllClear = tonightSkyStates.length > 0 &&
    tonightSkyStates.every((state) => state === "clear");
  const tonightHasOvercast = tonightSkyStates.includes("overcast");
  let stargazing: StargazingState = "unknown";
  if (
    tonightAllClear &&
    tonightRainProbability !== null &&
    tonightRainProbability <= 20 &&
    tonightHumidityPercent !== null &&
    tonightHumidityPercent < 80 &&
    !tonightThunder &&
    !tonightMentionsRain
  ) {
    stargazing = "good";
  } else if (
    tonightHasOvercast ||
    (tonightRainProbability !== null && tonightRainProbability >= 50) ||
    (tonightHumidityPercent !== null && tonightHumidityPercent >= 90) ||
    tonightThunder ||
    tonightMentionsRain
  ) {
    stargazing = "poor";
  }

  const temperatureC = observation?.temperatureC ?? currentTemperature;
  const localHour = taipeiHour(now);
  const tonightMinimum = minimum(tonightTemperatures);
  const next24Minimum = minimum(next24Temperatures);
  const next24Maximum = maximum(next24Temperatures);
  const datasetIds = [
    observationResults[0].status === "fulfilled" ? "O-A0001-001" : null,
    observationResults[1].status === "fulfilled" ? "O-A0002-001" : null,
    forecastResults[0].status === "fulfilled" ? forecastResults[0].value.id : null,
    forecastResults[1].status === "fulfilled" ? forecastResults[1].value.id : null,
  ].filter((value): value is string => value !== null);
  return {
    datasetIds,
    observedAt: observation?.observedAt ?? null,
    observationStationName: observation?.stationName ?? null,
    forecastLocationName: forecast?.name ?? null,
    temperatureC,
    apparentTemperatureC: currentApparent,
    humidityPercent: observation?.humidityPercent ?? currentHumidity,
    windSpeedMs: observation?.windSpeedMs ?? currentWind,
    futureWindSpeedMs: maximum(futureWind),
    rainPast10MinMm,
    isRaining,
    currentRainKnown,
    nextRainProbability,
    maxRainProbability6h: maximum(rainNext6),
    weatherDescription,
    currentCondition: weatherCondition(weatherDescription, isRaining),
    isDaytime: isDaytimeAt(now, args.latitude, args.longitude),
    hourlyForecast: buildHourlyForecast(
      series,
      now,
      args.latitude,
      args.longitude,
    ),
    skyState: skyState(weatherDescription),
    uvIndex: currentUv,
    localHour,
    tonightTemperatureDropC: temperatureC !== null && tonightMinimum !== null &&
      localHour >= 12
      ? Math.max(0, temperatureC - tonightMinimum)
      : null,
    next24HourTemperatureRangeC: next24Minimum !== null && next24Maximum !== null
      ? next24Maximum - next24Minimum
      : null,
    tonightWeatherDescription,
    tonightSkyState: tonightSky,
    tonightRainProbability,
    tonightHumidityPercent,
    stargazing,
    solarEvent: nextSolarEvent(
      now,
      args.latitude,
      args.longitude,
      series,
    ),
    hasThunderRisk: (weatherDescription?.includes("雷") ?? false) ||
      next6WeatherDescriptions.some((value) => value.includes("雷")),
    hasFogRisk: /霧|靄/.test(weatherDescription ?? "") ||
      next6WeatherDescriptions.some((value) => /霧|靄/.test(value)),
  };
}

function rounded(value: number | null): number {
  return Math.round(value ?? 0);
}

function oneDecimal(value: number | null): string {
  return (value ?? 0).toFixed(1);
}

const events: readonly WeatherEvent[] = [
  {
    id: "temperature_dangerous_heat",
    category: "temperature",
    priority: 110,
    isBase: false,
    condition: (context) => (context.apparentTemperatureC ?? context.temperatureC ?? -99) >= 36,
    templates: [
      {id: "dangerous_heat_water", render: (context) =>
        context.apparentTemperatureC !== null
          ? `外頭體感接近 ${rounded(context.apparentTemperatureC)}°C，記得補水，也別勉強久待在陽光下`
          : `外頭氣溫接近 ${rounded(context.temperatureC)}°C，記得補水，也別勉強久待在陽光下`},
      {id: "dangerous_heat_rest", render: () =>
        "今天的熱氣很有存在感，走一段路就找個陰影歇一下吧"},
    ],
  },
  {
    id: "temperature_hot",
    category: "temperature",
    priority: 90,
    isBase: false,
    condition: (context) => (context.apparentTemperatureC ?? -99) >= 33 ||
      (context.temperatureC ?? -99) >= 32,
    templates: [
      {id: "hot_gentle", render: (context) =>
        context.apparentTemperatureC !== null
          ? `現在體感約 ${rounded(context.apparentTemperatureC)}°C，帶點水再出發會舒服些`
          : `現在氣溫約 ${rounded(context.temperatureC)}°C，帶點水再出發會舒服些`},
      {id: "hot_shade", render: () => "外頭偏熱，光精靈建議把腳步放慢一點、沿著陰影走"},
    ],
  },
  {
    id: "temperature_cold",
    category: "temperature",
    priority: 90,
    isBase: false,
    condition: (context) => (context.temperatureC ?? 99) <= 15,
    templates: [
      {id: "cold_layer", render: (context) =>
        `外頭大約 ${rounded(context.temperatureC)}°C，離站前多添一層衣服吧`},
      {id: "cold_hands", render: () => "站外有些冷，口袋和外套會是很可靠的同行者"},
    ],
  },
  {
    id: "temperature_tonight_drop",
    category: "temperature",
    priority: 82,
    isBase: false,
    condition: (context) => (context.tonightTemperatureDropC ?? 0) >= 5,
    templates: [
      {id: "drop_layer", render: (context) =>
        `入夜後可能比現在低 ${rounded(context.tonightTemperatureDropC)}°C 左右，晚歸記得留件外套`},
      {id: "drop_evening", render: () => "今晚降溫會比較明顯，白天的暖意不會一路陪到深夜"},
    ],
  },
  {
    id: "temperature_large_range",
    category: "temperature",
    priority: 70,
    isBase: false,
    condition: (context) => (context.next24HourTemperatureRangeC ?? 0) >= 8,
    templates: [
      {id: "range_layers", render: (context) =>
        `接下來一天溫差約 ${rounded(context.next24HourTemperatureRangeC)}°C，分層穿會比較自在`},
      {id: "range_reminder", render: () => "接下來一天溫差不小，別被眼前的溫度騙走外套了"},
    ],
  },
  {
    id: "rain_thunder",
    category: "precipitation",
    priority: 120,
    isBase: false,
    condition: (context) => context.hasThunderRisk,
    templates: [
      {id: "thunder_shelter", render: () =>
        "現在到接下來幾小時有雷雨訊號，聽見雷聲時先留在穩固的室內"},
      {id: "thunder_route", render: () =>
        "現在到接下來幾小時可能出現雷雨，先避開空曠處，也別急著趕路"},
    ],
  },
  {
    id: "rain_now",
    category: "precipitation",
    priority: 105,
    isBase: false,
    condition: (context) => context.isRaining,
    templates: [
      {id: "rain_now_umbrella", render: () => "外頭正在下雨，走出站前先把傘準備好"},
      {id: "rain_now_steps", render: () => "雨已經落下來了，地面可能有些滑，慢慢走就好"},
    ],
  },
  {
    id: "rain_continues",
    category: "precipitation",
    priority: 108,
    isBase: false,
    condition: (context) => context.isRaining &&
      (context.maxRainProbability6h ?? 0) >= 50,
    templates: [
      {id: "rain_continues_wait", render: () => "這場雨短時間內可能還會陪著站點，傘先別收起來"},
      {id: "rain_continues_route", render: () => "接下來幾小時仍有雨的機會，行程留一點緩衝吧"},
    ],
  },
  {
    id: "rain_stopping",
    category: "precipitation",
    priority: 108,
    isBase: false,
    condition: (context) => context.isRaining &&
      context.maxRainProbability6h !== null && context.maxRainProbability6h <= 30,
    templates: [
      {id: "rain_stopping_patient", render: () => "雨還在落，不過接下來停下來的機會正在增加"},
      {id: "rain_stopping_umbrella", render: () => "這陣雨可能不會拖太久，但離站時傘還是先帶著"},
    ],
  },
  {
    id: "rain_soon",
    category: "precipitation",
    priority: 104,
    isBase: false,
    condition: (context) => context.currentRainKnown && !context.isRaining &&
      (context.maxRainProbability6h ?? 0) >= 50,
    templates: [
      {id: "rain_soon_umbrella", render: (context) =>
        `接下來幾小時降雨機率最高約 ${rounded(context.maxRainProbability6h)}%，帶把傘會安心些`},
      {id: "rain_soon_clouds", render: () => "雨雲可能快靠近了，現在沒下也先替傘留個位置吧"},
    ],
  },
  {
    id: "humidity_muggy",
    category: "humidity",
    priority: 86,
    isBase: false,
    condition: (context) => (context.temperatureC ?? -99) >= 27 &&
      (context.humidityPercent ?? 0) >= 75,
    templates: [
      {id: "muggy_water", render: () => "外頭有些悶熱，活動久了容易不舒服，記得適時補水"},
      {id: "muggy_slow", render: () => "濕氣和熱氣黏在一起了，今天適合把步調放慢"},
    ],
  },
  {
    id: "humidity_damp",
    category: "humidity",
    priority: 58,
    isBase: false,
    condition: (context) => (context.humidityPercent ?? 0) >= 88,
    templates: [
      {id: "damp_air", render: () => "空氣裡的濕氣很重，衣物可能不太容易乾"},
      {id: "damp_room", render: () => "現在濕度偏高，待在不通風的地方可能會有些悶"},
    ],
  },
  {
    id: "humidity_dry",
    category: "humidity",
    priority: 62,
    isBase: false,
    condition: (context) => (context.humidityPercent ?? 101) <= 45,
    templates: [
      {id: "dry_water", render: () => "空氣偏乾，喉嚨覺得渴之前就先喝幾口水吧"},
      {id: "dry_skin", render: () => "今天的空氣比較乾，替自己和皮膚多留一點水分"},
    ],
  },
  {
    id: "humidity_base",
    category: "humidity",
    priority: 9,
    isBase: true,
    condition: (context) => context.humidityPercent !== null,
    templates: [
      {id: "humidity_now", render: (context) =>
        `目前濕度約 ${rounded(context.humidityPercent)}%`},
      {id: "humidity_air", render: (context) =>
        `站外空氣濕度大約 ${rounded(context.humidityPercent)}%`},
    ],
  },
  {
    id: "wind_strong",
    category: "wind",
    priority: 94,
    isBase: false,
    condition: (context) => (context.windSpeedMs ?? 0) >= 8,
    templates: [
      {id: "wind_strong_loose", render: () => "外頭風勢偏強，帽子和輕便物品記得拿穩"},
      {id: "wind_strong_bike", render: () => "今天的風不太客氣，騎車或走在空曠處要多留意"},
    ],
  },
  {
    id: "wind_later_strong",
    category: "wind",
    priority: 90,
    isBase: false,
    condition: (context) => (context.windSpeedMs ?? 0) < 8 &&
      (context.futureWindSpeedMs ?? 0) >= 8,
    templates: [
      {id: "wind_later_loose", render: () => "接下來風勢可能轉強，帽子和輕便物品記得拿穩"},
      {id: "wind_later_route", render: () => "稍後的風可能不太客氣，空曠路段要多留意"},
    ],
  },
  {
    id: "wind_increasing",
    category: "wind",
    priority: 74,
    isBase: false,
    condition: (context) => context.windSpeedMs !== null &&
      context.futureWindSpeedMs !== null &&
      context.futureWindSpeedMs >= 6 &&
      context.futureWindSpeedMs - context.windSpeedMs >= 3,
    templates: [
      {id: "wind_increasing_later", render: () => "接下來風可能會再大一些，晚點離站要留意身邊的輕物"},
      {id: "wind_increasing_route", render: () => "風勢正在準備增強，空曠路段可能會比現在難走"},
    ],
  },
  {
    id: "wind_base",
    category: "wind",
    priority: 8,
    isBase: true,
    condition: (context) => context.windSpeedMs !== null,
    templates: [
      {id: "wind_now", render: (context) => `目前風速約 ${oneDecimal(context.windSpeedMs)} m/s`},
      {id: "wind_outside", render: (context) =>
        `站外的風大約是 ${oneDecimal(context.windSpeedMs)} m/s`},
    ],
  },
  {
    id: "uv_very_high",
    category: "uv",
    priority: 100,
    isBase: false,
    condition: (context) => context.localHour >= 7 && context.localHour <= 17 &&
      (context.uvIndex ?? 0) >= 8,
    templates: [
      {id: "uv_very_high_cover", render: (context) =>
        `紫外線指數約 ${rounded(context.uvIndex)}，外出請把遮陽和防曬準備好`},
      {id: "uv_very_high_shade", render: () => "今天的紫外線很強，能走陰影就別和陽光硬碰硬"},
    ],
  },
  {
    id: "uv_high",
    category: "uv",
    priority: 82,
    isBase: false,
    condition: (context) => context.localHour >= 7 && context.localHour <= 17 &&
      (context.uvIndex ?? 0) >= 6,
    templates: [
      {id: "uv_high_sunscreen", render: (context) =>
        `紫外線指數約 ${rounded(context.uvIndex)}，在戶外久留記得防曬`},
      {id: "uv_high_break", render: () => "陽光的紫外線偏高，走一段就讓自己躲進陰影休息一下"},
    ],
  },
  {
    id: "uv_base",
    category: "uv",
    priority: 7,
    isBase: true,
    condition: (context) => context.localHour >= 7 && context.localHour <= 17 &&
      context.uvIndex !== null,
    templates: [
      {id: "uv_now", render: (context) => `目前紫外線指數約 ${rounded(context.uvIndex)}`},
    ],
  },
  {
    id: "stargazing_good",
    category: "stargazing",
    priority: 72,
    isBase: false,
    condition: (context) => context.stargazing === "good",
    templates: [
      {id: "stars_good_pause", render: () => "今晚雲少、降雨機會也低，若有空可以抬頭找找星星"},
      {id: "stars_good_quiet", render: () => "今晚的觀星條件不錯，離開站點時別忘了看一眼天空"},
    ],
  },
  {
    id: "stargazing_poor",
    category: "stargazing",
    priority: 54,
    isBase: false,
    condition: (context) => context.stargazing === "poor",
    templates: [
      {id: "stars_poor_cloud", render: () => "今晚雲雨或濕氣可能遮住星光，觀星條件不太理想"},
      {id: "stars_poor_wait", render: () => "今晚的天空不太適合觀星，把期待留給下一個清朗夜晚吧"},
    ],
  },
  {
    id: "stargazing_base",
    category: "stargazing",
    priority: 5,
    isBase: true,
    condition: (context) => context.tonightWeatherDescription !== null,
    templates: [
      {id: "stars_forecast", render: (context) =>
        `今晚天空預報是${context.tonightWeatherDescription}`},
    ],
  },
  {
    id: "solar_good",
    category: "solar",
    priority: 88,
    isBase: false,
    condition: (context) => context.solarEvent?.viewing === "good",
    templates: [
      {id: "solar_good_open", render: (context) => {
        const event = context.solarEvent!;
        const label = event.type === "sunrise" ? "日出" : "日落";
        return `${label}約在 ${taipeiTimeText(event.at)}，雲層不厚，適合找個視野開闊的地方欣賞`;
      }},
      {id: "solar_good_sky", render: (context) => {
        const event = context.solarEvent!;
        const label = event.type === "sunrise" ? "晨光" : "晚霞";
        return `${event.type === "sunrise" ? "日出" : "日落"}約在 ${taipeiTimeText(event.at)}，天空條件不錯，可以留意${label}`;
      }},
    ],
  },
  {
    id: "solar_mixed",
    category: "solar",
    priority: 76,
    isBase: false,
    condition: (context) => context.solarEvent?.viewing === "mixed",
    templates: [
      {id: "solar_mixed_gaps", render: (context) => {
        const event = context.solarEvent!;
        const label = event.type === "sunrise" ? "日出" : "日落";
        return `${label}約在 ${taipeiTimeText(event.at)}，雲量偏多，能不能看見要看當時的雲隙`;
      }},
    ],
  },
  {
    id: "solar_poor",
    category: "solar",
    priority: 72,
    isBase: false,
    condition: (context) => context.solarEvent?.viewing === "poor",
    templates: [
      {id: "solar_poor_cloud", render: (context) => {
        const event = context.solarEvent!;
        const label = event.type === "sunrise" ? "日出" : "日落";
        return `${label}約在 ${taipeiTimeText(event.at)}，但雲雨較多，觀賞條件可能不太理想`;
      }},
    ],
  },
  {
    id: "solar_unknown",
    category: "solar",
    priority: 60,
    isBase: false,
    condition: (context) => context.solarEvent?.viewing === "unknown",
    templates: [
      {id: "solar_unknown_check", render: (context) => {
        const event = context.solarEvent!;
        const label = event.type === "sunrise" ? "日出" : "日落";
        return `${label}約在 ${taipeiTimeText(event.at)}，雲況資料有限，出發前可以再看看天空`;
      }},
    ],
  },
  {
    id: "visibility_fog",
    category: "visibility",
    priority: 106,
    isBase: false,
    condition: (context) => context.hasFogRisk,
    templates: [
      {id: "fog_slow", render: () =>
        "現在到接下來幾小時可能有霧，視線縮短時移動慢一點就好"},
      {id: "fog_lights", render: () =>
        "現在到接下來幾小時可能出現霧氣，過馬路或騎車時多確認一次來車"},
    ],
  },
];

const categoryEmoji: Record<WeatherCategory, string> = {
  temperature: "🌡️",
  precipitation: "🌧️",
  sky: "☁️",
  humidity: "💧",
  wind: "🌬️",
  uv: "☀️",
  stargazing: "✨",
  solar: "🌅",
  visibility: "🌫️",
};

function randomIndex(length: number, random: () => number): number {
  const value = Math.max(0, Math.min(0.999999, random()));
  return Math.floor(value * length);
}

function weightedPick<T>(
  values: readonly T[],
  weight: (value: T) => number,
  random: () => number,
): T {
  const total = values.reduce((sum, value) => sum + Math.max(1, weight(value)), 0);
  let cursor = Math.max(0, Math.min(0.999999, random())) * total;
  for (const value of values) {
    cursor -= Math.max(1, weight(value));
    if (cursor < 0) return value;
  }
  return values[values.length - 1];
}

function assertValidSelection(
  context: WeatherContext,
  selected: readonly WeatherEvent[],
): void {
  if (selected.length > 3) {
    throw new Error("Weather selection exceeded three categories");
  }
  if (new Set(selected.map((event) => event.category)).size !== selected.length) {
    throw new Error("Weather selection contains duplicate categories");
  }
  if (selected.some((event) => !event.condition(context))) {
    throw new Error("Weather selection contains an event with a false condition");
  }
}

export function selectWeatherEvents(
  context: WeatherContext,
  random: () => number = Math.random,
): SelectedWeatherEvent[] {
  const matching = events.filter((event) => event.condition(context));
  const byCategory = new Map<WeatherCategory, WeatherEvent[]>();
  for (const event of matching) {
    const categoryEvents = byCategory.get(event.category) ?? [];
    categoryEvents.push(event);
    byCategory.set(event.category, categoryEvents);
  }

  const categoryChoices: WeatherEvent[] = [];
  for (const categoryEvents of byCategory.values()) {
    const highest = Math.max(...categoryEvents.map((event) => event.priority));
    const closePriorities = categoryEvents.filter((event) => event.priority >= highest - 6);
    categoryChoices.push(weightedPick(
      closePriorities,
      (event) => event.priority,
      random,
    ));
  }
  if (categoryChoices.length === 0) return [];

  const count = Math.min(3, categoryChoices.length);
  const remaining = [...categoryChoices];
  const selected: WeatherEvent[] = [];
  while (selected.length < count && remaining.length > 0) {
    const choice = remaining[randomIndex(remaining.length, random)];
    selected.push(choice);
    remaining.splice(remaining.indexOf(choice), 1);
  }
  assertValidSelection(context, selected);
  selected.sort((left, right) => right.priority - left.priority);

  return selected.map((event) => {
    const template = event.templates[randomIndex(event.templates.length, random)];
    return {
      eventId: event.id,
      category: event.category,
      priority: event.priority,
      templateId: template.id,
      text: template.render(context),
    };
  });
}

export function buildWeatherMessage(
  context: WeatherContext,
  random: () => number = Math.random,
): {text: string; selected: SelectedWeatherEvent[]} {
  const selected = selectWeatherEvents(context, random);
  if (selected.length === 0) {
    throw new Error("No reliable weather event could be selected");
  }
  const lines = selected.map((item) =>
    `• ${categoryEmoji[item.category]} ${item.text}`,
  );
  return {
    text: `[目前站外天氣情報]\n${lines.join("\n")}`,
    selected,
  };
}
