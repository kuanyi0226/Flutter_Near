// lib/services/mail_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/app_data.dart';
import '../classes/station_user.dart';

/// 定義信件類型（擴充性極高）
enum MailType {
  system, // 官方公告
  reward, // 官方發放福利 (未來可擴充領取附件功能)
  coffeeThank, // 咖啡感謝信
  userMsg, // 玩家私訊
}

class MailService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 取得使用者個人信箱的路徑
  static CollectionReference<Map<String, dynamic>> _myMailboxRef(String uid) {
    return _db.collection('users').doc(uid).collection('mailbox');
  }

  /// 1. 發送私人咖啡感謝信給指定玩家
  static Future<void> sendCoffeeThankYou({
    required String targetUserId,
    required String senderName,
    String? customMessage,
  }) async {
    final String content =
        (customMessage != null && customMessage.trim().isNotEmpty)
        ? customMessage
        : '（這名過客默默地喝完了你的咖啡，並向你點頭致意。）';

    await _myMailboxRef(targetUserId).add({
      'type': MailType.coffeeThank.name,
      'senderId': AppData.stationUser?.uid ?? 'unknown',
      'senderName': senderName,
      'title': '來自 $senderName 的咖啡感謝信',
      'content': content,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// 2. 將信件標記為已讀 (區分全服與私人)
  static Future<void> markAsRead(String mailId, bool isGlobal) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    if (isGlobal) {
      // 全服公告：把 ID 塞進自己的 readGlobalMails 陣列裡
      await _db.collection('users').doc(uid).update({
        'readGlobalMails': FieldValue.arrayUnion([mailId]),
      });
    } else {
      // 私人信件：直接更改文檔狀態
      await _myMailboxRef(uid).doc(mailId).update({'isRead': true});
    }
  }

  /// 3. 刪除信件 (區分全服與私人)
  static Future<void> deleteMail(String mailId, bool isGlobal) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    if (isGlobal) {
      // 全服公告：把 ID 塞進自己的 deletedGlobalMails 陣列裡，UI 端就會過濾掉
      await _db.collection('users').doc(uid).update({
        'deletedGlobalMails': FieldValue.arrayUnion([mailId]),
      });
    } else {
      // 私人信件：直接從資料庫刪除
      await _myMailboxRef(uid).doc(mailId).delete();
    }
  }

  // ==========================================
  // 📻 荒野呼號與私訊系統
  // ==========================================

  /// 🌟 4. 驗證呼號是否有效，若有效則回傳目標 UID
  /// 此設計能極大化減少 Firebase 讀取次數，一次 Query 即可確認
  static Future<String?> verifyCallSign(
    String userName,
    String callSign,
  ) async {
    final snap = await _db
        .collection('users')
        .where('userName', isEqualTo: userName)
        .where('callSign', isEqualTo: callSign)
        .limit(1)
        .get();

    if (snap.docs.isNotEmpty) {
      return snap.docs.first.id;
    }
    return null;
  }

  /// 🌟 5. 安全扣款並發送私人信件 (綁定 Transaction 防止超扣)
  static Future<void> sendPrivateMail({
    required String targetUserId,
    required String title,
    required String content,
    required int cost,
    required String envelopeType,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    int newCoinBalance = 0;
    final docRef = _db.collection('users').doc(user.uid);

    // Step A: 安全扣除站緣幣
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) throw Exception('找不到您的使用者資料');

      final currentCoin = snapshot.data()?['coin'] ?? 0;
      if (currentCoin < cost) {
        throw Exception('站緣幣不足，無法購買該款訊號紙。');
      }

      newCoinBalance = currentCoin - cost;
      transaction.update(docRef, {'coin': FieldValue.increment(-cost)});
    });

    // Step B: 更新本地狀態
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: newCoinBalance,
    );

    // Step C: 投遞信件到對方信箱
    await _myMailboxRef(targetUserId).add({
      'type': MailType.userMsg.name,
      'senderId': user.uid,
      'senderName': user.userName,
      'title': title,
      'content': content,
      'envelopeType': envelopeType, // 儲存信封樣式 (basic, pinkHeart)
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
