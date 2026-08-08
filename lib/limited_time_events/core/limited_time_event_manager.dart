import 'package:flutter/foundation.dart';

import '../../services/station_service.dart';
import 'limited_time_event_config.dart';
import 'limited_time_event_module.dart';
import 'limited_time_event_reward.dart';
import 'limited_time_event_registry.dart';

class LimitedTimeEventManager {
  LimitedTimeEventManager._();

  static final LimitedTimeEventManager instance = LimitedTimeEventManager._();
  static const String remoteConfigKey = 'limited_time_events';

  final Map<String, LimitedTimeEventModule> _modules =
      <String, LimitedTimeEventModule>{};
  final Set<String> _stationVisitInFlight = <String>{};

  bool _initialized = false;
  int _schemaVersion = 1;

  bool get isInitialized => _initialized;
  int get schemaVersion => _schemaVersion;

  List<LimitedTimeEventModule> get allLimitedTimeEvents {
    final result = _modules.values.where((m) => m.isEnabled).toList();
    result.sort(
      (a, b) => b.limitedTimeEventConfig.priority.compareTo(
        a.limitedTimeEventConfig.priority,
      ),
    );
    return List<LimitedTimeEventModule>.unmodifiable(result);
  }

  List<LimitedTimeEventModule> get activeLimitedTimeEvents =>
      _wherePhase(LimitedTimeEventPhase.active);

  List<LimitedTimeEventModule> get upcomingLimitedTimeEvents =>
      _wherePhase(LimitedTimeEventPhase.upcoming);

  List<LimitedTimeEventModule> get archivedLimitedTimeEvents =>
      _wherePhase(LimitedTimeEventPhase.archived);

  List<LimitedTimeEventModule> get graceLimitedTimeEvents =>
      _wherePhase(LimitedTimeEventPhase.grace);

  List<LimitedTimeEventModule> get stationToolModules => allLimitedTimeEvents
      .where(
        (module) =>
            module.exposesStationTool &&
            (module.phaseAt() == LimitedTimeEventPhase.active ||
                module.phaseAt() == LimitedTimeEventPhase.grace),
      )
      .toList(growable: false);

  LimitedTimeEventModule? getById(String id) => _modules[id];

  bool isActive(String id) => getById(id)?.isActive == true;
  bool isGrace(String id) => getById(id)?.isGrace == true;

  /// 所有既有功能統一呼叫這個入口取得限時活動獎勵。
  ///
  /// 只遍歷 ACTIVE 活動，所以 upcoming / grace / archived 都不會發素材。
  Future<LimitedTimeEventRewardSummary> grantRewards({
    required String source,
    required String userId,
  }) async {
    if (!_initialized || userId.trim().isEmpty) {
      return const LimitedTimeEventRewardSummary();
    }

    final rewards = <LimitedTimeEventReward>[];
    final eligibleModules = activeLimitedTimeEvents
        .where((module) => module.supportsRewardSource(source))
        .toList(growable: false);

    for (final module in eligibleModules) {
      try {
        rewards.addAll(
          await module.grantRewards(
            source: source,
            userId: userId,
          ),
        );
      } catch (error, stackTrace) {
        // 某一個限時活動獎勵失敗，不應讓原本的簽到/採集等核心功能失敗。
        debugPrint(
          '[LimitedTimeEventManager] reward failed '
          '(${module.limitedTimeEventConfig.id}/$source): $error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    return LimitedTimeEventRewardSummary(
      rewards: List<LimitedTimeEventReward>.unmodifiable(rewards),
      sourceWasHandled: eligibleModules.isNotEmpty,
    );
  }

  /// 每日簽到專用 convenience API。
  ///
  /// HomeDrawer 永遠只需要這一行；未來新增活動不必再修改簽到頁。
  Future<LimitedTimeEventRewardSummary> grantDailyCheckInRewards(
    String userId,
  ) {
    return grantRewards(
      source: LimitedTimeEventRewardSource.dailyCheckIn,
      userId: userId,
    );
  }

  /// 區域事件結算完成後的通用入口。
  ///
  /// Regional Event 與 Civilization Echo 都只需要呼叫這個 API；
  /// 各 Limited Time Event module 自己決定是否有掉落與掉落內容。
  Future<LimitedTimeEventRewardSummary> grantRegionalEventCompletionRewards(
    String userId,
  ) {
    return grantRewards(
      source: LimitedTimeEventRewardSource.regionalEventCompletion,
      userId: userId,
    );
  }

  /// 成功使用任一站點設施後的通用入口。
  ///
  /// Widget 只需要提供 facilityId；Manager 會：
  /// 1. 讀取 StationService / SQLite 今日設施使用紀錄。
  /// 2. 只詢問目前 ACTIVE 且支援該 facilityId 的活動。
  /// 3. 寫回這次設施使用紀錄與實際取得的活動素材。
  ///
  /// 每個活動可以獨立選擇不同設施，不會把光精靈、字條、咖啡綁在一起。
  Future<LimitedTimeEventRewardSummary> handleStationFacilityUse({
    required String userId,
    required String stationId,
    required String facilityId,
    DateTime? usedAt,
  }) async {
    final normalizedUserId = userId.trim();
    final normalizedStationId = stationId.trim();
    final normalizedFacilityId = facilityId.trim();

    if (normalizedUserId.isEmpty ||
        normalizedStationId.isEmpty ||
        normalizedFacilityId.isEmpty) {
      return const LimitedTimeEventRewardSummary();
    }

    final usedAtUtc = (usedAt ?? DateTime.now()).toUtc();

    try {
      final todayUses =
          await StationService.getLocalStationFacilityUsesForTaipeiDay(
        userId: normalizedUserId,
        dayContaining: usedAtUtc,
      );

      final todayRewardCounts = <String, int>{};
      for (final use in todayUses) {
        for (final entry in use.rewardCounts.entries) {
          todayRewardCounts[entry.key] =
              (todayRewardCounts[entry.key] ?? 0) + entry.value;
        }
      }

      final eligibleModules = _initialized
          ? allLimitedTimeEvents
              .where(
                (module) =>
                    module.phaseAt(usedAtUtc) ==
                        LimitedTimeEventPhase.active &&
                    module.supportsStationFacility(normalizedFacilityId),
              )
              .toList(growable: false)
          : const <LimitedTimeEventModule>[];

      final context = LimitedTimeEventStationFacilityContext(
        userId: normalizedUserId,
        stationId: normalizedStationId,
        facilityId: normalizedFacilityId,
        usedAtUtc: usedAtUtc,
        todayRewardCounts: Map<String, int>.unmodifiable(todayRewardCounts),
      );

      final rewards = <LimitedTimeEventReward>[];
      for (final module in eligibleModules) {
        try {
          rewards.addAll(
            await module.grantStationFacilityRewards(context: context),
          );
        } catch (error, stackTrace) {
          // 活動素材失敗不能讓原本的站點設施操作失敗。
          debugPrint(
            '[LimitedTimeEventManager] station facility reward failed '
            '(${module.limitedTimeEventConfig.id}/$normalizedFacilityId): '
            '$error',
          );
          debugPrintStack(stackTrace: stackTrace);
        }
      }

      final rewardCounts = <String, int>{};
      for (final reward in rewards) {
        final trackingKey =
            '${reward.limitedTimeEventId}|${reward.inventoryKey}';
        rewardCounts[trackingKey] =
            (rewardCounts[trackingKey] ?? 0) + reward.amount;
      }

      // 不論有沒有命中活動掉落，都記錄這次成功使用設施。
      await StationService.recordLocalStationFacilityUse(
        userId: normalizedUserId,
        stationId: normalizedStationId,
        facilityId: normalizedFacilityId,
        usedAt: usedAtUtc,
        rewardCounts: rewardCounts,
      );

      return LimitedTimeEventRewardSummary(
        rewards: List<LimitedTimeEventReward>.unmodifiable(rewards),
        sourceWasHandled: eligibleModules.isNotEmpty,
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[LimitedTimeEventManager] handleStationFacilityUse failed '
        '($normalizedFacilityId): $error',
      );
      debugPrintStack(stackTrace: stackTrace);
      return const LimitedTimeEventRewardSummary();
    }
  }

  /// 玩家實際進入站點聊天室時呼叫一次。
  ///
  /// 流程固定為：
  /// 1. 從 StationService / SQLite 讀取「台北時間今天」的同站走訪。
  /// 2. 讓所有 ACTIVE Limited Time Event 各自判斷本次可觸發的素材。
  /// 3. 不論有沒有命中掉落，將本次已嘗試的 triggerKey 與進站時間寫回 SQLite。
  ///
  /// Firestore 只會在某個活動素材真的命中掉落時，由該活動 service 寫入 inventory。
  Future<LimitedTimeEventRewardSummary> handleStationVisit({
    required String userId,
    required String stationId,
    DateTime? visitedAt,
  }) async {
    final normalizedUserId = userId.trim();
    final normalizedStationId = stationId.trim();
    if (normalizedUserId.isEmpty || normalizedStationId.isEmpty) {
      return const LimitedTimeEventRewardSummary();
    }

    final visitedAtUtc = (visitedAt ?? DateTime.now()).toUtc();
    final visitDateKey = StationService.taipeiDateKey(visitedAtUtc);
    final lockKey = '$normalizedUserId|$normalizedStationId|$visitDateKey';

    // 避免同一個 ChatRoom lifecycle 因重複 callback 同時觸發兩次。
    if (!_stationVisitInFlight.add(lockKey)) {
      return const LimitedTimeEventRewardSummary();
    }

    try {
      final previousVisits = await StationService.getLocalStationVisitsForTaipeiDay(
        userId: normalizedUserId,
        stationId: normalizedStationId,
        dayContaining: visitedAtUtc,
      );

      final previouslyTriggeredKeys = <String>{
        for (final visit in previousVisits) ...visit.triggerKeys,
      };

      final context = LimitedTimeEventStationVisitContext(
        userId: normalizedUserId,
        stationId: normalizedStationId,
        visitedAtUtc: visitedAtUtc,
        previouslyTriggeredKeys: Set<String>.unmodifiable(
          previouslyTriggeredKeys,
        ),
      );

      final rewards = <LimitedTimeEventReward>[];
      final triggeredKeys = <String>{};

      if (_initialized) {
        final activeModules = allLimitedTimeEvents
            .where(
              (module) =>
                  module.phaseAt(visitedAtUtc) == LimitedTimeEventPhase.active,
            )
            .toList(growable: false);

        for (final module in activeModules) {
          try {
            final result = await module.grantStationVisitRewards(
              context: context,
            );
            rewards.addAll(result.rewards);
            triggeredKeys.addAll(result.triggeredKeys);
          } catch (error, stackTrace) {
            // 活動素材失敗不能阻止玩家進聊天室，也不影響其他活動。
            debugPrint(
              '[LimitedTimeEventManager] station visit reward failed '
              '(${module.limitedTimeEventConfig.id}/$normalizedStationId): '
              '$error',
            );
            debugPrintStack(stackTrace: stackTrace);
          }
        }
      }

      // 即使所有掉落都 miss，也要記錄 triggerKey，確保今天同站不再重骰。
      await StationService.recordLocalStationVisit(
        userId: normalizedUserId,
        stationId: normalizedStationId,
        visitedAt: visitedAtUtc,
        triggerKeys: triggeredKeys,
      );

      return LimitedTimeEventRewardSummary(
        rewards: List<LimitedTimeEventReward>.unmodifiable(rewards),
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[LimitedTimeEventManager] handleStationVisit failed '
        '($normalizedStationId): $error',
      );
      debugPrintStack(stackTrace: stackTrace);
      return const LimitedTimeEventRewardSummary();
    } finally {
      _stationVisitInFlight.remove(lockKey);
    }
  }

  void initializeFromRemoteConfigJson(String raw) {
    final bundle = LimitedTimeEventConfigBundle.fromRemoteConfig(raw);
    final next = <String, LimitedTimeEventModule>{};

    for (final config in bundle.limitedTimeEvents) {
      if (next.containsKey(config.id)) {
        throw FormatException('Limited Time Event id 重複：${config.id}');
      }
      next[config.id] = LimitedTimeEventRegistry.buildModule(config);
    }

    _modules
      ..clear()
      ..addAll(next);
    _schemaVersion = bundle.schemaVersion;
    _initialized = true;

    debugPrint(
      '[LimitedTimeEventManager] initialized: ${_modules.keys.join(', ')}',
    );
  }

  void reset() {
    _modules.clear();
    _stationVisitInFlight.clear();
    _initialized = false;
    _schemaVersion = 1;
  }

  List<LimitedTimeEventModule> _wherePhase(LimitedTimeEventPhase phase) {
    final now = DateTime.now();
    return allLimitedTimeEvents
        .where((module) => module.phaseAt(now) == phase)
        .toList(growable: false);
  }
}
