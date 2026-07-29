import '../materials/inventory_dictionary.dart';
import '../materials/regional_event_limits.dart';

enum RegionalEventStatus { upcoming, active, purified, expired }

enum RegionalEventParticipationMode { dailyOnce, unlimited }

enum RegionalEventAvailabilityMode { recurring, scheduled }

RegionalEventStatus regionalEventStatusFromName(String? value) {
  return RegionalEventStatus.values.firstWhere(
    (status) => status.name == value,
    orElse: () => RegionalEventStatus.expired,
  );
}

class RegionalEventDefinition {
  final String templateId;
  final String eventType;
  final String guardianId;
  final String title;
  final String subtitle;
  final String description;
  final String storyTitle;
  final List<RegionalEventStorySection> story;
  final String gameType;
  final int difficulty;
  final int participationLimit;
  final RegionalEventParticipationMode participationMode;
  final RegionalEventAvailabilityMode availabilityMode;
  final int occurrencePercent;
  final int completionScore;
  final String backgroundAsset;
  final List<RegionalEventStageDefinition> stages;
  final String finaleTitle;
  final String finaleMessage;
  final String successTitle;
  final String successQuote;
  final String failureTitle;
  final String failureMessage;

  const RegionalEventDefinition({
    required this.templateId,
    required this.eventType,
    required this.guardianId,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.storyTitle,
    required this.story,
    required this.gameType,
    required this.difficulty,
    required this.participationLimit,
    required this.participationMode,
    required this.availabilityMode,
    required this.occurrencePercent,
    required this.completionScore,
    required this.backgroundAsset,
    required this.stages,
    required this.finaleTitle,
    required this.finaleMessage,
    required this.successTitle,
    required this.successQuote,
    required this.failureTitle,
    required this.failureMessage,
  });

  List<String> get storyParagraphs =>
      story.map((section) => section.body).toList(growable: false);
}

class RegionalEventStageDefinition {
  final String id;
  final String title;
  final String instruction;
  final String goal;
  final String controls;
  final String scoreGuide;
  final String openingLine;
  final String briefingLine;
  final String completionNarration;
  final int durationSeconds;

  const RegionalEventStageDefinition({
    required this.id,
    required this.title,
    required this.instruction,
    required this.goal,
    required this.controls,
    required this.scoreGuide,
    required this.openingLine,
    required this.briefingLine,
    required this.completionNarration,
    required this.durationSeconds,
  });
}

class RegionalEventStorySection {
  final String title;
  final String body;

  const RegionalEventStorySection({required this.title, required this.body});
}

class RegionalEventDropDefinition {
  final String itemId;
  final String itemType;
  final int amount;
  final double probability;

  const RegionalEventDropDefinition({
    required this.itemId,
    required this.itemType,
    required this.amount,
    required this.probability,
  });

  InventoryItemDef get item => InventoryDictionary.get(itemId);
  String get name => item.nameZh;
  String get asset => item.imagePath;
}

class RegionalEventRewardDefinition {
  final int coinAmount;
  final List<RegionalEventDropDefinition> dropTable;

  const RegionalEventRewardDefinition({
    required this.coinAmount,
    required this.dropTable,
  });

  RegionalEventDropDefinition get primaryDrop => dropTable.first;
}

class RegionalEventShopItemDefinition {
  final String shopItemId;
  final String itemType;
  final String description;
  final String costItemId;
  final int costAmount;
  final String rewardItemId;
  final int rewardAmount;
  final bool unique;

  const RegionalEventShopItemDefinition({
    required this.shopItemId,
    required this.itemType,
    required this.description,
    required this.costItemId,
    required this.costAmount,
    required this.rewardItemId,
    required this.rewardAmount,
    required this.unique,
  });

  InventoryItemDef get costItem => InventoryDictionary.get(costItemId);
  InventoryItemDef get rewardItem => InventoryDictionary.get(rewardItemId);
  String get costName => costItem.nameZh;
  String get rewardName => rewardItem.nameZh;
  String get rewardAsset => rewardItem.imagePath;
}

class RegionalEventDailyEventState {
  final String eventId;
  final String templateId;
  final String status;
  final int attemptCount;
  final int completionCount;
  final int lastScore;

  const RegionalEventDailyEventState({
    required this.eventId,
    required this.templateId,
    required this.status,
    required this.attemptCount,
    required this.completionCount,
    required this.lastScore,
  });

  bool get completed => status == 'completed';

  factory RegionalEventDailyEventState.fromMap(
    String eventId,
    Map<String, dynamic> map,
  ) {
    return RegionalEventDailyEventState(
      eventId: eventId,
      templateId: map['templateId'] as String? ?? '',
      status: map['status'] as String? ?? 'unknown',
      attemptCount: (map['attemptCount'] as num?)?.toInt() ?? 0,
      completionCount: (map['completionCount'] as num?)?.toInt() ?? 0,
      lastScore: (map['lastScore'] as num?)?.toInt() ?? 0,
    );
  }
}

class RegionalEventInstance {
  final String eventId;
  final String stationId;
  final String dateKey;
  final String templateId;
  final RegionalEventStatus status;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const RegionalEventInstance({
    required this.eventId,
    required this.stationId,
    required this.dateKey,
    required this.templateId,
    required this.status,
    required this.startsAt,
    required this.endsAt,
    this.createdAt,
    this.updatedAt,
  });

  factory RegionalEventInstance.fromMap(Map<String, dynamic> map) {
    final startsAtMs = (map['startsAtMs'] as num?)?.toInt() ?? 0;
    final endsAtMs = (map['endsAtMs'] as num?)?.toInt() ?? 0;
    return RegionalEventInstance(
      eventId: map['eventId'] as String? ?? '',
      stationId: map['stationId'] as String? ?? '',
      dateKey: map['dateKey'] as String? ?? '',
      templateId: map['templateId'] as String? ?? '',
      status: regionalEventStatusFromName(map['status'] as String?),
      startsAt: DateTime.fromMillisecondsSinceEpoch(startsAtMs),
      endsAt: DateTime.fromMillisecondsSinceEpoch(endsAtMs),
      createdAt: _optionalDateTime(map['createdAtMs']),
      updatedAt: _optionalDateTime(map['updatedAtMs']),
    );
  }

  static DateTime? _optionalDateTime(Object? value) {
    final milliseconds = (value as num?)?.toInt();
    return milliseconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }
}

class RegionalEventDailyParticipation {
  final String dateKey;
  final String eventId;
  final bool completed;
  final DateTime? completedAt;
  final RegionalEventRewardDefinition rewards;

  const RegionalEventDailyParticipation({
    required this.dateKey,
    required this.eventId,
    required this.completed,
    required this.completedAt,
    required this.rewards,
  });
}

class RegionalEventOverview {
  final String dateKey;
  final RegionalEventInstance? event;
  final List<RegionalEventInstance> events;
  final bool dailyCompleted;
  final String? completedEventId;
  final bool hasParticipatedToday;
  final Map<String, RegionalEventDailyEventState> eventStates;
  final Map<String, int> inventoryCounts;
  final int brokenSistrumCount;
  final bool ownsBastetContract;
  final int explorationCompletedCount;

  const RegionalEventOverview({
    required this.dateKey,
    required this.event,
    this.events = const [],
    required this.dailyCompleted,
    required this.completedEventId,
    required this.hasParticipatedToday,
    required this.eventStates,
    this.inventoryCounts = const {},
    required this.brokenSistrumCount,
    required this.ownsBastetContract,
    this.explorationCompletedCount = 0,
  });

  factory RegionalEventOverview.fromMap(Map<String, dynamic> map) {
    final rawEvent = map['event'];
    final rawEvents = map['events'];
    final events = <RegionalEventInstance>[];
    if (rawEvents is List) {
      for (final value in rawEvents) {
        if (value is Map) {
          events.add(
            RegionalEventInstance.fromMap(Map<String, dynamic>.from(value)),
          );
        }
      }
    }
    final legacyEvent = rawEvent is Map
        ? RegionalEventInstance.fromMap(Map<String, dynamic>.from(rawEvent))
        : null;
    if (events.isEmpty && legacyEvent != null) events.add(legacyEvent);
    final rawStates = map['eventStates'];
    final eventStates = <String, RegionalEventDailyEventState>{};
    final inventoryCounts = <String, int>{};
    if (rawStates is Map) {
      for (final entry in rawStates.entries) {
        if (entry.key is String && entry.value is Map) {
          eventStates[entry.key
              as String] = RegionalEventDailyEventState.fromMap(
            entry.key as String,
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    final rawInventoryCounts = map['inventoryCounts'];
    if (rawInventoryCounts is Map) {
      for (final entry in rawInventoryCounts.entries) {
        final count = entry.value;
        if (entry.key is String && count is num) {
          inventoryCounts[entry.key as String] = count.toInt().clamp(
            0,
            1 << 31,
          );
        }
      }
    }
    return RegionalEventOverview(
      dateKey: map['dateKey'] as String? ?? '',
      event: legacyEvent ?? (events.isEmpty ? null : events.first),
      events: List.unmodifiable(events),
      dailyCompleted: map['dailyCompleted'] == true,
      completedEventId: map['completedEventId'] as String?,
      hasParticipatedToday: map['hasParticipatedToday'] == true,
      eventStates: Map.unmodifiable(eventStates),
      inventoryCounts: Map.unmodifiable(inventoryCounts),
      brokenSistrumCount: (map['brokenSistrumCount'] as num?)?.toInt() ?? 0,
      ownsBastetContract: map['ownsBastetContract'] == true,
      explorationCompletedCount:
          (map['explorationCompletedCount'] as num?)?.toInt().clamp(0, 3) ?? 0,
    );
  }

  RegionalEventOverview copyWith({
    bool? dailyCompleted,
    String? completedEventId,
    bool? hasParticipatedToday,
    Map<String, RegionalEventDailyEventState>? eventStates,
    Map<String, int>? inventoryCounts,
    int? brokenSistrumCount,
    bool? ownsBastetContract,
    int? explorationCompletedCount,
  }) {
    return RegionalEventOverview(
      dateKey: dateKey,
      event: event,
      events: events,
      dailyCompleted: dailyCompleted ?? this.dailyCompleted,
      completedEventId: completedEventId ?? this.completedEventId,
      hasParticipatedToday: hasParticipatedToday ?? this.hasParticipatedToday,
      eventStates: eventStates ?? this.eventStates,
      inventoryCounts: inventoryCounts ?? this.inventoryCounts,
      brokenSistrumCount: brokenSistrumCount ?? this.brokenSistrumCount,
      ownsBastetContract: ownsBastetContract ?? this.ownsBastetContract,
      explorationCompletedCount:
          explorationCompletedCount ?? this.explorationCompletedCount,
    );
  }

  List<RegionalEventInstance> get availableEvents => events.isNotEmpty
      ? events
      : event == null
      ? const []
      : [event!];

  bool isEventCompleted(RegionalEventInstance target) {
    final state = eventStates[target.eventId];
    if (state != null) return state.completed;
    return dailyCompleted && completedEventId == target.eventId;
  }

  bool isParticipationLocked(RegionalEventDefinition definition) {
    return definition.participationMode ==
            RegionalEventParticipationMode.dailyOnce &&
        dailyCompleted;
  }

  int get explorationRemainingCount =>
      (3 - explorationCompletedCount).clamp(0, 3);

  int inventoryCount(String itemId) {
    final count = inventoryCounts[itemId];
    if (count != null) return count;
    if (itemId == '[material]broken_sistrum') return brokenSistrumCount;
    if (itemId == '[item]guardian_summon_bastet') {
      return ownsBastetContract ? 1 : 0;
    }
    return 0;
  }
}

class RegionalEventCompletionResult {
  final int remainingCoins;
  final int awardedCoins;
  final bool receivedDrop;
  final Map<String, int> inventoryCounts;
  final int brokenSistrumCount;
  final bool alreadyCompleted;

  const RegionalEventCompletionResult({
    required this.remainingCoins,
    required this.awardedCoins,
    required this.receivedDrop,
    this.inventoryCounts = const {},
    required this.brokenSistrumCount,
    required this.alreadyCompleted,
  });

  factory RegionalEventCompletionResult.fromMap(Map<String, dynamic> map) {
    final inventoryCounts = <String, int>{};
    final rawInventoryCounts = map['inventoryCounts'];
    if (rawInventoryCounts is Map) {
      for (final entry in rawInventoryCounts.entries) {
        if (entry.key is String && entry.value is num) {
          inventoryCounts[entry.key as String] = (entry.value as num)
              .toInt()
              .clamp(0, 1 << 31);
        }
      }
    }
    return RegionalEventCompletionResult(
      remainingCoins: (map['remainingCoins'] as num?)?.toInt() ?? 0,
      awardedCoins: (map['awardedCoins'] as num?)?.toInt() ?? 0,
      receivedDrop: map['receivedDrop'] == true,
      inventoryCounts: Map.unmodifiable(inventoryCounts),
      brokenSistrumCount: (map['brokenSistrumCount'] as num?)?.toInt() ?? 0,
      alreadyCompleted: map['alreadyCompleted'] == true,
    );
  }
}

class RegionalEventCatalog {
  static const bastet = RegionalEventDefinition(
    templateId: 'bastet_stardust_rat_disaster',
    eventType: 'regional_disaster',
    guardianId: 'bastet',
    title: '星塵鼠災',
    subtitle: '災厄：星塵鼠王',
    description: '異常鼠群正侵入站點的微光核心。芭絲特留下了一道安靜的求援訊號。',
    storyTitle: '碎鈴下的足跡',
    story: [
      RegionalEventStorySection(
        title: '一、事件前導',
        body: '夜裡，站點的燈塔忽然像呼吸不順般顫動。巡線員在被咬斷的電纜旁，找到古老叉鈴。它沒有發出聲音，卻讓每一盞燈同時閃了一下。',
      ),
      RegionalEventStorySection(
        title: '二、災厄來源',
        body:
            '星塵風暴留下的黑暗滲進裂縫，依附在尋找溫暖的鼠群身上。牠們啃食物資、記憶載體與光精靈核心；黑霧彼此聚合，最後簇擁出戴著瓶蓋王冠的星塵鼠王。',
      ),
      RegionalEventStorySection(
        title: '三、芭絲特降臨',
        body:
            '光精靈把居民留下的信任與善意聚成一道回聲。芭絲特常以貓或貓首女神的形象出現，也曾被塑造成手持叉鈴的守護者。此刻鈴聲跨過荒蕪，她沒有完整現身，只讓金色的神性投影落在你身旁。',
      ),
      RegionalEventStorySection(
        title: '四、並肩作戰',
        body: '「別怕，牠們只是被黑暗纏住了。」芭絲特抬起發光的貓掌。「你沿著裂縫把微光縫回去，我就在你身邊，替每一針搖響叉鈴。」',
      ),
      RegionalEventStorySection(
        title: '五、月鈴逐影',
        body:
            '完整的節奏響起，金色月牙與貓掌光紋掃過站台。黑霧從鼠王身上碎裂，圓滾滾的鼠王縮回普通大小，抱著瓶蓋王冠逃進牆洞。光精靈重新亮起，燈塔恢復了原本的光芒',
      ),
      RegionalEventStorySection(
        title: '六、破碎的叉鈴',
        body: '貓神淨化後偶爾會留下「破碎的叉鈴」。它不是戰利品，而是芭絲特投影穿越星塵時散落的回聲。每一枚都記得你曾選擇安撫，而不是傷害。',
      ),
      RegionalEventStorySection(
        title: '七、芭絲特迎神契',
        body: '芭絲特迎神契是以破碎叉鈴重新拼合的古老神契。當鈴聲完整響起，芭絲特便會循著居民的微光，再次踏入這片荒蕪之地。',
      ),
    ],
    gameType: 'bastet_rat_purification',
    difficulty: 1,
    participationLimit: RegionalEventLimits.bastetDailyCompletionLimit,
    participationMode: RegionalEventLimits.bastetDailyCompletionLimit == 0
        ? RegionalEventParticipationMode.unlimited
        : RegionalEventParticipationMode.dailyOnce,
    availabilityMode: RegionalEventAvailabilityMode.recurring,
    occurrencePercent: RegionalEventLimits.bastetOccurrencePercent,
    completionScore: RegionalEventLimits.bastetCompletionScore,
    backgroundAsset: 'assets/img/regional_events/bastet_cat_temple_bg.webp',
    stages: [
      RegionalEventStageDefinition(
        id: 'find_mice',
        title: '一、找出星塵鼠',
        instruction: '輕觸躲在場景裡的鼠影',
        goal: '輕觸小鼠，淨化纏在牠們身上的黑暗星塵',
        controls: '在場景中找出鼠影並輕觸。',
        scoreGuide: '找到所有小鼠後，獲得本關最高 30 分。',
        openingLine: '我在你身邊。找到鼠影就輕輕點它，黑霧交給我的貓掌。',
        briefingLine: '不用傷害牠們。找到黑霧，我會替你把它輕輕拍散。',
        completionNarration: '',
        durationSeconds: RegionalEventLimits.bastetFindMiceSeconds,
      ),
      RegionalEventStageDefinition(
        id: 'repair_rifts',
        title: '二、縫補星塵裂縫',
        instruction: '沿著黑色裂縫滑動，從一端完整縫到另一端',
        goal: '縫補星塵裂縫，避免遭污染的小鼠繼續湧出',
        controls: '從裂縫任一端點起手，沿著黑痕不中斷滑到另一端，共縫合六道。',
        scoreGuide: '每完整縫合一道得 5 分，本關最高 30 分。',
        openingLine: '裂縫正在漏進星塵。沿著黑痕慢慢滑過，我會把鈴聲縫進你的光裡。',
        briefingLine: '從一端把微光縫到另一端；若中途放手，我們就重新來過。',
        completionNarration: '',
        durationSeconds: RegionalEventLimits.bastetRepairRiftsSeconds,
      ),
      RegionalEventStageDefinition(
        id: 'calm_swarm',
        title: '三、擊退星塵鼠王',
        instruction: '跟隨叉鈴打擊十次；每次命中都會擊散鼠王黑霧',
        goal: '跟著節奏搖響叉鈴，淨化星塵鼠王',
        controls: '青色圓環靠近金色目標環時輕觸中央；太早可等待，錯過則進入下一拍。',
        scoreGuide: 'Perfect 得 4 分、Good 得 2 分，本關最高 40 分；三關總分需達 65 分。',
        openingLine: '看著青色圓環。它貼近金環時敲下，我的貓掌會替你回應。',
        briefingLine: '別追著節奏跑。看著圓環，我會陪你接住每一次鈴聲。',
        completionNarration: '',
        durationSeconds: RegionalEventLimits.bastetCalmSwarmSeconds,
      ),
    ],
    finaleTitle: '月鈴逐影',
    finaleMessage: '金色鈴聲正在驅散最後的黑霧…',
    successTitle: '站點恢復穩定',
    successQuote: '做得很好。讓牠們帶著乾淨的影子回家吧。',
    failureTitle: '鼠王退回黑霧',
    failureMessage: '叉鈴的節奏尚未完整，未成功淨化鼠王。準備好後，今日仍可重新挑戰。',
  );

  static const thor = RegionalEventDefinition(
    templateId: 'thor_storm_outage',
    eventType: 'regional_disaster',
    guardianId: 'thor',
    title: '雷暴斷訊',
    subtitle: '災厄：星塵雷電巨人',
    description: '星塵風暴化為雷電巨人赫朗格尼爾，吸走站點電力。失去穩定的光精靈正呼喚居民與索爾並肩修復電網。',
    storyTitle: '斷訊之夜的雷鳴',
    story: [
      RegionalEventStorySection(
        title: '一、雷暴斷訊',
        body: '風暴越過廢土時吞進廢棄電纜與器械，最後長成雷電巨人。牠攫住站點避雷塔，電網與光精靈一同失去穩定。',
      ),
      RegionalEventStorySection(
        title: '二、赫朗格尼爾的殘影',
        body: '居民將這頭由岩塵、廢鐵與雷暴融合的巨人稱為赫朗格尼爾。',
      ),
      RegionalEventStorySection(
        title: '三、信念導雷',
        body: '微弱的信念沿著光精靈匯聚，召來索爾的神性投影。雷神沒有要求居民迎戰，只把妙爾尼爾的雷光交到願意修好第一條線路的人手中。',
      ),
      RegionalEventStorySection(
        title: '四、並肩修復',
        body: '玩家先接回電網，再護送光精靈收集電力與信仰光點。當避雷柱重新站起，索爾便能把狂亂雷霆引向安全的導電節點。',
      ),
      RegionalEventStorySection(
        title: '五、妙爾尼爾歸來',
        body: '妙爾尼爾擊碎巨人核心後循著召喚返回。廢纜與沙塵散落地面，雷聲逐漸變成遠方守護站點的低鳴。',
      ),
    ],
    gameType: 'thor_storm_restoration',
    difficulty: 1,
    participationLimit: RegionalEventLimits.thorDailyCompletionLimit,
    participationMode: RegionalEventLimits.thorDailyCompletionLimit == 0
        ? RegionalEventParticipationMode.unlimited
        : RegionalEventParticipationMode.dailyOnce,
    availabilityMode: RegionalEventAvailabilityMode.recurring,
    occurrencePercent: RegionalEventLimits.thorOccurrencePercent,
    completionScore: RegionalEventLimits.thorCompletionScore,
    backgroundAsset: 'assets/img/regional_events/thor_storm_outage_bg.webp',
    stages: [
      RegionalEventStageDefinition(
        id: 'repair_grid',
        title: '一、修復電網',
        instruction: '輕觸旋轉電路，將電源接到光精靈核心',
        goal: '修復電源與光精靈核心之間的完整通路',
        controls: '輕觸電路即可旋轉。只有真正與電源聯通的線路會流動發光。',
        scoreGuide: '依電流實際抵達的線路得分，接通完成可得 30 分。',
        openingLine: '先把線路接回來。別急，一格一格轉，我替你擋住亂竄的雷。',
        briefingLine: '看見發光的線了嗎？讓它一路走到核心，剩下的雷交給我。',
        completionNarration: '好樣的，電網醒了。雷不是只會破壞，走對了路，它也能把整座站點照亮。',
        durationSeconds: RegionalEventLimits.thorRepairGridSeconds,
      ),
      RegionalEventStageDefinition(
        id: 'charge_spirit',
        title: '二、蓄電',
        instruction: '拖曳光精靈接住電力與信仰光點，避開星塵球',
        goal: '替光精靈蓄滿穩定電力，準備重新啟動避雷塔',
        controls: '單指拖曳光精靈接住藍色電力與金色信仰光點。',
        scoreGuide: '收集完光點可得 30 分',
        openingLine: '把光精靈帶到光點下面。漏掉幾個沒關係，我會把下一道雷送得更近。',
        briefingLine: '抓穩就好，不用逞強。星塵球撞上來時，我的雷盾會先接住。',
        completionNarration: '蓄電夠了，光精靈也站穩了。接下來是大傢伙——你修塔，我來正面扛住赫朗格尼爾。',
        durationSeconds: RegionalEventLimits.thorChargeSpiritSeconds,
      ),
      RegionalEventStageDefinition(
        id: 'defeat_giant',
        title: '三、雷擊赫朗格尼爾',
        instruction: '逐座修復避雷柱、後拉彈射並召回妙爾尼爾三次、跟準節奏點亮導電節點',
        goal: '與索爾並肩引導最後一道雷，淨化星塵雷電巨人',
        controls:
            '先直接點擊各根避雷柱完成修復；接著按住妙爾尼爾向後拉，讓預測落點對準巨人身上的小光圈，放開手指彈射。命中並召回三次後，等青色能量球覆滿藍色圓環再點擊節點。',
        scoreGuide: '完成三座避雷柱、三次雷錘命中與召回、五個節奏節點共可得 40 分。',
        openingLine: '赫朗格尼爾就在前面。你照顧避雷柱與導電節點，我保證牠的雷碰不到你。',
        briefingLine: '先直接點亮三座避雷柱。看準柱身就動手，我會先對抗雷霆巨人。',
        completionNarration: '',
        durationSeconds: RegionalEventLimits.thorDefeatGiantSeconds,
      ),
    ],
    finaleTitle: '雷霆萬鈞',
    finaleMessage: '妙爾尼爾正擊碎巨人的雷暴核心…',
    successTitle: '站點恢復供電',
    successQuote: '幹得漂亮。真正撐過風暴的從來不只是一把錘，而是願意把燈重新接亮的人。',
    failureTitle: '雷暴仍在盤旋',
    failureMessage: '導電節點還沒有完全穩定。先喘口氣，索爾與光精靈會替你保留下一次修復機會。',
  );

  static const reward = RegionalEventRewardDefinition(
    coinAmount: RegionalEventLimits.bastetCoinReward,
    dropTable: [
      RegionalEventDropDefinition(
        itemId: '[material]broken_sistrum',
        itemType: 'material',
        amount: 1,
        probability: RegionalEventLimits.bastetDropPercent / 100,
      ),
    ],
  );

  static const thorReward = RegionalEventRewardDefinition(
    coinAmount: RegionalEventLimits.thorCoinReward,
    dropTable: [
      RegionalEventDropDefinition(
        itemId: '[material]mjolnir_residual_thunder',
        itemType: 'material',
        amount: 1,
        probability: RegionalEventLimits.thorDropPercent / 100,
      ),
    ],
  );

  static const Map<String, RegionalEventShopItemDefinition> shopItemsById = {
    'bastet_invocation_contract': RegionalEventShopItemDefinition(
      shopItemId: 'bastet_invocation_contract',
      itemType: 'invocation_contract',
      description:
          '以破碎叉鈴重新拼合的古老神契。'
          '完整鈴聲將引導芭絲特再次回應居民的心聲。',
      costItemId: '[material]broken_sistrum',
      costAmount: RegionalEventLimits.bastetContractCost,
      rewardItemId: '[item]guardian_summon_bastet',
      rewardAmount: 1,
      unique: RegionalEventLimits.bastetContractExchangeLimit == 1,
    ),

    'thor_invocation_contract': RegionalEventShopItemDefinition(
      shopItemId: 'thor_invocation_contract',
      itemType: 'invocation_contract',
      description:
          '以妙爾尼爾散落的殘雷重新刻成的迎神契。'
          '當站點電網再次點亮，索爾將循著雷鳴回應居民的呼喚。',
      costItemId: '[material]mjolnir_residual_thunder',
      costAmount: RegionalEventLimits.thorContractCost,
      rewardItemId: '[item]guardian_summon_thor',
      rewardAmount: 1,
      unique: RegionalEventLimits.thorContractExchangeLimit == 1,
    ),
  };

  static Iterable<RegionalEventShopItemDefinition> get shopItems =>
      shopItemsById.values;

  static RegionalEventShopItemDefinition? shopItemFor(String shopItemId) {
    return shopItemsById[shopItemId];
  }

  static const definitions = <String, RegionalEventDefinition>{
    'bastet_stardust_rat_disaster': bastet,
    'thor_storm_outage': thor,
  };

  static const rewards = <String, RegionalEventRewardDefinition>{
    'bastet_stardust_rat_disaster': reward,
    'thor_storm_outage': thorReward,
  };

  static RegionalEventDefinition? definitionFor(String? templateId) =>
      definitions[templateId];

  static RegionalEventRewardDefinition rewardFor(String templateId) =>
      rewards[templateId] ?? reward;
}
