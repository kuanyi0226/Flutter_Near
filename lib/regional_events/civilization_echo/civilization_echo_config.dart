import 'civilization_echo_characters.dart';
import 'civilization_echo_models.dart';
import 'factory/factory_civilization_echo_config.dart';

abstract final class CivilizationEchoAssets {
  static const String _forestRoot = 'assets/img/civilization_echo/map/forest';

  static const String forestPanorama =
      '$_forestRoot/forest_after_storm_panorama.webp';

  /// 各可淨化物件各自一張兩格圖：淨化前、淨化後。
  /// 順序必須與 [PurifiableObjectType.values] 一致。
  static const List<String> forestObjectSprites = [
    '$_forestRoot/objects/leaf_pile.webp',
    '$_forestRoot/objects/flower_bush.webp',
    '$_forestRoot/objects/muddy_stone.webp',
    '$_forestRoot/objects/twig_pile.webp',
    '$_forestRoot/objects/frost_shrub.webp',
    '$_forestRoot/objects/tree_stump.webp',
    '$_forestRoot/objects/fallen_log.webp',
    '$_forestRoot/objects/small_pond.webp',
    '$_forestRoot/objects/ancient_root.webp',
    '$_forestRoot/objects/ancient_core.webp',
  ];

  static const Map<PurifiableObjectType, String> forestObjectSpriteMap = {
    PurifiableObjectType.leafPile: '$_forestRoot/objects/leaf_pile.webp',
    PurifiableObjectType.flowerBush: '$_forestRoot/objects/flower_bush.webp',
    PurifiableObjectType.muddyStone: '$_forestRoot/objects/muddy_stone.webp',
    PurifiableObjectType.twigPile: '$_forestRoot/objects/twig_pile.webp',
    PurifiableObjectType.frostShrub: '$_forestRoot/objects/frost_shrub.webp',
    PurifiableObjectType.treeStump: '$_forestRoot/objects/tree_stump.webp',
    PurifiableObjectType.fallenLog: '$_forestRoot/objects/fallen_log.webp',
    PurifiableObjectType.smallPond: '$_forestRoot/objects/small_pond.webp',
    PurifiableObjectType.ancientRoot: '$_forestRoot/objects/ancient_root.webp',
    PurifiableObjectType.ancientCore: '$_forestRoot/objects/ancient_core.webp',
  };

  /// 森林自然事件動物。順序必須與 EchoNatureEventType.values 一致。
  static const List<String> forestAnimalSprites = [
    '$_forestRoot/animals/butterfly.webp',
    '$_forestRoot/animals/blue_bird.webp',
    '$_forestRoot/animals/pinecone_squirrel.webp',
    '$_forestRoot/animals/fox.webp',
    '$_forestRoot/animals/stag.webp',
  ];

  /// 一般關卡 BGM。
  static const String forestBgm2 = 'bgm/civilization_echo/forest_bgm_2.mp3';

  /// 最後一關 BGM。
  static const String forestBgm1 = 'bgm/civilization_echo/forest_bgm_1.mp3';

  /// 場景事件音效。
  static const String hazardWarning =
      'bgm/civilization_echo/hazard_warning.wav';
  static const String objectRestored =
      'bgm/civilization_echo/object_restored.wav';
  static const String stageComplete =
      'bgm/civilization_echo/stage_complete.wav';
}

abstract final class CivilizationEchoCatalog {
  /// 向下相容的角色入口；完整技能資料只維護在
  /// CivilizationEchoCharacterCatalog。
  static const CivilizationCharacterDefinition sakuraMiko =
      CivilizationEchoCharacterCatalog.sakuraMiko;

  static const Map<String, CivilizationDropTable> forestDropTables = {
    'forest_light': CivilizationDropTable(
      id: 'forest_light',
      rollCount: 1,
      entries: [
        CivilizationDropEntry(
          itemId: '[material]plant_fiber',
          probability: .02,
          minQuantity: 1,
          maxQuantity: 2,
        ),
        CivilizationDropEntry(
          itemId: '[material]natural_dye',
          probability: .03,
          minQuantity: 1,
          maxQuantity: 1,
        ),
      ],
    ),
    'forest_wood': CivilizationDropTable(
      id: 'forest_wood',
      rollCount: 1,
      entries: [
        CivilizationDropEntry(
          itemId: '[material]raw_timber',
          probability: .03,
          minQuantity: 1,
          maxQuantity: 2,
        ),
        CivilizationDropEntry(
          itemId: '[material]plant_fiber',
          probability: .02,
          minQuantity: 1,
          maxQuantity: 1,
        ),
      ],
    ),
    'forest_core': CivilizationDropTable(
      id: 'forest_core',
      rollCount: 2,
      entries: [
        CivilizationDropEntry(
          itemId: '[material]natural_dye',
          probability: .04,
          minQuantity: 1,
          maxQuantity: 2,
        ),
        CivilizationDropEntry(
          itemId: '[material]raw_timber',
          probability: .05,
          minQuantity: 1,
          maxQuantity: 1,
        ),
        CivilizationDropEntry(
          itemId: '[material]plant_fiber',
          probability: .02,
          minQuantity: 1,
          maxQuantity: 2,
        ),
      ],
    ),
  };

  static const Map<String, PurifiableObjectDefinition> forestObjects = {
    'leaf_pile': PurifiableObjectDefinition(
      id: 'leaf_pile',
      name: '沉灰枯葉',
      type: PurifiableObjectType.leafPile,
      pollution: 34,
      experience: 1,
      dropTableId: 'forest_light',
      soundLayer: 'wind',
    ),
    'flower_bush': PurifiableObjectDefinition(
      id: 'flower_bush',
      name: '覆塵花叢',
      type: PurifiableObjectType.flowerBush,
      pollution: 42,
      experience: 1,
      dropTableId: 'forest_light',
      soundLayer: 'bells',
    ),
    'muddy_stone': PurifiableObjectDefinition(
      id: 'muddy_stone',
      name: '泥封石',
      type: PurifiableObjectType.muddyStone,
      pollution: 50,
      experience: 2,
      dropTableId: 'forest_light',
      soundLayer: 'water',
    ),
    'twig_pile': PurifiableObjectDefinition(
      id: 'twig_pile',
      name: '纏結枝堆',
      type: PurifiableObjectType.twigPile,
      pollution: 46,
      experience: 1,
      dropTableId: 'forest_wood',
      soundLayer: 'wood',
    ),
    'frost_shrub': PurifiableObjectDefinition(
      id: 'frost_shrub',
      name: '霜覆灌木',
      type: PurifiableObjectType.frostShrub,
      pollution: 58,
      experience: 2,
      dropTableId: 'forest_light',
      soundLayer: 'birds',
    ),
    'tree_stump': PurifiableObjectDefinition(
      id: 'tree_stump',
      name: '失溫樹樁',
      type: PurifiableObjectType.treeStump,
      pollution: 80,
      experience: 2,
      dropTableId: 'forest_wood',
      soundLayer: 'wood',
    ),
    'fallen_log': PurifiableObjectDefinition(
      id: 'fallen_log',
      name: '沉睡倒木',
      type: PurifiableObjectType.fallenLog,
      pollution: 84,
      experience: 2,
      dropTableId: 'forest_wood',
      soundLayer: 'birds',
    ),
    'small_pond': PurifiableObjectDefinition(
      id: 'small_pond',
      name: '靜止水窪',
      type: PurifiableObjectType.smallPond,
      pollution: 100,
      experience: 4,
      dropTableId: 'forest_light',
      soundLayer: 'water',
    ),
    'ancient_root': PurifiableObjectDefinition(
      id: 'ancient_root',
      name: '古樹根脈',
      type: PurifiableObjectType.ancientRoot,
      pollution: 150,
      experience: 5,
      dropTableId: 'forest_core',
      soundLayer: 'koto',
    ),
    'ancient_core': PurifiableObjectDefinition(
      id: 'ancient_core',
      name: '沉睡古樹核心',
      type: PurifiableObjectType.ancientCore,
      pollution: 250,
      experience: 10,
      dropTableId: 'forest_core',
      soundLayer: 'forest',
    ),
  };

  static const CivilizationDungeonDefinition forestAfterStorm =
      CivilizationDungeonDefinition(
        id: 'forest_after_storm',
        name: '風暴後的森林',
        entryDescription:
            '星塵風暴留下低溫與沉灰。沿著林地慢慢前行，'
            '讓被覆蓋的花、石、水與古樹重新恢復呼吸。',
        story:
            '這裡沒有需要擊倒的生命。每一道灰痕都只是風暴離去後，'
            '還來不及被接住的疲憊。',
        backgroundAsset: CivilizationEchoAssets.forestPanorama,
        objectSpriteAssets: CivilizationEchoAssets.forestObjectSpriteMap,
        natureEventSpriteAssets: CivilizationEchoAssets.forestAnimalSprites,
        objects: forestObjects,
        dropTables: forestDropTables,
        stages: [
          CivilizationStageDefinition(
            id: 'forest_gate',
            name: '森林入口',
            objective: '靠近灰暗物件，淨化它們，直到生機完全恢復。留意暴雨留下的「危機」。',
            worldWidth: 1800,
            horizontalPadding: 320,
            objects: [],
            population: CivilizationStagePopulationDefinition(
              count: 24,
              objectIds: [
                'leaf_pile',
                'flower_bush',
                'muddy_stone',
                'twig_pile',
                'frost_shrub',
              ],
              minX: 360,
              maxX: 1440,
              minScale: .84,
              maxScale: 1.13,
              minGroundOffsetY: -9,
              maxGroundOffsetY: 12,
              horizontalJitterRatio: .46,
            ),
            hazards: [EchoHazardType.fallingBranch],
            completionText: '入口的灰塵散開了，林間重新有了風的方向。',
          ),
          CivilizationStageDefinition(
            id: 'forest_depths',
            name: '林間深處',
            objective: '來到了森林深處，繼續淨化這些被風暴污染的物件。',
            worldWidth: 2200,
            horizontalPadding: 340,
            objects: [],
            population: CivilizationStagePopulationDefinition(
              count: 30,
              objectIds: [
                'leaf_pile',
                'flower_bush',
                'muddy_stone',
                'twig_pile',
                'frost_shrub',
                'tree_stump',
                'small_pond',
              ],
              minX: 380,
              maxX: 1820,
              minScale: .82,
              maxScale: 1.18,
              minGroundOffsetY: -11,
              maxGroundOffsetY: 14,
              horizontalJitterRatio: .47,
            ),
            hazards: [EchoHazardType.windGust, EchoHazardType.coldMist],
            completionText: '水滴與鳥鳴回來了。這片林地開始記得自己的聲音。',
          ),
          CivilizationStageDefinition(
            id: 'ancient_courtyard',
            name: '古樹前庭',
            objective: '即將逼近核心，在密集淨化與走位之間做抉擇。',
            worldWidth: 2520,
            horizontalPadding: 360,
            objects: [],
            population: CivilizationStagePopulationDefinition(
              count: 36,
              objectIds: [
                'leaf_pile',
                'flower_bush',
                'muddy_stone',
                'twig_pile',
                'frost_shrub',
                'tree_stump',
                'fallen_log',
                'small_pond',
                'ancient_root',
              ],
              minX: 400,
              maxX: 2120,
              minScale: .84,
              maxScale: 1.22,
              minGroundOffsetY: -12,
              maxGroundOffsetY: 15,
              horizontalJitterRatio: .48,
            ),
            hazards: [
              EchoHazardType.leafWhirl,
              EchoHazardType.fallingBranch,
              EchoHazardType.coldMist,
            ],
            completionText: '前庭亮起溫柔微光，古樹的根脈正慢慢回應。',
          ),
          CivilizationStageDefinition(
            id: 'sleeping_ancient_tree',
            name: '沉睡古樹',
            objective: '依序喚醒森林核心物件。',
            worldWidth: 2160,
            horizontalPadding: 320,
            hazards: [
              EchoHazardType.rootRecoil,
              EchoHazardType.windGust,
              EchoHazardType.fallingBranch,
            ],
            completionText: '森林重新恢復呼吸。風穿過新葉。',
            finalStage: true,
            objects: [
              PurifiableObjectSpawn(
                spawnId: 'boss_root_a',
                objectId: 'ancient_root',
                x: 1050,
                groundOffsetY: -6,
                scale: 1.18,
              ),
              PurifiableObjectSpawn(
                spawnId: 'boss_root_b',
                objectId: 'ancient_root',
                x: 1360,
                groundOffsetY: 7,
                scale: 1.16,
              ),
              PurifiableObjectSpawn(
                spawnId: 'boss_core',
                objectId: 'ancient_core',
                x: 1700,
                scale: 1.58,
              ),
            ],
          ),
        ],
      );

  /// 所有可分配給站點的文明回響副本。
  ///
  /// 新增副本時只要加入此清單，站點分配與入口卡片就會自動納入。
  static const List<CivilizationDungeonDefinition> dungeons = [
    forestAfterStorm,
    FactoryCivilizationEchoCatalog.abandonedFactory,
  ];

  /// 依站點 ID 最後一個字元的 code unit 對副本數量取餘數。
  ///
  /// 同一站點永遠取得同一個副本；目前只有一個副本，因此所有站點
  /// 目前森林與工廠依站點穩定分配，同一站點不會每日改變。
  static CivilizationDungeonDefinition forStationId(String stationId) {
    if (dungeons.isEmpty) {
      throw StateError('文明回響副本清單不可為空。');
    }

    final normalized = stationId.trim();
    if (normalized.isEmpty) return dungeons.first;

    final index = normalized.codeUnits.last % dungeons.length;
    return dungeons[index];
  }
}
