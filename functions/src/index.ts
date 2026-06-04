import { onDocumentCreated } from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";

// 初始化 Admin SDK
admin.initializeApp();
const db = admin.firestore();

// ============================================================================
// 功能一：檢舉達標自動封鎖
// ============================================================================
export const checkAutoBanThreshold = onDocumentCreated("reports/{reportId}", async (event) => {
  const snap = event.data;
  if (!snap) return;

  const newReport = snap.data();
  const reportedUserId = newReport.reportedUserId;
  
  if (!reportedUserId) return;

  try {
    const now = new Date();
    const oneDayAgo = new Date(now.getTime() - (24 * 60 * 60 * 1000));

    const reportsSnapshot = await db.collection("reports")
      .where("reportedUserId", "==", reportedUserId)
      .where("timestamp", ">=", oneDayAgo)
      .get();

    const uniqueReporters = new Set<string>();
    
    reportsSnapshot.docs.forEach((doc) => {
      const data = doc.data();
      if (data.reporterId) {
        uniqueReporters.add(data.reporterId);
      }
    });

    const threshold = 3;
    if (uniqueReporters.size >= threshold) {
      await db.collection("users").doc(reportedUserId).update({
        isBanned: true,
        bannedAt: admin.firestore.FieldValue.serverTimestamp(),
        banReason: `系統自動封鎖：24小時內遭 ${uniqueReporters.size} 名不同使用者檢舉`,
      });
      console.log(`[Auto-Ban] 用戶 ${reportedUserId} 已被自動封鎖。`);
    }

  } catch (error) {
    console.error("執行自動封鎖檢查時發生錯誤:", error);
  }
});

// ============================================================================
// 功能二：防洗版攻擊監控 (30 分鐘內超過 180 則訊息)
// ============================================================================
export const checkSpamBehavior = onDocumentCreated("stations/{stationId}/messages/{messageId}", async (event) => {
  const snap = event.data;
  if (!snap) return;

  const messageData = snap.data();
  const senderId = messageData.senderId;
  
  // 如果沒有發送者 ID，直接結束
  if (!senderId) return;

  try {
    // 1. 計算 30 分鐘前的時間點
    const now = new Date();
    const thirtyMinsAgo = new Date(now.getTime() - (30 * 60 * 1000));

    // 2. 跨站點查詢該用戶在過去 30 分鐘內發送的訊息總數
    // 使用 collectionGroup 可以防止他「在這個站點發 90 則、跑到另一個站點發 90 則」的繞過手法
    const spamQuery = db.collectionGroup("messages")
      .where("senderId", "==", senderId)
      .where("timestamp", ">=", thirtyMinsAgo);

    // 3. 使用 count() 聚合查詢 (極度省資源、省錢)
    const aggregateSnapshot = await spamQuery.count().get();
    const messageCount = aggregateSnapshot.data().count;

    // 4. 判斷是否超過洗版閾值 (180 則)
    const threshold = 180;
    if (messageCount > threshold) {
      
      // 5. 達標！強制修改使用者的 isBanned 狀態
      await db.collection("users").doc(senderId).update({
        isBanned: true,
        bannedAt: admin.firestore.FieldValue.serverTimestamp(),
        banReason: `系統自動封鎖：30分鐘內發布超過 ${threshold} 則訊息 (洗版攻擊)`,
      });

      console.log(`[Anti-Spam] 用戶 ${senderId} 已被系統自動封鎖。30分鐘內發送了 ${messageCount} 則訊息。`);
    }

  } catch (error) {
    console.error("執行洗版防護檢查時發生錯誤:", error);
  }
});