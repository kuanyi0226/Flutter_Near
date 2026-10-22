import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {stationCoordinateForId} from "./station_catalog_service";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

const maximumReportsPerUser = 100;
const allowedContentTypes = new Set([
  "chat_message",
  "mirage_note",
  "wiki_post",
  "wiki_comment",
  "diary",
  "private_mail",
  "rv_message",
]);

type ReportCallableRequest = {
  auth?: {uid?: string} | null;
  data?: Record<string, unknown>;
};

function requireString(
  value: unknown,
  fieldName: string,
  minimumLength: number,
  maximumLength: number,
): string {
  if (
    typeof value !== "string" ||
    value.length < minimumLength ||
    value.length > maximumLength
  ) {
    throw new HttpsError("invalid-argument", `${fieldName} 不合法。`);
  }
  return value;
}

function objectValue(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value) ?
    value as Record<string, unknown> : {};
}

export async function submitUserReportHandler(request: ReportCallableRequest) {
  const reporterId = request.auth?.uid;
  if (!reporterId) {
    throw new HttpsError("unauthenticated", "請先登入。");
  }

  const requestedReportedUserId = requireString(
    request.data?.reportedUserId,
    "reportedUserId",
    1,
    128,
  );
  if (requestedReportedUserId.includes("/")) {
    throw new HttpsError("invalid-argument", "reportedUserId 不合法。");
  }

  const stationId = requireString(request.data?.stationId, "stationId", 1, 128);
  const contentType = requireString(
    request.data?.contentType,
    "contentType",
    1,
    40,
  );
  if (!allowedContentTypes.has(contentType)) {
    throw new HttpsError("invalid-argument", "contentType 不合法。");
  }

  const isWikiReport = contentType === "wiki_post" || contentType === "wiki_comment";
  const wikiId = isWikiReport ?
    requireString(request.data?.wikiId, "wikiId", 1, 128) : "";
  const commentId = contentType === "wiki_comment" ?
    requireString(request.data?.commentId, "commentId", 1, 128) : "";
  if (wikiId.includes("/") || commentId.includes("/")) {
    throw new HttpsError("invalid-argument", "Wiki 檢舉識別碼不合法。");
  }
  if (isWikiReport) {
    const projectId =
      process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT;
    const isDemoEmulator = Boolean(
      process.env.FIRESTORE_EMULATOR_HOST && projectId?.startsWith("demo-"),
    );
    if (!isDemoEmulator) {
      try {
        await stationCoordinateForId(stationId);
      } catch (_) {
        throw new HttpsError("invalid-argument", "stationId 不在正式站點清單中。");
      }
    }
  }

  const contentId = requireString(request.data?.contentId, "contentId", 0, 256);
  const isPrivateMailReport = contentType === "private_mail";
  if (isPrivateMailReport && (!contentId || contentId.includes("/"))) {
    throw new HttpsError("invalid-argument", "信件識別碼不合法。");
  }
  const isDiaryReport = contentType === "diary";
  const diaryIdParts = isDiaryReport ? contentId.split("/") : [];
  const diaryMonthKey = diaryIdParts[0] ?? "";
  const diaryEntryId = diaryIdParts[1] ?? "";
  if (
    isDiaryReport &&
    (diaryIdParts.length !== 2 ||
      !/^\d{4}_\d{2}$/.test(diaryMonthKey) ||
      !diaryEntryId ||
      diaryEntryId.length > 128)
  ) {
    throw new HttpsError("invalid-argument", "日記檢舉識別碼不合法。");
  }
  const contentSummary = requireString(
    request.data?.contentSummary,
    "contentSummary",
    0,
    3000,
  );
  const reportReason = requireString(
    request.data?.reportReason,
    "reportReason",
    1,
    120,
  );
  const reportDetails = requireString(
    request.data?.reportDetails,
    "reportDetails",
    0,
    1000,
  );

  const userRef = db.collection("users").doc(reporterId);
  const reportId = db.collection("reports").doc().id;

  await db.runTransaction(async (transaction) => {
    let reportedUserId = requestedReportedUserId;
    let verifiedStationId = stationId;
    let verifiedContentId = contentId;
    let verifiedContentSummary = contentSummary;
    let verifiedImageUrl = "";

    if (isWikiReport) {
      const wikiRef = db.collection("stations").doc(stationId)
        .collection("wiki").doc(wikiId);
      const wikiSnapshot = await transaction.get(wikiRef);
      if (
        !wikiSnapshot.exists ||
        wikiSnapshot.data()?.status !== "published" ||
        wikiSnapshot.data()?.deleted === true
      ) {
        throw new HttpsError("not-found", "找不到可檢舉的 Wiki 內容。");
      }
      const wikiData = wikiSnapshot.data() ?? {};
      if (contentType === "wiki_post") {
        reportedUserId = requireString(
          wikiData.createdBy,
          "wiki.createdBy",
          1,
          128,
        );
        const title = typeof wikiData.title === "string" ? wikiData.title : "";
        const body = typeof wikiData.body === "string" ? wikiData.body : "";
        verifiedContentId = wikiId;
        verifiedContentSummary = `${title}\n${body}`.slice(0, 3000);
      } else {
        const comments = Array.isArray(wikiData.comments) ? wikiData.comments : [];
        const comment = comments
          .map((value) => value !== null && typeof value === "object" ?
            value as Record<string, unknown> : {})
          .find((value) => value.commentId === commentId);
        if (!comment || comment.status !== "published") {
          throw new HttpsError("not-found", "找不到可檢舉的 Wiki 留言。");
        }
        reportedUserId = requireString(
          comment.authorUid,
          "comment.authorUid",
          1,
          128,
        );
        verifiedContentId = commentId;
        verifiedContentSummary = typeof comment.body === "string" ?
          comment.body.slice(0, 3000) : "";
      }
    }

    if (isDiaryReport) {
      const diaryRef = db.collection("users").doc(requestedReportedUserId)
        .collection("diary").doc(diaryMonthKey);
      const diarySnapshot = await transaction.get(diaryRef);
      const entries = objectValue(diarySnapshot.data()?.entries);
      const entry = objectValue(entries[diaryEntryId]);
      if (!diarySnapshot.exists || Object.keys(entry).length === 0) {
        throw new HttpsError("not-found", "找不到可檢舉的旅行日記。");
      }
      verifiedStationId = requireString(
        entry.stationId,
        "diary.stationId",
        1,
        128,
      );
      const stationName = typeof entry.stationNameZh === "string" ?
        entry.stationNameZh : "";
      const diaryText = typeof entry.text === "string" ? entry.text : "";
      verifiedContentSummary = `${stationName}\n${diaryText}`.slice(0, 3000);
      verifiedImageUrl = requireString(
        entry.imageUrl,
        "diary.imageUrl",
        1,
        4096,
      );
    }

    if (isPrivateMailReport) {
      const mailRef = userRef.collection("mailbox").doc(contentId);
      const mailSnapshot = await transaction.get(mailRef);
      const mailData = mailSnapshot.data() ?? {};
      const mailType = typeof mailData.type === "string" ?
        mailData.type : "userMsg";
      if (
        !mailSnapshot.exists ||
        (mailType !== "userMsg" && mailType !== "coffeeThank")
      ) {
        throw new HttpsError("not-found", "找不到可檢舉的私人信件。");
      }
      reportedUserId = requireString(
        mailData.senderId,
        "mail.senderId",
        1,
        128,
      );
      const mailStationId = typeof mailData.stationId === "string" ?
        mailData.stationId.trim() : "";
      verifiedStationId = mailStationId || stationId;
      const mailTitle = typeof mailData.title === "string" ?
        mailData.title : "";
      const mailContent = typeof mailData.content === "string" ?
        mailData.content : "";
      verifiedContentId = contentId;
      verifiedContentSummary = `${mailTitle}\n${mailContent}`.slice(0, 3000);
    }

    if (reportedUserId === reporterId || reportedUserId.includes("/")) {
      throw new HttpsError("invalid-argument", "reportedUserId 不合法。");
    }
    const reportRef = db.collection("reports").doc(reportedUserId);
    const [userSnapshot, reportSnapshot] = await transaction.getAll(
      userRef,
      reportRef,
    );
    const now = admin.firestore.Timestamp.now();
    const userData = userSnapshot.data() ?? {};
    const banExpiresAt = userData.banExpiresAt;
    if (
      userData.isBanned === true &&
      (!(banExpiresAt instanceof admin.firestore.Timestamp) ||
        banExpiresAt.toMillis() > now.toMillis())
    ) {
      throw new HttpsError("permission-denied", "封鎖期間無法提交檢舉。");
    }

    const existingData = reportSnapshot.data() ?? {};
    const existingList = Array.isArray(existingData.list)
      ? existingData.list
      : [];
    if (existingList.length >= maximumReportsPerUser) {
      throw new HttpsError(
        "resource-exhausted",
        "此帳號的待審檢舉已達上限。",
      );
    }

    transaction.set(reportRef, {
      reportedUserId,
      list: [
        ...existingList,
        {
          id: reportId,
          reporterId,
          stationId: verifiedStationId,
          contentType,
          contentId: verifiedContentId,
          contentSummary: verifiedContentSummary,
          ...(verifiedImageUrl ? {imageUrl: verifiedImageUrl} : {}),
          reportReason,
          reportDetails,
          status: "pending",
          timestamp: now,
          ...(isWikiReport ? {wikiId} : {}),
          ...(contentType === "wiki_comment" ? {commentId} : {}),
        },
      ],
      updatedAt: now,
    });
  });

  return {reportId};
}

export const submitUserReport = onCall(submitUserReportHandler);
