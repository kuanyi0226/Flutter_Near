/// 區域事件限制的唯一維護入口。
///
/// `0` 代表不限制。Functions 在每次 build/deploy 前會自動讀取此檔案並
/// 產生後端常數，因此不要直接修改 functions/src/generated 內的檔案。
abstract final class RegionalEventLimits {
  static const int bastetFindMiceSeconds = 20;
  static const int bastetRepairRiftsSeconds = 60;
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
}
