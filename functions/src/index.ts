import { onDocumentCreated, onDocumentUpdated } from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";

// 初始化 Admin SDK
if (!admin.apps.length) {
  admin.initializeApp();
}
const db = admin.firestore();

// ============================================================================
// 功能一：檢舉達標自動封鎖 (防禦惡意玩家)
// ============================================================================
export const checkAutoBanThreshold = onDocumentCreated("reports/{reportId}", async (event) => {
  const snap = event.data;
  if (!snap) return;

  const newReport = snap.data();
  const reportedUserId = newReport.reportedUserId;
  
  if (!reportedUserId) return;

  try {
    const now = new Date();
    // 抓取過去 24 小時的時間點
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
  
  if (!senderId) return;

  try {
    const now = new Date();
    const thirtyMinsAgo = new Date(now.getTime() - (30 * 60 * 1000));

    // 跨站點查詢該用戶在過去 30 分鐘內發送的訊息總數
    const spamQuery = db.collectionGroup("messages")
      .where("senderId", "==", senderId)
      .where("timestamp", ">=", thirtyMinsAgo);

    // 使用 count() 聚合查詢 (節省讀取費用)
    const aggregateSnapshot = await spamQuery.count().get();
    const messageCount = aggregateSnapshot.data().count;

    const threshold = 180;
    if (messageCount > threshold) {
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

// ============================================================================
// 功能三：圖騰畫布歷史快照 (RLE 像素壓縮演算法)
// ============================================================================
export const snapshotCanvasRLE = onDocumentUpdated("stations/{stationId}/canvas/current", async (event) => {
  const change = event.data;
  if (!change) return;

  const afterData = change.after.data();
  const beforeData = change.before.data();

  if (!afterData || !beforeData) return;

  const count = afterData.modificationCount || 0;
  const beforeCount = beforeData.modificationCount || 0;

  // 當修改次數突破 300 的倍數，且確定有實際增長時，觸發壓縮
  if (count > 0 && count % 300 === 0 && count !== beforeCount) {
    const pixelsMap = afterData.pixels || {};
    const gridSize = 100; // 固定 100x100 畫布

    let rleArray: string[] = [];
    let currentColor: string | null = null;
    let currentLength = 0;

    // 二維陣列巡覽，最大化壓縮連續同色區塊
    for (let y = 0; y < gridSize; y++) {
      for (let x = 0; x < gridSize; x++) {
        const key = `${x}_${y}`;
        // '00000000' 代表預設未填色的透明狀態
        const pixelColor = pixelsMap[key] || "00000000"; 

        if (pixelColor === currentColor) {
          currentLength++;
        } else {
          if (currentColor !== null) {
            rleArray.push(`${currentColor}:${currentLength}`);
          }
          currentColor = pixelColor;
          currentLength = 1;
        }
      }
    }
    
    // 推入迴圈結束後的最後一筆資料
    if (currentColor !== null) {
      rleArray.push(`${currentColor}:${currentLength}`);
    }

    // 將陣列轉化為單一逗號分隔字串，極致減少 Firestore Document 存儲體積
    const rleString = rleArray.join(',');
    const stationId = event.params.stationId; // v2 取得 param 的方式
    
    try {
      // 存入專屬的 canvas_history 子集合中
      await db.collection("stations")
        .doc(stationId)
        .collection("canvas_history")
        .add({
          snapshotIndex: count,
          compressedData: rleString,
          createdAt: admin.firestore.FieldValue.serverTimestamp()
        });

      console.log(`[Canvas RLE] 站點 ${stationId} 的縮時快照已儲存 (修改次數: ${count}).`);
    } catch (error) {
      console.error(`[Canvas RLE] 儲存站點 ${stationId} 快照時發生錯誤:`, error);
    }
  }
});