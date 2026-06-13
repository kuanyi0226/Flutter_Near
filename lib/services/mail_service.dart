// lib/services/mail_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/app_data.dart';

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

  /// 🌟 2. 將信件標記為已讀 (區分全服與私人)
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

  /// 🌟 3. 刪除信件 (區分全服與私人)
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
}
