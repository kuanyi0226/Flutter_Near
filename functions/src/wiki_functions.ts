import {createHash} from "crypto";
import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {stationCoordinateForId} from "./station_catalog_service";
import {wikiSearchKeywordHashes} from "./wiki_search";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

const wikiTitleMaximumLength = 80;
const wikiBodyMaximumLength = 8000;
const wikiCommentMaximumLength = 280;
const wikiEditSummaryMaximumLength = 200;
const wikiHistoryMaximumSerializedBytes = 900 * 1024;
const wikiArticleMaximumSerializedBytes = 800 * 1024;

const wikiCategories = new Set([
  "設施與空間",
  "站點規範",
  "站點歷史",
  "站點傳說",
  "站點生活",
  "其他",
]);

type WikiRevision = {
  version: number;
  parentVersion: number;
  body: string;
  editorUid: string;
  editSummary: string;
  createdAt: admin.firestore.Timestamp;
  bodyHash: string;
  restoredFromVersion?: number;
};

type WikiCallableRequest = {
  auth?: {uid?: string} | null;
  data?: Record<string, unknown>;
};

function objectValue(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value) ?
    value as Record<string, unknown> : {};
}

function authenticatedUid(request: {auth?: {uid?: string} | null}): string {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "請先登入。");
  return uid;
}

function requiredString(
  value: unknown,
  fieldName: string,
  minimumLength: number,
  maximumLength: number,
): string {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", `${fieldName} 不合法。`);
  }
  const normalized = value.trim();
  if (
    normalized.length < minimumLength ||
    normalized.length > maximumLength
  ) {
    throw new HttpsError("invalid-argument", `${fieldName} 長度不合法。`);
  }
  return normalized;
}

function requiredId(value: unknown, fieldName: string): string {
  const id = requiredString(value, fieldName, 1, 128);
  if (id.includes("/") || id === "." || id === "..") {
    throw new HttpsError("invalid-argument", `${fieldName} 不合法。`);
  }
  return id;
}

function requiredPositiveInteger(value: unknown, fieldName: string): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 1) {
    throw new HttpsError("invalid-argument", `${fieldName} 不合法。`);
  }
  return value;
}

function assertCategory(categoryId: string): void {
  if (!wikiCategories.has(categoryId)) {
    throw new HttpsError("invalid-argument", "Wiki 分類不合法。");
  }
}

function assertNotBanned(
  userData: Record<string, unknown>,
  now: admin.firestore.Timestamp,
): void {
  const banExpiresAt = userData.banExpiresAt;
  if (
    userData.isBanned === true &&
    (!(banExpiresAt instanceof admin.firestore.Timestamp) ||
      banExpiresAt.toMillis() > now.toMillis())
  ) {
    throw new HttpsError("permission-denied", "封鎖期間無法操作站點 Wiki。");
  }
}

function isCitizen(
  mascotData: Record<string, unknown>,
  uid: string,
): boolean {
  const fedHistory = objectValue(mascotData.fedHistory);
  const feeds = fedHistory[uid];
  return typeof feeds === "number" && Number.isFinite(feeds) && feeds >= 10;
}

function assertCitizen(
  mascotData: Record<string, unknown>,
  uid: string,
): void {
  if (!isCitizen(mascotData, uid)) {
    throw new HttpsError(
      "permission-denied",
      "只有向本站光精靈獻上 10 次能量的站點公民可以編輯或回溯 Wiki。",
    );
  }
}

function bodyHash(body: string): string {
  return createHash("sha256").update(body, "utf8").digest("hex");
}

function publicUserName(userData: Record<string, unknown>): string {
  const userName = typeof userData.userName === "string" ?
    userData.userName.trim() : "";
  return userName === "" ? "過客" : userName.slice(0, 40);
}

function wikiRef(stationId: string, wikiId: string) {
  return db.collection("stations").doc(stationId).collection("wiki").doc(wikiId);
}

function mascotRef(stationId: string) {
  return db.collection("stations").doc(stationId).collection("mascot").doc("current");
}

function historyRef(
  stationId: string,
  wikiId: string,
  year: number,
) {
  return wikiRef(stationId, wikiId).collection("history").doc(String(year));
}

function revisionsFrom(data: Record<string, unknown>): WikiRevision[] {
  if (!Array.isArray(data.revisions)) return [];
  return data.revisions
    .filter((value): value is WikiRevision =>
      value !== null && typeof value === "object" && !Array.isArray(value),
    );
}

function assertHistoryDocumentSize(
  year: number,
  revisions: WikiRevision[],
  updatedAt: admin.firestore.Timestamp,
): void {
  const serializedBytes = Buffer.byteLength(JSON.stringify({
    year,
    revisionCount: revisions.length,
    revisions,
    updatedAt,
  }), "utf8");
  if (serializedBytes > wikiHistoryMaximumSerializedBytes) {
    throw new HttpsError(
      "resource-exhausted",
      "年度版本紀錄已接近 Firestore 文件容量上限，暫時無法新增版本。",
    );
  }
}

function assertWikiArticleSize(
  article: Record<string, unknown>,
  comments: unknown[],
  searchKeywordHashes: string[],
): void {
  const serializedBytes = Buffer.byteLength(JSON.stringify({
    ...article,
    comments,
    searchKeywordHashes,
  }), "utf8");
  if (serializedBytes > wikiArticleMaximumSerializedBytes) {
    throw new HttpsError(
      "resource-exhausted",
      "本篇 Wiki 已接近 Firestore 文件容量上限，暫時無法新增資訊補充。",
    );
  }
}

function assertPublishedWiki(
  snapshot: admin.firestore.DocumentSnapshot,
): Record<string, unknown> {
  if (!snapshot.exists) throw new HttpsError("not-found", "找不到這篇 Wiki。");
  const data = snapshot.data() ?? {};
  if (data.status !== "published" || data.deleted === true) {
    throw new HttpsError("failed-precondition", "這篇 Wiki 目前不可操作。");
  }
  return data;
}

async function validateStationId(stationId: string): Promise<void> {
  const projectId =
    process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT;
  if (
    process.env.FIRESTORE_EMULATOR_HOST &&
    typeof projectId === "string" &&
    projectId.startsWith("demo-")
  ) {
    return;
  }
  try {
    await stationCoordinateForId(stationId);
  } catch (_) {
    throw new HttpsError("invalid-argument", "stationId 不在正式站點清單中。");
  }
}

export async function createStationWikiHandler(request: WikiCallableRequest) {
  const uid = authenticatedUid(request);
  const stationId = requiredId(request.data?.stationId, "stationId");
  const title = requiredString(
    request.data?.title,
    "title",
    1,
    wikiTitleMaximumLength,
  );
  const body = requiredString(
    request.data?.body,
    "body",
    1,
    wikiBodyMaximumLength,
  );
  const categoryId = requiredString(request.data?.categoryId, "categoryId", 1, 20);
  assertCategory(categoryId);
  await validateStationId(stationId);

  const articleRef = db.collection("stations").doc(stationId).collection("wiki").doc();
  const now = admin.firestore.Timestamp.now();
  const year = now.toDate().getUTCFullYear();
  const annualHistoryRef = historyRef(stationId, articleRef.id, year);
  const userRef = db.collection("users").doc(uid);

  await db.runTransaction(async (transaction) => {
    const userSnapshot = await transaction.get(userRef);
    assertNotBanned(userSnapshot.data() ?? {}, now);

    const revision: WikiRevision = {
      version: 1,
      parentVersion: 0,
      body,
      editorUid: uid,
      editSummary: "建立 Wiki",
      createdAt: now,
      bodyHash: bodyHash(body),
    };

    transaction.create(articleRef, {
      title,
      body,
      categoryId,
      status: "published",
      deleted: false,
      createdBy: uid,
      createdAt: now,
      updatedBy: uid,
      updatedAt: now,
      currentVersion: 1,
      comments: [],
      usefulCount: 0,
      notHelpfulCount: 0,
      historyYears: [year],
      searchKeywordHashes: wikiSearchKeywordHashes(title, body, []),
    });
    transaction.create(annualHistoryRef, {
      year,
      revisionCount: 1,
      revisions: [revision],
      updatedAt: now,
    });
  });

  return {wikiId: articleRef.id, currentVersion: 1};
}

export const createStationWiki = onCall(createStationWikiHandler);

export async function deleteStationWikiHandler(request: WikiCallableRequest) {
  const uid = authenticatedUid(request);
  const stationId = requiredId(request.data?.stationId, "stationId");
  const wikiId = requiredId(request.data?.wikiId, "wikiId");
  await validateStationId(stationId);

  const articleRef = wikiRef(stationId, wikiId);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(articleRef);
    if (!snapshot.exists) {
      throw new HttpsError("not-found", "找不到這篇 Wiki。");
    }
    const article = snapshot.data() ?? {};
    if (article.createdBy !== uid) {
      throw new HttpsError("permission-denied", "只有建立者可以刪除這篇 Wiki。");
    }
    if (article.deleted === true) return {deleted: true, changed: false};
    if (article.status !== "published") {
      throw new HttpsError("failed-precondition", "這篇 Wiki 目前不可操作。");
    }
    transaction.update(articleRef, {deleted: true});
    return {deleted: true, changed: true};
  });
}

export const deleteStationWiki = onCall(deleteStationWikiHandler);

export async function editStationWikiHandler(request: WikiCallableRequest) {
  const uid = authenticatedUid(request);
  const stationId = requiredId(request.data?.stationId, "stationId");
  const wikiId = requiredId(request.data?.wikiId, "wikiId");
  const baseVersion = requiredPositiveInteger(request.data?.baseVersion, "baseVersion");
  const body = requiredString(
    request.data?.body,
    "body",
    1,
    wikiBodyMaximumLength,
  );
  const editSummary = requiredString(
    request.data?.editSummary,
    "editSummary",
    1,
    wikiEditSummaryMaximumLength,
  );
  await validateStationId(stationId);

  const now = admin.firestore.Timestamp.now();
  const year = now.toDate().getUTCFullYear();
  const articleRef = wikiRef(stationId, wikiId);
  const annualHistoryRef = historyRef(stationId, wikiId, year);
  const userRef = db.collection("users").doc(uid);
  const citizenRef = mascotRef(stationId);

  return db.runTransaction(async (transaction) => {
    const [userSnapshot, mascotSnapshot, articleSnapshot, historySnapshot] =
      await transaction.getAll(
        userRef,
        citizenRef,
        articleRef,
        annualHistoryRef,
      );
    assertNotBanned(userSnapshot.data() ?? {}, now);
    assertCitizen(mascotSnapshot.data() ?? {}, uid);
    const article = assertPublishedWiki(articleSnapshot);
    const currentVersion = typeof article.currentVersion === "number" ?
      Math.trunc(article.currentVersion) : 0;
    if (currentVersion !== baseVersion) {
      throw new HttpsError(
        "aborted",
        "Wiki 已被其他公民更新，請重新載入後再編輯。",
      );
    }

    const history = historySnapshot.data() ?? {};
    const revisions = revisionsFrom(history);
    const nextVersion = currentVersion + 1;
    const revision: WikiRevision = {
      version: nextVersion,
      parentVersion: currentVersion,
      body,
      editorUid: uid,
      editSummary,
      createdAt: now,
      bodyHash: bodyHash(body),
    };
    const nextRevisions = [...revisions, revision];
    assertHistoryDocumentSize(year, nextRevisions, now);
    const historyYears = Array.isArray(article.historyYears) ?
      article.historyYears.filter((value): value is number =>
        typeof value === "number" && Number.isInteger(value),
      ) : [];
    if (!historyYears.includes(year)) historyYears.push(year);

    transaction.update(articleRef, {
      body,
      updatedBy: uid,
      updatedAt: now,
      currentVersion: nextVersion,
      historyYears: historyYears.sort((a, b) => a - b),
      searchKeywordHashes: wikiSearchKeywordHashes(
        typeof article.title === "string" ? article.title : "",
        body,
        Array.isArray(article.comments) ? article.comments : [],
      ),
    });
    transaction.set(annualHistoryRef, {
      year,
      revisionCount: nextRevisions.length,
      revisions: nextRevisions,
      updatedAt: now,
    });
    return {currentVersion: nextVersion};
  });
}

export const editStationWiki = onCall(editStationWikiHandler);

export async function restoreStationWikiRevisionHandler(
  request: WikiCallableRequest,
) {
  const uid = authenticatedUid(request);
  const stationId = requiredId(request.data?.stationId, "stationId");
  const wikiId = requiredId(request.data?.wikiId, "wikiId");
  const baseVersion = requiredPositiveInteger(request.data?.baseVersion, "baseVersion");
  const sourceVersion = requiredPositiveInteger(
    request.data?.sourceVersion,
    "sourceVersion",
  );
  const sourceYear = requiredPositiveInteger(request.data?.sourceYear, "sourceYear");
  if (sourceYear < 2000 || sourceYear > 2100) {
    throw new HttpsError("invalid-argument", "sourceYear 不合法。");
  }
  await validateStationId(stationId);

  const now = admin.firestore.Timestamp.now();
  const destinationYear = now.toDate().getUTCFullYear();
  const articleRef = wikiRef(stationId, wikiId);
  const sourceHistoryRef = historyRef(stationId, wikiId, sourceYear);
  const destinationHistoryRef = historyRef(stationId, wikiId, destinationYear);
  const userRef = db.collection("users").doc(uid);
  const citizenRef = mascotRef(stationId);

  return db.runTransaction(async (transaction) => {
    const baseSnapshots = await transaction.getAll(
      userRef,
      citizenRef,
      articleRef,
      sourceHistoryRef,
    );
    const [userSnapshot, mascotSnapshot, articleSnapshot, sourceSnapshot] =
      baseSnapshots;
    const destinationSnapshot = sourceYear === destinationYear ?
      sourceSnapshot : await transaction.get(destinationHistoryRef);

    assertNotBanned(userSnapshot.data() ?? {}, now);
    assertCitizen(mascotSnapshot.data() ?? {}, uid);
    const article = assertPublishedWiki(articleSnapshot);
    const currentVersion = typeof article.currentVersion === "number" ?
      Math.trunc(article.currentVersion) : 0;
    if (currentVersion !== baseVersion) {
      throw new HttpsError(
        "aborted",
        "Wiki 已被其他公民更新，請重新載入後再回溯。",
      );
    }

    const sourceRevision = revisionsFrom(sourceSnapshot.data() ?? {})
      .find((revision) => revision.version === sourceVersion);
    if (!sourceRevision) {
      throw new HttpsError("not-found", "找不到指定的 Wiki 版本。");
    }
    const destinationRevisions = revisionsFrom(destinationSnapshot.data() ?? {});

    const nextVersion = currentVersion + 1;
    const restoredBody = requiredString(
      sourceRevision.body,
      "revision.body",
      1,
      wikiBodyMaximumLength,
    );
    const revision: WikiRevision = {
      version: nextVersion,
      parentVersion: currentVersion,
      body: restoredBody,
      editorUid: uid,
      editSummary: `回溯至 v${sourceVersion}`,
      createdAt: now,
      bodyHash: bodyHash(restoredBody),
      restoredFromVersion: sourceVersion,
    };
    const nextRevisions = [...destinationRevisions, revision];
    assertHistoryDocumentSize(destinationYear, nextRevisions, now);
    const historyYears = Array.isArray(article.historyYears) ?
      article.historyYears.filter((value): value is number =>
        typeof value === "number" && Number.isInteger(value),
      ) : [];
    if (!historyYears.includes(destinationYear)) historyYears.push(destinationYear);

    transaction.update(articleRef, {
      body: restoredBody,
      updatedBy: uid,
      updatedAt: now,
      currentVersion: nextVersion,
      historyYears: historyYears.sort((a, b) => a - b),
      searchKeywordHashes: wikiSearchKeywordHashes(
        typeof article.title === "string" ? article.title : "",
        restoredBody,
        Array.isArray(article.comments) ? article.comments : [],
      ),
    });
    transaction.set(destinationHistoryRef, {
      year: destinationYear,
      revisionCount: nextRevisions.length,
      revisions: nextRevisions,
      updatedAt: now,
    });
    return {currentVersion: nextVersion};
  });
}

export const restoreStationWikiRevision = onCall(
  restoreStationWikiRevisionHandler,
);

export async function addStationWikiCommentHandler(
  request: WikiCallableRequest,
) {
  const uid = authenticatedUid(request);
  const stationId = requiredId(request.data?.stationId, "stationId");
  const wikiId = requiredId(request.data?.wikiId, "wikiId");
  const body = requiredString(
    request.data?.body,
    "body",
    1,
    wikiCommentMaximumLength,
  );
  await validateStationId(stationId);

  const now = admin.firestore.Timestamp.now();
  const articleRef = wikiRef(stationId, wikiId);
  const userRef = db.collection("users").doc(uid);
  const commentId = articleRef.collection("comment_ids").doc().id;

  await db.runTransaction(async (transaction) => {
    const [userSnapshot, articleSnapshot] = await transaction.getAll(
      userRef,
      articleRef,
    );
    assertNotBanned(userSnapshot.data() ?? {}, now);
    const article = assertPublishedWiki(articleSnapshot);
    const comments = Array.isArray(article.comments) ? article.comments : [];
    const nextComments = [
      ...comments,
      {
        commentId,
        authorUid: uid,
        authorName: publicUserName(userSnapshot.data() ?? {}),
        body,
        createdAt: now,
        status: "published",
      },
    ];
    const searchKeywordHashes = wikiSearchKeywordHashes(
      typeof article.title === "string" ? article.title : "",
      typeof article.body === "string" ? article.body : "",
      nextComments,
    );
    assertWikiArticleSize(article, nextComments, searchKeywordHashes);
    transaction.update(articleRef, {
      comments: nextComments,
      searchKeywordHashes,
    });
  });

  return {commentId};
}

export const addStationWikiComment = onCall(addStationWikiCommentHandler);

export async function reactToStationWikiHandler(request: WikiCallableRequest) {
  const uid = authenticatedUid(request);
  const stationId = requiredId(request.data?.stationId, "stationId");
  const wikiId = requiredId(request.data?.wikiId, "wikiId");
  const reaction = requiredString(request.data?.reaction, "reaction", 1, 20);
  if (
    reaction !== "useful" &&
    reaction !== "not_helpful" &&
    reaction !== "none"
  ) {
    throw new HttpsError("invalid-argument", "reaction 不合法。");
  }
  await validateStationId(stationId);

  const now = admin.firestore.Timestamp.now();
  const articleRef = wikiRef(stationId, wikiId);
  const reactionRef = articleRef.collection("reactions").doc(uid);
  const userRef = db.collection("users").doc(uid);

  return db.runTransaction(async (transaction) => {
    const [userSnapshot, articleSnapshot, reactionSnapshot] =
      await transaction.getAll(userRef, articleRef, reactionRef);
    assertNotBanned(userSnapshot.data() ?? {}, now);
    const article = assertPublishedWiki(articleSnapshot);
    const previous = reactionSnapshot.data()?.reaction;
    if (
      reaction === "none" &&
      previous !== "useful" &&
      previous !== "not_helpful"
    ) {
      return {
        reaction,
        usefulCount: Number(article.usefulCount ?? 0),
        notHelpfulCount: Number(article.notHelpfulCount ?? 0),
        changed: false,
      };
    }
    if (previous === reaction) {
      return {
        reaction,
        usefulCount: Number(article.usefulCount ?? 0),
        notHelpfulCount: Number(article.notHelpfulCount ?? 0),
        changed: false,
      };
    }

    let usefulCount = Math.max(0, Math.trunc(Number(article.usefulCount ?? 0)));
    let notHelpfulCount = Math.max(
      0,
      Math.trunc(Number(article.notHelpfulCount ?? 0)),
    );
    if (previous === "useful") usefulCount = Math.max(0, usefulCount - 1);
    if (previous === "not_helpful") {
      notHelpfulCount = Math.max(0, notHelpfulCount - 1);
    }
    if (reaction === "useful") usefulCount += 1;
    if (reaction === "not_helpful") notHelpfulCount += 1;

    transaction.update(articleRef, {usefulCount, notHelpfulCount});
    if (reaction === "none") {
      transaction.delete(reactionRef);
    } else {
      transaction.set(reactionRef, {
        uid,
        reaction,
        updatedAt: now,
      });
    }
    return {reaction, usefulCount, notHelpfulCount, changed: true};
  });
}

export const reactToStationWiki = onCall(reactToStationWikiHandler);
