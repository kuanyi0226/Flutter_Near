// lib/services/guardian/guardian_gacha_service.dart

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../materials/app_data.dart';
import '../../materials/guardian_info.dart';
import '../transaction_service.dart';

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
  });

  final String guardianId;
  final bool isPity;
  final bool isFeatured;

  String get summonItemId => '[item]guardian_summon_$guardianId';

  @override
  Map<String, dynamic> toMap() => {
    'type': 'guardian_summon',
    'guardian_id': guardianId,
    'item_id': summonItemId,
    'is_pity': isPity,
    'is_featured': isFeatured,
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
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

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

    final response = await EconomyTransactionService.execute(
      operation: 'perform_guardian_gacha',
      payload: <String, dynamic>{'bannerId': banner.id, 'pulls': pulls},
    );
    final results = <GuardianPullResult>[];
    for (final raw in response['results'] as List? ?? const <dynamic>[]) {
      if (raw is! Map) continue;
      final value = Map<String, dynamic>.from(raw);
      if (value['type'] == 'guardian_summon') {
        results.add(
          GuardianObtainedResult(
            guardianId: value['guardian_id'] as String? ?? '',
            isPity: value['is_pity'] == true,
            isFeatured: value['is_featured'] == true,
          ),
        );
      } else if (value['type'] == 'item') {
        results.add(
          GuardianItemResult(
            itemId: value['item_id'] as String? ?? '',
            amount: (value['amount'] as num?)?.toInt() ?? 1,
          ),
        );
      }
    }
    final oldWorldGold = (response['old_world_gold'] as num?)?.toInt();
    final user = AppData.stationUser;
    if (user != null && oldWorldGold != null) {
      AppData.stationUser = user.copyWith(oldWorldGold: oldWorldGold);
    }
    return results;
  }
}
