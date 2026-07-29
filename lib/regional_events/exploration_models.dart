import 'dart:math' as math;

import '../materials/inventory_dictionary.dart';
import '../materials/regional_event_limits.dart';

/// 每一種互動都有獨立的操作規則與視覺，不以素材種類決定玩法。
enum ExplorationInteractionType {
  cargoBalancing,
  latchSequence,
  signalCalibration,
  salvageSorting,
  sealSynchronization,
  canopyResonance,
  timberGuidance,
  rootNetwork,
  heartRestoration,
  // 舊版 board 尚保留於同一檔案以維持目前 hot reload 相容性，目錄不再使用。
  obstacleRouting,
  vineTracing,
  directionalSwipe,
  orderedTap,
  valveRouting,
  conveyorSort,
  composite,
}

enum ExplorationVisualTheme { warehouse, forest }

enum ExplorationRarity { common, uncommon, rare }

class ExplorationDropEntry {
  final String itemId;
  final double probability;
  final int minQuantity;
  final int maxQuantity;
  final bool guaranteed;
  final ExplorationRarity rarity;

  const ExplorationDropEntry({
    required this.itemId,
    required this.probability,
    required this.minQuantity,
    required this.maxQuantity,
    this.guaranteed = false,
    this.rarity = ExplorationRarity.common,
  }) : assert(probability >= 0 && probability <= 1),
       assert(minQuantity >= 0),
       assert(maxQuantity >= minQuantity);

  InventoryItemDef get item => InventoryDictionary.get(itemId);
}

class ExplorationDropTable {
  static const double defaultDropProbability = .45;
  static const double defaultDoubleQuantityProbability = .05;

  final List<ExplorationDropEntry> entries;
  final double dropProbability;
  final double doubleQuantityProbability;

  const ExplorationDropTable({
    required this.entries,
    this.dropProbability = defaultDropProbability,
    this.doubleQuantityProbability = defaultDoubleQuantityProbability,
  }) : assert(dropProbability >= 0 && dropProbability <= 1),
       assert(doubleQuantityProbability >= 0 && doubleQuantityProbability <= 1);

  Map<String, int> roll(int seed) {
    final random = math.Random(seed);
    final guaranteedEntries = entries
        .where((entry) => entry.guaranteed)
        .toList(growable: false);
    if (guaranteedEntries.isEmpty && random.nextDouble() >= dropProbability) {
      return const {};
    }
    final candidates =
        (guaranteedEntries.isNotEmpty
                ? guaranteedEntries
                : entries.where((entry) => entry.probability > 0))
            .toList(growable: false);
    if (candidates.isEmpty) return const {};

    final selected = _weightedEntry(candidates, random);
    final quantity = random.nextDouble() < doubleQuantityProbability ? 2 : 1;
    return Map.unmodifiable({selected.itemId: quantity});
  }

  ExplorationRarity rarityFor(String itemId) {
    return entries
            .where((entry) => entry.itemId == itemId)
            .firstOrNull
            ?.rarity ??
        ExplorationRarity.common;
  }

  static ExplorationDropEntry _weightedEntry(
    List<ExplorationDropEntry> candidates,
    math.Random random,
  ) {
    final totalWeight = candidates.fold<double>(
      0,
      (sum, entry) => sum + entry.probability,
    );
    if (totalWeight <= 0) return candidates[random.nextInt(candidates.length)];
    var cursor = random.nextDouble() * totalWeight;
    for (final entry in candidates) {
      cursor -= entry.probability;
      if (cursor <= 0) return entry;
    }
    return candidates.last;
  }
}

class ExplorationEncounterDefinition {
  final String encounterId;
  final String displayName;
  final String description;
  final ExplorationInteractionType interactionType;
  final int completionTarget;
  final int durationSeconds;
  final bool required;
  final String dropTableId;
  final int dropRollCount;
  final ExplorationVisualTheme visualTheme;
  final String tutorial;
  final String completionFeedback;
  final String sourceLabel;

  const ExplorationEncounterDefinition({
    required this.encounterId,
    required this.displayName,
    required this.description,
    required this.interactionType,
    required this.completionTarget,
    required this.durationSeconds,
    required this.required,
    required this.dropTableId,
    this.dropRollCount = 1,
    required this.visualTheme,
    required this.tutorial,
    required this.completionFeedback,
    required this.sourceLabel,
  }) : assert(completionTarget > 0),
       assert(durationSeconds > 0),
       assert(dropRollCount > 0);
}

class ExplorationStageDefinition {
  final String stageId;
  final String title;
  final List<String> encounterIds;
  final List<String> guaranteedEncounterIds;
  final int pickCount;
  final bool finalStage;

  const ExplorationStageDefinition({
    required this.stageId,
    required this.title,
    required this.encounterIds,
    this.guaranteedEncounterIds = const [],
    required this.pickCount,
    this.finalStage = false,
  });
}

class ExplorationMapDefinition {
  final String mapId;
  final String title;
  final String description;
  final ExplorationVisualTheme visualTheme;
  final List<String> primaryMaterialIds;
  final List<ExplorationStageDefinition> stages;
  final Map<String, ExplorationEncounterDefinition> encounters;
  final Map<String, ExplorationDropTable> dropTables;

  const ExplorationMapDefinition({
    required this.mapId,
    required this.title,
    required this.description,
    required this.visualTheme,
    required this.primaryMaterialIds,
    required this.stages,
    required this.encounters,
    required this.dropTables,
  });

  List<ExplorationEncounterDefinition> sequenceForSeed(int seed) {
    final result = <ExplorationEncounterDefinition>[];
    for (var stageIndex = 0; stageIndex < stages.length; stageIndex++) {
      final stage = stages[stageIndex];
      final stageRandom = math.Random(seed ^ (stageIndex * 7919));
      final guaranteed = stage.guaranteedEncounterIds
          .map((id) => encounters[id])
          .whereType<ExplorationEncounterDefinition>()
          .take(stage.pickCount)
          .toList(growable: true);
      final guaranteedIds = guaranteed
          .map((encounter) => encounter.encounterId)
          .toSet();
      final candidates =
          stage.encounterIds
              .where((id) => !guaranteedIds.contains(id))
              .map((id) => encounters[id])
              .whereType<ExplorationEncounterDefinition>()
              .toList(growable: true)
            ..shuffle(stageRandom);
      final selected = <ExplorationEncounterDefinition>[
        ...guaranteed,
        ...candidates.take(stage.pickCount - guaranteed.length),
      ]..shuffle(stageRandom);
      result.addAll(selected);
    }
    return List.unmodifiable(result);
  }

  ExplorationDropTable dropTableFor(ExplorationEncounterDefinition encounter) {
    return dropTables[encounter.dropTableId] ??
        (throw StateError('找不到探索掉落表：${encounter.dropTableId}'));
  }
}

class TemporaryExplorationItem {
  final String itemId;
  final int quantity;
  final ExplorationRarity rarity;
  final Set<String> sources;

  const TemporaryExplorationItem({
    required this.itemId,
    required this.quantity,
    required this.rarity,
    required this.sources,
  });

  InventoryItemDef get item => InventoryDictionary.get(itemId);
}

class TemporaryExplorationInventory {
  final Map<String, TemporaryExplorationItem> _items = {};

  List<TemporaryExplorationItem> get items => List.unmodifiable(_items.values);
  int get totalQuantity =>
      _items.values.fold(0, (sum, item) => sum + item.quantity);
  int get typeCount => _items.length;
  Map<String, int> get quantities => Map.unmodifiable({
    for (final item in _items.values) item.itemId: item.quantity,
  });

  void addAll(
    Map<String, int> drops, {
    required ExplorationEncounterDefinition source,
    required ExplorationDropTable dropTable,
  }) {
    for (final entry in drops.entries) {
      if (entry.value <= 0) continue;
      final previous = _items[entry.key];
      _items[entry.key] = TemporaryExplorationItem(
        itemId: entry.key,
        quantity: (previous?.quantity ?? 0) + entry.value,
        rarity: dropTable.rarityFor(entry.key),
        sources: {...?previous?.sources, source.sourceLabel},
      );
    }
  }

  void clear() => _items.clear();
}

class ExplorationRunState {
  final String runId;

  /// 固定於同一個 run，只用於掉落與後端結算，避免重新進入洗獎勵。
  final int seed;

  /// 每次進入本機重新產生，只影響關卡順序、方向與生成位置。
  final int playSeed;
  final String dateKey;
  final String stationId;
  final ExplorationMapDefinition map;
  final List<ExplorationEncounterDefinition> sequence;
  final TemporaryExplorationInventory temporaryInventory;
  int currentIndex;
  bool isSettling;
  bool isCompleted;

  ExplorationRunState({
    required this.runId,
    required this.seed,
    required this.playSeed,
    required this.dateKey,
    required this.stationId,
    required this.map,
    required this.sequence,
    TemporaryExplorationInventory? temporaryInventory,
    this.currentIndex = 0,
    this.isSettling = false,
    this.isCompleted = false,
  }) : temporaryInventory =
           temporaryInventory ?? TemporaryExplorationInventory();

  ExplorationEncounterDefinition get currentEncounter =>
      sequence[currentIndex.clamp(0, sequence.length - 1)];
  double get progress => sequence.isEmpty ? 0 : currentIndex / sequence.length;
}

class ExplorationDailyStatus {
  static const int dailyLimit = 3;
  final int completedCount;
  final Set<String> claimedRunIds;

  const ExplorationDailyStatus({
    required this.completedCount,
    this.claimedRunIds = const {},
  });

  int get remaining => (dailyLimit - completedCount).clamp(0, dailyLimit);
  bool get isLocked => remaining == 0;
}

class ExplorationResult {
  final String runId;
  final String mapId;
  final Map<String, int> rewards;
  final int completedCount;
  final int remainingCount;
  final bool alreadyClaimed;

  const ExplorationResult({
    required this.runId,
    required this.mapId,
    required this.rewards,
    required this.completedCount,
    required this.remainingCount,
    required this.alreadyClaimed,
  });

  factory ExplorationResult.fromMap(Map<String, dynamic> map) {
    final rewards = <String, int>{};
    final rawRewards = map['rewards'];
    if (rawRewards is Map) {
      for (final entry in rawRewards.entries) {
        if (entry.key is String && entry.value is num) {
          final count = (entry.value as num).toInt().clamp(0, 999);
          if (count > 0) rewards[entry.key as String] = count;
        }
      }
    }
    return ExplorationResult(
      runId: map['runId'] as String? ?? '',
      mapId: map['mapId'] as String? ?? '',
      rewards: Map.unmodifiable(rewards),
      completedCount: (map['completedCount'] as num?)?.toInt() ?? 0,
      remainingCount: (map['remainingCount'] as num?)?.toInt() ?? 0,
      alreadyClaimed: map['alreadyClaimed'] == true,
    );
  }
}

abstract final class ExplorationCatalog {
  static const mechanicalParts = '[material]mechanical_parts';
  static const purifiedWater = '[material]purified_water';
  static const circuitBoard = '[material]circuit_board';
  static const polymerPlastic = '[material]polymer_plastic';
  static const plantFiber = '[material]plant_fiber';
  static const rawTimber = '[material]raw_timber';
  static const naturalDye = '[material]natural_dye';

  static const warehouse = ExplorationMapDefinition(
    mapId: 'abandoned_warehouse',
    title: '廢棄倉庫',
    description: '每次進入都會遇到不同封鎖。完成三個隨機區域，再同步最深處的封存核心。',
    visualTheme: ExplorationVisualTheme.warehouse,
    primaryMaterialIds: [
      mechanicalParts,
      purifiedWater,
      circuitBoard,
      polymerPlastic,
    ],
    stages: [
      ExplorationStageDefinition(
        stageId: 'warehouse_route',
        title: '突破倉儲封鎖',
        encounterIds: [
          'cargo_route',
          'access_latches',
          'signal_array',
          'salvage_sort',
        ],
        pickCount: 3,
      ),
      ExplorationStageDefinition(
        stageId: 'warehouse_final',
        title: '同步封存核心',
        encounterIds: ['vault_sync'],
        pickCount: 1,
        finalStage: true,
      ),
    ],
    dropTables: {
      'warehouse_scavenge': ExplorationDropTable(
        entries: [
          ExplorationDropEntry(
            itemId: mechanicalParts,
            probability: .72,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: purifiedWater,
            probability: .52,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: polymerPlastic,
            probability: .58,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.uncommon,
          ),
          ExplorationDropEntry(
            itemId: circuitBoard,
            probability: .36,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.rare,
          ),
        ],
      ),
      'warehouse_cache': ExplorationDropTable(
        entries: [
          ExplorationDropEntry(
            itemId: mechanicalParts,
            probability: 1,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: purifiedWater,
            probability: .66,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: polymerPlastic,
            probability: .66,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: circuitBoard,
            probability: .55,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.rare,
          ),
        ],
      ),
    },
    encounters: {
      'cargo_route': ExplorationEncounterDefinition(
        encounterId: 'cargo_route',
        displayName: '貨箱配重',
        description: '根據載重數值挑出三只貨箱，讓升降台剛好達到安全載重。',
        interactionType: ExplorationInteractionType.cargoBalancing,
        completionTarget: 3,
        durationSeconds: RegionalEventLimits.explorationCargoBalanceSeconds,
        required: true,
        dropTableId: 'warehouse_scavenge',
        visualTheme: ExplorationVisualTheme.warehouse,
        tutorial: '觀察六只貨箱的載重，輕觸選出三箱，讓合計數值等於升降台上方的安全載重。選錯可隨時取消。',
        completionFeedback: '升降台保持平衡，貨架深處的可用物資已安全回收。',
        sourceLabel: '貨箱配重',
      ),
      'access_latches': ExplorationEncounterDefinition(
        encounterId: 'access_latches',
        displayName: '門禁卡榫',
        description: '記住短暫亮起的卡榫順序，再依序解鎖。',
        interactionType: ExplorationInteractionType.latchSequence,
        completionTarget: 6,
        durationSeconds: RegionalEventLimits.explorationAccessLatchesSeconds,
        required: true,
        dropTableId: 'warehouse_scavenge',
        visualTheme: ExplorationVisualTheme.warehouse,
        tutorial: '四個卡榫會依序閃動。每完成一輪，序列會增加一步，最終需重現六步；輸入時不會顯示答案，錯誤只重播目前輪次。',
        completionFeedback: '門禁鎖平穩滑開，附近可用物資已完成掃描。',
        sourceLabel: '門禁卡榫',
      ),
      'signal_array': ExplorationEncounterDefinition(
        encounterId: 'signal_array',
        displayName: '訊號陣列',
        description: '旋轉三層訊號環，讓缺口與中央波束對齊。',
        interactionType: ExplorationInteractionType.signalCalibration,
        completionTarget: 3,
        durationSeconds: RegionalEventLimits.explorationSignalArraySeconds,
        required: true,
        dropTableId: 'warehouse_scavenge',
        visualTheme: ExplorationVisualTheme.warehouse,
        tutorial: '輕觸不同半徑的訊號環使它旋轉。三個缺口朝向頂端即完成校準。',
        completionFeedback: '陣列恢復同步，倉內物資位置已被重新標記。',
        sourceLabel: '訊號陣列',
      ),
      'salvage_sort': ExplorationEncounterDefinition(
        encounterId: 'salvage_sort',
        displayName: '殘骸分流',
        description: '依掃描顏色將穩定物件送往右側，危險殘骸排向左側。',
        interactionType: ExplorationInteractionType.salvageSorting,
        completionTarget: 7,
        durationSeconds: RegionalEventLimits.explorationSalvageSortSeconds,
        required: true,
        dropTableId: 'warehouse_scavenge',
        visualTheme: ExplorationVisualTheme.warehouse,
        tutorial: '青色標記向右滑、暗紅標記向左滑。連續失誤時光精靈會自動減速。',
        completionFeedback: '分流軌道停止，回收區留下了一批種類不固定的可用物資。',
        sourceLabel: '殘骸分流',
      ),
      'vault_sync': ExplorationEncounterDefinition(
        encounterId: 'vault_sync',
        displayName: '封存核心同步',
        description: '在掃描波進入任一穩定區時鎖定三枚封存印記。',
        interactionType: ExplorationInteractionType.sealSynchronization,
        completionTarget: 3,
        durationSeconds: RegionalEventLimits.explorationVaultSyncSeconds,
        required: true,
        dropTableId: 'warehouse_cache',
        visualTheme: ExplorationVisualTheme.warehouse,
        tutorial: '掃描線移入任一金色穩定區時輕觸核心，不必依照順序。未命中不會消耗印記，可等待下一輪。',
        completionFeedback: '封存核心展開，系統已完成一次隨機物資掃描。',
        sourceLabel: '封存核心',
      ),
    },
  );

  static const forest = ExplorationMapDefinition(
    mapId: 'unmanned_forest',
    title: '無人森林',
    description: '森林沒有敵意。沿不同自然訊號深入，最後讓沉寂的心根重新呼吸。',
    visualTheme: ExplorationVisualTheme.forest,
    primaryMaterialIds: [plantFiber, rawTimber, naturalDye],
    stages: [
      ExplorationStageDefinition(
        stageId: 'forest_path',
        title: '讀取林徑訊號',
        encounterIds: ['canopy_trace', 'timber_balance', 'mycelium_links'],
        guaranteedEncounterIds: ['mycelium_links'],
        pickCount: 3,
      ),
      ExplorationStageDefinition(
        stageId: 'forest_final',
        title: '喚醒森林心根',
        encounterIds: ['heart_resonance'],
        pickCount: 1,
        finalStage: true,
      ),
    ],
    dropTables: {
      'forest_scavenge': ExplorationDropTable(
        entries: [
          ExplorationDropEntry(
            itemId: plantFiber,
            probability: .72,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: rawTimber,
            probability: .52,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.uncommon,
          ),
          ExplorationDropEntry(
            itemId: naturalDye,
            probability: .30,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.uncommon,
          ),
        ],
      ),
      'forest_cache': ExplorationDropTable(
        entries: [
          ExplorationDropEntry(
            itemId: plantFiber,
            probability: 1,
            minQuantity: 1,
            maxQuantity: 1,
          ),
          ExplorationDropEntry(
            itemId: rawTimber,
            probability: 1,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.uncommon,
          ),
          ExplorationDropEntry(
            itemId: naturalDye,
            probability: .55,
            minQuantity: 1,
            maxQuantity: 1,
            rarity: ExplorationRarity.uncommon,
          ),
        ],
      ),
    },
    encounters: {
      'canopy_trace': ExplorationEncounterDefinition(
        encounterId: 'canopy_trace',
        displayName: '冠層共鳴',
        description: '判讀葉脈之間的影響，讓九枚沉寂葉片同時恢復微光。',
        interactionType: ExplorationInteractionType.canopyResonance,
        completionTarget: 9,
        durationSeconds: RegionalEventLimits.explorationCanopyResonanceSeconds,
        required: true,
        dropTableId: 'forest_scavenge',
        visualTheme: ExplorationVisualTheme.forest,
        tutorial: '輕觸一枚葉片會切換它自己與上下左右相鄰葉片。讓九枚葉片同時發亮即可完成，操作錯誤不會失敗。',
        completionFeedback: '整片冠層形成穩定共鳴，森林回贈了一些隨機可用物資。',
        sourceLabel: '冠層共鳴',
      ),
      'timber_balance': ExplorationEncounterDefinition(
        encounterId: 'timber_balance',
        displayName: '枯木導向',
        description: '依木紋方向完成切口，再控制枯木倒向安全空地。',
        interactionType: ExplorationInteractionType.timberGuidance,
        completionTarget: 5,
        durationSeconds: RegionalEventLimits.explorationTimberBalanceSeconds,
        required: true,
        dropTableId: 'forest_scavenge',
        visualTheme: ExplorationVisualTheme.forest,
        tutorial: '跟著木紋箭頭完成四次交替滑動，最後朝標示的空地滑動。偏差只降低當次進度。',
        completionFeedback: '枯木平穩落在空地，沿途找到的物資已收入暫存背包。',
        sourceLabel: '枯木導向',
      ),
      'mycelium_links': ExplorationEncounterDefinition(
        encounterId: 'mycelium_links',
        displayName: '菌絲星圖',
        description: '以不相交的曲線連接同色根系，並繞開中央污染結節。',
        interactionType: ExplorationInteractionType.rootNetwork,
        completionTarget: 3,
        durationSeconds: RegionalEventLimits.explorationMyceliumLinksSeconds,
        required: true,
        dropTableId: 'forest_scavenge',
        visualTheme: ExplorationVisualTheme.forest,
        tutorial: '從外圈節點拖到相同顏色的另一端。手勢不可碰到中央污染核心，也不可穿越已接好的異色菌絲。',
        completionFeedback: '菌絲網恢復通訊，林地標記出一小批可安全帶走的物資。',
        sourceLabel: '菌絲星圖',
      ),
      'heart_resonance': ExplorationEncounterDefinition(
        encounterId: 'heart_resonance',
        displayName: '心根共鳴',
        description: '按住中央心根蓄光，再把微光自由引向任一片沉寂葉脈。',
        interactionType: ExplorationInteractionType.heartRestoration,
        completionTarget: 3,
        durationSeconds: RegionalEventLimits.explorationHeartResonanceSeconds,
        required: true,
        dropTableId: 'forest_cache',
        visualTheme: ExplorationVisualTheme.forest,
        tutorial: '手指按住中央心根不動即可蓄光。光圈完整後拖向任一片尚未修復的葉脈，不需要遵循順序。',
        completionFeedback: '心根重新呼吸，森林完成了一次隨機物資回贈。',
        sourceLabel: '森林心根',
      ),
    },
  );

  static const maps = <ExplorationMapDefinition>[warehouse, forest];

  static ExplorationMapDefinition? byId(String mapId) =>
      maps.where((map) => map.mapId == mapId).firstOrNull;

  static int stationLastLetterAscii(String stationId) {
    for (final unit in stationId.codeUnits.reversed) {
      final isEnglishLetter =
          (unit >= 65 && unit <= 90) || (unit >= 97 && unit <= 122);
      if (isEnglishLetter) return unit;
    }
    return 0;
  }

  static ExplorationMapDefinition forStationId(
    String stationId, {
    required List<ExplorationMapDefinition> availableMaps,
  }) {
    if (availableMaps.isEmpty) {
      throw StateError('區域探索清單不可為空。');
    }
    final index = stationLastLetterAscii(stationId) % availableMaps.length;
    return availableMaps[index];
  }
}
