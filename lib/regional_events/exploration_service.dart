import 'package:cloud_functions/cloud_functions.dart';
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
  final FirebaseFunctions functions;

  FirebaseExplorationBackend({FirebaseFunctions? functions})
    : functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  @override
  Future<Map<String, dynamic>> completeRun({
    required String runId,
    required String stationId,
    required String mapId,
    required int seed,
    required Map<String, int> rewards,
  }) async {
    final result = await functions
        .httpsCallable('completeRegionalExploration')
        .call({
          'runId': runId,
          'stationId': stationId,
          'mapId': mapId,
          'seed': seed,
          'rewards': rewards,
        });
    return result.data is Map
        ? Map<String, dynamic>.from(result.data as Map)
        : const <String, dynamic>{};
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
    } on FirebaseFunctionsException catch (error) {
      if (error.code == 'not-found' || error.code == 'unimplemented') {
        throw const RegionalEventException('探索結算服務尚未啟用，請保留此畫面並稍後重試。');
      }
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        throw const RegionalEventException('探索結算訊號暫時中斷，素材仍保留在本次暫存背包中。');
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
