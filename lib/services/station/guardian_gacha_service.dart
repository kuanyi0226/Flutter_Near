// lib/services/guardian/guardian_gacha_service.dart

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../materials/app_data.dart';
import '../../materials/guardian_info.dart';

enum GuardianPrayerCurrency { prayerTalisman, oldWorldGold }

class GuardianBanner {
  const GuardianBanner({
    required this.id,
    required this.name,
    required this.isLimited,
    required this.featuredIds,
    required this.standardIds,
    required this.currency,
    this.startTime,
    this.endTime,
  });

  final String id;
  final String name;
  final bool isLimited;

  /// 限定／機率 UP 守護神。神聖祈願中分配 guardianFeaturedShare。
  final List<String> featuredIds;

  /// 常駐守護神。一般祈願只使用此池；限定池中承接剩餘機率。
  final List<String> standardIds;

  final GuardianPrayerCurrency currency;
  final DateTime? startTime;
  final DateTime? endTime;

  List<String> get allGuardianIds =>
      <String>{...featuredIds, ...standardIds}.toList(growable: false);

  bool get isAvailable => allGuardianIds.isNotEmpty;
}

sealed class GuardianPullResult {
  const GuardianPullResult();

  Map<String, dynamic> toMap();
}

class GuardianObtainedResult extends GuardianPullResult {
  const GuardianObtainedResult({
    required this.guardianId,
    required this.isPity,
    required this.isFeatured,
    required this.isDuplicate,
  });

  final String guardianId;
  final bool isPity;
  final bool isFeatured;
  final bool isDuplicate;

  @override
  Map<String, dynamic> toMap() => {
    'type': 'guardian',
    'guardian_id': guardianId,
    'is_pity': isPity,
    'is_featured': isFeatured,
    'is_duplicate': isDuplicate,
  };
}

class GuardianItemResult extends GuardianPullResult {
  const GuardianItemResult({required this.itemId, this.amount = 1});

  final String itemId;
  final int amount;

  @override
  Map<String, dynamic> toMap() => {
    'type': 'item',
    'item_id': itemId,
    'amount': amount,
  };
}

class GuardianGachaService {
  GuardianGachaService({FirebaseFirestore? firestore, Random? random})
    : _db = firestore ?? FirebaseFirestore.instance,
      _random = random ?? Random.secure();

  final FirebaseFirestore _db;
  final Random _random;

  static const GuardianBanner _standardBanner = GuardianBanner(
    id: 'guardian_standard_01',
    name: '眾神低語',
    isLimited: false,
    featuredIds: <String>[],
    standardIds: AppData.guardianNormalPool,
    currency: GuardianPrayerCurrency.prayerTalisman,
  );

  /// 只監聽一份 official/guardian 文件。
  ///
  /// Firestore 結構與英靈殿一致：
  /// official/guardian
  ///   active_banners: [
  ///     {
  ///       id: "sakura_2026",
  ///       name: "花開之時",
  ///       limited_ids: ["konohanasakuya_hime"],
  ///       standard_ids: [],
  ///       start_time: Timestamp,
  ///       end_time: Timestamp
  ///     }
  ///   ]
  Stream<List<GuardianBanner>> streamActiveBanners() {
    return _db.collection('official').doc('guardian').snapshots().map((doc) {
      final banners = <GuardianBanner>[_standardBanner];
      final data = doc.data();
      if (data == null) return banners;

      final rawBanners = data['active_banners'];
      if (rawBanners is! List) return banners;

      final now = DateTime.now();

      for (final raw in rawBanners) {
        if (raw is! Map) continue;

        final map = Map<String, dynamic>.from(raw);
        final id = (map['id'] as String?)?.trim() ?? '';
        final name = (map['name'] as String?)?.trim() ?? '神聖祈願';
        final startTimestamp = map['start_time'] as Timestamp?;
        final endTimestamp = map['end_time'] as Timestamp?;

        if (id.isEmpty || id.contains('/')) {
          debugPrint('忽略無效守護神卡池 id: $id');
          continue;
        }
        if (startTimestamp == null || endTimestamp == null) continue;

        final start = startTimestamp.toDate();
        final end = endTimestamp.toDate();
        if (now.isBefore(start) || !now.isBefore(end)) continue;

        final featuredIds = _validGuardianIds(map['limited_ids']);
        final standardIds = _validGuardianIds(
          map['standard_ids'],
        ).where((id) => !featuredIds.contains(id)).toList(growable: false);

        if (featuredIds.isEmpty && standardIds.isEmpty) {
          debugPrint('忽略空的守護神卡池: $id');
          continue;
        }

        banners.add(
          GuardianBanner(
            id: id,
            name: name.isEmpty ? '神聖祈願' : name,
            isLimited: true,
            featuredIds: featuredIds,
            standardIds: standardIds,
            currency: GuardianPrayerCurrency.oldWorldGold,
            startTime: start,
            endTime: end,
          ),
        );
      }

      return banners;
    });
  }

  static List<String> _validGuardianIds(dynamic raw) {
    if (raw is! List) return const <String>[];

    return raw
        .whereType<String>()
        .map((id) => id.trim())
        .where(
          (id) => id.isNotEmpty && GuardianDictionary.guardians.containsKey(id),
        )
        .toSet()
        .toList(growable: false);
  }

  /// 單抽與十連抽都只執行一個 transaction。
  ///
  /// 每次 transaction 固定：
  /// - 讀取 users/{uid}
  /// - 讀取 users/{uid}/guardian/guardian_list
  /// - 讀取 users/{uid}/guardian/{bannerId}
  /// - 寫回 users/{uid}
  /// - 必要時寫回 guardian_list
  /// - 寫回該卡池 history
  ///
  /// 因此十連抽不會變成十次 Firestore round-trip。
  Future<List<GuardianPullResult>> performGachaPull(
    GuardianBanner banner,
    int pulls,
  ) async {
    if (pulls != 1 && pulls != 10) {
      throw ArgumentError.value(pulls, 'pulls', '只允許單抽或十連抽');
    }
    if (!banner.isAvailable) {
      throw Exception('此卡池目前沒有可抽取的守護神');
    }
    if (banner.id.isEmpty || banner.id.contains('/')) {
      throw Exception('卡池 ID 格式錯誤');
    }

    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception('尚未登入');

    final userRef = _db.collection('users').doc(uid);
    final guardianListRef = userRef.collection('guardian').doc('guardian_list');

    // 與英靈殿相同：history 以卡池 ID 區分。
    final historyRef = userRef.collection('guardian').doc(banner.id);

    return _db.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final guardianListSnap = await transaction.get(guardianListRef);
      final historySnap = await transaction.get(historyRef);

      if (!userSnap.exists) throw Exception('找不到使用者資料');

      final userData = userSnap.data() ?? <String, dynamic>{};
      final inventory = Map<String, dynamic>.from(
        userData['inventory'] as Map? ?? const <String, dynamic>{},
      );

      final ownedGuardianIds = List<String>.from(
        guardianListSnap.data()?['guardian_ids'] as List? ?? const <String>[],
      );
      final ownedSet = ownedGuardianIds.toSet();

      final currentPity =
          (historySnap.data()?['pity_counter'] as num?)?.toInt() ?? 0;

      _deductTotalCost(
        banner: banner,
        pulls: pulls,
        userData: userData,
        inventory: inventory,
      );

      var pityCounter = currentPity;
      var guardianListChanged = false;
      final results = <GuardianPullResult>[];

      for (int i = 0; i < pulls; i++) {
        pityCounter += 1;
        final isPity = pityCounter >= AppData.guardianPityPulls;
        final winsGuardian =
            isPity || _random.nextDouble() < AppData.guardianBaseRate;

        if (!winsGuardian) {
          _incrementInventory(inventory, '[item]charm', 1);
          results.add(GuardianItemResult(itemId: '[item]charm'));
          continue;
        }

        final guardianId = _selectGuardian(banner);
        final isFeatured = banner.featuredIds.contains(guardianId);
        final isDuplicate = ownedSet.contains(guardianId);

        if (isDuplicate) {
          _incrementInventory(
            inventory,
            '[item]guardian_summon_$guardianId',
            1,
          );
        } else {
          ownedSet.add(guardianId);
          ownedGuardianIds.add(guardianId);
          guardianListChanged = true;
        }

        results.add(
          GuardianObtainedResult(
            guardianId: guardianId,
            isPity: isPity,
            isFeatured: isFeatured,
            isDuplicate: isDuplicate,
          ),
        );

        pityCounter = 0;
      }

      final userUpdate = <String, dynamic>{'inventory': inventory};

      if (banner.currency == GuardianPrayerCurrency.oldWorldGold) {
        final currentGold = (userData['old_world_gold'] as num?)?.toInt() ?? 0;
        userUpdate['old_world_gold'] =
            currentGold - AppData.guardianSacredGoldCost * pulls;
      }

      transaction.set(userRef, userUpdate, SetOptions(merge: true));

      // 只有首次獲得新守護神時才寫 guardian_list，避免多餘 write。
      if (guardianListChanged || !guardianListSnap.exists) {
        transaction.set(guardianListRef, {
          'guardian_ids': ownedGuardianIds,
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // 不保存無限成長的 pull_logs，只保存最近一批（最多 10 筆）。
      transaction.set(historyRef, {
        'banner_id': banner.id,
        'banner_name': banner.name,
        'pity_counter': pityCounter,
        'total_pulls': FieldValue.increment(pulls),
        'last_pull_at': FieldValue.serverTimestamp(),
        'last_results': results.map((result) => result.toMap()).toList(),
      }, SetOptions(merge: true));

      return results;
    });
  }

  void _deductTotalCost({
    required GuardianBanner banner,
    required int pulls,
    required Map<String, dynamic> userData,
    required Map<String, dynamic> inventory,
  }) {
    switch (banner.currency) {
      case GuardianPrayerCurrency.prayerTalisman:
        final totalCost = AppData.guardianNormalTicketCost * pulls;
        final current =
            (inventory['[item]prayer_talisman'] as num?)?.toInt() ?? 0;

        if (current < totalCost) {
          throw Exception('祈願符不足，需要 $totalCost 枚');
        }

        inventory['[item]prayer_talisman'] = current - totalCost;
        return;

      case GuardianPrayerCurrency.oldWorldGold:
        final totalCost = AppData.guardianSacredGoldCost * pulls;
        final current = (userData['old_world_gold'] as num?)?.toInt() ?? 0;

        if (current < totalCost) {
          throw Exception('舊世金不足，需要 $totalCost 枚');
        }
        return;
    }
  }

  void _incrementInventory(
    Map<String, dynamic> inventory,
    String itemId,
    int amount,
  ) {
    inventory[itemId] = ((inventory[itemId] as num?)?.toInt() ?? 0) + amount;
  }

  String _selectGuardian(GuardianBanner banner) {
    if (!banner.isLimited) {
      return _randomFrom(banner.standardIds);
    }

    final featured = banner.featuredIds;
    final standard = banner.standardIds;

    if (featured.isEmpty) return _randomFrom(standard);
    if (standard.isEmpty) return _randomFrom(featured);

    if (_random.nextDouble() < AppData.guardianFeaturedShare) {
      return _randomFrom(featured);
    }

    return _randomFrom(standard);
  }

  String _randomFrom(List<String> ids) {
    if (ids.isEmpty) throw StateError('守護神卡池為空');
    return ids[_random.nextInt(ids.length)];
  }
}
