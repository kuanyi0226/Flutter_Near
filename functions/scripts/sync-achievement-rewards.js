const fs = require("node:fs");
const path = require("node:path");

const sourcePath = path.resolve(
  __dirname,
  "../../lib/materials/achievement_list.dart",
);
const outputPath = path.resolve(
  __dirname,
  "../src/generated/achievement_rewards.ts",
);

function findMatching(source, openingIndex, opening, closing) {
  let depth = 0;
  let quote = null;
  let escaped = false;

  for (let index = openingIndex; index < source.length; index += 1) {
    const character = source[index];
    if (quote !== null) {
      if (escaped) {
        escaped = false;
      } else if (character === "\\") {
        escaped = true;
      } else if (character === quote) {
        quote = null;
      }
      continue;
    }
    if (character === "'" || character === '"') {
      quote = character;
      continue;
    }
    if (character === opening) depth += 1;
    if (character === closing) {
      depth -= 1;
      if (depth === 0) return index;
    }
  }
  throw new Error(`找不到與 ${openingIndex} 對應的 ${closing}。`);
}

function requiredInteger(source, field, context) {
  const match = source.match(new RegExp(`${field}\\s*:\\s*(\\d+)`));
  const value = match === null ? Number.NaN : Number(match[1]);
  if (!Number.isSafeInteger(value) || value <= 0) {
    throw new Error(`${context}.${field} 必須是正整數。`);
  }
  return value;
}

function requiredString(source, field, context) {
  const match = source.match(
    new RegExp(`${field}\\s*:\\s*'((?:\\\\.|[^'])*)'`),
  );
  if (match === null || match[1].length === 0) {
    throw new Error(`${context}.${field} 必須是非空字串。`);
  }
  return match[1].replace(/\\'/g, "'").replace(/\\\\/g, "\\");
}

function parseAchievementRewards(source) {
  const rewards = {};
  const entryPattern = /'([^']+)'\s*:\s*AchievementConfig\s*\(/g;
  let entryMatch;

  while ((entryMatch = entryPattern.exec(source)) !== null) {
    const mapKey = entryMatch[1];
    const openingIndex = source.indexOf("(", entryMatch.index);
    const closingIndex = findMatching(source, openingIndex, "(", ")");
    const body = source.slice(openingIndex + 1, closingIndex);
    const id = requiredString(body, "id", mapKey);
    if (id !== mapKey) {
      throw new Error(`成就 map key ${mapKey} 與 id ${id} 不一致。`);
    }
    if (Object.prototype.hasOwnProperty.call(rewards, id)) {
      throw new Error(`成就 id 重複：${id}。`);
    }

    const tiersLabelIndex = body.indexOf("tiers:");
    const tiersOpeningIndex = body.indexOf("[", tiersLabelIndex);
    if (tiersLabelIndex < 0 || tiersOpeningIndex < 0) {
      throw new Error(`${id}.tiers 不存在。`);
    }
    const tiersClosingIndex = findMatching(
      body,
      tiersOpeningIndex,
      "[",
      "]",
    );
    const tiersSource = body.slice(tiersOpeningIndex + 1, tiersClosingIndex);
    const tiers = [];
    const tierPattern = /AchievementTier\s*\(/g;
    let tierMatch;

    while ((tierMatch = tierPattern.exec(tiersSource)) !== null) {
      const tierOpeningIndex = tiersSource.indexOf("(", tierMatch.index);
      const tierClosingIndex = findMatching(
        tiersSource,
        tierOpeningIndex,
        "(",
        ")",
      );
      const tierBody = tiersSource.slice(
        tierOpeningIndex + 1,
        tierClosingIndex,
      );
      const context = `${id}.tiers[${tiers.length}]`;
      tiers.push({
        target: requiredInteger(tierBody, "targetProgress", context),
        coin: requiredInteger(tierBody, "rewardCoin", context),
        title: requiredString(tierBody, "rewardTitle", context),
      });
      tierPattern.lastIndex = tierClosingIndex + 1;
    }
    if (tiers.length === 0) {
      throw new Error(`${id}.tiers 不可為空。`);
    }
    rewards[id] = tiers;
    entryPattern.lastIndex = closingIndex + 1;
  }

  if (Object.keys(rewards).length === 0) {
    throw new Error("achievement_list.dart 中找不到成就設定。");
  }
  return rewards;
}

const source = fs.readFileSync(sourcePath, "utf8");
const rewards = parseAchievementRewards(source);
const output =
  "// GENERATED FILE. Edit lib/materials/achievement_list.dart instead.\n" +
  "export const achievementRewards: Record<\n" +
  "  string,\n" +
  "  readonly {coin: number; title: string; target: number}[]\n" +
  `> = ${JSON.stringify(rewards, null, 2)};\n`;

fs.mkdirSync(path.dirname(outputPath), {recursive: true});
if (!fs.existsSync(outputPath) || fs.readFileSync(outputPath, "utf8") !== output) {
  fs.writeFileSync(outputPath, output);
}
