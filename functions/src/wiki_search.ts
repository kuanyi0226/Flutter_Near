import {createHash} from "crypto";

const wikiSearchKeywordMaximumLength = 20;
const wikiTitleSearchKeywordMaximumCount = 600;
const wikiBodySearchKeywordMaximumCount = 2700;
const wikiCommentSearchKeywordMaximumCount = 2700;

type SearchSegment = {segment: string; isWordLike?: boolean};
type SearchSegmenter = {segment: (value: string) => Iterable<SearchSegment>};
type SearchSegmenterConstructor = new (
  locale: string,
  options: {granularity: "word"},
) => SearchSegmenter;

const searchSegmenter = (() => {
  const constructor = (
    Intl as unknown as {Segmenter?: SearchSegmenterConstructor}
  ).Segmenter;
  return constructor ? new constructor("zh-TW", {granularity: "word"}) : null;
})();

function objectValue(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value) ?
    value as Record<string, unknown> : {};
}

export function normalizeWikiSearchText(value: string): string {
  return value.trim().toLocaleLowerCase("zh-TW").replace(/\s+/gu, "");
}

function wikiSearchTokens(value: string): string[] {
  if (searchSegmenter) {
    return [...searchSegmenter.segment(value)]
      .filter((item) => item.isWordLike !== false)
      .map((item) => normalizeWikiSearchText(item.segment))
      .filter((item) => item !== "");
  }
  return value
    .split(/[^\p{L}\p{N}]+/gu)
    .map(normalizeWikiSearchText)
    .filter((item) => item !== "");
}

export function wikiSearchKeywordHash(value: string): string {
  return createHash("sha256")
    .update(normalizeWikiSearchText(value), "utf8")
    .digest("hex")
    .slice(0, 16);
}

function searchKeywordsForText(
  value: string,
  maximumCount: number,
  includeWholeTextPrefix: boolean,
): string[] {
  const keywordHashes = new Set<string>();
  const addKeyword = (keyword: string) => {
    const normalized = normalizeWikiSearchText(keyword);
    if (
      normalized === "" ||
      normalized.length > wikiSearchKeywordMaximumLength ||
      keywordHashes.size >= maximumCount
    ) {
      return;
    }
    keywordHashes.add(wikiSearchKeywordHash(normalized));
  };
  const addPrefixes = (term: string) => {
    const maximum = Math.min(term.length, wikiSearchKeywordMaximumLength);
    for (let length = 1; length <= maximum; length += 1) {
      addKeyword(term.slice(0, length));
    }
  };

  if (includeWholeTextPrefix) {
    addPrefixes(normalizeWikiSearchText(value));
  }
  const tokens = wikiSearchTokens(value);
  for (const token of tokens) {
    addPrefixes(token);
    if (keywordHashes.size >= maximumCount) break;
  }
  for (let start = 0; start < tokens.length; start += 1) {
    let phrase = tokens[start];
    for (let width = 2; width <= 3 && start + width <= tokens.length; width += 1) {
      phrase += tokens[start + width - 1];
      addKeyword(phrase);
    }
    if (keywordHashes.size >= maximumCount) break;
  }
  return [...keywordHashes];
}

export function wikiSearchKeywordHashes(
  title: string,
  body: string,
  comments: unknown[],
): string[] {
  const publishedCommentBodies = comments
    .map(objectValue)
    .filter((comment) => comment.status === "published")
    .map((comment) => typeof comment.body === "string" ? comment.body : "")
    .filter((commentBody) => commentBody !== "")
    .join("\n");
  return [...new Set([
    ...searchKeywordsForText(
      title,
      wikiTitleSearchKeywordMaximumCount,
      true,
    ),
    ...searchKeywordsForText(
      body,
      wikiBodySearchKeywordMaximumCount,
      false,
    ),
    ...searchKeywordsForText(
      publishedCommentBodies,
      wikiCommentSearchKeywordMaximumCount,
      false,
    ),
  ])];
}
