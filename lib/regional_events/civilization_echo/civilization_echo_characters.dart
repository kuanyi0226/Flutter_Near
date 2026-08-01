import 'civilization_echo_models.dart';

/// 文明回響角色與專屬技能的唯一資料來源。
///
/// 新增角色時，請在這個檔案新增完整的角色定義與三種專屬技能；
/// Controller、Painter 與 UI 不得再散落寫死角色技能數值。
abstract final class CivilizationEchoCharacterCatalog {
  static const CivilizationCharacterDefinition sakuraMiko =
      CivilizationCharacterDefinition(
        id: 'sakura_miko',
        name: '神櫻巫女',
        subtitle: '文明淨化載體',
        description:
            '光精靈將古老文明的祓禊記憶寄託在她身上。她不驅逐生命，'
            '只用櫻花與鈴音，讓被風暴覆蓋的地方重新呼吸。',
        spriteAtlasAsset:
            'assets/img/civilization_echo/character/sakura/idle.webp',
        effectAtlasAsset:
            'assets/img/civilization_echo/character/sakura/ordinary_vfx.webp',
        animation: CivilizationCharacterAnimationDefinition(
          columns: 4,
          rows: 2,
          idleFrame: 0,
          walkFrames: [0, 1, 0, 2],
          ordinaryFrame: 4,
          specialFrame: 5,
          ritualFrame: 6,
          hitFrame: 7,
          anchorXByFrame: [.548, .438, .479, .447, .480, .438, .516, .438],
          anchorYByFrame: [.892, 1, 1, .889, .880, .895, .892, .877],
          sourceFacesRightByFrame: [
            true, // frame 0
            true, // frame 1
            true, // frame 2
            false, // frame 3
            true, // frame 4：櫻祓
            false, // frame 5：花巡，原始圖片面向左
            true, // frame 6：萬櫻歸息
            true, // frame 7：受擊
          ],
          neutralFacingFrames: {6},
        ),
        moveSpeed: 200,
        maxStability: 200,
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
            locksMovement: true,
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
            visualId: 'sakura_circle_vfx',
            audioId: 'purify_special',
            locksMovement: true,
          ),
          CivilizationSkillDefinition(
            id: 'sakura_civilization_ritual',
            name: '萬櫻歸息',
            description: '消耗完整共鳴，於大範圍內展開四波櫻花儀式。',
            type: CivilizationSkillType.grandRitual,
            delivery: CivilizationSkillDelivery.multiWave,
            targeting: CivilizationSkillTargeting.radialArea,
            cleansePower: 200,
            range: 300,
            cooldown: Duration.zero,
            castDuration: Duration(milliseconds: 3350),
            pulseCount: 4,
            firstPulseDelay: Duration(milliseconds: 350),
            pulseInterval: Duration(milliseconds: 700),
            chargeCost: 100,
            visualId: 'sakura_grand_ritual_vfx',
            audioId: 'grand_ritual',
            locksMovement: true,
          ),
        ],
      );

  static const Map<String, CivilizationCharacterDefinition> all = {
    'sakura_miko': sakuraMiko,
  };

  static CivilizationCharacterDefinition byId(String id) =>
      all[id] ?? (throw StateError('找不到文明回響角色：$id'));
}
