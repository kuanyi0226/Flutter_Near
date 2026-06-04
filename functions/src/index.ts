import { onDocumentCreated } from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";

// 初始化 Admin SDK (這讓 Function 擁有無視 Firestore Rules 的神級權限)
admin.initializeApp();
const db = admin.firestore();

// 監聽 'reports' 集合中每一筆「新增」的檢舉 (使用 v2 語法)
export const checkAutoBanThreshold = onDocumentCreated("reports/{reportId}", async (event) => {
  // 1. 取得剛剛新增的檢舉資料 snapshot
  const snap = event.data;
  if (!snap) return; // 防呆機制：確保資料存在

  const newReport = snap.data();
  const reportedUserId = newReport.reportedUserId;
  
  // 如果沒有被檢舉人的 ID，直接結束
  if (!reportedUserId) return;

  try {
    // 2. 計算 24 小時前的時間點
    const now = new Date();
    const oneDayAgo = new Date(now.getTime() - (24 * 60 * 60 * 1000));

    // 3. 查詢該被檢舉用戶在過去 24 小時內收到的所有檢舉
    const reportsSnapshot = await db.collection("reports")
      .where("reportedUserId", "==", reportedUserId)
      .where("timestamp", ">=", oneDayAgo)
      .get();

    // 4. 計算「不同」的檢舉人數 (使用 Set 來過濾重複的 reporterId)
    // 這能防止同一個帳號瘋狂連點 3 次檢舉來惡意弄死別人
    const uniqueReporters = new Set<string>();
    
    reportsSnapshot.docs.forEach((doc) => {
      const data = doc.data();
      if (data.reporterId) {
        uniqueReporters.add(data.reporterId);
      }
    });

    // 5. 判斷是否超過自動封鎖閾值 (3個不同的人檢舉)
    const threshold = 3;
    if (uniqueReporters.size >= threshold) {
      
      // 6. 達標！使用 Admin 權限強制修改使用者的 isBanned 狀態
      await db.collection("users").doc(reportedUserId).update({
        isBanned: true,
        bannedAt: admin.firestore.FieldValue.serverTimestamp(),
        banReason: `系統自動封鎖：24小時內遭 ${uniqueReporters.size} 名不同使用者檢舉`,
      });

      console.log(`[Auto-Ban] 用戶 ${reportedUserId} 已被自動封鎖。`);
    } else {
      console.log(`[Status] 用戶 ${reportedUserId} 目前檢舉人數: ${uniqueReporters.size}/3，未達封鎖標準。`);
    }

  } catch (error) {
    console.error("執行自動封鎖檢查時發生錯誤:", error);
  }
});