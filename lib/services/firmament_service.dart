// lib/services/firmament_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../materials/app_data.dart';
import '../classes/station.dart';
import 'crash_reporting_service.dart';
import 'station_service.dart';
import 'transaction_service.dart';
import 'dart:math';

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
    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception("User not logged in");

    final userRef = _db.collection('users').doc(uid);

    // Treat valhalla_record as a collection directly under the user document.
    // This targets the specific banner document to prevent 1MB size limit issues.
    final historyRef = userRef.collection('valhalla_record').doc(banner.id);
    final int totalCost = pulls * 5;
    final oldWorldGoldSpend = OldWorldGoldTransactionService.createSpendRecord(
      category: 'valhalla_gacha',
      uid: uid,
      amount: totalCost,
      metadata: <String, dynamic>{
        'banner_id': banner.id,
        'banner_name': banner.name,
        'pulls': pulls,
      },
    );

    return await _db.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final historySnap = await transaction.get(historyRef);

      // Check Old World Gold balance
      int currentGold = userSnap.data()?['old_world_gold'] ?? 0;
      if (currentGold < totalCost) {
        throw Exception("Insufficient Old World Gold!");
      }

      // Read pity counter from the specific banner document
      int pityCounter = historySnap.data()?['pity_counter'] ?? 0;

      // Dynamically calculate owned fragment IDs directly from the inventory.
      // This Set updates in real-time within the loop to handle consecutive pities.
      final Map<String, dynamic> rawInventory = Map<String, dynamic>.from(
        userSnap.data()?['inventory'] ?? {},
      );
      final Map<String, Set<int>> ownedFragments = {};
      for (final avatarId in [...banner.limitedIds, ...banner.standardIds]) {
        final key = '[avatar_memory]$avatarId';
        final List<dynamic> owned = List<dynamic>.from(rawInventory[key] ?? []);
        ownedFragments[avatarId] = owned.map((e) => (e as num).toInt()).toSet();
      }

      List<Map<String, dynamic>> results = [];

      // 直接在 transaction 內維護完整背包：
      // - 新殘片加入對應 [avatar_memory] 陣列
      // - 重複殘片轉換成 [material]valhalla_echo
      final updatedInventory = Map<String, dynamic>.from(rawInventory);
      const valhallaEchoItemId = '[material]valhalla_echo';
      int echoAmount =
          (updatedInventory[valhallaEchoItemId] as num?)?.toInt() ?? 0;

      final random = Random();

      for (int i = 0; i < pulls; i++) {
        pityCounter++;
        String pulledAvatarId;
        int fragmentIndex;
        bool isEpic = false;
        bool isPity = false;

        // Pity mechanism logic
        final List<String> pityPool = banner.isLimited
            ? banner.limitedIds
            : banner.standardIds;

        if (pityCounter >= 5 && pityPool.isNotEmpty) {
          isPity = true;
          // Only limited banner pity is considered Epic
          isEpic = banner.isLimited;

          // Filter candidates that have not yet reached 50 fragments
          final candidates = pityPool.where((id) {
            final owned = ownedFragments[id] ?? <int>{};
            return owned.length < 50;
          }).toList();

          if (candidates.isNotEmpty) {
            pulledAvatarId = candidates[random.nextInt(candidates.length)];
            final owned = ownedFragments[pulledAvatarId]!;

            // Find missing fragment indexes to guarantee a new fragment
            final missing = [
              for (int n = 1; n <= 50; n++)
                if (!owned.contains(n)) n,
            ];
            fragmentIndex = missing[random.nextInt(missing.length)];
          } else {
            // Fallback if all avatars in the pity pool are fully collected
            pulledAvatarId = pityPool[random.nextInt(pityPool.length)];
            fragmentIndex = random.nextInt(50) + 1;
          }

          pityCounter = 0; // Reset pity counter
        } else {
          double roll = random.nextDouble();

          if (banner.isLimited && roll < 0.5 && banner.limitedIds.isNotEmpty) {
            pulledAvatarId =
                banner.limitedIds[random.nextInt(banner.limitedIds.length)];
            isEpic = true;
          } else {
            pulledAvatarId =
                banner.standardIds[random.nextInt(banner.standardIds.length)];
            isEpic = false;
          }
          fragmentIndex = random.nextInt(50) + 1;
        }

        final invKey = '[avatar_memory]$pulledAvatarId';
        final ownedSet = ownedFragments.putIfAbsent(
          pulledAvatarId,
          () => <int>{},
        );
        final isDuplicate = ownedSet.contains(fragmentIndex);

        results.add({
          'avatarId': pulledAvatarId,
          'fragmentId': fragmentIndex,
          'isEpic': isEpic,
          'isPity': isPity,
          'isDuplicate': isDuplicate,
          'convertedItemId': isDuplicate ? valhallaEchoItemId : null,
          'timestamp': DateTime.now().toIso8601String(),
        });

        if (isDuplicate) {
          // 重複殘片不再寫回英靈記憶陣列，改為一份英靈殘響。
          echoAmount += 1;
          updatedInventory[valhallaEchoItemId] = echoAmount;
        } else {
          ownedSet.add(fragmentIndex);

          final currentFragments = List<dynamic>.from(
            updatedInventory[invKey] as List? ?? const <dynamic>[],
          );
          currentFragments.add(fragmentIndex);
          updatedInventory[invKey] = currentFragments;
        }
      }

      // 一次寫回完整背包，避免同時混用 arrayUnion 與數值累加。
      transaction.set(userRef, {
        'old_world_gold': FieldValue.increment(-totalCost),
        'inventory': updatedInventory,
      }, SetOptions(merge: true));

      OldWorldGoldTransactionService.appendRecordInTransaction(
        firestore: _db,
        transaction: transaction,
        record: oldWorldGoldSpend,
      );

      // Save pull logs directly to the isolated banner document
      transaction.set(historyRef, {
        'pity_counter': pityCounter,
        'last_pull_time': FieldValue.serverTimestamp(),
        'pull_logs': FieldValue.arrayUnion(results),
      }, SetOptions(merge: true));

      return results;
    });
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

    final userRef = _db.collection('users').doc(uid);
    final stallRef = _db.collection('marketplace').doc(stallId);
    // 每次上架建立獨立結算批次，避免重用攤位時沿用舊結算信件。
    final settlementId = _db.collection('marketplace').doc().id;

    await _db.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final stallSnap = await transaction.get(stallRef);

      if (!userSnap.exists) {
        throw Exception("找不到使用者資料");
      }

      if (!stallSnap.exists || stallSnap.data()?['sellerId'] != uid) {
        throw Exception("您失去了此攤位的控制權");
      }

      final stallData = stallSnap.data()!;
      final stallStatus = stallData['status'] as String? ?? 'empty';

      if (stallStatus != 'preparing') {
        throw Exception("此攤位目前無法開始營業");
      }

      final prepLockedUntil = stallData['prepLockedUntil'] as Timestamp?;

      if (prepLockedUntil != null &&
          !prepLockedUntil.toDate().isAfter(DateTime.now())) {
        throw Exception("攤位準備時間已經到期");
      }

      final inventory = Map<String, dynamic>.from(
        userSnap.data()?['inventory'] ?? {},
      );

      // transaction 已讀取完整使用者文件，因此直接建立扣除後的完整背包。
      final updatedInventory = Map<String, dynamic>.from(inventory);

      final Map<String, dynamic> stallItems = {};

      for (final listing in listingItems) {
        final currentAmount = (inventory[listing.itemId] as num?)?.toInt() ?? 0;

        if (currentAmount < listing.amount) {
          throw Exception("${listing.itemId} 數量不足，目前只有 $currentAmount 個");
        }

        final remainingAmount = currentAmount - listing.amount;
        if (remainingAmount == 0) {
          updatedInventory.remove(listing.itemId);
        } else {
          updatedInventory[listing.itemId] = remainingAmount;
        }

        stallItems[listing.itemId] = {
          'stock': listing.amount,
          'price': listing.price,
          'soldAmount': 0,
        };
      }

      // 一次寫入完整背包，transaction 會處理同時寫入的衝突。
      transaction.update(userRef, {'inventory': updatedInventory});

      transaction.set(stallRef, {
        'status': 'selling',
        'items': stallItems,
        'earnedCoins': 0,
        'settlementId': settlementId,
        'sellerName': AppData.stationUser?.userName,
        'prepLockedUntil': null,
        'expiresAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(hours: 24)),
        ),

        // 移除舊版單品欄位
        'itemId': FieldValue.delete(),
        'stock': FieldValue.delete(),
        'price': FieldValue.delete(),
        'soldAmount': FieldValue.delete(),
      }, SetOptions(merge: true));
    });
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

    final buyerRef = _db.collection('users').doc(uid);
    final stallRef = _db.collection('marketplace').doc(stallId);

    await _db.runTransaction((transaction) async {
      final buyerSnap = await transaction.get(buyerRef);
      final stallSnap = await transaction.get(stallRef);

      if (!buyerSnap.exists) {
        throw Exception("找不到買家資料");
      }

      if (!stallSnap.exists || stallSnap.data() == null) {
        throw Exception("找不到此攤位");
      }

      final stall = stallSnap.data()!;

      if (stall['status'] != 'selling') {
        throw Exception("該攤位已打烊");
      }

      if (stall['sellerId'] == uid) {
        throw Exception("不能購買自己的商品！");
      }

      final expiresAt = stall['expiresAt'] as Timestamp?;

      if (expiresAt == null || !expiresAt.toDate().isAfter(DateTime.now())) {
        throw Exception("該攤位已經到期");
      }

      final rawItems = stall['items'];

      if (rawItems is! Map) {
        throw Exception("攤位商品資料格式錯誤");
      }

      final items = Map<String, dynamic>.from(rawItems);

      if (!items.containsKey(itemId)) {
        throw Exception("該商品不存在或已經下架");
      }

      final itemData = Map<String, dynamic>.from(items[itemId] as Map);

      final currentStock = (itemData['stock'] as num?)?.toInt() ?? 0;

      final unitPrice = (itemData['price'] as num?)?.toInt() ?? 0;

      final soldAmount = (itemData['soldAmount'] as num?)?.toInt() ?? 0;

      if (currentStock < buyAmount) {
        throw Exception("庫存不足，目前只剩 $currentStock 個");
      }

      if (unitPrice <= 0) {
        throw Exception("商品價格資料錯誤");
      }

      final totalCost = unitPrice * buyAmount;
      final currentCoin = (buyerSnap.data()?['coin'] as num?)?.toInt() ?? 0;

      if (currentCoin < totalCost) {
        throw Exception("站緣幣不足！");
      }

      final buyerInventory = Map<String, dynamic>.from(
        buyerSnap.data()?['inventory'] ?? {},
      );

      final currentBuyerItemAmount =
          (buyerInventory[itemId] as num?)?.toInt() ?? 0;

      buyerInventory[itemId] = currentBuyerItemAmount + buyAmount;

      // 更新該品項的剩餘數量
      items[itemId] = {
        ...itemData,
        'stock': currentStock - buyAmount,
        'soldAmount': soldAmount + buyAmount,
      };

      transaction.set(buyerRef, {
        'coin': currentCoin - totalCost,
        'inventory': buyerInventory,
      }, SetOptions(merge: true));

      transaction.set(stallRef, {
        'items': items,
        'earnedCoins':
            ((stall['earnedCoins'] as num?)?.toInt() ?? 0) + totalCost,
      }, SetOptions(merge: true));
    });
  }
}
