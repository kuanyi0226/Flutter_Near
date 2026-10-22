class LimitedTimeEventRewardSource {
  const LimitedTimeEventRewardSource._();

  static const String dailyCheckIn = 'daily_check_in';
  static const String gathering = 'gathering';
  static const String stationVisit = 'station_visit';
  static const String chatInteraction = 'chat_interaction';
  static const String stationEvent = 'station_event';
  static const String regionalEventCompletion = 'regional_event_completion';
}

class LimitedTimeEventSocialAction {
  const LimitedTimeEventSocialAction._();

  static const String stationEnter = 'station_enter';
  static const String chatMessage = 'chat_message';
  static const String candyResponse = 'candy_response';
  static const String coffeeLeave = 'coffee_leave';
  static const String mirageNoteLeave = 'mirage_note_leave';
  static const String regionalAnomaly = 'regional_anomaly';
  static const String civilizationEcho = 'civilization_echo';
}

class LimitedTimeEventStationFacility {
  const LimitedTimeEventStationFacility._();

  static const String mascotFeed = 'mascot_feed';
  static const String mirageNoteLeave = 'mirage_note_leave';
  static const String coffeeLeave = 'coffee_leave';
}

class LimitedTimeEventReward {
  final String limitedTimeEventId;
  final String inventoryKey;
  final String nameZh;
  final int amount;

  const LimitedTimeEventReward({
    required this.limitedTimeEventId,
    required this.inventoryKey,
    required this.nameZh,
    required this.amount,
  });
}

class LimitedTimeEventRewardSummary {
  final List<LimitedTimeEventReward> rewards;
  final bool sourceWasHandled;

  const LimitedTimeEventRewardSummary({
    this.rewards = const <LimitedTimeEventReward>[],
    this.sourceWasHandled = false,
  });

  bool get isEmpty => rewards.isEmpty;
  bool get isNotEmpty => rewards.isNotEmpty;

  String get displayText => rewards
      .map((reward) => '${reward.nameZh} ×${reward.amount}')
      .join('、');
}

/// 一天中的可觸發時段，以「分鐘」表示，區間採 [start, end)。
///
/// 例如：
/// - 06:00 ~ 18:00 => startMinuteOfDay=360, endMinuteOfDay=1080
/// - 18:00 ~ 06:00 => startMinuteOfDay=1080, endMinuteOfDay=360
///
/// start > end 時表示跨午夜；start == end 表示全天。
class LimitedTimeEventTimeWindow {
  final int startMinuteOfDay;
  final int endMinuteOfDay;

  const LimitedTimeEventTimeWindow({
    required this.startMinuteOfDay,
    required this.endMinuteOfDay,
  }) : assert(startMinuteOfDay >= 0 && startMinuteOfDay < 1440),
       assert(endMinuteOfDay >= 0 && endMinuteOfDay < 1440);

  const LimitedTimeEventTimeWindow.hours({
    required int startHour,
    required int endHour,
  }) : startMinuteOfDay = startHour * 60,
       endMinuteOfDay = endHour * 60,
       assert(startHour >= 0 && startHour <= 23),
       assert(endHour >= 0 && endHour <= 23);

  bool contains(DateTime wallClockTime) {
    final minute = wallClockTime.hour * 60 + wallClockTime.minute;

    if (startMinuteOfDay == endMinuteOfDay) return true;
    if (startMinuteOfDay < endMinuteOfDay) {
      return minute >= startMinuteOfDay && minute < endMinuteOfDay;
    }

    // 跨午夜，例如 18:00 ~ 06:00。
    return minute >= startMinuteOfDay || minute < endMinuteOfDay;
  }
}

/// 站點進入活動的通用 context。
///
/// [previouslyTriggeredKeys] 來自 SQLite 今日同站點的走訪紀錄。
/// 每個素材/規則使用自己的 triggerKey，因此即使同一天同站點，
/// 不同素材仍能各自獨立觸發一次。
class LimitedTimeEventStationVisitContext {
  final String userId;
  final String stationId;
  final DateTime visitedAtUtc;
  final Set<String> previouslyTriggeredKeys;

  const LimitedTimeEventStationVisitContext({
    required this.userId,
    required this.stationId,
    required this.visitedAtUtc,
    this.previouslyTriggeredKeys = const <String>{},
  });

  /// Near 的活動時段統一以台北時間 UTC+8 判斷，不依賴手機目前時區。
  DateTime get taipeiTime => visitedAtUtc.toUtc().add(const Duration(hours: 8));

  bool wasTriggeredToday(String triggerKey) =>
      previouslyTriggeredKeys.contains(triggerKey);
}

/// 某次進站後，一個 Limited Time Event module 的處理結果。
///
/// [triggeredKeys] 不論實際有沒有命中掉落，都必須包含本次已經嘗試的規則，
/// 之後會跟走訪時間一起寫入 SQLite，確保同站點當日不會再次骰同一素材。
class LimitedTimeEventStationVisitResult {
  final List<LimitedTimeEventReward> rewards;
  final Set<String> triggeredKeys;

  const LimitedTimeEventStationVisitResult({
    this.rewards = const <LimitedTimeEventReward>[],
    this.triggeredKeys = const <String>{},
  });

  bool get didTriggerAnyRule => triggeredKeys.isNotEmpty;
}


/// 一次「成功使用站點設施」時，傳給各 Limited Time Event module 的 context。
///
/// [todayRewardCounts] 只來自 StationService 的 SQLite 本機紀錄，
/// 用來做每日上限等低成本判斷，不會額外讀 Firestore。
class LimitedTimeEventStationFacilityContext {
  final String userId;
  final String stationId;
  final String facilityId;
  final DateTime usedAtUtc;
  final Map<String, int> todayRewardCounts;

  const LimitedTimeEventStationFacilityContext({
    required this.userId,
    required this.stationId,
    required this.facilityId,
    required this.usedAtUtc,
    this.todayRewardCounts = const <String, int>{},
  });

  int rewardCountToday({
    required String limitedTimeEventId,
    required String inventoryKey,
  }) {
    final key = '$limitedTimeEventId|$inventoryKey';
    return todayRewardCounts[key] ?? 0;
  }
}
