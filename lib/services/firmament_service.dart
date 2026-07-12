// lib/services/firmament_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../materials/app_data.dart';
import '../classes/station.dart';
import 'station_service.dart';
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
      final List<dynamic> rawList = data['station list of map'] ?? [];

      List<Station> visitedStations = [];

      for (var item in rawList) {
        if (item is Map && item.containsKey('id')) {
          final stationId = item['id'] as String;
          final station = StationService.getStationById(stationId);
          if (station != null) {
            visitedStations.add(station);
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
  final DateTime? endTime; // 🌟 新增：用於倒數計時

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

  // 🌟 常駐池不再需要 featuredImage，改為依賴 standardIds 讀取
  static final ValhallaBanner _standardBanner = ValhallaBanner(
    id: 'standard_banner_01',
    name: '歲月長河',
    isLimited: false,
    limitedIds: [],
    standardIds: ['basketball_boy', 'ballerina', 'dame'],
    endTime: null,
  );

  /// 🌟 透過 Stream 即時讀取當前所有開放的卡池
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

              // 判斷是否在限定時間內
              if (now.isAfter(start) && now.isBefore(end)) {
                banners.add(
                  ValhallaBanner(
                    id: b['id'] ?? 'unknown',
                    name: b['name'] ?? '限定祈願',
                    isLimited: true,
                    limitedIds: List<String>.from(b['limited_ids'] ?? []),
                    standardIds: List<String>.from(b['standard_ids'] ?? []),
                    endTime: end, // 傳入結束時間供 UI 倒數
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

  // 執行抽卡交易
  static Future<List<Map<String, dynamic>>> performGachaPull(
    ValhallaBanner banner,
    int pulls,
  ) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception("User not logged in");

    final userRef = _db.collection('users').doc(uid);
    final historyRef = userRef.collection('history').doc('valhalla_record');
    final int totalCost = pulls * 5;

    return await _db.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final historySnap = await transaction.get(historyRef);

      // 檢查舊世金餘額
      int currentGold = userSnap.data()?['old_world_gold'] ?? 0;
      if (currentGold < totalCost) {
        throw Exception("Insufficient Old World Gold!");
      }

      // ---- 保底計數（沿用原本每卡池獨立紀錄）----
      Map<String, dynamic>? historyData = historySnap.data();
      Map<String, dynamic>? bannerHistory =
          (historyData != null && historyData.containsKey('banners'))
          ? historyData['banners'][banner.id]
          : null;
      int pityCounter = bannerHistory?['pity_counter'] ?? 0;

      // ---- 關鍵修正：從背包即時算出每個英靈「已擁有的碎片編號」----
      // 這個 Set 會在迴圈中即時更新，確保十連抽裡若觸發兩次保底
      // (第5抽、第10抽)，第10抽不會選到第5抽剛保底到的同一個編號。
      // 涵蓋 limitedIds + standardIds，因為限定池、常駐池都要能查詢保底候選。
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
      Map<String, List<int>> inventoryUpdates = {};
      final random = Random();

      for (int i = 0; i < pulls; i++) {
        pityCounter++;
        String pulledAvatarId;
        int fragmentIndex;
        bool isEpic = false;
        bool isPity = false;

        // 保底機制 -- 限定池保底出「限定英靈」，常駐池保底出「常駐英靈」，
        // 兩者都遵循「每 5 抽必得一個尚未擁有的碎片編號」規則。
        final List<String> pityPool = banner.isLimited
            ? banner.limitedIds
            : banner.standardIds;

        if (pityCounter >= 5 && pityPool.isNotEmpty) {
          isPity = true;
          // 只有限定池的保底才算「isEpic」；常駐池保底出的仍是常駐英靈。
          isEpic = banner.isLimited;

          // 候選：碎片還沒收滿 50 個的英靈（僅在保底池範圍內挑選）
          final candidates = pityPool.where((id) {
            final owned = ownedFragments[id] ?? <int>{};
            return owned.length < 50;
          }).toList();

          if (candidates.isNotEmpty) {
            pulledAvatarId = candidates[random.nextInt(candidates.length)];
            final owned = ownedFragments[pulledAvatarId]!;
            // 找出這個英靈「還沒擁有」的編號，只從這些裡面挑
            final missing = [
              for (int n = 1; n <= 50; n++)
                if (!owned.contains(n)) n,
            ];
            fragmentIndex = missing[random.nextInt(missing.length)];
          } else {
            // 保底池裡的英靈全部都已經 50/50 收滿，沒有「缺的」可以保底了
            // 退回隨機（此時必為重複，屬於已完成收集的邊界狀況）
            pulledAvatarId = pityPool[random.nextInt(pityPool.length)];
            fragmentIndex = random.nextInt(50) + 1;
          }

          pityCounter = 0; // 重置保底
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

        results.add({
          'avatarId': pulledAvatarId,
          'fragmentId': fragmentIndex,
          'isEpic': isEpic,
          'isPity': isPity, // 方便前端標示「保底」提示
          'timestamp': DateTime.now().toIso8601String(),
        });

        final invKey = '[avatar_memory]$pulledAvatarId';
        inventoryUpdates.putIfAbsent(invKey, () => []).add(fragmentIndex);

        // 即時同步「擁有集合」，讓同一批次後續的抽卡看到最新狀態
        ownedFragments
            .putIfAbsent(pulledAvatarId, () => <int>{})
            .add(fragmentIndex);
      }

      // 寫入背包更新
      Map<String, dynamic> inventoryMap = {};
      inventoryUpdates.forEach((key, fragments) {
        inventoryMap[key] = FieldValue.arrayUnion(fragments);
      });

      transaction.set(userRef, {
        'old_world_gold': FieldValue.increment(-totalCost),
        'inventory': inventoryMap,
      }, SetOptions(merge: true));

      // 寫入抽卡紀錄（不再需要 collected_limited，改由即時讀 inventory 判斷是否收滿）
      transaction.set(historyRef, {
        'banners': {
          banner.id: {
            'pity_counter': pityCounter,
            'last_pull_time': FieldValue.serverTimestamp(),
            'pull_logs': FieldValue.arrayUnion(results),
          },
        },
      }, SetOptions(merge: true));

      return results;
    });
  }
}
