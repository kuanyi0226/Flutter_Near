import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../materials/regional_event_limits.dart';
import '../../materials/app_data.dart';
import '../regional_event_service.dart';
import 'civilization_echo_characters.dart';
import 'civilization_echo_config.dart';
import 'civilization_echo_models.dart';

class _CivilizationRewardCaps {
  final int total;
  final Map<String, int> perItem;

  const _CivilizationRewardCaps({required this.total, required this.perItem});
}

const int civilizationEchoDailyLimit = 3;

class CivilizationEchoDailyStatus {
  final int completedCount;

  const CivilizationEchoDailyStatus({required this.completedCount});

  int get remainingCount => (civilizationEchoDailyLimit - completedCount)
      .clamp(0, civilizationEchoDailyLimit)
      .toInt();

  bool get canStart => remainingCount > 0;

  factory CivilizationEchoDailyStatus.fromMap(Object? value) {
    final data = value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};

    return CivilizationEchoDailyStatus(
      completedCount: ((data['completedCount'] as num?)?.toInt() ?? 0)
          .clamp(0, civilizationEchoDailyLimit)
          .toInt(),
    );
  }
}

class CivilizationEchoService {
  final String stationId;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final math.Random _random = math.Random.secure();
  bool _settling = false;

  CivilizationEchoService({
    required this.stationId,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  CivilizationDungeonDefinition get assignedDungeon =>
      CivilizationEchoCatalog.forStationId(stationId);

  Future<CivilizationEchoDailyStatus> loadDailyStatus({
    required String dateKey,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再查看文明回響。');
    }

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('regional_event')
        .doc(dateKey)
        .get();

    final daily = snapshot.data() ?? const <String, dynamic>{};
    return CivilizationEchoDailyStatus.fromMap(daily['civilizationEcho']);
  }

  CivilizationEchoRun createRun({
    required String dateKey,
    required CivilizationEchoDailyStatus dailyStatus,
    required String selectedCharacterId,
    CivilizationDungeonDefinition? dungeon,
  }) {
    if (!dailyStatus.canStart) {
      throw const RegionalEventException('今天的三次文明回響都已完成，明天再回應新的文明訊號。');
    }

    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再回應文明訊號。');
    }

    final selectedDungeon = dungeon ?? assignedDungeon;
    if (selectedDungeon.id != assignedDungeon.id) {
      throw const RegionalEventException('這個站點沒有偵測到該文明回響副本。');
    }
    final character = CivilizationEchoCharacterCatalog.tryById(
      selectedCharacterId,
    );
    if (character == null) {
      throw const RegionalEventException('已選文明角色資料無效，請重新登入後再試。');
    }
    final nonce =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(1 << 30)}';
    final runId =
        'echo_${dateKey.replaceAll('-', '')}_${_stableHash(stationId).toRadixString(16)}_$nonce';
    return CivilizationEchoRun(
      runId: runId,
      seed: _stableHash('$uid|$stationId|$runId'),
      dateKey: dateKey,
      stationId: stationId,
      dungeon: selectedDungeon,
      character: character,
    );
  }

  /// 第一次選定角色時只執行一次 users/{uid} update。一般進入副本只讀
  /// AppData，不會因此增加 Firestore read 或 listener。
  Future<void> saveCharacterSelection(String characterId) async {
    final character = CivilizationEchoCharacterCatalog.tryById(characterId);
    if (character == null) {
      throw const RegionalEventException('無法辨識這個文明角色。');
    }
    final firebaseUid = _auth.currentUser?.uid;
    final localUser = AppData.stationUser;
    if (firebaseUid == null ||
        localUser == null ||
        localUser.uid != firebaseUid) {
      throw const RegionalEventException('請重新登入後再選擇文明角色。');
    }
    if (localUser.civilizationEchoCharacter != null) {
      if (localUser.civilizationEchoCharacter == characterId) return;
      throw const RegionalEventException('文明角色選定後無法更換。');
    }

    try {
      await _firestore.collection('users').doc(firebaseUid).update({
        'civilization_echo_character': characterId,
      });
      final currentUser = AppData.stationUser;
      if (currentUser != null && currentUser.uid == firebaseUid) {
        AppData.stationUser = currentUser.copyWith(
          civilizationEchoCharacter: characterId,
        );
      }
    } on FirebaseException catch (error) {
      throw RegionalEventException(
        error.code == 'permission-denied'
            ? '角色可能已在其他裝置選定，請重新登入確認。'
            : '角色資料儲存失敗，請檢查網路後再試。',
      );
    }
  }

  Future<CivilizationEchoResult> settle(CivilizationEchoRun run) async {
    if (_settling || run.settling) {
      throw RegionalEventException('${run.dungeon.name}的回響正在封存，請不要重複點擊。');
    }
    if (!run.completed) {
      throw RegionalEventException('${run.dungeon.name}尚未完成淨化，現在不能結算。');
    }
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再封存文明回響。');
    }
    _validateRun(run);
    _settling = true;
    run.settling = true;
    try {
      final userRef = _firestore.collection('users').doc(uid);
      final dailyRef = userRef.collection('regional_event').doc(run.dateKey);
      final result = await _firestore.runTransaction((transaction) async {
        final userSnapshot = await transaction.get(userRef);
        final dailySnapshot = await transaction.get(dailyRef);
        if (!userSnapshot.exists) {
          throw const RegionalEventException('找不到使用者資料。');
        }
        final userData = userSnapshot.data()!;
        if (userData['civilization_echo_character'] != run.character.id) {
          throw const RegionalEventException('本次副本角色與已選文明角色不一致。');
        }

        final daily = dailySnapshot.data() ?? const <String, dynamic>{};
        final rawEcho = daily['civilizationEcho'];
        final echo = rawEcho is Map
            ? Map<String, dynamic>.from(rawEcho)
            : <String, dynamic>{};
        final completedCount = ((echo['completedCount'] as num?)?.toInt() ?? 0)
            .clamp(0, civilizationEchoDailyLimit)
            .toInt();
        final claimed = _stringList(
          echo['claimedRunIds'],
        ).takeLast(civilizationEchoDailyLimit);
        final completedRuns = echo['completedRuns'] is Map
            ? Map<String, dynamic>.from(echo['completedRuns'] as Map)
            : <String, dynamic>{};
        if (claimed.contains(run.runId)) {
          final previous = completedRuns[run.runId] is Map
              ? Map<String, dynamic>.from(completedRuns[run.runId] as Map)
              : const <String, dynamic>{};
          return CivilizationEchoResult.fromMap({
            'runId': run.runId,
            'rewards': previous['rewards'] ?? const <String, int>{},
            'experienceAwarded': (previous['experience'] as num?)?.toInt() ?? 0,
            'totalExperience': _civilizationExperience(userSnapshot.data()),
            'alreadyClaimed': true,
          });
        }

        if (completedCount >= civilizationEchoDailyLimit) {
          throw const RegionalEventException('今天的三次文明回響都已完成，明天再回應新的文明訊號。');
        }

        final inventory = _inventoryFrom(userData['inventory']);
        for (final entry in run.temporaryInventory.quantities.entries) {
          inventory[entry.key] = (inventory[entry.key] ?? 0) + entry.value;
        }
        final civilization = userData['civilizationEcho'] is Map
            ? Map<String, dynamic>.from(userData['civilizationEcho'] as Map)
            : <String, dynamic>{};
        final previousExperience =
            (civilization['experience'] as num?)?.toInt() ?? 0;
        final totalExperience = previousExperience + run.experience;
        civilization['experience'] = totalExperience;
        civilization['lastCharacterId'] = run.character.id;
        civilization['lastDungeonId'] = run.dungeon.id;
        civilization['updatedAt'] = FieldValue.serverTimestamp();

        final now = Timestamp.now();
        final nextCount = completedCount + 1;
        completedRuns[run.runId] = {
          'runId': run.runId,
          'dungeonId': run.dungeon.id,
          'characterId': run.character.id,
          'stationId': run.stationId,
          'seed': run.seed,
          'experience': run.experience,
          'rewards': run.temporaryInventory.quantities,
          'completedAt': now,
        };
        _trimCompletedRuns(completedRuns);

        final storedClaimed = [
          ...claimed.where((id) => id != run.runId),
          run.runId,
        ].takeLast(civilizationEchoDailyLimit);

        transaction.set(userRef, {
          'inventory': inventory,
          'civilizationEcho': civilization,
        }, SetOptions(merge: true));
        transaction.set(dailyRef, {
          'schemaVersion': 5,
          'dateKey': run.dateKey,
          'civilizationEcho': {
            'completedCount': nextCount,
            'claimedRunIds': storedClaimed,
            'completedRuns': completedRuns,
            'updatedAt': now,
          },
          'updatedAt': now,
        }, SetOptions(merge: true));

        return CivilizationEchoResult(
          runId: run.runId,
          rewards: run.temporaryInventory.quantities,
          experienceAwarded: run.experience,
          totalExperience: totalExperience,
          alreadyClaimed: false,
        );
      });
      return result;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const RegionalEventException('文明回響結算權限尚未同步，暫存素材仍保留，請稍後重試。');
      }
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        throw const RegionalEventException('結算訊號暫時中斷，暫存素材仍保留在本次副本中。');
      }
      throw RegionalEventException(error.message ?? '文明回響結算失敗，請稍後重試。');
    } finally {
      _settling = false;
      run.settling = false;
    }
  }

  void _validateRun(CivilizationEchoRun run) {
    final catalogCharacter = CivilizationEchoCharacterCatalog.tryById(
      run.character.id,
    );
    if (run.runId.isEmpty ||
        run.runId.length > 180 ||
        run.stationId != stationId ||
        !identical(catalogCharacter, run.character) ||
        run.experience < 0 ||
        run.experience > 5000) {
      throw const RegionalEventException('文明回響結算資料不完整。');
    }

    final caps = _rewardCapsFor(run.dungeon);
    var total = 0;
    for (final entry in run.temporaryInventory.quantities.entries) {
      final itemCap = caps.perItem[entry.key] ?? 0;
      if (entry.value <= 0 || entry.value > itemCap) {
        throw const RegionalEventException('文明回響素材資料不合法。');
      }
      total += entry.value;
    }
    if (total > caps.total) {
      throw const RegionalEventException('文明回響素材總量不合法。');
    }
  }

  static _CivilizationRewardCaps _rewardCapsFor(
    CivilizationDungeonDefinition dungeon,
  ) {
    final perItem = <String, int>{};
    var total = 0;

    void addTable(CivilizationDropTable table, {required int multiplier}) {
      var maxPerRoll = 0;
      for (final entry in table.entries) {
        final itemMax = table.rollCount * entry.maxQuantity * multiplier;
        perItem[entry.itemId] = (perItem[entry.itemId] ?? 0) + itemMax;
        maxPerRoll = math.max(maxPerRoll, entry.maxQuantity);
      }
      total += table.rollCount * maxPerRoll * multiplier;
    }

    for (final stage in dungeon.stages) {
      final population = stage.population;
      if (!stage.finalStage && population != null) {
        final stageItemCaps = <String, int>{};
        var stageObjectTotalCap = 0;
        for (final objectId in population.objectIds) {
          final object = dungeon.objectFor(objectId);
          final table = dungeon.dropTableFor(object.dropTableId);
          var objectTotalCap = 0;
          for (final entry in table.entries) {
            final value = table.rollCount * entry.maxQuantity;
            stageItemCaps[entry.itemId] = math.max(
              stageItemCaps[entry.itemId] ?? 0,
              value,
            );
            objectTotalCap = math.max(objectTotalCap, value);
          }
          stageObjectTotalCap = math.max(stageObjectTotalCap, objectTotalCap);
        }
        for (final entry in stageItemCaps.entries) {
          perItem[entry.key] =
              (perItem[entry.key] ?? 0) + entry.value * population.count;
        }
        total += stageObjectTotalCap * population.count;
        continue;
      }

      for (final spawn in stage.objects) {
        final object = dungeon.objectFor(spawn.objectId);
        addTable(dungeon.dropTableFor(object.dropTableId), multiplier: 1);
      }
    }

    return _CivilizationRewardCaps(
      total: math.max(1, total),
      perItem: Map.unmodifiable(perItem),
    );
  }

  static Map<String, int> _inventoryFrom(Object? value) {
    final result = <String, int>{};
    if (value is! Map) return result;
    for (final entry in value.entries) {
      if (entry.key is String && entry.value is num) {
        result[entry.key as String] = (entry.value as num).toInt().clamp(
          0,
          1 << 31,
        );
      }
    }
    return result;
  }

  static List<String> _stringList(Object? value) =>
      value is List ? value.whereType<String>().toList(growable: false) : [];

  static int _civilizationExperience(Map<String, dynamic>? data) {
    final raw = data?['civilizationEcho'];
    if (raw is! Map) return 0;
    return (raw['experience'] as num?)?.toInt().clamp(0, 1 << 31) ?? 0;
  }

  static void _trimCompletedRuns(Map<String, dynamic> runs) {
    final limit = RegionalEventLimits.civilizationEchoClaimHistoryLimit;
    while (runs.length > limit) {
      runs.remove(runs.keys.first);
    }
  }

  static int _stableHash(String value) {
    var hash = 0x811C9DC5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }
}

extension _CivilizationEchoListExtension<T> on List<T> {
  List<T> takeLast(int count) {
    if (length <= count) return List<T>.from(this);
    return sublist(length - count);
  }
}
