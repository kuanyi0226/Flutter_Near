// lib/services/mail_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

import '../classes/station_user.dart';
import '../materials/app_data.dart';
import '../materials/inventory_dictionary.dart';

/// 定義信件類型
enum MailType { system, reward, coffeeThank, userMsg, marketReward }

/// 交易所附件領取結果，供 UI 顯示本次實際領到的內容。
class MarketClaimResult {
  final int coins;
  final Map<String, int> returnedItems;

  const MarketClaimResult({required this.coins, required this.returnedItems});
}

class MailService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String plainEnvelopeItemId = '[item]plain_envelope';
  static const String heartEnvelopeItemId = '[item]heart_envelope';

  static CollectionReference<Map<String, dynamic>> _myMailboxRef(String uid) {
    return _db.collection('users').doc(uid).collection('mailbox');
  }

  /// 發送私人咖啡感謝信。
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

  /// 將信件標記為已讀。
  static Future<void> markAsRead(String mailId, bool isGlobal) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    if (isGlobal) {
      await _db.collection('users').doc(uid).update({
        'readGlobalMails': FieldValue.arrayUnion([mailId]),
      });
    } else {
      await _myMailboxRef(uid).doc(mailId).update({'isRead': true});
    }
  }

  /// 刪除信件。
  ///
  /// 私人信件除了 UI 檢查外，Service 層也會再次驗證：
  /// 1. 未閱讀不能刪除。
  /// 2. 尚未領取的交易所結算信不能刪除。
  /// 3. 一般官方 reward 信目前仍維持不可刪除。
  static Future<void> deleteMail(String mailId, bool isGlobal) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception('未登入');

    if (isGlobal) {
      await _db.collection('users').doc(uid).update({
        'deletedGlobalMails': FieldValue.arrayUnion([mailId]),
      });
      return;
    }

    final mailRef = _myMailboxRef(uid).doc(mailId);

    await _db.runTransaction((transaction) async {
      final mailSnap = await transaction.get(mailRef);
      if (!mailSnap.exists || mailSnap.data() == null) {
        throw Exception('信件不存在');
      }

      final data = mailSnap.data()!;
      final type = data['type'] as String? ?? MailType.userMsg.name;
      final isRead = data['isRead'] == true;
      final isClaimed = data['isClaimed'] == true;

      if (!isRead) {
        throw Exception('請先閱讀信件再進行刪除');
      }

      if (type == MailType.marketReward.name && !isClaimed) {
        throw Exception('此信件仍有尚未領取的交易所附件');
      }

      if (type == MailType.reward.name) {
        throw Exception('官方獎勵信件目前無法刪除');
      }

      transaction.delete(mailRef);
    });
  }

  /// 驗證呼號是否有效，若有效則回傳目標 UID。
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

  /// 通訊局開啟時一次讀取兩種信封庫存，不建立額外 listener。
  static Future<Map<String, int>> loadEnvelopeInventory() async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final snapshot = await _db.collection('users').doc(user.uid).get();
    if (!snapshot.exists || snapshot.data() == null) {
      throw Exception('找不到您的使用者資料');
    }

    final inventory = Map<String, dynamic>.from(
      snapshot.data()?['inventory'] as Map? ?? const {},
    );
    return {
      plainEnvelopeItemId:
          (inventory[plainEnvelopeItemId] as num?)?.toInt() ?? 0,
      heartEnvelopeItemId:
          (inventory[heartEnvelopeItemId] as num?)?.toInt() ?? 0,
    };
  }

  /// 安全扣除一個通訊信封並發送私人信件。
  ///
  /// 回傳該種信封扣除後的最新數量，供畫面直接更新，避免寄出後再次讀取。
  static Future<int> sendPrivateMail({
    required String targetUserId,
    required String title,
    required String content,
    required String envelopeItemId,
    required String envelopeType,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final userRef = _db.collection('users').doc(user.uid);
    final mailRef = _myMailboxRef(targetUserId).doc();
    final envelope = InventoryDictionary.get(envelopeItemId);
    var remainingAmount = 0;

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (!snapshot.exists) throw Exception('找不到您的使用者資料');

      final data = snapshot.data()!;
      final inventory = Map<String, dynamic>.from(
        data['inventory'] as Map? ?? const {},
      );
      final currentAmount = (inventory[envelopeItemId] as num?)?.toInt() ?? 0;
      if (currentAmount < 1) {
        throw Exception('${envelope.nameZh}不足，請先至個人工作坊製作');
      }
      remainingAmount = currentAmount - 1;
      inventory[envelopeItemId] = remainingAmount;
      transaction.update(userRef, {'inventory': inventory});
      transaction.set(mailRef, {
        'type': MailType.userMsg.name,
        'senderId': user.uid,
        'senderName': user.userName,
        'title': title,
        'content': content,
        'envelopeType': envelopeType,
        'envelopeItemId': envelopeItemId,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    return remainingAmount;
  }

  /// 安全領取交易所附件。
  ///
  /// Cloud Function 新格式：
  ///   attachedCoin: int
  ///   unsoldItems: { itemId: amount, ... }
  ///
  /// 同時保留舊格式 unsoldItemId / unsoldAmount 的相容處理。
  static Future<MarketClaimResult> claimMarketReward(String mailId) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final userRef = _db.collection('users').doc(user.uid);
    final mailRef = _myMailboxRef(user.uid).doc(mailId);

    int newCoinBalance = user.coin;
    int claimedCoins = 0;
    Map<String, int> claimedItems = <String, int>{};

    await _db.runTransaction((transaction) async {
      final mailSnap = await transaction.get(mailRef);
      final userSnap = await transaction.get(userRef);

      if (!mailSnap.exists || mailSnap.data() == null) {
        throw Exception('信件不存在');
      }
      if (!userSnap.exists || userSnap.data() == null) {
        throw Exception('找不到使用者資料');
      }

      final mailData = mailSnap.data()!;
      final mailType = mailData['type'] as String?;

      if (mailType != MailType.marketReward.name) {
        throw Exception('這不是交易所結算信件');
      }
      if (mailData['isClaimed'] == true) {
        throw Exception('此附件已經領取過了！');
      }

      claimedCoins = (mailData['attachedCoin'] as num?)?.toInt() ?? 0;
      if (claimedCoins < 0) claimedCoins = 0;

      claimedItems = _parseUnsoldItems(mailData);

      final userData = userSnap.data()!;
      final currentCoin = (userData['coin'] as num?)?.toInt() ?? 0;
      newCoinBalance = currentCoin + claimedCoins;

      final updatedInventory = Map<String, dynamic>.from(
        userData['inventory'] as Map? ?? <String, dynamic>{},
      );

      for (final entry in claimedItems.entries) {
        if (entry.value <= 0) continue;

        final currentAmount =
            (updatedInventory[entry.key] as num?)?.toInt() ?? 0;
        updatedInventory[entry.key] = currentAmount + entry.value;
      }

      // 使用完整 inventory map 寫回，避免 itemId 內含特殊字元時，
      // inventory.xxx 的點路徑更新造成解析錯誤。
      transaction.set(userRef, {
        'coin': newCoinBalance,
        'inventory': updatedInventory,
      }, SetOptions(merge: true));

      transaction.update(mailRef, {
        'isClaimed': true,
        'isRead': true,
        'claimedAt': FieldValue.serverTimestamp(),
      });
    });

    // 讓依賴 AppData 的頁面立即取得新的幣值。
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: newCoinBalance,
    );

    return MarketClaimResult(
      coins: claimedCoins,
      returnedItems: Map<String, int>.unmodifiable(claimedItems),
    );
  }

  static Map<String, int> _parseUnsoldItems(Map<String, dynamic> mailData) {
    final result = <String, int>{};
    final rawUnsoldItems = mailData['unsoldItems'];

    if (rawUnsoldItems is Map) {
      for (final entry in rawUnsoldItems.entries) {
        final itemId = entry.key.toString();
        final amount = (entry.value as num?)?.toInt() ?? 0;
        if (itemId.isNotEmpty && amount > 0) {
          result[itemId] = amount;
        }
      }
    }

    // 舊版單品結構相容。
    final oldItemId = mailData['unsoldItemId'] as String?;
    final oldAmount = (mailData['unsoldAmount'] as num?)?.toInt() ?? 0;
    if (oldItemId != null && oldItemId.isNotEmpty && oldAmount > 0) {
      result[oldItemId] = (result[oldItemId] ?? 0) + oldAmount;
    }

    return result;
  }
}
