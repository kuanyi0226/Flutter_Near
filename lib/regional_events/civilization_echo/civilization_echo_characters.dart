import 'civilization_echo_models.dart';

/// 文明回響角色、動作、技能、特效與音效的唯一資料來源。
///
/// 新增角色時只需新增一份 [CivilizationCharacterDefinition]，Controller、
/// Painter 與 UI 會依 targeting、delivery 與 visualId 使用共用流程。
abstract final class CivilizationEchoCharacterCatalog {
  static const String _sakuraRoot =
      'assets/img/civilization_echo/character/sakura';
  static const String _dawnPriestRoot =
      'assets/img/civilization_echo/character/dawn_priest';

  static const Map<String, String> _temporarySakuraAudio = {
    'purify_single': 'bgm/civilization_echo/sakura_normal_1.mp3',
    'purify_special': 'bgm/civilization_echo/sakura_skill_1.mp3',
    'grand_ritual': 'bgm/civilization_echo/sakura_ritual_1.mp3',
  };
  static const Map<String, String> _temporaryPriestAudio = {
    'purify_single': 'bgm/civilization_echo/priest_normal_1.mp3',
    'purify_special': 'bgm/civilization_echo/priest_skill_1.mp3',
    'grand_ritual': 'bgm/civilization_echo/priest_ritual_1.mp3',
  };

  static const CivilizationCharacterDefinition
  sakuraMiko = CivilizationCharacterDefinition(
    id: 'sakura_miko',
    visualId: 'sakura',
    restorationVisualId: 'sakura_petals',
    name: '神櫻巫女',
    subtitle: '柔和範圍淨化',
    description:
        '光精靈將古老文明的祓禊記憶寄託在她身上。她不驅逐生命，'
        '用櫻花，讓被風暴覆蓋的地方重新呼吸。',
    actions: {
      CivilizationCharacterAction.idle: CivilizationCharacterActionDefinition(
        assetPath: '$_sakuraRoot/idle.webp',
        columns: 1,
        rows: 1,
        frameSequence: [0],
        frameDuration: Duration(milliseconds: 650),
        anchorXByFrame: [.548],
        anchorYByFrame: [.892],
        sourceFacesRightByFrame: [true],
      ),
      CivilizationCharacterAction.walk: CivilizationCharacterActionDefinition(
        assetPath: '$_sakuraRoot/walk.webp',
        columns: 4,
        rows: 1,
        frameSequence: [0, 1, 0, 2],
        frameDuration: Duration(milliseconds: 115),
        anchorXByFrame: [.548, .438, .479, .447],
        anchorYByFrame: [.892, 1, 1, .889],
        sourceFacesRightByFrame: [true, true, true, false],
      ),
      CivilizationCharacterAction.ordinary:
          CivilizationCharacterActionDefinition(
            assetPath: '$_sakuraRoot/ordinary.webp',
            columns: 1,
            rows: 1,
            frameSequence: [0],
            frameDuration: Duration(milliseconds: 180),
            anchorXByFrame: [.480],
            anchorYByFrame: [.880],
            sourceFacesRightByFrame: [true],
          ),
      CivilizationCharacterAction.special:
          CivilizationCharacterActionDefinition(
            assetPath: '$_sakuraRoot/special.webp',
            columns: 1,
            rows: 1,
            frameSequence: [0],
            frameDuration: Duration(milliseconds: 180),
            anchorXByFrame: [.438],
            anchorYByFrame: [.895],
            sourceFacesRightByFrame: [false],
          ),
      CivilizationCharacterAction.ritual: CivilizationCharacterActionDefinition(
        assetPath: '$_sakuraRoot/ritual.webp',
        columns: 1,
        rows: 1,
        frameSequence: [0],
        frameDuration: Duration(milliseconds: 180),
        anchorXByFrame: [.516],
        anchorYByFrame: [.892],
        sourceFacesRightByFrame: [true],
        neutralFacingFrames: {0},
      ),
      CivilizationCharacterAction.hit: CivilizationCharacterActionDefinition(
        assetPath: '$_sakuraRoot/hit.webp',
        columns: 1,
        rows: 1,
        frameSequence: [0],
        frameDuration: Duration(milliseconds: 180),
        anchorXByFrame: [.438],
        anchorYByFrame: [.877],
        sourceFacesRightByFrame: [true],
      ),
    },
    skillVisuals: {
      'sakura_single_vfx': CivilizationSkillVisualDefinition(
        visualId: 'sakura_single_vfx',
        assetPath: '$_sakuraRoot/ordinary_vfx.webp',
        columns: 4,
        rows: 1,
        frameDuration: Duration(milliseconds: 105),
      ),
      'sakura_circle_vfx': CivilizationSkillVisualDefinition(
        visualId: 'sakura_circle_vfx',
        assetPath: '$_sakuraRoot/special_vfx.webp',
        columns: 4,
        rows: 1,
        frameDuration: Duration(milliseconds: 105),
      ),
      'sakura_grand_ritual_vfx': CivilizationSkillVisualDefinition(
        visualId: 'sakura_grand_ritual_vfx',
        assetPath: '$_sakuraRoot/ritual_vfx.webp',
        columns: 4,
        rows: 1,
        frameDuration: Duration(milliseconds: 120),
      ),
    },
    audioAssets: _temporarySakuraAudio,
    moveSpeed: 200,
    maxStability: 200,
    renderWidthFactor: .292,
    minRenderWidth: 106,
    maxRenderWidth: 142,
    skills: [
      CivilizationSkillDefinition(
        id: 'sakura_single_purification',
        name: '櫻祓',
        description: '按住後持續淨化最近的單一物件。',
        type: CivilizationSkillType.ordinary,
        delivery: CivilizationSkillDelivery.continuous,
        targeting: CivilizationSkillTargeting.singleTarget,
        cleansePower: 10,
        range: 110,
        cooldown: Duration.zero,
        castDuration: Duration.zero,
        maxTargets: 1,
        visualId: 'sakura_single_vfx',
        audioId: 'purify_single',
      ),
      CivilizationSkillDefinition(
        id: 'sakura_circle_purification',
        name: '花舞',
        description: '以自身為中心綻放小範圍櫻花淨化。',
        type: CivilizationSkillType.special,
        delivery: CivilizationSkillDelivery.instant,
        targeting: CivilizationSkillTargeting.radialArea,
        cleansePower: 50,
        range: 130,
        cooldown: Duration(seconds: 9),
        castDuration: Duration(milliseconds: 1150),
        movementLockDuration: Duration(milliseconds: 340),
        visualId: 'sakura_circle_vfx',
        audioId: 'purify_special',
      ),
      CivilizationSkillDefinition(
        id: 'sakura_civilization_ritual',
        name: '萬櫻歸息',
        description: '消耗完整共鳴，於大範圍內展開四波櫻花儀式。',
        type: CivilizationSkillType.grandRitual,
        delivery: CivilizationSkillDelivery.multiWave,
        targeting: CivilizationSkillTargeting.radialArea,
        cleansePower: 150,
        range: 300,
        cooldown: Duration.zero,
        castDuration: Duration(milliseconds: 3350),
        pulseCount: 4,
        firstPulseDelay: Duration(milliseconds: 350),
        pulseInterval: Duration(milliseconds: 700),
        chargeCost: 100,
        visualId: 'sakura_grand_ritual_vfx',
        audioId: 'grand_ritual',
      ),
    ],
  );

  static const CivilizationCharacterDefinition
  dawnPriest = CivilizationCharacterDefinition(
    id: 'dawn_priest',
    visualId: 'dawn_priest',
    restorationVisualId: 'dawn_sand',
    name: '曙光祭司',
    subtitle: '單體審判',
    description:
        '承接沙海古文明的晨曦記憶，以日輪祭杖引導光流、真知與莊嚴聖裁。'
        '他的力量不是火焰，而是讓穢塵在陽光中重新顯露原貌。',
    actions: {
      CivilizationCharacterAction.idle: CivilizationCharacterActionDefinition(
        assetPath: '$_dawnPriestRoot/idle.webp',
        columns: 1,
        rows: 1,
        frameSequence: [0],
        frameDuration: Duration(milliseconds: 650),
        anchorXByFrame: [.5],
        anchorYByFrame: [.985],
        sourceFacesRightByFrame: [true],
      ),
      CivilizationCharacterAction.walk: CivilizationCharacterActionDefinition(
        assetPath: '$_dawnPriestRoot/walk.webp',
        columns: 2,
        rows: 1,
        frameSequence: [0, 1],
        frameDuration: Duration(milliseconds: 120),
        anchorXByFrame: [.5, .5],
        anchorYByFrame: [.985, .985],
        sourceFacesRightByFrame: [true, true],
      ),
      CivilizationCharacterAction.ordinary:
          CivilizationCharacterActionDefinition(
            assetPath: '$_dawnPriestRoot/ordinary.webp',
            columns: 1,
            rows: 1,
            frameSequence: [0],
            frameDuration: Duration(milliseconds: 180),
            anchorXByFrame: [.5],
            anchorYByFrame: [.985],
            sourceFacesRightByFrame: [true],
          ),
      CivilizationCharacterAction.special:
          CivilizationCharacterActionDefinition(
            assetPath: '$_dawnPriestRoot/special.webp',
            columns: 1,
            rows: 1,
            frameSequence: [0],
            frameDuration: Duration(milliseconds: 180),
            anchorXByFrame: [.5],
            anchorYByFrame: [.985],
            sourceFacesRightByFrame: [true],
          ),
      CivilizationCharacterAction.ritual: CivilizationCharacterActionDefinition(
        assetPath: '$_dawnPriestRoot/ritual.webp',
        columns: 1,
        rows: 1,
        frameSequence: [0],
        frameDuration: Duration(milliseconds: 180),
        anchorXByFrame: [.5],
        anchorYByFrame: [.985],
        sourceFacesRightByFrame: [true],
      ),
      CivilizationCharacterAction.hit: CivilizationCharacterActionDefinition(
        assetPath: '$_dawnPriestRoot/hit.webp',
        columns: 1,
        rows: 1,
        frameSequence: [0],
        frameDuration: Duration(milliseconds: 180),
        anchorXByFrame: [.5],
        anchorYByFrame: [.985],
        sourceFacesRightByFrame: [true],
      ),
    },
    skillVisuals: {
      'dawn_solar_stream_vfx': CivilizationSkillVisualDefinition(
        visualId: 'dawn_solar_stream_vfx',
        assetPath: '$_dawnPriestRoot/ordinary_vfx.webp',
        columns: 8,
        rows: 1,
        frameDuration: Duration(milliseconds: 100),
      ),
      'dawn_eye_of_truth_vfx': CivilizationSkillVisualDefinition(
        visualId: 'dawn_eye_of_truth_vfx',
        assetPath: '$_dawnPriestRoot/special_vfx.webp',
        columns: 8,
        rows: 1,
        frameDuration: Duration(milliseconds: 125),
      ),
      'dawn_ra_judgment_vfx': CivilizationSkillVisualDefinition(
        visualId: 'dawn_ra_judgment_vfx',
        assetPath: '$_dawnPriestRoot/ritual_vfx.webp',
        columns: 8,
        rows: 1,
        // 八格在約 0.56 秒內連續播放，避免每格停留過久而像投影片。
        frameDuration: Duration(milliseconds: 70),
      ),
    },
    // 曙光祭司正式音效尚未提供；路徑仍由角色資料持有，之後替換
    // 此處即可，不需修改 Controller 或 Audio。
    audioAssets: _temporaryPriestAudio,
    moveSpeed: 180,
    maxStability: 230,
    // 新素材的人體可見高度約占 cell 的 82%；此組投影值是依神櫻巫女
    // 的實機可見高度反算，不以圖片畫布大小直接等比例。
    renderWidthFactor: .274,
    minRenderWidth: 100,
    maxRenderWidth: 134,
    skills: [
      CivilizationSkillDefinition(
        id: 'dawn_solar_stream',
        name: '日輪聖流',
        description: '點擊一次送出一道日輪光波。',
        type: CivilizationSkillType.ordinary,
        delivery: CivilizationSkillDelivery.travelingWave,
        targeting: CivilizationSkillTargeting.directionalArea,
        cleansePower: 5,
        range: 125,
        cooldown: Duration.zero,
        castDuration: Duration(milliseconds: 200),
        travelDuration: Duration(milliseconds: 500),
        visualId: 'dawn_solar_stream_vfx',
        audioId: 'purify_single',
      ),
      CivilizationSkillDefinition(
        id: 'dawn_eye_of_truth',
        name: '真知之眼',
        description: '鎖定最近目標，以數次脈衝完成單體淨化。',
        type: CivilizationSkillType.special,
        delivery: CivilizationSkillDelivery.multiPulse,
        targeting: CivilizationSkillTargeting.singleTarget,
        cleansePower: 100,
        range: 180,
        cooldown: Duration(seconds: 3),
        castDuration: Duration(milliseconds: 1350),
        pulseCount: 8,
        firstPulseDelay: Duration(milliseconds: 125),
        pulseInterval: Duration(milliseconds: 125),
        movementLockDuration: Duration(milliseconds: 1100),
        maxTargets: 1,
        visualId: 'dawn_eye_of_truth_vfx',
        audioId: 'purify_special',
      ),
      CivilizationSkillDefinition(
        id: 'dawn_ra_judgment',
        name: '拉的熾日聖裁',
        description: '鎖定最近目標，蓄力後降下莊嚴的日輪聖裁。',
        type: CivilizationSkillType.grandRitual,
        delivery: CivilizationSkillDelivery.chargedSingleTarget,
        targeting: CivilizationSkillTargeting.singleTarget,
        cleansePower: 300,
        range: 180,
        cooldown: Duration.zero,
        // 0.52 秒命中；角色與 WebP 約在 0.76 秒完成。
        // 四道 Flutter 光束與四個日輪在 0.88 秒後開始以 0.5 秒淡出，
        // 1.38 秒時透明度歸零；再保留 0.08 秒安全尾端，避免 Controller
        // 在 Painter 完成淡出前把 effect 直接切成 none。
        castDuration: Duration(milliseconds: 1260),
        pulseCount: 1,
        firstPulseDelay: Duration(milliseconds: 520),
        chargeCost: 70,
        maxTargets: 1,
        refundChargeIfTargetLost: true,
        visualId: 'dawn_ra_judgment_vfx',
        audioId: 'grand_ritual',
      ),
    ],
  );

  static const Map<String, CivilizationCharacterDefinition> all = {
    'sakura_miko': sakuraMiko,
    'dawn_priest': dawnPriest,
  };

  static const Set<String> ids = {'sakura_miko', 'dawn_priest'};

  static CivilizationCharacterDefinition byId(String id) =>
      all[id] ?? (throw StateError('找不到文明回響角色：$id'));

  static CivilizationCharacterDefinition? tryById(String? id) =>
      id == null ? null : all[id];
}
