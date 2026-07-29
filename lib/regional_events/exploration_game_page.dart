import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../materials/inventory_dictionary.dart';
import 'exploration_encounter_games.dart';
import 'exploration_models.dart';
import 'exploration_service.dart';
import 'regional_event_service.dart';

class ExplorationGamePage extends StatefulWidget {
  final ExplorationRunState run;
  final ExplorationService service;

  const ExplorationGamePage({
    super.key,
    required this.run,
    required this.service,
  });

  @override
  State<ExplorationGamePage> createState() => _ExplorationGamePageState();
}

class _ExplorationGamePageState extends State<ExplorationGamePage>
    with WidgetsBindingObserver {
  Timer? _encounterTimer;
  bool _showTutorial = true;
  bool _isCompletingEncounter = false;
  bool _isSettling = false;
  bool _isInteractionPaused = false;
  bool _allowPop = false;
  ExplorationResult? _result;
  String? _failureReason;
  String? _error;
  Map<String, int> _latestDrops = const {};
  String _latestCompletionFeedback = '';
  late int _remainingSeconds;

  ExplorationRunState get _run => widget.run;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remainingSeconds = _run.currentEncounter.durationSeconds;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _encounterTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted) setState(() => _isInteractionPaused = false);
      _startEncounterTimer();
    } else {
      _pauseEncounterTimer();
      if (mounted) setState(() => _isInteractionPaused = true);
    }
  }

  void _startEncounter() {
    if (!_showTutorial || _failureReason != null) return;
    setState(() => _showTutorial = false);
    _startEncounterTimer();
  }

  void _startEncounterTimer() {
    if (!mounted ||
        _showTutorial ||
        _failureReason != null ||
        _result != null ||
        _isCompletingEncounter ||
        _isSettling ||
        _encounterTimer?.isActive == true) {
      return;
    }
    _encounterTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _showTutorial || _isCompletingEncounter) return;
      if (_remainingSeconds > 1) {
        setState(() => _remainingSeconds -= 1);
      } else {
        _encounterTimer?.cancel();
        _failRun('環境在封鎖前未能穩定下來，本次暫存物資已遺失。');
      }
    });
  }

  void _pauseEncounterTimer() {
    _encounterTimer?.cancel();
    _encounterTimer = null;
  }

  Future<bool> _confirmExit() async {
    if (_result != null) return true;
    final shouldResumeTimer = !_showTutorial && _failureReason == null;
    _pauseEncounterTimer();
    setState(() => _isInteractionPaused = true);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF201E1C),
        title: const Text('確定撤離？'),
        content: const Text(
          '現在撤離將失去本次探索取得的全部素材。',
          style: TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('繼續探索'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('放棄並撤離'),
          ),
        ],
      ),
    );
    if (leave == true) _run.temporaryInventory.clear();
    if (leave != true && mounted) {
      setState(() => _isInteractionPaused = false);
      if (shouldResumeTimer) _startEncounterTimer();
    }
    return leave == true;
  }

  Future<void> _exit() async {
    if (await _confirmExit() && mounted) {
      setState(() => _allowPop = true);
      Navigator.pop(context);
    }
  }

  Future<void> _showTemporaryBag() {
    final shouldResumeTimer = !_showTutorial && _failureReason == null;
    _pauseEncounterTimer();
    setState(() => _isInteractionPaused = true);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1D201E),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .66,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Row(
                  children: [
                    Icon(Icons.backpack_rounded, color: Color(0xFF75C7BD)),
                    SizedBox(width: 10),
                    Text(
                      '暫存探索背包',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '只有完成最終區域並封存後，這些物資才會寫入正式背包。',
                  style: TextStyle(color: AppColors.bodyText, height: 1.45),
                ),
              ),
              const Divider(height: 24, color: Colors.white12),
              Flexible(
                child: _run.temporaryInventory.items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          '背包還是空的。先完成眼前的環境處理。',
                          style: TextStyle(color: AppColors.bodyText),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        itemCount: _run.temporaryInventory.items.length,
                        itemBuilder: (context, index) {
                          final entry = _run.temporaryInventory.items[index];
                          return _TemporaryItemTile(item: entry);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      if (!mounted) return;
      setState(() => _isInteractionPaused = false);
      if (shouldResumeTimer) _startEncounterTimer();
    });
  }

  Future<void> _completeEncounter() async {
    if (_isCompletingEncounter) return;
    _pauseEncounterTimer();
    setState(() => _isCompletingEncounter = true);
    final encounter = _run.currentEncounter;
    final dropTable = _run.map.dropTableFor(encounter);
    final drops = dropTable.roll(
      _run.seed ^ stableExplorationSeed(encounter.encounterId),
    );
    _run.temporaryInventory.addAll(
      drops,
      source: encounter,
      dropTable: dropTable,
    );
    setState(() {
      _latestDrops = drops;
      _latestCompletionFeedback = drops.isEmpty
          ? '${encounter.displayName}已完成；這次沒有掃描到可回收素材。'
          : encounter.completionFeedback;
    });
    if (!MediaQuery.disableAnimationsOf(context)) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
    }
    if (!mounted) return;
    if (_run.currentIndex + 1 >= _run.sequence.length) {
      _run.isCompleted = true;
      setState(() => _isCompletingEncounter = false);
      await _showCompletionDialog();
      return;
    }
    setState(() {
      _run.currentIndex += 1;
      _latestDrops = const {};
      _latestCompletionFeedback = '';
      _showTutorial = true;
      _isCompletingEncounter = false;
      _remainingSeconds = _run.currentEncounter.durationSeconds;
    });
  }

  Future<void> _showCompletionDialog() async {
    final shouldSettle = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1D211E),
        icon: const Icon(
          Icons.auto_awesome_rounded,
          color: Color(0xFFD7BD79),
          size: 36,
        ),
        title: Text('${_run.map.title}探索完成'),
        content: Text(
          '安全路線已建立，共找到 ${_run.temporaryInventory.totalQuantity} 份物資。現在封存後才會加入正式背包。',
          style: const TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('封存物資'),
          ),
        ],
      ),
    );
    if (shouldSettle == true) await _settle();
  }

  Future<void> _settle() async {
    if (_isSettling) return;
    setState(() {
      _isSettling = true;
      _error = null;
    });
    try {
      final result = await widget.service.settle(_run);
      if (!mounted) return;
      setState(() {
        _result = result;
        _isSettling = false;
      });
    } on RegionalEventException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isSettling = false;
      });
    }
  }

  void _failRun(String reason) {
    if (_failureReason != null || _result != null) return;
    _pauseEncounterTimer();
    _run.temporaryInventory.clear();
    setState(() => _failureReason = reason);
  }

  @override
  Widget build(BuildContext context) {
    if (_failureReason != null) {
      return _ExplorationFailureView(
        map: _run.map,
        reason: _failureReason!,
        onDone: () => Navigator.pop(context),
      );
    }
    if (_result != null) {
      return _ExplorationResultView(
        result: _result!,
        map: _run.map,
        onDone: () => Navigator.pop(context, _result),
      );
    }
    final encounter = _run.currentEncounter;
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmExit() && mounted) {
          setState(() => _allowPop = true);
          navigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0C0F0E),
        body: SafeArea(
          child: Column(
            children: [
              _ExplorationHud(
                map: _run.map,
                encounter: encounter,
                currentIndex: _run.currentIndex,
                totalStages: _run.sequence.length,
                bagCount: _run.temporaryInventory.totalQuantity,
                remainingSeconds: _remainingSeconds,
                onBag: _showTemporaryBag,
                onExit: _exit,
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ExplorationBackdrop(theme: _run.map.visualTheme),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      child: ExplorationEncounterGame(
                        key: ValueKey('${_run.runId}_${encounter.encounterId}'),
                        definition: encounter,
                        seed:
                            _run.playSeed ^
                            stableExplorationSeed(encounter.encounterId),
                        isActive:
                            !_showTutorial &&
                            !_isInteractionPaused &&
                            !_isCompletingEncounter,
                        onCompleted: _completeEncounter,
                        onFailed: _failRun,
                      ),
                    ),
                    if (_showTutorial)
                      _TutorialOverlay(
                        encounter: encounter,
                        onStart: _startEncounter,
                      ),
                    IgnorePointer(
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 260),
                        child: _latestDrops.isEmpty
                            ? const SizedBox.shrink()
                            : _DropBurst(
                                key: ValueKey(_latestDrops.toString()),
                                drops: _latestDrops,
                                feedback: _latestCompletionFeedback,
                              ),
                      ),
                    ),
                    if (_isSettling)
                      const ColoredBox(
                        color: Color(0xAA0B0D0C),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                  ],
                ),
              ),
              if (_error != null)
                Material(
                  color: const Color(0xFF442D2D),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: _settle,
                          child: const Text('重試封存'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExplorationHud extends StatelessWidget {
  final ExplorationMapDefinition map;
  final ExplorationEncounterDefinition encounter;
  final int currentIndex;
  final int totalStages;
  final int bagCount;
  final int remainingSeconds;
  final VoidCallback onBag;
  final VoidCallback onExit;

  const _ExplorationHud({
    required this.map,
    required this.encounter,
    required this.currentIndex,
    required this.totalStages,
    required this.bagCount,
    required this.remainingSeconds,
    required this.onBag,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: '撤離',
            onPressed: onExit,
            icon: const Icon(Icons.close_rounded),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  encounter.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          value: (currentIndex + 1) / totalStages,
                          backgroundColor: Colors.white10,
                          color:
                              map.visualTheme == ExplorationVisualTheme.forest
                              ? const Color(0xFF8DB58A)
                              : const Color(0xFF77BEBB),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${currentIndex + 1}/$totalStages',
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _ExplorationTimerBadge(seconds: remainingSeconds),
          const SizedBox(width: 2),
          Badge(
            isLabelVisible: bagCount > 0,
            label: Text('$bagCount'),
            child: IconButton(
              tooltip: '暫存背包',
              onPressed: onBag,
              icon: const Icon(Icons.backpack_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExplorationTimerBadge extends StatelessWidget {
  final int seconds;

  const _ExplorationTimerBadge({required this.seconds});

  @override
  Widget build(BuildContext context) {
    final urgent = seconds <= 10;
    return Semantics(
      label: '本關剩餘 $seconds 秒',
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: urgent ? const Color(0x553F2222) : const Color(0x332D3431),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: urgent ? const Color(0xFFB87870) : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.hourglass_bottom_rounded,
              size: 15,
              color: urgent ? const Color(0xFFD99488) : const Color(0xFFD7BD79),
            ),
            const SizedBox(width: 4),
            Text(
              '${seconds}s',
              style: TextStyle(
                color: urgent
                    ? const Color(0xFFE6A399)
                    : const Color(0xFFD7BD79),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExplorationBackdrop extends StatelessWidget {
  final ExplorationVisualTheme theme;

  const _ExplorationBackdrop({required this.theme});

  @override
  Widget build(BuildContext context) {
    final forest = theme == ExplorationVisualTheme.forest;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: forest
              ? const [Color(0xFF15211C), Color(0xFF0C1210)]
              : const [Color(0xFF1D1C1A), Color(0xFF0E1111)],
        ),
      ),
      child: CustomPaint(painter: _BackdropPainter(forest: forest)),
    );
  }
}

class _TutorialOverlay extends StatelessWidget {
  final ExplorationEncounterDefinition encounter;
  final VoidCallback onStart;

  const _TutorialOverlay({required this.encounter, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xC90B0D0C),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFF1A201E),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0x5578C4BA)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x44000000),
                    blurRadius: 24,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    encounter.displayName,
                    style: const TextStyle(
                      color: Color(0xFFD7BD79),
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    encounter.description,
                    style: const TextStyle(fontSize: 16, height: 1.5),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Icon(
                        Icons.hourglass_bottom_rounded,
                        color: Color(0xFFD7BD79),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '本區限時 ${encounter.durationSeconds} 秒；教學關閉後才開始倒數。',
                          style: const TextStyle(
                            color: Color(0xFFD7BD79),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.touch_app_rounded,
                        color: Color(0xFF79C9C0),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          encounter.tutorial,
                          style: const TextStyle(
                            color: AppColors.bodyText,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onStart,
                      icon: const Icon(Icons.explore_rounded),
                      label: const Text('開始處理'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ExplorationEncounterBoard extends StatefulWidget {
  final ExplorationEncounterDefinition definition;
  final int seed;
  final VoidCallback onCompleted;
  final ValueChanged<String> onFailed;

  const ExplorationEncounterBoard({
    super.key,
    required this.definition,
    required this.seed,
    required this.onCompleted,
    required this.onFailed,
  });

  @override
  State<ExplorationEncounterBoard> createState() =>
      _ExplorationEncounterBoardState();
}

class _ExplorationEncounterBoardState extends State<ExplorationEncounterBoard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final List<int> _tapOrder;
  late final List<bool> _conveyorGood;
  Offset? _dragStart;
  Offset _dragDelta = Offset.zero;
  int _progress = 0;
  int _mistakes = 0;
  String _feedback = '等待操作';

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    final random = math.Random(widget.seed);
    _tapOrder = List<int>.generate(
      widget.definition.completionTarget,
      (index) => index,
    )..shuffle(random);
    _conveyorGood = List<bool>.generate(
      widget.definition.completionTarget,
      (_) => random.nextBool(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = .5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _onPanStart(DragStartDetails details) {
    _dragStart = details.localPosition;
    _dragDelta = Offset.zero;
    setState(() => _feedback = '保持方向，繼續滑動');
  }

  void _onPanUpdate(DragUpdateDetails details) {
    _dragDelta += details.delta;
    if (mounted) setState(() {});
  }

  void _onPanEnd(DragEndDetails details) {
    if (_dragStart == null || _progress >= widget.definition.completionTarget) {
      return;
    }
    final distance = _dragDelta.distance;
    final expected = _expectedDirection(_progress);
    final normalized = distance == 0 ? Offset.zero : _dragDelta / distance;
    final agreement = normalized.dx * expected.dx + normalized.dy * expected.dy;
    final conveyor =
        widget.definition.interactionType ==
        ExplorationInteractionType.conveyorSort;
    if (widget.definition.interactionType ==
            ExplorationInteractionType.composite &&
        _progress == 1) {
      _dragStart = null;
      _dragDelta = Offset.zero;
      setState(() => _feedback = '這一步請輕觸中央微光節點');
      return;
    }
    final correct = conveyor
        ? distance > 45 &&
              ((_conveyorGood[_progress] && _dragDelta.dx > 0) ||
                  (!_conveyorGood[_progress] && _dragDelta.dx < 0))
        : distance > 54 && agreement > .42;
    _dragStart = null;
    _dragDelta = Offset.zero;
    if (correct) {
      _advance('操作成功，結構正在穩定');
    } else {
      _mistakes += 1;
      setState(() {
        _feedback = conveyor && _mistakes >= 2
            ? '光精靈已降低輸送帶速度；看清標記後再分類'
            : '方向稍有偏差，進度已保留，再試一次';
      });
      if (conveyor && _mistakes >= 4) {
        widget.onFailed('輸送帶的危險廢料累積過多，光精靈已切斷電源。');
      }
    }
  }

  void _onTap(TapUpDetails details, Size size) {
    final type = widget.definition.interactionType;
    if (type == ExplorationInteractionType.composite && _progress == 1) {
      final center = Offset(size.width / 2, size.height * .48);
      if ((details.localPosition - center).distance <= 76) {
        _advance('節點已接回，最後一道封鎖正在鬆動');
      } else {
        setState(() => _feedback = '請輕觸中央發光節點');
      }
      return;
    }
    if (type != ExplorationInteractionType.orderedTap &&
        type != ExplorationInteractionType.valveRouting) {
      return;
    }
    final positions = _nodePositions(size, widget.definition.completionTarget);
    var tapped = -1;
    for (var index = 0; index < positions.length; index++) {
      if ((positions[index] - details.localPosition).distance <= 46) {
        tapped = index;
        break;
      }
    }
    if (tapped < 0) {
      setState(() => _feedback = '請直接輕觸發光節點');
      return;
    }
    if (tapped == _tapOrder[_progress]) {
      _advance(
        type == ExplorationInteractionType.valveRouting
            ? '閥門已關閉，水壓更穩定了'
            : '順序正確，微光已通過節點',
      );
    } else {
      setState(() {
        _mistakes += 1;
        _progress = math.max(0, _progress - 1);
        _feedback = '順序不對，只退回一格；觀察脈動後再試';
      });
    }
  }

  void _advance(String feedback) {
    if (_progress >= widget.definition.completionTarget) return;
    setState(() {
      _progress += 1;
      _feedback = feedback;
    });
    if (_progress >= widget.definition.completionTarget) {
      widget.onCompleted();
    }
  }

  Offset _expectedDirection(int index) {
    if (widget.definition.interactionType ==
        ExplorationInteractionType.composite) {
      return const [Offset(1, 0), Offset(0, -1), Offset(-1, 0)][index % 3];
    }
    final directions = widget.definition.encounterId == 'tree_harvest'
        ? const [
            Offset(1, 0),
            Offset(-1, 0),
            Offset(1, 0),
            Offset(-1, 0),
            Offset(.7, .7),
          ]
        : const [
            Offset(.8, -.4),
            Offset(-.7, -.5),
            Offset(.9, .2),
            Offset(-.8, .3),
          ];
    return directions[index % directions.length];
  }

  List<Offset> _nodePositions(Size size, int count) {
    return List.generate(count, (index) {
      final x = size.width * (.24 + (index % 2) * .52);
      final y = size.height * (.30 + (index / math.max(1, count - 1)) * .40);
      return Offset(x, y);
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.definition.completionTarget;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          onTapUp: (details) => _onTap(details, size),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) => CustomPaint(
                    painter: _EncounterPainter(
                      definition: widget.definition,
                      progress: _progress,
                      target: target,
                      mistakes: _mistakes,
                      pulse: _pulse.value,
                      dragDelta: _dragDelta,
                      tapOrder: _tapOrder,
                      conveyorGood: _conveyorGood,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
                  decoration: BoxDecoration(
                    color: const Color(0xD9141816),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _feedback,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.bodyText,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '$_progress / $target',
                            style: const TextStyle(
                              color: Color(0xFFD7BD79),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: _progress / target,
                          backgroundColor: Colors.white10,
                          color:
                              widget.definition.visualTheme ==
                                  ExplorationVisualTheme.forest
                              ? const Color(0xFF8DB58A)
                              : const Color(0xFF70C7C0),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EncounterPainter extends CustomPainter {
  final ExplorationEncounterDefinition definition;
  final int progress;
  final int target;
  final int mistakes;
  final double pulse;
  final Offset dragDelta;
  final List<int> tapOrder;
  final List<bool> conveyorGood;

  const _EncounterPainter({
    required this.definition,
    required this.progress,
    required this.target,
    required this.mistakes,
    required this.pulse,
    required this.dragDelta,
    required this.tapOrder,
    required this.conveyorGood,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final forest = definition.visualTheme == ExplorationVisualTheme.forest;
    final glow = forest ? const Color(0xFF8DB58A) : const Color(0xFF72C8C1);
    final gold = const Color(0xFFD0AB5E);
    final center = Offset(size.width / 2, size.height * .44);
    final cardRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: size.width * .86,
        height: size.height * .58,
      ),
      const Radius.circular(28),
    );
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = forest ? const Color(0xB8192821) : const Color(0xB8262523),
    );
    canvas.drawRRect(
      cardRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = glow.withValues(alpha: .26 + pulse * .16),
    );

    switch (definition.interactionType) {
      case ExplorationInteractionType.orderedTap:
      case ExplorationInteractionType.valveRouting:
        _paintNodes(canvas, size, glow, gold);
      case ExplorationInteractionType.conveyorSort:
        _paintConveyor(canvas, size, glow);
      case ExplorationInteractionType.directionalSwipe:
      case ExplorationInteractionType.composite:
        _paintSwipeTarget(canvas, size, glow, gold, forest);
      default:
        _paintSwipeTarget(canvas, size, glow, gold, forest);
    }
  }

  void _paintNodes(Canvas canvas, Size size, Color glow, Color gold) {
    final positions = List.generate(target, (index) {
      final x = size.width * (.24 + (index % 2) * .52);
      final y = size.height * (.30 + (index / math.max(1, target - 1)) * .40);
      return Offset(x, y);
    });
    final line = Paint()
      ..color = glow.withValues(alpha: .34)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    for (var index = 1; index < positions.length; index++) {
      canvas.drawLine(positions[index - 1], positions[index], line);
    }
    for (var index = 0; index < positions.length; index++) {
      final completed = index < progress;
      final expected =
          progress < tapOrder.length && tapOrder[progress] == index;
      final radius =
          definition.interactionType == ExplorationInteractionType.valveRouting
          ? 37.0
          : 31.0;
      canvas.drawCircle(
        positions[index],
        radius + (expected ? pulse * 7 : 0),
        Paint()..color = (completed ? glow : gold).withValues(alpha: .20),
      );
      canvas.drawCircle(
        positions[index],
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = completed ? 7 : 4
          ..color = completed ? glow : gold,
      );
      if (definition.interactionType ==
          ExplorationInteractionType.valveRouting) {
        for (var spoke = 0; spoke < 4; spoke++) {
          final angle = math.pi / 2 * spoke + (completed ? math.pi / 4 : 0);
          canvas.drawLine(
            positions[index],
            positions[index] + Offset(math.cos(angle), math.sin(angle)) * 25,
            Paint()
              ..color = completed ? glow : gold
              ..strokeWidth = 5
              ..strokeCap = StrokeCap.round,
          );
        }
      } else {
        _text(
          canvas,
          completed ? '✓' : '${index + 1}',
          positions[index],
          completed ? glow : Colors.white70,
          18,
        );
      }
    }
  }

  void _paintConveyor(Canvas canvas, Size size, Color glow) {
    final belt = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * .52),
        width: size.width * .78,
        height: 100,
      ),
      const Radius.circular(22),
    );
    canvas.drawRRect(belt, Paint()..color = const Color(0xFF292725));
    final linePaint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 3;
    for (var x = belt.left + 16; x < belt.right; x += 34) {
      canvas.drawLine(
        Offset(x, belt.top + 10),
        Offset(x - 18, belt.bottom - 10),
        linePaint,
      );
    }
    final good = conveyorGood[progress.clamp(0, conveyorGood.length - 1)];
    final itemCenter =
        Offset(size.width / 2, size.height * .43) + dragDelta * .35;
    canvas.drawCircle(
      itemCenter,
      46 + pulse * 4,
      Paint()
        ..color = (good ? glow : const Color(0xFF8D625A)).withValues(
          alpha: .25,
        ),
    );
    canvas.drawCircle(
      itemCenter,
      34,
      Paint()..color = good ? const Color(0xFF557F77) : const Color(0xFF624A47),
    );
    _text(canvas, good ? '可用' : '警示', itemCenter, Colors.white, 14);
    _text(
      canvas,
      '← 排除',
      Offset(size.width * .22, size.height * .67),
      const Color(0xFFB77A72),
      14,
    );
    _text(
      canvas,
      '收集 →',
      Offset(size.width * .78, size.height * .67),
      glow,
      14,
    );
  }

  void _paintSwipeTarget(
    Canvas canvas,
    Size size,
    Color glow,
    Color gold,
    bool forest,
  ) {
    final objectRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * .48),
      width: size.width * .56,
      height: size.height * .34,
    );
    final objectPaint = Paint()
      ..color = forest ? const Color(0xFF3C4737) : const Color(0xFF49443E);
    if (definition.encounterId == 'tree_harvest' ||
        definition.encounterId == 'fiber_gathering' ||
        definition.encounterId == 'forest_heart_root') {
      canvas.drawRRect(
        RRect.fromRectAndRadius(objectRect, const Radius.circular(80)),
        objectPaint,
      );
      for (var index = 0; index < 5; index++) {
        final y = objectRect.top + 28 + index * (objectRect.height - 56) / 4;
        final path = Path()
          ..moveTo(objectRect.left + 20, y)
          ..quadraticBezierTo(
            objectRect.center.dx,
            y + (index.isEven ? 22 : -22),
            objectRect.right - 20,
            y,
          );
        canvas.drawPath(
          path,
          Paint()
            ..color = glow.withValues(alpha: .38)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4,
        );
      }
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(objectRect, const Radius.circular(18)),
        objectPaint,
      );
      for (var index = 0; index < 4; index++) {
        final x = objectRect.left + 30 + index * (objectRect.width - 60) / 3;
        canvas.drawLine(
          Offset(x, objectRect.top + 16),
          Offset(x - 28, objectRect.bottom - 16),
          Paint()
            ..color = Colors.black26
            ..strokeWidth = 8,
        );
      }
    }
    final direction = _directionFor(progress);
    final origin = objectRect.center;
    if (definition.interactionType == ExplorationInteractionType.composite &&
        progress == 1) {
      canvas.drawCircle(
        origin,
        52 + pulse * 10,
        Paint()..color = glow.withValues(alpha: .18),
      );
      canvas.drawCircle(
        origin,
        38,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..color = glow,
      );
      _text(canvas, '接回', origin, Colors.white, 15);
      _text(
        canvas,
        '輕觸中央微光節點',
        Offset(size.width / 2, objectRect.bottom + 42),
        Colors.white70,
        14,
      );
      return;
    }
    final length = math.min(size.width, size.height) * .15;
    final end = origin + direction * length;
    canvas.drawLine(
      origin,
      end,
      Paint()
        ..color = gold.withValues(alpha: .75 + pulse * .25)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    final angle = math.atan2(direction.dy, direction.dx);
    final arrow = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - math.cos(angle - .55) * 24,
        end.dy - math.sin(angle - .55) * 24,
      )
      ..lineTo(
        end.dx - math.cos(angle + .55) * 24,
        end.dy - math.sin(angle + .55) * 24,
      )
      ..close();
    canvas.drawPath(arrow, Paint()..color = gold);
    if (dragDelta != Offset.zero) {
      canvas.drawLine(
        origin,
        origin + dragDelta * .45,
        Paint()
          ..color = glow
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round,
      );
    }
    _text(
      canvas,
      definition.interactionType == ExplorationInteractionType.composite
          ? ['推開封鎖', '接回節點', '解除封印'][progress % 3]
          : '順著箭頭滑動',
      Offset(size.width / 2, objectRect.bottom + 42),
      Colors.white70,
      14,
    );
  }

  Offset _directionFor(int index) {
    if (definition.interactionType == ExplorationInteractionType.composite) {
      return const [Offset(1, 0), Offset(0, -1), Offset(-1, 0)][index % 3];
    }
    if (definition.encounterId == 'tree_harvest') {
      return const [
        Offset(1, 0),
        Offset(-1, 0),
        Offset(1, 0),
        Offset(-1, 0),
        Offset(.7, .7),
      ][index % 5];
    }
    return const [
      Offset(.8, -.4),
      Offset(-.7, -.5),
      Offset(.9, .2),
      Offset(-.8, .3),
    ][index % 4];
  }

  void _text(
    Canvas canvas,
    String value,
    Offset center,
    Color color,
    double fontSize,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _EncounterPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.pulse != pulse ||
      oldDelegate.dragDelta != dragDelta ||
      oldDelegate.mistakes != mistakes;
}

class _BackdropPainter extends CustomPainter {
  final bool forest;

  const _BackdropPainter({required this.forest});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = (forest ? const Color(0xFF78977A) : const Color(0xFF786E60))
          .withValues(alpha: .14);
    for (var index = 0; index < 9; index++) {
      final path = Path()
        ..moveTo(size.width * index / 8, 0)
        ..quadraticBezierTo(
          size.width * (.45 + (index % 3) * .08),
          size.height * .42,
          size.width * (1 - index / 10),
          size.height,
        );
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter oldDelegate) =>
      oldDelegate.forest != forest;
}

class _DropBurst extends StatelessWidget {
  final Map<String, int> drops;
  final String feedback;

  const _DropBurst({super.key, required this.drops, required this.feedback});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(28),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xEE20231F),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x88D4B96F)),
          boxShadow: const [
            BoxShadow(color: Color(0x5538A99B), blurRadius: 28),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              feedback,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.bodyText, height: 1.45),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: drops.entries
                  .map((entry) {
                    final item = InventoryDictionary.get(entry.key);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ExplorationItemImage(item: item, size: 28),
                        const SizedBox(width: 6),
                        Text(
                          '${item.nameZh} × ${entry.value}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    );
                  })
                  .toList(growable: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemporaryItemTile extends StatelessWidget {
  final TemporaryExplorationItem item;

  const _TemporaryItemTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final rarity = switch (item.rarity) {
      ExplorationRarity.common => '一般',
      ExplorationRarity.uncommon => '少見',
      ExplorationRarity.rare => '稀有',
    };
    return Card(
      color: const Color(0xFF252724),
      child: ListTile(
        leading: _ExplorationItemImage(item: item.item, size: 42),
        title: Text(item.item.nameZh),
        subtitle: Text(
          '$rarity · ${item.sources.join('、')}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          '× ${item.quantity}',
          style: const TextStyle(
            color: Color(0xFFD7BD79),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ExplorationFailureView extends StatelessWidget {
  final ExplorationMapDefinition map;
  final String reason;
  final VoidCallback onDone;

  const _ExplorationFailureView({
    required this.map,
    required this.reason,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  const Icon(
                    Icons.shield_moon_outlined,
                    color: Color(0xFF9AA8A1),
                    size: 62,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '${map.title}暫時封閉',
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '本次暫存物資已遺失，但不會消耗今日探索次數。稍作休息後可以重新進入。',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF7FC1B8),
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonal(
                      onPressed: onDone,
                      child: const Text('返回地圖'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExplorationResultView extends StatelessWidget {
  final ExplorationResult result;
  final ExplorationMapDefinition map;
  final VoidCallback onDone;

  const _ExplorationResultView({
    required this.result,
    required this.map,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  const Icon(
                    Icons.task_alt_rounded,
                    size: 66,
                    color: Color(0xFF78C7BD),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '${map.title}已封存',
                    style: const TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    result.alreadyClaimed
                        ? '這一場探索已經封存過，未重複加入素材。'
                        : '暫存物資已一次加入正式背包。',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 22),
                  for (final reward in result.rewards.entries)
                    Card(
                      color: const Color(0xFF211F1D),
                      child: ListTile(
                        leading: _ExplorationItemImage(
                          item: InventoryDictionary.get(reward.key),
                          size: 42,
                        ),
                        title: Text(InventoryDictionary.get(reward.key).nameZh),
                        trailing: Text(
                          '× ${reward.value}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    '今日剩餘探索 ${result.remainingCount} 次',
                    style: const TextStyle(color: AppColors.bodyText),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onDone,
                      child: const Text('返回區域事件'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExplorationItemImage extends StatelessWidget {
  final InventoryItemDef item;
  final double size;

  const _ExplorationItemImage({required this.item, required this.size});

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: const Color(0xFF33453F),
      child: Center(
        child: Icon(
          Icons.widgets_rounded,
          color: const Color(0xFF83C4B9),
          size: size * .55,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .24),
      child: SizedBox.square(
        dimension: size,
        child: item.imagePath.isEmpty
            ? fallback
            : Image.asset(
                item.imagePath,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      ),
    );
  }
}
