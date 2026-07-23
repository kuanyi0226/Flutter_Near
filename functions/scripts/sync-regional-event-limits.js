const fs = require("node:fs");
const path = require("node:path");

const sourcePath = path.resolve(
  __dirname,
  "../../lib/materials/regional_event_limits.dart",
);
const outputPath = path.resolve(
  __dirname,
  "../src/generated/regional_event_limits.ts",
);
const source = fs.readFileSync(sourcePath, "utf8");
const entries = Object.fromEntries(
  [...source.matchAll(/static const (\w+)\s*=\s*(\d+)\s*;/g)].map(
    (match) => [match[1], Number(match[2])],
  ),
);
const requiredKeys = [
  "bastetDailyCompletionLimit",
  "bastetOccurrencePercent",
  "bastetCompletionScore",
  "bastetCoinReward",
  "bastetDropPercent",
  "bastetContractCost",
  "bastetContractExchangeLimit",
  "thorDailyCompletionLimit",
  "thorOccurrencePercent",
  "thorCompletionScore",
  "thorCoinReward",
  "thorDropPercent",
  "thorContractCost",
  "thorContractExchangeLimit",
];

for (const key of requiredKeys) {
  if (!Number.isInteger(entries[key]) || entries[key] < 0) {
    throw new Error(`RegionalEventLimits.${key} 必須是非負整數。`);
  }
}
for (const key of [
  "bastetOccurrencePercent",
  "bastetCompletionScore",
  "bastetDropPercent",
  "thorOccurrencePercent",
  "thorCompletionScore",
  "thorDropPercent",
]) {
  if (entries[key] > 100) {
    throw new Error(`RegionalEventLimits.${key} 不可超過 100。`);
  }
}
if (![0, 1].includes(entries.bastetDailyCompletionLimit)) {
  throw new Error("bastetDailyCompletionLimit 目前只支援 0（不限）或 1。 ");
}
if (![0, 1].includes(entries.thorDailyCompletionLimit)) {
  throw new Error("thorDailyCompletionLimit 目前只支援 0（不限）或 1。 ");
}
if (![0, 1].includes(entries.bastetContractExchangeLimit)) {
  throw new Error("bastetContractExchangeLimit 目前只支援 0（不限）或 1。 ");
}
if (![0, 1].includes(entries.thorContractExchangeLimit)) {
  throw new Error("thorContractExchangeLimit 目前只支援 0（不限）或 1。 ");
}

const output = `// GENERATED FILE. Edit lib/materials/regional_event_limits.dart instead.\n` +
  `export const regionalEventLimits: Record<string, number> = ${JSON.stringify(entries, null, 2)};\n`;
fs.mkdirSync(path.dirname(outputPath), {recursive: true});
fs.writeFileSync(outputPath, output);
