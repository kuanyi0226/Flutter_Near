// lib/services/mail_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../materials/app_data.dart';
import 'achievement_service.dart';
import 'crash_reporting_service.dart';
import 'transaction_service.dart';
import 'station_service.dart';

/// 定義信件類型
enum MailType { system, reward, coffeeThank, userMsg, marketReward }

/// 官方信件附件領取結果。
class OfficialMailClaimResult {
  final int coins;
  final int oldWorldGold;
  final Map<String, int> items;
  final String? title;
  final String? badge;

  const OfficialMailClaimResult({
    required this.coins,
    required this.oldWorldGold,
    required this.items,
    required this.title,
    required this.badge,
  });
}

/// 交易所附件領取結果，供 UI 顯示本次實際領到的內容。
class MarketClaimResult {
  final int coins;
  final Map<String, int> returnedItems;

  const MarketClaimResult({required this.coins, required this.returnedItems});
}

class MailService {
  static Map<String, String> _stationOrigin(
    String? stationId, {
    String? stationNameZh,
    String? stationNameEn,
  }) {
    final id = stationId?.trim() ?? '';
    final station = id.isEmpty ? null : StationService.getStationById(id);
    return {
      'stationId': id,
      'stationNameZh': stationNameZh?.trim().isNotEmpty == true
          ? stationNameZh!.trim()
          : station?.nameZh ?? '',
      'stationNameEn': stationNameEn?.trim().isNotEmpty == true
          ? stationNameEn!.trim()
          : station?.nameEn ?? '',
    };
  }

  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String plainEnvelopeItemId = '[item]plain_envelope';
  static const String heartEnvelopeItemId = '[item]heart_envelope';

  static Future<HttpsCallableResult<T>> _callMailFunction<T>(
    String name,
    Map<String, dynamic> data,
  ) {
    return CrashReportingService.runBoundary(
      feature: 'mail',
      operation: '${name}_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () =>
          FirebaseFunctions.instance.httpsCallable(name).call<T>(data),
    );
  }

  static CollectionReference<Map<String, dynamic>> _myMailboxRef(String uid) {
    return _db.collection('users').doc(uid).collection('mailbox');
  }

  /// 發送私人咖啡感謝信。
  static Future<void> sendCoffeeThankYou({
    required String targetUserId,
    required String senderName,
    String? customMessage,
    String? stationId,
  }) async {
    final String content =
        (customMessage != null && customMessage.trim().isNotEmpty)
        ? customMessage
        : '（這名過客默默地喝完了你的咖啡，並向你點頭致意。）';

    await _myMailboxRef(targetUserId).add({
      'type': MailType.coffeeThank.name,
      ..._stationOrigin(stationId),
      'senderId': AppData.stationUser?.uid ?? 'unknown',
      'senderName': senderName,
      'title': '來自 $senderName 的咖啡感謝信',
      'content': content,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// 將信件標記為已讀。
  ///
  /// 官方信件的已讀狀態不再寫入 users/{uid}。
  /// 後端會把目前 uid 加到該官方信件 element 的 readBy field。
  static Future<void> markAsRead(String mailId, bool isGlobal) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    if (isGlobal) {
      await _callMailFunction<Map<String, dynamic>>('markOfficialMailRead', {
        'mailId': mailId,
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
  /// 3. 官方 reward 信在尚未領取附件時不能刪除。
  static Future<void> deleteMail(String mailId, bool isGlobal) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception('未登入');

    if (isGlobal) {
      await _callMailFunction<Map<String, dynamic>>('deleteOfficialMail', {
        'mailId': mailId,
      });
      return;
    }

    final mailRef = _myMailboxRef(uid).doc(mailId);

    final transactionFuture = _db.runTransaction((transaction) async {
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

      transaction.delete(mailRef);
    });
    await CrashReportingService.trackBoundaryFuture(
      feature: 'mail',
      operation: 'delete_private_mail_transaction',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      future: transactionFuture,
    );
  }

  /// 驗證呼號是否有效，若有效則回傳目標 UID。
  static Future<String?> verifyCallSign(
    String userName,
    String callSign,
  ) async {
    final response = await _callMailFunction<Map<String, dynamic>>(
      'verifyPrivateMailRecipient',
      {'userName': userName, 'callSign': callSign},
    );
    final uid = response.data['uid'];
    return uid is String && uid.isNotEmpty ? uid : null;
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
    String? stationId,
    String? stationNameZh,
    String? stationNameEn,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final result = await EconomyTransactionService.execute(
      operation: 'send_private_mail',
      payload: <String, dynamic>{
        'targetUserId': targetUserId,
        ..._stationOrigin(
          stationId,
          stationNameZh: stationNameZh,
          stationNameEn: stationNameEn,
        ),
        'title': title,
        'content': content,
        'envelopeItemId': envelopeItemId,
        'envelopeType': envelopeType,
      },
    );
    return (result['remainingAmount'] as num?)?.toInt() ?? 0;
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

    final result = await EconomyTransactionService.execute(
      operation: 'claim_market_reward',
      payload: <String, dynamic>{'mailId': mailId},
    );
    final newCoinBalance = (result['coin'] as num?)?.toInt() ?? user.coin;
    final claimedCoins = (result['claimedCoins'] as num?)?.toInt() ?? 0;
    final claimedItems = <String, int>{};
    final rawItems = result['returnedItems'];
    if (rawItems is Map) {
      for (final entry in rawItems.entries) {
        final amount = (entry.value as num?)?.toInt() ?? 0;
        if (amount > 0) claimedItems[entry.key.toString()] = amount;
      }
    }

    // 讓依賴 AppData 的頁面立即取得新的幣值。
    AppData.stationUser = user.copyWith(coin: newCoinBalance);
    if (claimedCoins > 0) {
      AchievementService.trackProgress(
        achievementId: 'market_earned_coin_count',
        count: claimedCoins,
      );
    }

    return MarketClaimResult(
      coins: claimedCoins,
      returnedItems: Map<String, int>.unmodifiable(claimedItems),
    );
  }

  /// 透過 Cloud Function 安全領取官方信件附件。
  ///
  /// 後端 transaction 會同時驗證官方信件、永久領取 receipt，並更新
  /// coin、old_world_gold、inventory、titles 與 badges，客戶端不負責安全判斷。
  static Future<OfficialMailClaimResult> claimOfficialMailReward(
    String mailId,
  ) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final response = await _callMailFunction<Map<String, dynamic>>(
      'claimOfficialMailReward',
      {'mailId': mailId},
    );
    final data = Map<String, dynamic>.from(response.data);
    final rewards = Map<String, dynamic>.from(
      data['rewards'] as Map? ?? const <String, dynamic>{},
    );
    final balances = Map<String, dynamic>.from(
      data['balances'] as Map? ?? const <String, dynamic>{},
    );
    final rawItems = rewards['inventory'];
    final items = <String, int>{};

    if (rawItems is Map) {
      for (final entry in rawItems.entries) {
        final amount = (entry.value as num?)?.toInt() ?? 0;
        if (amount > 0) items[entry.key.toString()] = amount;
      }
    }

    final newCoinBalance = (balances['coin'] as num?)?.toInt() ?? user.coin;
    final newOldWorldGold =
        (balances['old_world_gold'] as num?)?.toInt() ?? user.old_world_gold;

    AppData.stationUser = user.copyWith(
      coin: newCoinBalance,
      oldWorldGold: newOldWorldGold,
    );

    return OfficialMailClaimResult(
      coins: (rewards['coin'] as num?)?.toInt() ?? 0,
      oldWorldGold: (rewards['old_world_gold'] as num?)?.toInt() ?? 0,
      items: Map<String, int>.unmodifiable(items),
      title: _optionalRewardString(rewards['title']),
      badge: _optionalRewardString(rewards['badge']),
    );
  }

  static String? _optionalRewardString(dynamic value) {
    final normalized = value is String ? value.trim() : '';
    return normalized.isEmpty ? null : normalized;
  }
}
