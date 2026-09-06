import * as admin from "firebase-admin";
import {HttpsError, onCall} from "firebase-functions/v2/https";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

function requireRecipientUserName(value: unknown): string {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", "暱稱不合法。");
  }

  const userName = value.trim();
  if (userName.length < 1 || userName.length > 512) {
    throw new HttpsError("invalid-argument", "暱稱不合法。");
  }
  return userName;
}

function requireRecipientCallSign(value: unknown): string {
  if (typeof value !== "string" || !/^\d{4}$/.test(value)) {
    throw new HttpsError("invalid-argument", "呼號不合法。");
  }
  return value;
}

/**
 * 以暱稱與呼號確認私人信件收件者，只回傳寄信所需的 UID。
 * 空 select 不讀回 user document 欄位；limit(1) 將有效查詢限制為最多一次文件讀取。
 */
export const verifyPrivateMailRecipient = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "請先登入。");
  }

  const userName = requireRecipientUserName(request.data?.userName);
  const callSign = requireRecipientCallSign(request.data?.callSign);
  const snapshot = await db
    .collection("users")
    .where("userName", "==", userName)
    .where("callSign", "==", callSign)
    .limit(1)
    .select()
    .get();

  return {uid: snapshot.docs[0]?.id ?? null};
});
