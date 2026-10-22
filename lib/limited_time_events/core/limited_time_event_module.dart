import 'package:flutter/material.dart';

import 'limited_time_event_config.dart';
import 'limited_time_event_reward.dart';

abstract class LimitedTimeEventModule {
  LimitedTimeEventConfig get limitedTimeEventConfig;

  LimitedTimeEventPhase phaseAt([DateTime? now]) =>
      limitedTimeEventConfig.phaseAt(now ?? DateTime.now());

  bool get isEnabled => limitedTimeEventConfig.enabled;
  bool get isActive => isEnabled && phaseAt() == LimitedTimeEventPhase.active;
  bool get isGrace => isEnabled && phaseAt() == LimitedTimeEventPhase.grace;

  Widget buildOverviewPage(BuildContext context);

  /// 此活動是否有處理某種通用獎勵來源。
  ///
  /// Manager 會先用這個方法判斷「這次是否真的有活動獎勵規則」，
  /// 讓結算 UI 可以區分「沒有任何活動規則」與「有規則但本次沒掉落」。
  bool supportsRewardSource(String source) => false;

  /// 通用限時活動獎勵 hook。
  ///
  /// 核心頁面只需要告訴 LimitedTimeEventManager「發生了什麼」；
  /// 每個活動 module 自己決定該來源要不要發、要發什麼。
  Future<List<LimitedTimeEventReward>> grantRewards({
    required String source,
    required String userId,
  }) async {
    return const <LimitedTimeEventReward>[];
  }

  /// 此活動是否會處理某個站點設施的成功使用事件。
  ///
  /// 不把光精靈、幻象字條、咖啡廳綁成一組；
  /// 每個活動自行宣告它需要哪些 facilityId。
  bool supportsStationFacility(String facilityId) => false;

  /// 成功使用站點設施後的通用限時活動 hook。
  Future<List<LimitedTimeEventReward>> grantStationFacilityRewards({
    required LimitedTimeEventStationFacilityContext context,
  }) async {
    return const <LimitedTimeEventReward>[];
  }

  /// 進入站點時的通用限時活動 hook。
  ///
  /// 核心只負責提供「這次進站時間、站點、今日已觸發過哪些 triggerKey」；
  /// 各活動 module 自己決定目前時段有哪些素材規則符合。
  Future<LimitedTimeEventStationVisitResult> grantStationVisitRewards({
    required LimitedTimeEventStationVisitContext context,
  }) async {
    return const LimitedTimeEventStationVisitResult();
  }

  bool supportsSocialAction(String action) => false;

  Future<void> recordSocialAction({
    required String action,
    required String userId,
    String? stationId,
  }) async {}

  bool get exposesStationTool => false;
  String get stationToolLabel => limitedTimeEventConfig.nameZh;
  IconData get stationToolIcon => Icons.hourglass_bottom_rounded;

  Widget buildStationToolWidget({
    required BuildContext context,
    required String stationId,
    required String stationNameZh,
    required String stationNameEn,
  }) {
    return const Center(child: Text('此限時活動沒有站點工具。'));
  }
}
