import 'package:near/materials/app_data.dart';

class AchievementList {
  // Global static configuration for tiered achievements
  static const Map<String, AchievementConfig> list = {
    'daily_check_in': AchievementConfig(
      id: 'daily_check_in',
      title: '時光軌跡',
      descriptionPrefix: '每日簽到天數達到 ',
      descriptionSuffix: ' 次',
      tiers: [
        AchievementTier(targetProgress: 30, rewardCoin: 25, rewardTitle: '初遇者'),
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 50,
          rewardTitle: '常駐旅人',
        ),
        AchievementTier(
          targetProgress: 365,
          rewardCoin: 100,
          rewardTitle: '緣分收藏家',
        ),
      ],
    ),
    'chat_count': AchievementConfig(
      id: 'chat_count',
      title: '滔滔不絕',
      descriptionPrefix: '在任意聊天室發言達到 ',
      descriptionSuffix: ' 次',
      tiers: [
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 25,
          rewardTitle: '話匣子',
        ),
        AchievementTier(
          targetProgress: 500,
          rewardCoin: 25,
          rewardTitle: '社交達人',
        ),
        AchievementTier(
          targetProgress: 1000,
          rewardCoin: 50,
          rewardTitle: '派對動物',
        ),
      ],
    ),
    'mascot_feed_count': AchievementConfig(
      id: 'mascot_feed_count',
      title: '微光共鳴',
      descriptionPrefix: '餵食光精靈 ',
      descriptionSuffix: ' 次',
      tiers: [
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 25,
          rewardTitle: '餵光人',
        ),
        AchievementTier(
          targetProgress: 500,
          rewardCoin: 30,
          rewardTitle: '精靈摯友',
        ),
        AchievementTier(
          targetProgress: 1000,
          rewardCoin: 80,
          rewardTitle: '星芒守護者',
        ),
      ],
    ),
    'pixel_count': AchievementConfig(
      id: 'pixel_count',
      title: '妙手丹青',
      descriptionPrefix: '在圖騰畫布上塗鴉達到 ',
      descriptionSuffix: ' 個像素',
      tiers: [
        AchievementTier(
          targetProgress: 500,
          rewardCoin: 100,
          rewardTitle: '色彩學徒',
        ),
        AchievementTier(
          targetProgress: 2000,
          rewardCoin: 200,
          rewardTitle: '色彩主宰',
        ),
        AchievementTier(
          targetProgress: 10000,
          rewardCoin: 500,
          rewardTitle: '神筆馬良',
        ),
      ],
    ),
    'mirage_count': AchievementConfig(
      id: 'mirage_count',
      title: '幻象星海',
      descriptionPrefix: '在世上的角落留下 ',
      descriptionSuffix: ' 則幻象字條',
      tiers: [
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 25,
          rewardTitle: '秘密傾訴者',
        ),
        AchievementTier(
          targetProgress: 500,
          rewardCoin: 50,
          rewardTitle: '幻象創造神',
        ),
      ],
    ),
    'house_count': AchievementConfig(
      id: 'house_count',
      title: '萬家燈火',
      descriptionPrefix: '購買 ',
      descriptionSuffix: ' 間${AppData.house_name}',
      tiers: [
        AchievementTier(targetProgress: 5, rewardCoin: 50, rewardTitle: '地產大亨'),
        AchievementTier(
          targetProgress: 50,
          rewardCoin: 100,
          rewardTitle: '比屋連甍',
        ),
      ],
    ),
    'coffee_leave_count': AchievementConfig(
      id: 'coffee_leave_count',
      title: '苦澀與溫柔',
      descriptionPrefix: '在咖啡廳拉花並留下 ',
      descriptionSuffix: ' 杯咖啡',
      tiers: [
        AchievementTier(
          targetProgress: 15,
          rewardCoin: 25,
          rewardTitle: '第一口暖意',
        ),
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 50,
          rewardTitle: '咖啡信使',
        ),
        AchievementTier(
          targetProgress: 1000,
          rewardCoin: 100,
          rewardTitle: '相遇調飲師',
        ),
      ],
    ),
    'gather_lumen_sand_count': AchievementConfig(
      id: 'gather_lumen_sand_count',
      title: '光塵探勘',
      descriptionPrefix: '在採集場採集到 ',
      descriptionSuffix: ' 個微光源砂',
      tiers: [
        AchievementTier(
          targetProgress: 200,
          rewardCoin: 25,
          rewardTitle: '採光新兵',
        ),
        AchievementTier(
          targetProgress: 3000,
          rewardCoin: 100,
          rewardTitle: '採光專家',
        ),
        AchievementTier(
          targetProgress: 8000,
          rewardCoin: 200,
          rewardTitle: '採光大師',
        ),
      ],
    ),
    'process_lumen_sand_count': AchievementConfig(
      id: 'process_lumen_sand_count',
      title: '微光煉成',
      descriptionPrefix: '成功使用共鳴爐製作 ',
      descriptionSuffix: ' 個微光源砂的加工品',
      tiers: [
        AchievementTier(
          targetProgress: 50,
          rewardCoin: 25,
          rewardTitle: '微光加工學徒',
        ),
        AchievementTier(
          targetProgress: 1500,
          rewardCoin: 100,
          rewardTitle: '微光加工專家',
        ),
        AchievementTier(
          targetProgress: 4000,
          rewardCoin: 200,
          rewardTitle: '微光加工大師',
        ),
      ],
    ),
    'market_earned_coin_count': AchievementConfig(
      id: 'market_earned_coin_count',
      title: '蒼穹商道',
      descriptionPrefix: '透過交易所累計賺取 ',
      descriptionSuffix: ' 枚站緣幣',
      tiers: [
        AchievementTier(
          targetProgress: 1000,
          rewardCoin: 25,
          rewardTitle: '初入商道',
        ),
        AchievementTier(
          targetProgress: 5000,
          rewardCoin: 50,
          rewardTitle: '蒼穹行商',
        ),
        AchievementTier(
          targetProgress: 10000,
          rewardCoin: 100,
          rewardTitle: '萬國商旅',
        ),
      ],
    ),
    'vinyl_craft_count': AchievementConfig(
      id: 'vinyl_craft_count',
      title: '刻下餘音',
      descriptionPrefix: '成功製作 ',
      descriptionSuffix: ' 張黑膠唱片',
      tiers: [
        AchievementTier(targetProgress: 1, rewardCoin: 20, rewardTitle: '初次壓製'),
        AchievementTier(
          targetProgress: 10,
          rewardCoin: 50,
          rewardTitle: '留聲工匠',
        ),
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 100,
          rewardTitle: '舊世聲紋刻錄師',
        ),
      ],
    ),
    'regional_event_complete_count': AchievementConfig(
      id: 'regional_event_complete_count',
      title: '異常平息者',
      descriptionPrefix: '完成並結算 ',
      descriptionSuffix: ' 次區域異常事件',
      tiers: [
        AchievementTier(
          targetProgress: 10,
          rewardCoin: 25,
          rewardTitle: '訊號回應者',
        ),
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 50,
          rewardTitle: '區域守望者',
        ),
        AchievementTier(
          targetProgress: 50,
          rewardCoin: 1000,
          rewardTitle: '守望大將軍',
        ),
      ],
    ),
    'civilization_echo_complete_count': AchievementConfig(
      id: 'civilization_echo_complete_count',
      title: '文明回響',
      descriptionPrefix: '完成並結算 ',
      descriptionSuffix: ' 次文明回響事件',
      tiers: [
        AchievementTier(targetProgress: 5, rewardCoin: 25, rewardTitle: '初聞回響'),
        AchievementTier(
          targetProgress: 50,
          rewardCoin: 50,
          rewardTitle: '遺跡聆聽者',
        ),
        AchievementTier(
          targetProgress: 500,
          rewardCoin: 100,
          rewardTitle: '文明重建者',
        ),
      ],
    ),
    'travel_diary_count': AchievementConfig(
      id: 'travel_diary_count',
      title: '旅途拾光',
      descriptionPrefix: '在站點寫下 ',
      descriptionSuffix: ' 篇旅行日記',
      tiers: [
        AchievementTier(
          targetProgress: 10,
          rewardCoin: 20,
          rewardTitle: '旅途記錄者',
        ),
        AchievementTier(
          targetProgress: 200,
          rewardCoin: 50,
          rewardTitle: '你好！今天',
        ),
        AchievementTier(
          targetProgress: 1000,
          rewardCoin: 100,
          rewardTitle: '浮世塵遊',
        ),
      ],
    ),

    'station_wiki_count': AchievementConfig(
      id: 'station_wiki_count',
      title: '文明編年',
      descriptionPrefix: '建立 ',
      descriptionSuffix: ' 則站點 Wiki',
      tiers: [
        AchievementTier(targetProgress: 5, rewardCoin: 20, rewardTitle: '初識此地'),
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 50,
          rewardTitle: '站點考據者',
        ),
        AchievementTier(
          targetProgress: 100,
          rewardCoin: 1000,
          rewardTitle: '文明編纂者',
        ),
      ],
    ),
  };
}

// Represents a specific phase/tier of an achievement
class AchievementTier {
  final int targetProgress;
  final int rewardCoin;
  final String rewardTitle;

  const AchievementTier({
    required this.targetProgress,
    required this.rewardCoin,
    required this.rewardTitle,
  });
}

class AchievementConfig {
  final String id;
  final String title;
  final String descriptionPrefix;
  final String descriptionSuffix;
  final List<AchievementTier> tiers; // Array of progressive goals

  const AchievementConfig({
    required this.id,
    required this.title,
    required this.descriptionPrefix,
    required this.descriptionSuffix,
    required this.tiers,
  });
}
