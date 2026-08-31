import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

const maximumReportsPerUser = 100;
const allowedContentTypes = new Set(["chat_message", "mirage_note"]);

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

export const submitUserReport = onCall(async (request) => {
  const reporterId = request.auth?.uid;
  if (!reporterId) {
    throw new HttpsError("unauthenticated", "請先登入。");
  }

  const reportedUserId = requireString(
    request.data?.reportedUserId,
    "reportedUserId",
    1,
    128,
  );
  if (reportedUserId === reporterId || reportedUserId.includes("/")) {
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

  const contentId = requireString(request.data?.contentId, "contentId", 0, 256);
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

  const reportRef = db.collection("reports").doc(reportedUserId);
  const userRef = db.collection("users").doc(reporterId);
  const reportId = db.collection("reports").doc().id;

  await db.runTransaction(async (transaction) => {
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
          stationId,
          contentType,
          contentId,
          contentSummary,
          reportReason,
          reportDetails,
          status: "pending",
          timestamp: now,
        },
      ],
      updatedAt: now,
    });
  });

  return {reportId};
});
