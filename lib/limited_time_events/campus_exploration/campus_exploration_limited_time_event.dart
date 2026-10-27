import 'package:flutter/material.dart';

import '../../classes/station.dart';
import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/firmament_service.dart';
import '../../services/station_service.dart';
import '../../services/transaction_service.dart';
import '../core/limited_time_event_config.dart';
import '../core/limited_time_event_gate.dart';
import '../core/limited_time_event_manager.dart';
import '../core/limited_time_event_module.dart';

class CampusExplorationLimitedTimeEvent extends LimitedTimeEventModule {
  @override
  final LimitedTimeEventConfig limitedTimeEventConfig;

  final _CampusExplorationConfig _campusConfig;

  CampusExplorationLimitedTimeEvent._({
    required this.limitedTimeEventConfig,
    required _CampusExplorationConfig campusConfig,
  }) : _campusConfig = campusConfig;

  factory CampusExplorationLimitedTimeEvent.fromConfig(
    LimitedTimeEventConfig config,
  ) {
    return CampusExplorationLimitedTimeEvent._(
      limitedTimeEventConfig: config,
      campusConfig: _CampusExplorationConfig.fromJson(config.config),
    );
  }

  @override
  Widget buildOverviewPage(BuildContext context) => LimitedTimeEventGate(
    eventId: limitedTimeEventConfig.id,
    access: LimitedTimeEventAccess.activeOrGraceUi,
    child: _CampusExplorationPage(
      limitedTimeEventConfig: limitedTimeEventConfig,
      config: _campusConfig,
    ),
  );
}

class _CampusExplorationConfig {
  final int requiredProgressPercent;
  final List<_CampusDefinition> campuses;

  const _CampusExplorationConfig({
    required this.requiredProgressPercent,
    required this.campuses,
  });

  factory _CampusExplorationConfig.fromJson(Map<String, dynamic> json) {
    final requiredProgressPercent =
        (json['requiredProgressPercent'] as num?)?.toInt() ?? 80;
    if (requiredProgressPercent < 1 || requiredProgressPercent > 100) {
      throw const FormatException('校園巡禮 requiredProgressPercent 不合法');
    }

    final rawCampuses = json['campuses'];
    if (rawCampuses is! List || rawCampuses.isEmpty) {
      throw const FormatException('校園巡禮缺少 campuses 設定');
    }

    final campuses = rawCampuses
        .whereType<Map>()
        .map(
          (item) => _CampusDefinition.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
    if (campuses.isEmpty) {
      throw const FormatException('校園巡禮沒有可用的校園設定');
    }

    return _CampusExplorationConfig(
      requiredProgressPercent: requiredProgressPercent,
      campuses: campuses,
    );
  }
}

class _CampusDefinition {
  final String id;
  final String parentId;
  final String nameZh;
  final String rewardItemId;

  const _CampusDefinition({
    required this.id,
    required this.parentId,
    required this.nameZh,
    required this.rewardItemId,
  });

  factory _CampusDefinition.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final parentId = (json['parentId'] ?? '').toString().trim();
    final nameZh = (json['nameZh'] ?? '').toString().trim();
    final rewardItemId = (json['rewardItemId'] ?? '').toString().trim();
    if (id.isEmpty ||
        parentId.isEmpty ||
        nameZh.isEmpty ||
        rewardItemId.isEmpty) {
      throw const FormatException('校園巡禮 campus 設定不完整');
    }
    if (!rewardItemId.startsWith('[decoration]')) {
      throw FormatException('校園巡禮 $id 的獎勵不是房車裝飾');
    }
    if (!InventoryDictionary.items.containsKey(rewardItemId)) {
      throw FormatException('校園巡禮 $id 的獎勵不存在');
    }
    return _CampusDefinition(
      id: id,
      parentId: parentId,
      nameZh: nameZh,
      rewardItemId: rewardItemId,
    );
  }
}

class _CampusExplorationService {
  final String eventId;

  const _CampusExplorationService({required this.eventId});

  Future<Set<String>> loadClaimedCampusIds() =>
      LimitedTimeEventManager.instance.runWithAccess<Set<String>>(
        eventId: eventId,
        access: LimitedTimeEventAccess.activeOrGraceData,
        unavailableMessage: '校園巡禮目前未開放。',
        action: () async {
          final result = await EconomyTransactionService.execute(
            operation: 'campus_exploration_status',
          );
          final raw = result['claimedCampusIds'];
          if (raw is! List) return <String>{};
          return raw
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toSet();
        },
      );

  Future<void> claimReward(String campusId) =>
      LimitedTimeEventManager.instance.runWithAccess<void>(
        eventId: eventId,
        access: LimitedTimeEventAccess.activeFeature,
        unavailableMessage: '校園巡禮目前未開放。',
        action: () async {
          await EconomyTransactionService.execute(
            operation: 'campus_exploration_claim',
            payload: <String, dynamic>{'campusId': campusId},
          );
        },
      );
}

class _CampusExplorationPage extends StatefulWidget {
  final LimitedTimeEventConfig limitedTimeEventConfig;
  final _CampusExplorationConfig config;

  const _CampusExplorationPage({
    required this.limitedTimeEventConfig,
    required this.config,
  });

  @override
  State<_CampusExplorationPage> createState() => _CampusExplorationPageState();
}

class _CampusExplorationPageState extends State<_CampusExplorationPage> {
  late final _CampusExplorationService _service;
  final Set<String> _claimingCampusIds = <String>{};
  final Set<String> _claimedCampusIds = <String>{};
  List<_CampusProgress> _campusProgress = const <_CampusProgress>[];
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _service = _CampusExplorationService(
      eventId: widget.limitedTimeEventConfig.id,
    );
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      await StationService.ensureLoaded();
      final results = await Future.wait<Object>(<Future<Object>>[
        FirmamentService.getVisitedStations(),
        _service.loadClaimedCampusIds(),
      ]);
      final visitedStations = results[0] as List<Station>;
      final claimedCampusIds = results[1] as Set<String>;
      final allStations = StationService.getAllStations();
      final visitedStationIds = visitedStations
          .map((station) => station.id)
          .toSet();

      final progress = <_CampusProgress>[
        for (final campus in widget.config.campuses)
          _CampusProgress.fromStations(
            campus: campus,
            allStations: allStations,
            visitedStationIds: visitedStationIds,
            requiredProgressPercent: widget.config.requiredProgressPercent,
          ),
      ];

      if (!mounted) return;
      setState(() {
        _campusProgress = progress;
        _claimedCampusIds
          ..clear()
          ..addAll(claimedCampusIds);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = _readableError(error);
      });
    }
  }

  Future<void> _claim(_CampusProgress progress) async {
    final campusId = progress.campus.id;
    if (!progress.canClaim ||
        _claimedCampusIds.contains(campusId) ||
        !_claimingCampusIds.add(campusId)) {
      return;
    }
    setState(() {});

    try {
      await _service.claimReward(campusId);
      if (!mounted) return;
      final reward = InventoryDictionary.get(progress.campus.rewardItemId);
      setState(() => _claimedCampusIds.add(campusId));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('已領取「${reward.nameZh}」。'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(_readableError(error)),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      _claimingCampusIds.remove(campusId);
      if (mounted) setState(() {});
    }
  }

  void _showMissingStations(_CampusProgress progress) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: Text(
          '${progress.campus.nameZh}・尚未探索',
          style: const TextStyle(color: AppColors.titleText),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: progress.missingStations.isEmpty
              ? const Text(
                  '所有站點都已探索。',
                  style: TextStyle(color: AppColors.bodyText),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: progress.missingStations.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      progress.missingStations[index].nameZh,
                      style: const TextStyle(color: AppColors.bodyText),
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('關閉'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(title: Text(widget.limitedTimeEventConfig.nameZh)),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.bodyText),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重新讀取'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        itemCount: _campusProgress.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _EventDescription(
              text: widget.limitedTimeEventConfig.descriptionZh,
              requiredProgressPercent: widget.config.requiredProgressPercent,
            );
          }
          final progress = _campusProgress[index - 1];
          return _CampusTile(
            progress: progress,
            claimed: _claimedCampusIds.contains(progress.campus.id),
            claiming: _claimingCampusIds.contains(progress.campus.id),
            onDetails: () => _showMissingStations(progress),
            onClaim: () => _claim(progress),
          );
        },
      ),
    );
  }

  String _readableError(Object error) {
    final message = error.toString().trim();
    return message.startsWith('Exception: ')
        ? message.substring('Exception: '.length)
        : message;
  }
}

class _CampusProgress {
  final _CampusDefinition campus;
  final int visitedCount;
  final List<Station> missingStations;
  final int requiredProgressPercent;

  const _CampusProgress({
    required this.campus,
    required this.visitedCount,
    required this.missingStations,
    required this.requiredProgressPercent,
  });

  factory _CampusProgress.fromStations({
    required _CampusDefinition campus,
    required List<Station> allStations,
    required Set<String> visitedStationIds,
    required int requiredProgressPercent,
  }) {
    final campusStations = allStations
        .where((station) => station.parentId == campus.parentId)
        .toList(growable: false);
    final missingStations =
        campusStations
            .where((station) => !visitedStationIds.contains(station.id))
            .toList(growable: false)
          ..sort((a, b) => a.nameZh.compareTo(b.nameZh));
    return _CampusProgress(
      campus: campus,
      visitedCount: campusStations.length - missingStations.length,
      missingStations: missingStations,
      requiredProgressPercent: requiredProgressPercent,
    );
  }

  int get totalCount => visitedCount + missingStations.length;
  int get remainingCount => missingStations.length;
  double get progress => totalCount == 0 ? 0 : visitedCount / totalCount;
  int get progressPercent => (progress * 100).floor();
  bool get canClaim =>
      totalCount > 0 &&
      visitedCount * 100 >= totalCount * requiredProgressPercent;
}

class _EventDescription extends StatelessWidget {
  final String text;
  final int requiredProgressPercent;

  const _EventDescription({
    required this.text,
    required this.requiredProgressPercent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x335C7896)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.explore_rounded, color: Color(0xFF86B9C8)),
              SizedBox(width: 9),
              Text(
                '活動說明',
                style: TextStyle(
                  color: AppColors.titleText,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            style: const TextStyle(
              color: AppColors.bodyText,
              fontSize: 15,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '只要進入站點就算完成該站點的探索，可以到「蒼穹-地表觀測站」查看已探索站點。\n\n探索進度達 $requiredProgressPercent% 即可領取獎勵',
            style: const TextStyle(
              color: Color(0xFFD1AD72),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CampusTile extends StatelessWidget {
  final _CampusProgress progress;
  final bool claimed;
  final bool claiming;
  final VoidCallback onDetails;
  final VoidCallback onClaim;

  const _CampusTile({
    required this.progress,
    required this.claimed,
    required this.claiming,
    required this.onDetails,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final reward = InventoryDictionary.get(progress.campus.rewardItemId);
    final buttonEnabled = progress.canClaim && !claimed && !claiming;

    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.cardBackground,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0x334B6570)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        leading: Container(
          width: 72,
          height: 72,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF171B20),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x335C7896)),
          ),
          child: Image.asset(
            reward.imagePath,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(
              Icons.inventory_2_outlined,
              color: AppColors.bodyText,
            ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                progress.campus.nameZh,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              onPressed: onDetails,
              tooltip: '查看尚未探索的站點',
              icon: const Icon(
                Icons.format_list_bulleted_rounded,
                color: Color(0xFF86B9C8),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                reward.nameZh,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFD1AD72),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress.progress.clamp(0, 1),
                  minHeight: 8,
                  backgroundColor: const Color(0xFF30343C),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF6E9B8F),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _ProgressNumber(
                      value: '${progress.visitedCount}',
                      label: '已探索',
                    ),
                  ),
                  Expanded(
                    child: _ProgressNumber(
                      value: '${progress.remainingCount}',
                      label: '未探索',
                    ),
                  ),
                  Expanded(
                    child: _ProgressNumber(
                      value: '${progress.progressPercent}%',
                      label: '進度',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: buttonEnabled ? onClaim : null,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF806544),
                  foregroundColor: AppColors.titleText,
                ),
                child: claiming
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        claimed
                            ? '已領取'
                            : progress.canClaim
                            ? '領取獎勵'
                            : '尚未達成',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressNumber extends StatelessWidget {
  final String value;
  final String label;

  const _ProgressNumber({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: AppColors.titleText,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: AppColors.bodyText, fontSize: 11),
        ),
      ],
    );
  }
}
