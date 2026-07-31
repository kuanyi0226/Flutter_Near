/// 區域事件限制的唯一維護入口。
///
/// `0` 代表不限制。Functions 在每次 build/deploy 前會自動讀取此檔案並
/// 產生後端常數，因此不要直接修改 functions/src/generated 內的檔案。
abstract final class RegionalEventLimits {
  static const int bastetFindMiceSeconds = 40;
  static const int bastetRepairRiftsSeconds = 40;
  static const int bastetCalmSwarmSeconds = 30;
  static const bastetDailyCompletionLimit = 1;
  static const bastetOccurrencePercent = 30;
  static const bastetCompletionScore = 65;
  static const bastetCoinReward = 10;
  static const bastetDropPercent = 30;
  static const bastetContractCost = 20; //合成迎神契所需數量
  static const bastetContractExchangeLimit = 0;

  static const int thorRepairGridSeconds = 60;
  static const int thorChargeSpiritSeconds = 55;
  static const int thorDefeatGiantSeconds = 90;
  static const thorDailyCompletionLimit = 1;
  static const thorOccurrencePercent = 30;
  static const thorCompletionScore = 65;
  static const thorCoinReward = 10;
  static const thorDropPercent = 30;
  static const thorContractCost = 20; //合成迎神契所需數量
  static const thorContractExchangeLimit = 0;

  // 區域探索各過程倒數。探索只在教學關閉後開始計時。
  static const int explorationCargoBalanceSeconds = 55;
  static const int explorationAccessLatchesSeconds = 65;
  static const int explorationSignalArraySeconds = 50;
  static const int explorationSalvageSortSeconds = 55;
  static const int explorationVaultSyncSeconds = 45;
  static const int explorationCanopyResonanceSeconds = 65;
  static const int explorationTimberBalanceSeconds = 55;
  static const int explorationMyceliumLinksSeconds = 60;
  static const int explorationHeartResonanceSeconds = 65;

  // 文明回響：角色與專屬技能的正式資料來源已移至
  // civilization_echo_characters.dart。以下舊常數只保留相容性，
  // 新程式不得再引用，避免破壞既有 Functions 產生器或其他舊頁面。
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoMaxStability = 100;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoMoveSpeed = 270;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoOrdinaryPowerPerSecond = 38;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoOrdinaryRange = 180;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoSpecialPower = 34;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoSpecialRange = 280;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const int civilizationEchoSpecialCooldown = 9;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoRitualPower = 240;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoRitualRange = 560;
  @Deprecated('請改用 CivilizationEchoCharacterCatalog')
  static const double civilizationEchoRitualChargeRequired = 100;

  static const double civilizationEchoHazardDamage = 18;
  static const int civilizationEchoClaimHistoryLimit = 20;
}
