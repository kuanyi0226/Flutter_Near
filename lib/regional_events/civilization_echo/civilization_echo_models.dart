import 'dart:math' as math;

import '../../materials/inventory_dictionary.dart';

enum CivilizationSkillType { ordinary, special, grandRitual }

/// 技能的作用方式。所有角色的技能數值與設計集中在
/// `civilization_echo_characters.dart`，Controller 只依這些資料執行。
enum CivilizationSkillDelivery {
  continuous,
  instant,
  multiWave,
  multiPulse,
  travelingWave,
  chargedSingleTarget,
}

enum CivilizationSkillTargeting {
  singleTarget,
  radialArea,
  directionalArea,
  highestPollutionSingleTarget,
}

enum CivilizationCharacterAction { idle, walk, ordinary, special, ritual, hit }

enum PurifiableObjectType {
  leafPile,
  flowerBush,
  muddyStone,
  twigPile,
  frostShrub,
  treeStump,
  fallenLog,
  smallPond,
  ancientRoot,
  ancientCore,
  rustedToolRack,
  stalledConveyorTerminal,
  dustboundPartsPile,
  failedWorkLight,
  leakingValve,
  jammedPressureTank,
  pollutedFilterVat,
  blockedDrainagePump,
  unbalancedRobotArm,
  pollutedGearTower,
  runawayDistributionPanel,
  tangledCableBundle,
  coreCoolingPump,
  unbalancedEnergyValves,
  coreSafetyConsole,
  unstableIndustrialCore,
}

enum EchoHazardType { fallingBranch, windGust, coldMist, leafWhirl, rootRecoil }

enum CivilizationSceneKind { forest, factory }

enum CivilizationHazardShape {
  circle,
  rectangle,
  line,
  ring,
  movingRectangle,
  multipleCircles,
}

enum CivilizationRecoveryTrigger { purifiedObjectChance, progressMilestone }

enum CivilizationRecoveryRarity { milestone, common, rare }

class CivilizationHazardDefinition {
  final String id;
  final String name;
  final Duration warningDuration;
  final Duration activeDuration;
  final double stabilityLoss;
  final CivilizationHazardShape shape;
  final List<String> allowedStageIds;
  final String visualId;
  final String audioId;
  final bool repeatable;
  final double radius;
  final double width;
  final double movementSpeed;
  final double temporaryMoveMultiplier;
  final bool centeredOnBoss;

  const CivilizationHazardDefinition({
    required this.id,
    required this.name,
    required this.warningDuration,
    required this.activeDuration,
    required this.stabilityLoss,
    required this.shape,
    required this.allowedStageIds,
    required this.visualId,
    required this.audioId,
    required this.repeatable,
    required this.radius,
    this.width = 0,
    this.movementSpeed = 0,
    this.temporaryMoveMultiplier = 1,
    this.centeredOnBoss = false,
  }) : assert(stabilityLoss >= 0),
       assert(radius > 0),
       assert(temporaryMoveMultiplier > 0 && temporaryMoveMultiplier <= 1);
}

class CivilizationRecoveryEventDefinition {
  final String id;
  final String name;
  final CivilizationRecoveryTrigger trigger;
  final CivilizationRecoveryRarity rarity;
  final double probability;
  final int? milestone;
  final List<String> allowedStageIds;
  final String sceneEffectId;
  final String message;
  final Duration duration;
  final bool persistent;
  final bool repeatable;

  const CivilizationRecoveryEventDefinition({
    required this.id,
    required this.name,
    required this.trigger,
    required this.rarity,
    required this.probability,
    required this.allowedStageIds,
    required this.sceneEffectId,
    required this.message,
    required this.duration,
    required this.persistent,
    required this.repeatable,
    this.milestone,
  }) : assert(probability >= 0 && probability <= 1),
       assert(
         trigger != CivilizationRecoveryTrigger.progressMilestone ||
             milestone != null,
       );
}

class CivilizationBossPhaseDefinition {
  final int phase;
  final double remainingPollutionRatio;
  final String visualEffectId;

  const CivilizationBossPhaseDefinition({
    required this.phase,
    required this.remainingPollutionRatio,
    required this.visualEffectId,
  }) : assert(phase > 0),
       assert(remainingPollutionRatio >= 0 && remainingPollutionRatio <= 1);
}

class CivilizationBossDefinition {
  final String objectId;
  final Duration pollutedGearPeriod;
  final Duration restoredGearPeriod;
  final Duration fanPeriod;
  final Duration smokeCycle;
  final List<CivilizationBossPhaseDefinition> phases;

  const CivilizationBossDefinition({
    required this.objectId,
    required this.pollutedGearPeriod,
    required this.restoredGearPeriod,
    required this.fanPeriod,
    required this.smokeCycle,
    required this.phases,
  });
}

class CivilizationSkillDefinition {
  final String id;
  final String name;
  final String description;
  final CivilizationSkillType type;

  /// continuous 技能為每秒淨化值；instant / multiWave 為整次技能總淨化值。
  final double cleansePower;
  final double range;
  final Duration cooldown;
  final Duration castDuration;
  final CivilizationSkillDelivery delivery;
  final CivilizationSkillTargeting targeting;

  /// 0 代表不限制目標數；單體技能固定為 1。
  final int maxTargets;

  /// multiWave 技能的波數與波距。整體淨化值會平均分配至每一波。
  final int pulseCount;
  final Duration firstPulseDelay;
  final Duration pulseInterval;

  /// travelingWave 從祭杖傳遞到最遠判定點所需時間。
  final Duration travelDuration;

  final double chargeCost;
  final bool locksMovement;
  final Duration movementLockDuration;
  final bool refundChargeIfTargetLost;
  final String visualId;
  final String audioId;

  const CivilizationSkillDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.type,
    required this.cleansePower,
    required this.range,
    required this.cooldown,
    required this.castDuration,
    required this.delivery,
    required this.targeting,
    required this.visualId,
    required this.audioId,
    this.maxTargets = 0,
    this.pulseCount = 1,
    this.firstPulseDelay = Duration.zero,
    this.pulseInterval = Duration.zero,
    this.travelDuration = Duration.zero,
    this.chargeCost = 0,
    this.locksMovement = true,
    this.movementLockDuration = Duration.zero,
    this.refundChargeIfTargetLost = false,
  }) : assert(cleansePower >= 0),
       assert(range >= 0),
       assert(maxTargets >= 0),
       assert(pulseCount > 0),
       assert(chargeCost >= 0);

  double get cleansePowerPerPulse => cleansePower / pulseCount;
}

class CivilizationCharacterActionDefinition {
  final String assetPath;
  final int columns;
  final int rows;
  final List<int> frameSequence;
  final Duration frameDuration;
  final List<double> anchorXByFrame;
  final List<double> anchorYByFrame;
  final List<bool> sourceFacesRightByFrame;
  final Set<int> neutralFacingFrames;

  const CivilizationCharacterActionDefinition({
    required this.assetPath,
    required this.columns,
    required this.rows,
    required this.frameSequence,
    required this.frameDuration,
    required this.anchorXByFrame,
    required this.anchorYByFrame,
    required this.sourceFacesRightByFrame,
    this.neutralFacingFrames = const {},
  }) : assert(columns > 0),
       assert(rows > 0);

  int get frameCount => columns * rows;

  double anchorXFor(int frame) =>
      frame >= 0 && frame < anchorXByFrame.length ? anchorXByFrame[frame] : .5;

  double anchorYFor(int frame) =>
      frame >= 0 && frame < anchorYByFrame.length ? anchorYByFrame[frame] : 1;

  bool sourceFacesRightFor(int frame) =>
      frame >= 0 && frame < sourceFacesRightByFrame.length
      ? sourceFacesRightByFrame[frame]
      : true;

  bool isNeutralFacingFrame(int frame) => neutralFacingFrames.contains(frame);
}

class CivilizationSkillVisualDefinition {
  final String visualId;
  final String assetPath;
  final int columns;
  final int rows;
  final Duration frameDuration;

  const CivilizationSkillVisualDefinition({
    required this.visualId,
    required this.assetPath,
    required this.columns,
    required this.rows,
    required this.frameDuration,
  }) : assert(columns > 0),
       assert(rows > 0);

  int get frameCount => columns * rows;
}

class CivilizationCharacterDefinition {
  final String id;
  final String visualId;
  final String restorationVisualId;
  final String name;
  final String subtitle;
  final String description;
  final Map<CivilizationCharacterAction, CivilizationCharacterActionDefinition>
  actions;
  final Map<String, CivilizationSkillVisualDefinition> skillVisuals;
  final Map<String, String> audioAssets;
  final double moveSpeed;
  final double maxStability;
  final double renderWidthFactor;
  final double minRenderWidth;
  final double maxRenderWidth;
  final CivilizationCharacterAction previewAction;
  final List<CivilizationSkillDefinition> skills;

  const CivilizationCharacterDefinition({
    required this.id,
    required this.visualId,
    required this.restorationVisualId,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.actions,
    required this.skillVisuals,
    required this.audioAssets,
    required this.moveSpeed,
    required this.maxStability,
    required this.renderWidthFactor,
    required this.minRenderWidth,
    required this.maxRenderWidth,
    required this.skills,
    this.previewAction = CivilizationCharacterAction.ritual,
  });

  CivilizationSkillDefinition skill(CivilizationSkillType type) =>
      skills.firstWhere((skill) => skill.type == type);

  CivilizationCharacterActionDefinition action(
    CivilizationCharacterAction action,
  ) => actions[action] ?? (throw StateError('角色 $id 缺少 ${action.name} 動作定義'));

  CivilizationSkillVisualDefinition? visual(String id) => skillVisuals[id];

  String? audioAsset(String audioId) => audioAssets[audioId];
}

class CivilizationDropEntry {
  final String itemId;
  final double probability;
  final int minQuantity;
  final int maxQuantity;

  const CivilizationDropEntry({
    required this.itemId,
    required this.probability,
    required this.minQuantity,
    required this.maxQuantity,
  }) : assert(probability >= 0 && probability <= 1),
       assert(minQuantity > 0),
       assert(maxQuantity >= minQuantity);

  InventoryItemDef get item => InventoryDictionary.get(itemId);
}

class CivilizationDropTable {
  final String id;
  final int rollCount;
  final List<CivilizationDropEntry> entries;

  const CivilizationDropTable({
    required this.id,
    required this.rollCount,
    required this.entries,
  }) : assert(rollCount > 0);

  Map<String, int> roll(int seed) {
    final random = math.Random(seed);
    final result = <String, int>{};
    for (var roll = 0; roll < rollCount; roll++) {
      for (final entry in entries) {
        if (random.nextDouble() > entry.probability) continue;
        final quantity =
            entry.minQuantity +
            random.nextInt(entry.maxQuantity - entry.minQuantity + 1);
        result[entry.itemId] = (result[entry.itemId] ?? 0) + quantity;
        break;
      }
    }
    return Map.unmodifiable(result);
  }
}

class PurifiableObjectDefinition {
  final String id;
  final String name;
  final PurifiableObjectType type;
  final double pollution;
  final int experience;
  final String dropTableId;
  final String soundLayer;
  final double worldWidth;
  final double beforeAnchorY;
  final double afterAnchorY;
  final bool isBoss;

  const PurifiableObjectDefinition({
    required this.id,
    required this.name,
    required this.type,
    required this.pollution,
    required this.experience,
    required this.dropTableId,
    required this.soundLayer,
    this.worldWidth = 50,
    this.beforeAnchorY = 1,
    this.afterAnchorY = 1,
    this.isBoss = false,
  });
}

class PurifiableObjectSpawn {
  final String spawnId;
  final String objectId;
  final double x;

  /// 相對道路基準線的螢幕邏輯像素偏移。只允許小幅度變化，
  /// 讓物件有前後層次，但陰影與根部仍會固定在道路上。
  final double groundOffsetY;
  final double scale;
  final bool required;

  const PurifiableObjectSpawn({
    required this.spawnId,
    required this.objectId,
    required this.x,
    this.groundOffsetY = 0,
    this.scale = 1,
    this.required = true,
  });
}

/// 非魔王關卡的固定數量、決定性隨機生成規則。
/// 同一個 runId / seed 會得到相同配置，重新進入不會反覆洗位置。
class CivilizationStagePopulationDefinition {
  final int count;
  final List<String> objectIds;
  final double minX;
  final double maxX;
  final double minScale;
  final double maxScale;
  final double minGroundOffsetY;
  final double maxGroundOffsetY;
  final double horizontalJitterRatio;

  const CivilizationStagePopulationDefinition({
    required this.count,
    required this.objectIds,
    required this.minX,
    required this.maxX,
    this.minScale = .88,
    this.maxScale = 1.16,
    this.minGroundOffsetY = -10,
    this.maxGroundOffsetY = 12,
    this.horizontalJitterRatio = .42,
  }) : assert(count > 0),
       assert(maxX > minX),
       assert(maxScale >= minScale),
       assert(maxGroundOffsetY >= minGroundOffsetY),
       assert(horizontalJitterRatio >= 0 && horizontalJitterRatio <= .49);
}

class CivilizationStageDefinition {
  final String id;
  final String name;
  final String objective;
  final double worldWidth;
  final List<PurifiableObjectSpawn> objects;
  final CivilizationStagePopulationDefinition? population;
  final List<EchoHazardType> hazards;
  final String completionText;
  final bool finalStage;
  final String? backgroundAsset;
  final List<String> hazardIds;
  final List<String> recoveryEventIds;
  final List<String> milestoneSpawnIds;
  final String? bossSpawnId;
  final bool sequentialUnlock;
  final double groundYRatio;

  /// 角色可移動區域與地圖邊緣保留距離。此距離也確保鏡頭以角色為
  /// 正中央時，不會取到背景圖外。
  final double horizontalPadding;
  final double? playerStartX;

  const CivilizationStageDefinition({
    required this.id,
    required this.name,
    required this.objective,
    required this.worldWidth,
    required this.objects,
    required this.hazards,
    required this.completionText,
    this.population,
    this.finalStage = false,
    this.horizontalPadding = 300,
    this.playerStartX,
    this.backgroundAsset,
    this.hazardIds = const [],
    this.recoveryEventIds = const [],
    this.milestoneSpawnIds = const [],
    this.bossSpawnId,
    this.sequentialUnlock = true,
    this.groundYRatio = .735,
  }) : assert(worldWidth > horizontalPadding * 2),
       assert(groundYRatio > .55 && groundYRatio < .9);

  double get minPlayerX => horizontalPadding;
  double get maxPlayerX => worldWidth - horizontalPadding;
  double get resolvedPlayerStartX =>
      (playerStartX ?? minPlayerX).clamp(minPlayerX, maxPlayerX).toDouble();
}

class CivilizationDungeonDefinition {
  final String id;
  final String name;
  final String entryDescription;
  final String story;
  final String backgroundAsset;
  final List<CivilizationStageDefinition> stages;
  final Map<String, PurifiableObjectDefinition> objects;
  final Map<String, CivilizationDropTable> dropTables;
  final CivilizationSceneKind sceneKind;
  final Map<PurifiableObjectType, String> objectSpriteAssets;
  final List<String> natureEventSpriteAssets;
  final Map<String, CivilizationHazardDefinition> hazardDefinitions;
  final Map<String, CivilizationRecoveryEventDefinition> recoveryEvents;
  final Map<String, String> sceneEffectSpriteAssets;
  final Map<String, CivilizationBossDefinition> bosses;
  final String normalBgmAsset;
  final String finalBgmAsset;
  final String stageCompleteTitle;
  final String finalCompleteTitle;
  final String resultTitle;
  final String nextStageLabel;

  const CivilizationDungeonDefinition({
    required this.id,
    required this.name,
    required this.entryDescription,
    required this.story,
    required this.backgroundAsset,
    required this.stages,
    required this.objects,
    required this.dropTables,
    this.sceneKind = CivilizationSceneKind.forest,
    this.objectSpriteAssets = const {},
    this.natureEventSpriteAssets = const [],
    this.hazardDefinitions = const {},
    this.recoveryEvents = const {},
    this.sceneEffectSpriteAssets = const {},
    this.bosses = const {},
    this.normalBgmAsset = 'bgm/civilization_echo/forest_bgm_1.mp3',
    this.finalBgmAsset = 'bgm/civilization_echo/forest_bgm_2.mp3',
    this.stageCompleteTitle = '前方的沉灰正在散去',
    this.finalCompleteTitle = '森林重新恢復呼吸',
    this.resultTitle = '森林重新聽見了風聲',
    this.nextStageLabel = '前往下一片林地',
  });

  PurifiableObjectDefinition objectFor(String id) =>
      objects[id] ?? (throw StateError('找不到可淨化物件：$id'));

  String? sceneEffectSpriteFor(String visualId) =>
      sceneEffectSpriteAssets[visualId];

  CivilizationDropTable dropTableFor(String id) =>
      dropTables[id] ?? (throw StateError('找不到文明回響掉落表：$id'));

  String backgroundFor(CivilizationStageDefinition stage) =>
      stage.backgroundAsset ?? backgroundAsset;

  String? objectSpriteFor(PurifiableObjectType type) =>
      objectSpriteAssets[type];

  CivilizationHazardDefinition hazardFor(String id) =>
      hazardDefinitions[id] ?? (throw StateError('找不到文明回響危險事件：$id'));
}

class CivilizationObjectState {
  final PurifiableObjectSpawn spawn;
  final PurifiableObjectDefinition definition;
  double pollutionRemaining;
  bool rewardRolled;

  /// 完成淨化後經過的秒數。未完成時維持 infinity，僅供本機演出使用。
  /// 不參與掉落、結算或 Firestore 資料。
  double restorationAge;

  CivilizationObjectState({required this.spawn, required this.definition})
    : pollutionRemaining = definition.pollution,
      rewardRolled = false,
      restorationAge = double.infinity;

  double get progress =>
      (1 - pollutionRemaining / definition.pollution).clamp(0, 1);
  bool get purified => pollutionRemaining <= 0;
}

class TemporaryCivilizationInventory {
  final Map<String, int> _quantities = {};

  Map<String, int> get quantities => Map.unmodifiable(_quantities);
  int get totalQuantity =>
      _quantities.values.fold<int>(0, (sum, value) => sum + value);
  int get typeCount => _quantities.length;

  void addAll(Map<String, int> values) {
    for (final entry in values.entries) {
      if (entry.value <= 0) continue;
      _quantities[entry.key] = (_quantities[entry.key] ?? 0) + entry.value;
    }
  }

  void clear() => _quantities.clear();
}

class CivilizationEchoRun {
  final String runId;
  final int seed;
  final String dateKey;
  final String stationId;
  final CivilizationDungeonDefinition dungeon;
  final CivilizationCharacterDefinition character;
  final TemporaryCivilizationInventory temporaryInventory;
  int stageIndex;
  int experience;
  bool completed;
  bool settling;

  CivilizationEchoRun({
    required this.runId,
    required this.seed,
    required this.dateKey,
    required this.stationId,
    required this.dungeon,
    required this.character,
    TemporaryCivilizationInventory? temporaryInventory,
    this.stageIndex = 0,
    this.experience = 0,
    this.completed = false,
    this.settling = false,
  }) : temporaryInventory =
           temporaryInventory ?? TemporaryCivilizationInventory();

  CivilizationStageDefinition get stage => dungeon.stages[stageIndex];
}

class CivilizationEchoResult {
  final String runId;
  final Map<String, int> rewards;
  final int experienceAwarded;
  final int totalExperience;
  final bool alreadyClaimed;

  const CivilizationEchoResult({
    required this.runId,
    required this.rewards,
    required this.experienceAwarded,
    required this.totalExperience,
    required this.alreadyClaimed,
  });

  factory CivilizationEchoResult.fromMap(Map<String, dynamic> map) {
    final rewards = <String, int>{};
    final rawRewards = map['rewards'];
    if (rawRewards is Map) {
      for (final entry in rawRewards.entries) {
        if (entry.key is String && entry.value is num) {
          rewards[entry.key as String] = (entry.value as num).toInt();
        }
      }
    }
    return CivilizationEchoResult(
      runId: map['runId'] as String? ?? '',
      rewards: Map.unmodifiable(rewards),
      experienceAwarded:
          (map['experienceAwarded'] as num?)?.toInt().clamp(0, 100000) ?? 0,
      totalExperience:
          (map['totalExperience'] as num?)?.toInt().clamp(0, 1 << 31) ?? 0,
      alreadyClaimed: map['alreadyClaimed'] == true,
    );
  }
}
