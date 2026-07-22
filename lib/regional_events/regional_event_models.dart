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
  });

  List<String> get storyParagraphs =>
      story.map((section) => section.body).toList(growable: false);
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
  final int brokenSistrumCount;
  final bool alreadyCompleted;

  const RegionalEventCompletionResult({
    required this.remainingCoins,
    required this.awardedCoins,
    required this.receivedDrop,
    required this.brokenSistrumCount,
    required this.alreadyCompleted,
  });

  factory RegionalEventCompletionResult.fromMap(Map<String, dynamic> map) {
    return RegionalEventCompletionResult(
      remainingCoins: (map['remainingCoins'] as num?)?.toInt() ?? 0,
      awardedCoins: (map['awardedCoins'] as num?)?.toInt() ?? 0,
      receivedDrop: map['receivedDrop'] == true,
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

  static const shopItem = RegionalEventShopItemDefinition(
    shopItemId: 'bastet_invocation_contract',
    itemType: 'invocation_contract',
    description: '以破碎叉鈴重新拼合的古老神契。完整鈴聲將引導芭絲特再次回應居民的心聲。',
    costItemId: '[material]broken_sistrum',
    costAmount: RegionalEventLimits.bastetContractCost,
    rewardItemId: '[item]guardian_summon_bastet',
    rewardAmount: 1,
    unique: RegionalEventLimits.bastetContractExchangeLimit == 1,
  );

  static const shopItems = <RegionalEventShopItemDefinition>[shopItem];

  static const definitions = <String, RegionalEventDefinition>{
    'bastet_stardust_rat_disaster': bastet,
  };

  static const rewards = <String, RegionalEventRewardDefinition>{
    'bastet_stardust_rat_disaster': reward,
  };

  static RegionalEventDefinition? definitionFor(String? templateId) =>
      definitions[templateId];

  static RegionalEventRewardDefinition rewardFor(String templateId) =>
      rewards[templateId] ?? reward;
}
