import 'package:flutter/material.dart';

import '../core/limited_time_event_config.dart';
import '../core/limited_time_event_gate.dart';
import '../core/limited_time_event_manager.dart';
import '../core/limited_time_event_module.dart';
import '../core/limited_time_event_reward.dart';
import 'first_brew_config.dart';
import 'first_brew_page.dart';
import 'first_brew_service.dart';
import 'widgets/brewing_cellar_widget.dart';

class FirstBrewLimitedTimeEvent extends LimitedTimeEventModule {
  @override
  final LimitedTimeEventConfig limitedTimeEventConfig;
  final FirstBrewConfig firstBrewConfig;
  late final FirstBrewService service;

  static const List<_FirstBrewStationVisitRewardRule>
  _stationVisitRewardRules = <_FirstBrewStationVisitRewardRule>[
    _FirstBrewStationVisitRewardRule(
      triggerId: 'september_wheat_station_visit',
      inventoryKey: FirstBrewConfig.septemberWheatKey,
      dropRate: 0.50,
      timeWindow: LimitedTimeEventTimeWindow.hours(startHour: 6, endHour: 18),
    ),
    _FirstBrewStationVisitRewardRule(
      triggerId: 'twilight_spice_station_visit',
      inventoryKey: FirstBrewConfig.twilightSpiceKey,
      dropRate: 0.70,
      timeWindow: LimitedTimeEventTimeWindow.hours(startHour: 18, endHour: 6),
    ),
  ];

  static const int _firstBloomStationFacilityDailyLimit = 5;

  static const Map<String, double> _firstBloomStationFacilityDropRates =
      <String, double>{
        LimitedTimeEventStationFacility.mascotFeed: 0.40,
        LimitedTimeEventStationFacility.mirageNoteLeave: 0.20,
        LimitedTimeEventStationFacility.coffeeLeave: 0.30,
      };

  FirstBrewLimitedTimeEvent._({
    required this.limitedTimeEventConfig,
    required this.firstBrewConfig,
  }) {
    service = FirstBrewService(
      limitedTimeEventConfig: limitedTimeEventConfig,
      firstBrewConfig: firstBrewConfig,
    );
  }

  factory FirstBrewLimitedTimeEvent.fromConfig(
    LimitedTimeEventConfig limitedTimeEventConfig,
  ) {
    final firstBrewConfig = FirstBrewConfig.fromJson(
      limitedTimeEventConfig.config,
      fallbackLimitedTimeEventId: limitedTimeEventConfig.id,
    );
    if (firstBrewConfig.limitedTimeEventId != limitedTimeEventConfig.id) {
      throw FormatException(
        '初釀祭 config.eventId 必須與 Limited Time Event id 相同：${limitedTimeEventConfig.id}',
      );
    }
    return FirstBrewLimitedTimeEvent._(
      limitedTimeEventConfig: limitedTimeEventConfig,
      firstBrewConfig: firstBrewConfig,
    );
  }

  @override
  bool supportsRewardSource(String source) =>
      source == LimitedTimeEventRewardSource.dailyCheckIn ||
      source == LimitedTimeEventRewardSource.regionalEventCompletion;

  @override
  Future<List<LimitedTimeEventReward>> grantRewards({
    required String source,
    required String userId,
  }) async {
    switch (source) {
      case LimitedTimeEventRewardSource.dailyCheckIn:
        final reward = await service.grantMaterial(
          userId: userId,
          inventoryKey: FirstBrewConfig.starDewFruitKey,
          amount: 1,
          dropRate: 1.0,
        );
        return reward == null
            ? const <LimitedTimeEventReward>[]
            : <LimitedTimeEventReward>[reward];

      case LimitedTimeEventRewardSource.regionalEventCompletion:
        final reward = await service.grantMaterial(
          userId: userId,
          inventoryKey: FirstBrewConfig.wastelandBerryKey,
          amount: 1,
          dropRate: 0.60,
        );
        return reward == null
            ? const <LimitedTimeEventReward>[]
            : <LimitedTimeEventReward>[reward];

      default:
        return const <LimitedTimeEventReward>[];
    }
  }

  @override
  bool supportsStationFacility(String facilityId) =>
      _firstBloomStationFacilityDropRates.containsKey(facilityId);

  @override
  Future<List<LimitedTimeEventReward>> grantStationFacilityRewards({
    required LimitedTimeEventStationFacilityContext context,
  }) async {
    if (!LimitedTimeEventManager.instance.allows(
      limitedTimeEventConfig.id,
      LimitedTimeEventAccess.activeFeature,
    )) {
      return const <LimitedTimeEventReward>[];
    }

    final dropRate = _firstBloomStationFacilityDropRates[context.facilityId];
    if (dropRate == null) {
      return const <LimitedTimeEventReward>[];
    }

    // 三種設施共用「初識花」每日取得上限 5 個；
    // SQLite 紀錄的是實際取得數量，因此 miss 不會消耗每日上限。
    final receivedToday = context.rewardCountToday(
      limitedTimeEventId: limitedTimeEventConfig.id,
      inventoryKey: FirstBrewConfig.firstBloomKey,
    );
    if (receivedToday >= _firstBloomStationFacilityDailyLimit) {
      return const <LimitedTimeEventReward>[];
    }

    final reward = await service.grantMaterial(
      userId: context.userId,
      inventoryKey: FirstBrewConfig.firstBloomKey,
      amount: 1,
      dropRate: dropRate,
    );

    return reward == null
        ? const <LimitedTimeEventReward>[]
        : <LimitedTimeEventReward>[reward];
  }

  @override
  Future<LimitedTimeEventStationVisitResult> grantStationVisitRewards({
    required LimitedTimeEventStationVisitContext context,
  }) async {
    if (!LimitedTimeEventManager.instance.allows(
      limitedTimeEventConfig.id,
      LimitedTimeEventAccess.activeFeature,
    )) {
      return const LimitedTimeEventStationVisitResult();
    }

    final rewards = <LimitedTimeEventReward>[];
    final triggeredKeys = <String>{};
    final taipeiTime = context.taipeiTime;

    for (final rule in _stationVisitRewardRules) {
      final triggerKey = '${limitedTimeEventConfig.id}:${rule.triggerId}';

      // 不在這個素材的時段，今天仍可在其他時段觸發。
      if (!rule.timeWindow.contains(taipeiTime)) continue;

      // 同玩家 + 同站點 + 台北時間同一天 + 同素材，只能骰一次。
      if (context.wasTriggeredToday(triggerKey)) continue;

      // 無論稍後有沒有命中掉落，都先標記本規則「本次已嘗試」。
      triggeredKeys.add(triggerKey);

      final reward = await service.grantMaterial(
        userId: context.userId,
        inventoryKey: rule.inventoryKey,
        amount: 1,
        dropRate: rule.dropRate,
      );
      if (reward != null) rewards.add(reward);
    }

    return LimitedTimeEventStationVisitResult(
      rewards: List<LimitedTimeEventReward>.unmodifiable(rewards),
      triggeredKeys: Set<String>.unmodifiable(triggeredKeys),
    );
  }

  @override
  bool get exposesStationTool => true;

  @override
  String get stationToolLabel => '釀酒地窖';

  @override
  IconData get stationToolIcon => Icons.wine_bar_rounded;

  @override
  Widget buildOverviewPage(BuildContext context) => LimitedTimeEventGate(
    eventId: limitedTimeEventConfig.id,
    access: LimitedTimeEventAccess.activeOrGraceUi,
    child: FirstBrewPage(
      limitedTimeEventConfig: limitedTimeEventConfig,
      service: service,
    ),
  );

  @override
  Widget buildStationToolWidget({
    required BuildContext context,
    required String stationId,
    required String stationNameZh,
    required String stationNameEn,
  }) {
    return LimitedTimeEventGate(
      eventId: limitedTimeEventConfig.id,
      access: LimitedTimeEventAccess.activeOrGraceUi,
      child: BrewingCellarWidget(
        service: service,
        stationId: stationId,
        stationNameZh: stationNameZh,
      ),
    );
  }
}

class _FirstBrewStationVisitRewardRule {
  final String triggerId;
  final String inventoryKey;
  final double dropRate;
  final LimitedTimeEventTimeWindow timeWindow;

  const _FirstBrewStationVisitRewardRule({
    required this.triggerId,
    required this.inventoryKey,
    required this.dropRate,
    required this.timeWindow,
  });
}
