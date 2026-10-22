import 'dart:async';

import 'package:flutter/material.dart';

import '../materials/app_data.dart';
import '../materials/guardian_info.dart';
import '../limited_time_events/core/limited_time_event_manager.dart';
import '../limited_time_events/core/limited_time_event_reward.dart';
import '../services/achievement_service.dart';
import '../widgets/bgm_player.dart';
import 'bastet_rat_disaster_game.dart';
import 'regional_event_models.dart';
import 'regional_event_service.dart';
import 'thor_storm_outage_game.dart';

int calculateRegionalEventDisplayedScore({
  required Map<String, int> stageScores,
  required String currentStageId,
  required int currentScore,
}) {
  final committedScore = stageScores.values.fold(
    0,
    (sum, value) => sum + value,
  );
  return committedScore +
      (stageScores.containsKey(currentStageId) ? 0 : currentScore);
}

class RegionalEventGamePage extends StatefulWidget {
  final RegionalEventInstance event;
  final RegionalEventService service;
  final String stationName;

  const RegionalEventGamePage({
    super.key,
    required this.event,
    required this.service,
    required this.stationName,
  });

  @override
  State<RegionalEventGamePage> createState() => _RegionalEventGamePageState();
}

class _RegionalEventGamePageState extends State<RegionalEventGamePage>
    with WidgetsBindingObserver {
  Timer? _timer;
  Timer? _guardianLineTimer;
  int _stageIndex = 0;
  final Map<String, int> _stageScores = {};
  int _currentScore = 0;
  late int _remainingSeconds;
  bool _isActive = true;
  bool _isSubmitting = false;
  bool _isFinisherPlaying = false;
  bool _isTransitioning = false;
  bool _isAwaitingStageStart = true;
  bool _isStageBriefingVisible = false;
  late String _guardianLine;

  RegionalEventDefinition get _definition =>
      RegionalEventCatalog.definitionFor(widget.event.templateId) ??
      RegionalEventCatalog.bastet;
  RegionalEventRewardDefinition get _reward =>
      RegionalEventCatalog.rewardFor(widget.event.templateId);
  RegionalEventStageDefinition get _stage => _definition.stages[_stageIndex];
  bool get _isFinalStage => _stageIndex == _definition.stages.length - 1;

  String? get _eventBgmAsset {
    switch (_definition.gameType) {
      case 'thor_storm_restoration':
        return 'bgm/event_thor_bgm.mp3';
      case 'bastet_rat_purification':
        return 'bgm/event_bastet_bgm.mp3';
      default:
        return null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remainingSeconds = _stage.durationSeconds;
    _guardianLine = _stage.openingLine;
    _scheduleStageBriefing();
  }

  void _scheduleStageBriefing() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isAwaitingStageStart) _showStageBriefing();
    });
  }

  Future<void> _showStageBriefing() async {
    if (!mounted || !_isAwaitingStageStart || _isStageBriefingVisible) return;
    _isStageBriefingVisible = true;
    final shouldStart = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: const Color(0xFF1B1918),
          titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
          contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
          actionsPadding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
          title: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0x1F63D5CE),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0x5563D5CE)),
                ),
                child: Icon(_briefingIcon, color: const Color(0xFF70D5CE)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _stage.title,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${GuardianDictionary.get(_definition.guardianId).nameZh}的行動提示',
                      style: TextStyle(
                        color: const Color(0xFFE0C17C).withValues(alpha: .82),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _stage.goal,
                  style: const TextStyle(
                    color: Color(0xFFF0D796),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                _BriefingRow(
                  icon: Icons.touch_app_outlined,
                  label: '操作',
                  text: _stage.controls,
                ),
                const SizedBox(height: 9),
                _BriefingRow(
                  icon: Icons.auto_awesome_outlined,
                  label: '計分',
                  text: _stage.scoreGuide,
                ),
                const SizedBox(height: 13),
                Text(
                  '「${_stage.briefingLine}」',
                  style: const TextStyle(
                    color: Color(0xFFA9A39B),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('開始'),
              ),
            ),
          ],
        ),
      ),
    );
    _isStageBriefingVisible = false;
    if (!mounted || shouldStart != true) return;
    setState(() => _isAwaitingStageStart = false);
    _startTimer();
    _scheduleAutomaticGuardianLine();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isActive || _isSubmitting || _isTransitioning || !mounted) return;
      if (_remainingSeconds > 1) {
        setState(() => _remainingSeconds--);
      } else {
        _finishStage();
      }
    });
  }

  void _scheduleAutomaticGuardianLine() {
    _guardianLineTimer?.cancel();
    final stageId = _stage.id;
    final nextLine = _stage.briefingLine.trim();
    if (nextLine.isEmpty || nextLine == _guardianLine) return;
    _guardianLineTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted ||
          !_isActive ||
          _isAwaitingStageStart ||
          _isTransitioning ||
          _stage.id != stageId) {
        return;
      }
      setState(() => _guardianLine = nextLine);
    });
  }

  Future<void> _finishStage({bool objectiveCompleted = false}) async {
    if (_isTransitioning && !objectiveCompleted) return;
    _timer?.cancel();
    _guardianLineTimer?.cancel();
    _isTransitioning = true;
    _stageScores[_stage.id] = _currentScore;
    if (!_isFinalStage) {
      if (_stage.completionNarration.isNotEmpty) {
        await _showGuardianNarration(_stage.completionNarration);
        if (!mounted) return;
      }
      _moveTo(_stageIndex + 1);
      return;
    }
    if (objectiveCompleted && _totalScore >= _definition.completionScore) {
      await _claimReward();
    } else {
      await _showGentleFailure();
    }
  }

  int get _totalScore =>
      _stageScores.values.fold(0, (sum, value) => sum + value);

  int get _displayedScore => calculateRegionalEventDisplayedScore(
    stageScores: _stageScores,
    currentStageId: _stage.id,
    currentScore: _currentScore,
  );

  void _moveTo(int nextIndex) {
    if (!mounted) return;
    _timer?.cancel();
    _guardianLineTimer?.cancel();
    setState(() {
      _stageIndex = nextIndex;
      _currentScore = 0;
      _remainingSeconds = _stage.durationSeconds;
      _guardianLine = _stage.openingLine;
      _isTransitioning = false;
      _isAwaitingStageStart = true;
    });
    _scheduleStageBriefing();
  }

  Future<void> _showGuardianNarration(String line) {
    final guardian = GuardianDictionary.get(_definition.guardianId);
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1B1918),
        title: Text(guardian.nameZh),
        content: SingleChildScrollView(
          child: Text(
            '「$line」',
            style: const TextStyle(color: Color(0xFFD8D3CB), height: 1.55),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('繼續'),
          ),
        ],
      ),
    );
  }

  void _showGuardianFeedback(String line) {
    if (!mounted || line == _guardianLine) return;
    setState(() => _guardianLine = line);
  }

  Future<void> _claimReward() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _isFinisherPlaying = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    setState(() => _isFinisherPlaying = false);
    try {
      final result = await widget.service.completeEvent(
        eventId: widget.event.eventId,
        performanceScore: _totalScore.clamp(0, 100),
      );

      var limitedTimeEventRewards = const LimitedTimeEventRewardSummary();
      final userId = AppData.stationUser?.uid ?? '';
      if (!result.alreadyCompleted && userId.isNotEmpty) {
        AchievementService.trackProgress(
          achievementId: 'regional_event_complete_count',
          count: 1,
        );
        limitedTimeEventRewards = await LimitedTimeEventManager.instance
            .grantRegionalEventCompletionRewards(userId);
        await LimitedTimeEventManager.instance.recordSocialAction(
          action: LimitedTimeEventSocialAction.regionalAnomaly,
          userId: userId,
        );
      }

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1D1A18),
          title: Text(_definition.successTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  GuardianDictionary.get(_definition.guardianId).imagePath,
                  height: 150,
                ),
                const SizedBox(height: 12),
                Text(
                  '完成 ${widget.stationName} 突發事件',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  '「${_definition.successQuote}」——${GuardianDictionary.get(_definition.guardianId).nameZh}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFB9B2A8), height: 1.45),
                ),
                const SizedBox(height: 10),
                Text('站緣幣 ×${result.awardedCoins}'),
                if (result.receivedDrop)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${_reward.primaryDrop.name} ×1'),
                  ),
                if (limitedTimeEventRewards.sourceWasHandled)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      limitedTimeEventRewards.isNotEmpty
                          ? '活動素材：${limitedTimeEventRewards.displayText}'
                          : '活動素材：本次未獲得',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: limitedTimeEventRewards.isNotEmpty
                            ? const Color(0xFFE0C17C)
                            : const Color(0xFF9E978E),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('今日區域事件已完成'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('離開'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, result);
    } on RegionalEventException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      setState(() => _isSubmitting = false);
    }
  }

  Future<void> _showGentleFailure() async {
    _timer?.cancel();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1D1A18),
        title: Text(_definition.failureTitle),
        content: Text(_definition.failureMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('返回'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<bool> _confirmLeave() async {
    if (_isSubmitting) return false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF1D1A18),
            title: const Text('暫時離開？'),
            content: const Text('離開不會消耗今日事件參與次數，也不會產生獎勵。之後仍可重新開始。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('繼續'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('離開'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() => _isActive = state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed &&
        !_isAwaitingStageStart &&
        _guardianLine == _stage.openingLine) {
      _scheduleAutomaticGuardianLine();
    }
  }

  IconData get _briefingIcon => switch (_stage.id) {
    'find_mice' => Icons.pest_control_rodent_outlined,
    'repair_rifts' || 'repair_grid' => Icons.gesture_rounded,
    'calm_swarm' => Icons.music_note_rounded,
    'charge_spirit' => Icons.battery_charging_full_rounded,
    'defeat_giant' => Icons.thunderstorm_rounded,
    _ => Icons.auto_awesome_rounded,
  };

  void _onScoreChanged(int score) {
    if (!mounted || score == _currentScore) return;
    setState(() => _currentScore = score);
  }

  void _onFinaleStarted() {
    if (!mounted || _isTransitioning) return;
    setState(() => _isTransitioning = true);
  }

  Widget _buildGameBoard() {
    final seed = widget.event.eventId.codeUnits.fold(
      0,
      (value, element) => (value * 31 + element) & 0x7fffffff,
    );
    final paused = !_isActive || _isSubmitting || _isAwaitingStageStart;
    switch (_definition.gameType) {
      case 'bastet_rat_purification':
        return BastetRatDisasterGame(
          key: ValueKey('${_definition.gameType}_${_stage.id}'),
          stage: BastetGameStage.values[_stageIndex],
          seed: seed,
          paused: paused,
          onScoreChanged: _onScoreChanged,
          onFeedback: _showGuardianFeedback,
          onFinaleStarted: _onFinaleStarted,
          onStageCompleted: () => _finishStage(objectiveCompleted: true),
        );
      case 'thor_storm_restoration':
        return ThorStormOutageGame(
          key: ValueKey('${_definition.gameType}_${_stage.id}'),
          stage: ThorStormStage.values[_stageIndex],
          seed: seed,
          paused: paused,
          onScoreChanged: _onScoreChanged,
          onFeedback: _showGuardianFeedback,
          onFinaleStarted: _onFinaleStarted,
          onStageCompleted: () => _finishStage(objectiveCompleted: true),
        );
      default:
        return const Center(child: Text('這項事件尚未配置關卡。'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await _confirmLeave() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0C0C),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_eventBgmAsset case final assetPath?)
              BgmPlayer(
                key: ValueKey('regional_event_game_bgm_$assetPath'),
                assetPath: assetPath,
                volume: 0.55,
                replayDelay: Duration.zero,
                debugLog: false,
              ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () async {
                            if (await _confirmLeave() && context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                          icon: const Icon(Icons.close),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _stage.title,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _stage.instruction,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFAAA59D),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_remainingSeconds}s',
                          style: const TextStyle(
                            color: Color(0xFFE0C17C),
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          _definition.backgroundAsset,
                          fit: BoxFit.cover,
                        ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 360),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: _buildGameBoard(),
                        ),
                        Positioned(
                          right: -12,
                          bottom: 4,
                          width: 176,
                          height: 210,
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: .88,
                              child: Image.asset(
                                GuardianDictionary.get(
                                  _definition.guardianId,
                                ).imagePath,
                                fit: BoxFit.contain,
                                alignment: Alignment.bottomRight,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 12,
                          top: 14,
                          right: 72,
                          child: IgnorePointer(
                            child: _GuardianDialogueBubble(
                              guardianName: GuardianDictionary.get(
                                _definition.guardianId,
                              ).nameZh,
                              line: _guardianLine,
                            ),
                          ),
                        ),
                        if (!_isActive || _isSubmitting)
                          ColoredBox(
                            color: const Color(0x99000000),
                            child: Center(
                              child: _isFinisherPlaying
                                  ? TweenAnimationBuilder<double>(
                                      tween: Tween(begin: .72, end: 1.08),
                                      duration: const Duration(
                                        milliseconds: 1100,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      builder: (context, value, child) =>
                                          Transform.scale(
                                            scale: value,
                                            child: child,
                                          ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.bolt_rounded,
                                            color: Color(0xFFE6C66F),
                                            size: 76,
                                          ),
                                          SizedBox(height: 12),
                                          Text(
                                            _definition.finaleTitle,
                                            style: TextStyle(
                                              color: Color(0xFFF1D991),
                                              fontSize: 24,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          SizedBox(height: 5),
                                          Text(_definition.finaleMessage),
                                        ],
                                      ),
                                    )
                                  : _isSubmitting
                                  ? const Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircularProgressIndicator(),
                                        SizedBox(height: 12),
                                        Text('正在確認事件結果…'),
                                      ],
                                    )
                                  : const Text('已暫停'),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: _displayedScore.clamp(0, 100) / 100,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(8),
                            color: const Color(0xFF62C8C4),
                            backgroundColor: const Color(0xFF302B28),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text('${_displayedScore.clamp(0, 100)} / 100'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _guardianLineTimer?.cancel();
    super.dispose();
  }
}

class _GuardianDialogueBubble extends StatelessWidget {
  final String guardianName;
  final String line;

  const _GuardianDialogueBubble({
    required this.guardianName,
    required this.line,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Container(
        key: ValueKey(line),
        padding: const EdgeInsets.fromLTRB(13, 10, 13, 11),
        decoration: BoxDecoration(
          color: const Color(0xDD17191A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x6659CFC8)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x44000000),
              blurRadius: 12,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              guardianName,
              style: const TextStyle(
                color: Color(0xFFE4C980),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              line,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFE5E0D7),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BriefingRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String text;

  const _BriefingRow({
    required this.icon,
    required this.label,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: const Color(0xFF68CFC8)),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label　',
                  style: const TextStyle(
                    color: Color(0xFFDCC27F),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(text: text),
              ],
            ),
            style: const TextStyle(
              color: Color(0xFFD8D3CB),
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}
