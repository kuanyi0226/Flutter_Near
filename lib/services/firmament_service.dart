// lib/services/firmament_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../materials/app_data.dart';
import '../classes/station.dart';
import 'crash_reporting_service.dart';
import 'station_service.dart';
import 'transaction_service.dart';

class FirmamentService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Fetch visited stations
  static Future<List<Station>> getVisitedStations() async {
    try {
      final uid = AppData.stationUser?.uid;
      if (uid == null) return [];

      final doc = await _db
          .collection('users')
          .doc(uid)
          .collection('history')
          .doc('station_history')
          .get();

      if (!doc.exists || doc.data() == null) return [];

      final data = doc.data()!;
      final rawLists = <dynamic>[
        data['station_list'],
        data['station list of map'],
      ];

      List<Station> visitedStations = [];
      final visitedIds = <String>{};

      for (final rawList in rawLists) {
        if (rawList is! List) continue;
        for (final item in rawList) {
          if (item is Map && item.containsKey('id')) {
            final stationId = item['id']?.toString().trim() ?? '';
            if (stationId.isEmpty || !visitedIds.add(stationId)) continue;

            final station = StationService.getStationById(stationId);
            if (station != null) {
              visitedStations.add(station);
            }
          }
        }
      }

      return visitedStations;
    } catch (e) {
      debugPrint("Error fetching visited stations: $e");
      return [];
    }
  }
}

class ValhallaBanner {
  final String id;
  final String name;
  final bool isLimited;
  final List<String> limitedIds;
  final List<String> standardIds;
  final DateTime? endTime; // Used for the UI countdown timer

  ValhallaBanner({
    required this.id,
    required this.name,
    required this.isLimited,
    required this.limitedIds,
    required this.standardIds,
    this.endTime,
  });
}

class ValhallaService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Local standard banner configuration relying on standardIds
  static final ValhallaBanner _standardBanner = ValhallaBanner(
    id: 'standard_banner_01',
    name: '歲月長河',
    isLimited: false,
    limitedIds: [],
    standardIds: ['basketball_boy', 'ballerina', 'dame'],
    endTime: null,
  );

  // Fetch active banners from Firestore via Stream
  static Stream<List<ValhallaBanner>> streamActiveBanners() {
    return _db.collection('official').doc('valhalla').snapshots().map((doc) {
      List<ValhallaBanner> banners = [_standardBanner];

      if (doc.exists && doc.data() != null) {
        final List<dynamic> bannerList = doc.data()!['active_banners'] ?? [];
        final now = DateTime.now();

        for (var b in bannerList) {
          if (b is Map<String, dynamic>) {
            Timestamp? startTs = b['start_time'];
            Timestamp? endTs = b['end_time'];

            if (startTs != null && endTs != null) {
              DateTime start = startTs.toDate();
              DateTime end = endTs.toDate();

              // Check if the banner is currently active
              if (now.isAfter(start) && now.isBefore(end)) {
                banners.add(
                  ValhallaBanner(
                    id: b['id'] ?? 'unknown',
                    name: b['name'] ?? '限定祈願',
                    isLimited: true,
                    limitedIds: List<String>.from(b['limited_ids'] ?? []),
                    standardIds: List<String>.from(b['standard_ids'] ?? []),
                    endTime: end,
                  ),
                );
              }
            }
          }
        }
      }
      return banners;
    });
  }

  // Execute gacha pull transaction
  static Future<List<Map<String, dynamic>>> performGachaPull(
    ValhallaBanner banner,
    int pulls,
  ) async {
    if (AppData.stationUser?.uid == null) {
      throw Exception("User not logged in");
    }
    final response = await EconomyTransactionService.execute(
      operation: 'perform_valhalla_gacha',
      payload: <String, dynamic>{'bannerId': banner.id, 'pulls': pulls},
    );
    final results = (response['results'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .toList(growable: false);
    final user = AppData.stationUser;
    final oldWorldGold = (response['old_world_gold'] as num?)?.toInt();
    if (user != null && oldWorldGold != null) {
      AppData.stationUser = user.copyWith(oldWorldGold: oldWorldGold);
    }
    return results;
  }
}

/// 交易所禁售規則。
///
/// 新增禁售品時優先加入 [blockedItemIds]；若整個系列都禁售，則加入
/// [blockedItemPrefixes]。UI 會隱藏禁售品，Service 仍會再次驗證，避免
/// 修改版 App 或舊版客戶端繞過限制。
class MarketTradePolicy {
  const MarketTradePolicy._();

  static const Set<String> blockedItemIds = <String>{
    // 後續可在此加入單一道具 ID。
  };

  static const List<String> blockedItemPrefixes = <String>[
    // 所有守護神信物禁止販售。
    '[item]guardian_token_',
  ];

  static bool canSell(String itemId) {
    if (blockedItemIds.contains(itemId)) return false;
    return !blockedItemPrefixes.any(itemId.startsWith);
  }

  static String blockedReason(String itemId) {
    if (itemId.startsWith('[item]guardian_token_')) {
      return '守護神信物不可在交易所販售';
    }
    return '此道具不可在交易所販售';
  }
}

class MarketListingItem {
  final String itemId;
  final int amount;
  final int price;

  const MarketListingItem({
    required this.itemId,
    required this.amount,
    required this.price,
  });
}

class MarketService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 取消自己的營業攤位，交由後端以同一筆結算交易建立交易所信件。
  static Future<void> cancelSelling(String stallId) async {
    if (AppData.stationUser?.uid == null) throw Exception('未登入');

    await CrashReportingService.runBoundary(
      feature: 'marketplace',
      operation: 'cancel_market_stall_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => FirebaseFunctions.instance
          .httpsCallable('cancelMarketStall')
          .call({'stallId': stallId}),
    );
  }

  /// 分頁讀取攤位 (1~50號，每頁10個，減少讀取成本)
  static Stream<QuerySnapshot> streamStalls(int page) {
    // 假設攤位 ID 為 1 到 50 補零，例如 '01', '02' ... '50'
    String startId = ((page - 1) * 10 + 1).toString().padLeft(2, '0');
    String endId = (page * 10).toString().padLeft(2, '0');

    return _db
        .collection('marketplace')
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: startId)
        .where(FieldPath.documentId, isLessThanOrEqualTo: endId)
        .snapshots();
  }

  /// 選擇空攤位（轉為準備中，鎖定 5 分鐘防搶）
  static Future<void> lockStallForPrep(String stallId) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception("未登入");

    final now = DateTime.now();

    final myStallsSnapshot = await _db
        .collection('marketplace')
        .where('sellerId', isEqualTo: uid)
        .get();

    final WriteBatch cleanupBatch = _db.batch();
    bool hasExpiredPrepStall = false;

    for (final doc in myStallsSnapshot.docs) {
      final data = doc.data();
      final status = data['status'] as String? ?? 'empty';

      // 🌟 修正：營業中的攤位 (無論是否過期) 絕對不能由前端清除！必須等待 Backend Functions 結算發信。
      if (status == 'selling') {
        final Timestamp? expiresAt = data['expiresAt'] as Timestamp?;
        if (expiresAt != null && !expiresAt.toDate().isAfter(now)) {
          throw Exception("您有一個攤位正在結算中，請等待系統發送收益信件！");
        } else {
          throw Exception("您已經有一個攤位在營業中了！");
        }
      }
      // 只有「準備中」且過期的幽靈攤位，才允許由前端順手清理
      else if (status == 'preparing') {
        final Timestamp? lockedUntil = data['prepLockedUntil'] as Timestamp?;
        if (lockedUntil != null && lockedUntil.toDate().isAfter(now)) {
          throw Exception("您已經有一個攤位在準備中了！");
        } else {
          hasExpiredPrepStall = true;
          cleanupBatch.set(doc.reference, {
            'status': 'empty',
            'sellerId': null,
            'sellerName': null,
            'prepLockedUntil': null,
            'expiresAt': null,
            'items': FieldValue.delete(),
            'earnedCoins': 0,
          }, SetOptions(merge: true));
        }
      }
    }

    if (hasExpiredPrepStall) {
      await cleanupBatch.commit();
    }

    final stallRef = _db.collection('marketplace').doc(stallId);

    await _db.runTransaction((transaction) async {
      final snap = await transaction.get(stallRef);
      final transactionNow = DateTime.now();

      if (snap.exists && snap.data() != null) {
        final data = snap.data()!;
        final status = data['status'] as String? ?? 'empty';

        // 🌟 修正：如果目標攤位是 selling，不管有沒有過期都必須阻擋覆蓋
        if (status == 'selling') {
          throw Exception("此攤位已被佔用或正在結算中！");
        } else if (status == 'preparing') {
          final Timestamp? lockedUntil = data['prepLockedUntil'] as Timestamp?;
          final isStillPreparing =
              lockedUntil != null &&
              lockedUntil.toDate().isAfter(transactionNow);

          if (isStillPreparing) {
            throw Exception("此攤位已被其他旅行者佔用！");
          }
        }
      }

      transaction.set(stallRef, {
        'status': 'preparing',
        'sellerId': uid,
        'sellerName': null,
        'prepLockedUntil': Timestamp.fromDate(
          transactionNow.add(const Duration(minutes: 5)),
        ),
        'expiresAt': null,
        'items': FieldValue.delete(),
        'earnedCoins': 0,
      }, SetOptions(merge: true));
    });
  }

  /// 正式上架多個品項，並一次扣除背包物資
  static Future<void> startSelling(
    String stallId,
    List<MarketListingItem> listingItems,
  ) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) {
      throw Exception("未登入");
    }

    if (listingItems.isEmpty) {
      throw Exception("請至少選擇一項商品");
    }

    // 防止相同 itemId 重複送入
    final uniqueItemIds = listingItems.map((item) => item.itemId).toSet();

    if (uniqueItemIds.length != listingItems.length) {
      throw Exception("商品清單包含重複品項");
    }

    for (final item in listingItems) {
      if (!MarketTradePolicy.canSell(item.itemId)) {
        throw Exception(MarketTradePolicy.blockedReason(item.itemId));
      }

      if (item.amount <= 0) {
        throw Exception("商品數量必須大於 0");
      }

      if (item.price <= 0 || item.price > 9999) {
        throw Exception("商品價格必須介於 1 到 9999");
      }
    }

    await EconomyTransactionService.execute(
      operation: 'start_market_selling',
      payload: <String, dynamic>{
        'stallId': stallId,
        'items': listingItems
            .map(
              (item) => <String, dynamic>{
                'itemId': item.itemId,
                'amount': item.amount,
                'price': item.price,
              },
            )
            .toList(growable: false),
      },
    );
  }

  /// 買家購買攤位中的指定品項
  static Future<void> buyItem(
    String stallId,
    String itemId,
    int buyAmount,
  ) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) {
      throw Exception("未登入");
    }

    if (buyAmount <= 0) {
      throw Exception("購買數量必須大於 0");
    }

    final response = await EconomyTransactionService.execute(
      operation: 'buy_market_item',
      payload: <String, dynamic>{
        'stallId': stallId,
        'itemId': itemId,
        'amount': buyAmount,
      },
    );
    final user = AppData.stationUser;
    final coin = (response['coin'] as num?)?.toInt();
    if (user != null && coin != null) {
      AppData.stationUser = user.copyWith(coin: coin);
    }
  }
}
