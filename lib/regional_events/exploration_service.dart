import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'exploration_models.dart';
import 'regional_event_models.dart';
import 'regional_event_service.dart';

int _explorationPlayNonce = 0;
final Map<String, String> _lastExplorationSequenceByMap = {};

abstract class ExplorationBackend {
  Future<Map<String, dynamic>> completeRun({
    required String runId,
    required String stationId,
    required String mapId,
    required int seed,
    required Map<String, int> rewards,
  });
}

class FirebaseExplorationBackend implements ExplorationBackend {
  final FirebaseFirestore firestore;
  final FirebaseAuth auth;

  FirebaseExplorationBackend({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : firestore = firestore ?? FirebaseFirestore.instance,
      auth = auth ?? FirebaseAuth.instance;

  @override
  Future<Map<String, dynamic>> completeRun({
    required String runId,
    required String stationId,
    required String mapId,
    required int seed,
    required Map<String, int> rewards,
  }) async {
    final uid = auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再封存探索物資。');
    }
    final map = ExplorationCatalog.maps
        .where((definition) => definition.mapId == mapId)
        .firstOrNull;
    if (map == null) {
      throw const RegionalEventException('不是有效的探索地圖。');
    }
    if (runId.isEmpty ||
        runId.length > 160 ||
        stationId.isEmpty ||
        stationId.length > 200 ||
        seed < 0 ||
        seed > 0x7FFFFFFF) {
      throw const RegionalEventException('探索結算資料不完整。');
    }

    // 直接從地圖掉落表取得合法素材，未來擴充掉落時不必再維護另一份白名單。
    final allowedMaterialIds = map.dropTables.values
        .expand((table) => table.entries)
        .map((entry) => entry.itemId)
        .toSet();
    var rewardTotal = 0;
    for (final entry in rewards.entries) {
      if (!allowedMaterialIds.contains(entry.key)) {
        throw const RegionalEventException('探索素材不合法。');
      }
      if (entry.value <= 0 || entry.value > 12) {
        throw const RegionalEventException('探索素材數量不合法。');
      }
      rewardTotal += entry.value;
    }
    if (rewardTotal > 40) {
      throw const RegionalEventException('探索結算內容不合法。');
    }

    final now = Timestamp.now();
    final dateKey = _taipeiDateKey(now.toDate());
    final userRef = firestore.collection('users').doc(uid);
    final dailyRef = userRef.collection('regional_event').doc(dateKey);

    return firestore.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      final dailySnapshot = await transaction.get(dailyRef);
      if (!userSnapshot.exists) {
        throw const RegionalEventException('找不到使用者資料。');
      }

      final dailyData = dailySnapshot.data() ?? const <String, dynamic>{};
      final explorationData = dailyData['exploration'] is Map
          ? Map<String, dynamic>.from(dailyData['exploration'] as Map)
          : <String, dynamic>{};
      final completedCount =
          ((explorationData['completedCount'] as num?)?.toInt() ?? 0).clamp(
            0,
            ExplorationDailyStatus.dailyLimit,
          );
      final claimedRunIds = _stringList(
        explorationData['claimedRunIds'],
      ).takeLast(ExplorationDailyStatus.dailyLimit);
      final completedRuns = explorationData['completedRuns'] is Map
          ? Map<String, dynamic>.from(explorationData['completedRuns'] as Map)
          : <String, dynamic>{};

      if (claimedRunIds.contains(runId)) {
        final previousRun = completedRuns[runId] is Map
            ? Map<String, dynamic>.from(completedRuns[runId] as Map)
            : const <String, dynamic>{};
        final previousRewards = previousRun['rewards'] is Map
            ? Map<String, dynamic>.from(previousRun['rewards'] as Map)
            : <String, dynamic>{};
        return {
          'runId': runId,
          'mapId': previousRun['mapId'] is String
              ? previousRun['mapId']
              : mapId,
          'rewards': previousRewards,
          'completedCount': completedCount,
          'remainingCount': ExplorationDailyStatus.dailyLimit - completedCount,
          'alreadyClaimed': true,
        };
      }
      if (completedCount >= ExplorationDailyStatus.dailyLimit) {
        throw const RegionalEventException('今天的區域探索次數已用完。');
      }

      final inventory = _inventoryFrom(userSnapshot.data()?['inventory']);
      for (final entry in rewards.entries) {
        inventory[entry.key] = (inventory[entry.key] ?? 0) + entry.value;
      }
      final nextCount = completedCount + 1;
      final nextClaimedRunIds = [
        ...claimedRunIds,
        runId,
      ].takeLast(ExplorationDailyStatus.dailyLimit);
      completedRuns[runId] = {
        'runId': runId,
        'mapId': mapId,
        'stationId': stationId,
        'seed': seed,
        'rewards': rewards,
        'completedAt': now,
      };

      transaction.set(userRef, {
        'inventory': inventory,
      }, SetOptions(merge: true));
      transaction.set(dailyRef, {
        'schemaVersion': 4,
        'dateKey': dateKey,
        'exploration': {
          'completedCount': nextCount,
          'claimedRunIds': nextClaimedRunIds,
          'completedRuns': completedRuns,
          'updatedAt': now,
        },
        'updatedAt': now,
      }, SetOptions(merge: true));

      return {
        'runId': runId,
        'mapId': mapId,
        'rewards': rewards,
        'completedCount': nextCount,
        'remainingCount': ExplorationDailyStatus.dailyLimit - nextCount,
        'alreadyClaimed': false,
      };
    });
  }

  static String _taipeiDateKey(DateTime value) {
    final taipei = value.toUtc().add(const Duration(hours: 8));
    return '${taipei.year.toString().padLeft(4, '0')}-'
        '${taipei.month.toString().padLeft(2, '0')}-'
        '${taipei.day.toString().padLeft(2, '0')}';
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return value.whereType<String>().toList(growable: false);
  }

  static Map<String, int> _inventoryFrom(Object? value) {
    final inventory = <String, int>{};
    if (value is! Map) return inventory;
    for (final entry in value.entries) {
      if (entry.key is! String || entry.value is! num) continue;
      inventory[entry.key as String] = (entry.value as num).toInt().clamp(
        0,
        1 << 31,
      );
    }
    return inventory;
  }
}

extension _ExplorationIterableExtension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}

extension _ExplorationListExtension<T> on List<T> {
  List<T> takeLast(int count) {
    if (length <= count) return List<T>.from(this);
    return sublist(length - count);
  }
}

class ExplorationService {
  final String stationId;
  final ExplorationBackend _backend;
  final FirebaseAuth _auth;
  bool _isSettling = false;

  ExplorationService({
    required this.stationId,
    ExplorationBackend? backend,
    FirebaseAuth? auth,
  }) : _backend = backend ?? FirebaseExplorationBackend(),
       _auth = auth ?? FirebaseAuth.instance;

  ExplorationRunState createRun({
    required RegionalEventOverview overview,
    required ExplorationMapDefinition map,
  }) {
    if (overview.explorationRemainingCount <= 0) {
      throw const RegionalEventException('今天的三次區域探索都已完成，明天再出發。');
    }
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再開始探索。');
    }
    final assignedMap = ExplorationCatalog.forStationId(
      stationId,
      availableMaps: ExplorationCatalog.maps,
    );
    if (assignedMap.mapId != map.mapId) {
      throw const RegionalEventException('這個站點沒有偵測到該區域探索訊號。');
    }
    final ordinal = overview.explorationCompletedCount + 1;
    final stationHash = stableExplorationSeed(stationId).toUnsigned(32);
    final runId =
        'exp_${overview.dateKey.replaceAll('-', '')}_${map.mapId}_${ordinal}_'
        '${stationHash.toRadixString(16)}';
    final seed = stableExplorationSeed('$uid|$runId');
    final playNonce = _explorationPlayNonce++;
    var playSeed = stableExplorationSeed(
      '$uid|$runId|${DateTime.now().microsecondsSinceEpoch}|$playNonce',
    );
    var sequence = map.sequenceForSeed(playSeed);
    final previousSignature = _lastExplorationSequenceByMap[map.mapId];
    var signature = sequence
        .map((encounter) => encounter.encounterId)
        .join('|');
    if (signature == previousSignature && sequence.length > 2) {
      final reordered = sequence.toList(growable: true);
      final firstOrdinaryEncounter = reordered.removeAt(0);
      reordered.insert(reordered.length - 1, firstOrdinaryEncounter);
      sequence = List.unmodifiable(reordered);
      signature = sequence.map((encounter) => encounter.encounterId).join('|');
      playSeed = stableExplorationSeed('$playSeed|alternate-order');
    }
    _lastExplorationSequenceByMap[map.mapId] = signature;
    return ExplorationRunState(
      runId: runId,
      seed: seed,
      playSeed: playSeed,
      dateKey: overview.dateKey,
      stationId: stationId,
      map: map,
      sequence: sequence,
    );
  }

  Future<ExplorationResult> settle(ExplorationRunState run) async {
    if (_isSettling || run.isSettling) {
      throw const RegionalEventException('探索物資正在封存，請稍候。');
    }
    if (!run.isCompleted) {
      throw const RegionalEventException('尚未完成最終區域，不能封存暫存物資。');
    }
    _isSettling = true;
    run.isSettling = true;
    try {
      final response = await _backend.completeRun(
        runId: run.runId,
        stationId: run.stationId,
        mapId: run.map.mapId,
        seed: run.seed,
        rewards: run.temporaryInventory.quantities,
      );
      return ExplorationResult.fromMap(response);
    } on FirebaseException catch (error) {
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        throw const RegionalEventException('探索結算訊號暫時中斷，素材仍保留在本次暫存背包中。');
      }
      if (error.code == 'permission-denied') {
        throw const RegionalEventException('目前無法寫入探索結算，請更新 Firestore 規則後重試。');
      }
      throw RegionalEventException(error.message ?? '探索物資封存失敗，請稍後重試。');
    } catch (error) {
      throw RegionalEventException.from(error);
    } finally {
      _isSettling = false;
      run.isSettling = false;
    }
  }
}

int stableExplorationSeed(String value) {
  var hash = 0x811C9DC5;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash;
}
