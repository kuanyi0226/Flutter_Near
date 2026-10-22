import 'package:flutter/material.dart';

import '../core/limited_time_event_config.dart';
import '../core/limited_time_event_gate.dart';
import '../core/limited_time_event_manager.dart';
import '../core/limited_time_event_module.dart';
import '../core/limited_time_event_reward.dart';
import 'halloween_config.dart';
import 'halloween_page.dart';
import 'halloween_service.dart';

class HalloweenLimitedTimeEvent extends LimitedTimeEventModule {
  @override
  final LimitedTimeEventConfig limitedTimeEventConfig;
  final HalloweenConfig halloweenConfig;
  late final HalloweenService service;

  HalloweenLimitedTimeEvent._({
    required this.limitedTimeEventConfig,
    required this.halloweenConfig,
  }) {
    service = HalloweenService(
      eventId: limitedTimeEventConfig.id,
      config: halloweenConfig,
    );
  }

  factory HalloweenLimitedTimeEvent.fromConfig(LimitedTimeEventConfig config) =>
      HalloweenLimitedTimeEvent._(
        limitedTimeEventConfig: config,
        halloweenConfig: HalloweenConfig.fromJson(config.config),
      );

  @override
  bool supportsRewardSource(String source) =>
      source == LimitedTimeEventRewardSource.dailyCheckIn;

  @override
  Future<List<LimitedTimeEventReward>> grantRewards({
    required String source,
    required String userId,
  }) async {
    if (!LimitedTimeEventManager.instance.allows(
          limitedTimeEventConfig.id,
          LimitedTimeEventAccess.activeFeature,
        ) ||
        source != LimitedTimeEventRewardSource.dailyCheckIn) {
      return const <LimitedTimeEventReward>[];
    }
    final result = await service.recordAction(
      userId: userId,
      action: 'daily_check_in',
    );
    final amount = (result['grantedCandy'] as num?)?.toInt() ?? 0;
    if (amount <= 0) return const <LimitedTimeEventReward>[];
    return <LimitedTimeEventReward>[
      LimitedTimeEventReward(
        limitedTimeEventId: limitedTimeEventConfig.id,
        inventoryKey: HalloweenConfig.redCandyId,
        nameZh: '紅色糖果',
        amount: amount,
      ),
    ];
  }

  @override
  bool supportsStationFacility(String facilityId) =>
      facilityId == LimitedTimeEventStationFacility.coffeeLeave ||
      facilityId == LimitedTimeEventStationFacility.mirageNoteLeave;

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
    final action =
        context.facilityId == LimitedTimeEventStationFacility.coffeeLeave
        ? LimitedTimeEventSocialAction.coffeeLeave
        : LimitedTimeEventSocialAction.mirageNoteLeave;
    await service.recordAction(
      userId: context.userId,
      action: action,
      stationId: context.stationId,
    );
    return const <LimitedTimeEventReward>[];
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
    await service.recordAction(
      userId: context.userId,
      action: LimitedTimeEventSocialAction.stationEnter,
    );
    return const LimitedTimeEventStationVisitResult();
  }

  @override
  bool supportsSocialAction(String action) => <String>{
    LimitedTimeEventSocialAction.chatMessage,
    LimitedTimeEventSocialAction.regionalAnomaly,
    LimitedTimeEventSocialAction.civilizationEcho,
  }.contains(action);

  @override
  Future<void> recordSocialAction({
    required String action,
    required String userId,
    String? stationId,
  }) async {
    if (!LimitedTimeEventManager.instance.allows(
      limitedTimeEventConfig.id,
      LimitedTimeEventAccess.activeFeature,
    )) {
      return;
    }
    await service.recordAction(
      userId: userId,
      action: action,
      stationId: stationId,
    );
  }

  @override
  Widget buildOverviewPage(BuildContext context) => LimitedTimeEventGate(
    eventId: limitedTimeEventConfig.id,
    access: LimitedTimeEventAccess.activeOrGraceUi,
    child: HalloweenPage(
      limitedTimeEventConfig: limitedTimeEventConfig,
      config: halloweenConfig,
      service: service,
    ),
  );
}
