import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../materials/app_colors.dart';
import 'exploration_models.dart';

/// 共用輸入與生命週期，但每個互動類型都有獨立判定及繪製方式。
class ExplorationEncounterGame extends StatefulWidget {
  final ExplorationEncounterDefinition definition;
  final int seed;
  final bool isActive;
  final VoidCallback onCompleted;
  final ValueChanged<String> onFailed;

  const ExplorationEncounterGame({
    super.key,
    required this.definition,
    required this.seed,
    this.isActive = true,
    required this.onCompleted,
    required this.onFailed,
  });

  @override
  State<ExplorationEncounterGame> createState() =>
      _ExplorationEncounterGameState();
}

class _ExplorationEncounterGameState extends State<ExplorationEncounterGame>
    with TickerProviderStateMixin {
  late final AnimationController _motion;
  late final AnimationController _timberImpact;
  late final Listenable _mechanicAnimation;
  late final List<int> _latchOrder;
  late final List<bool> _sortingSequence;
  late final List<int> _ringTurns;
  late final List<int> _cargoWeights;
  late final int _cargoTargetWeight;
  late final List<bool> _canopyLit;
  late final List<Offset> _canopyNodeJitter;
  late final List<double> _sealCenters;
  late final List<Offset> _timberDirections;
  late final List<Offset> _rootNodeFactors;
  late final List<({Offset first, Offset second, Offset control})> _rootRoutes;
  late final List<Offset> _heartLeafFactors;
  late final List<Offset> _heartRelayFactors;
  late final List<Offset> _heartHazardFactors;
  final Set<int> _linkedRootPairs = {};
  final Map<int, List<Offset>> _completedRootPaths = {};
  final List<Offset> _activeRootPath = [];
  final Set<int> _selectedCargo = {};
  final Set<int> _restoredHeartLeaves = {};
  final Set<int> _activatedHeartRelays = {};

  int _progress = 0;
  int _mistakes = 0;
  int _sortingLostCount = 0;
  int? _activeRoot;
  Offset? _pointer;
  Offset _panDelta = Offset.zero;
  DateTime? _heartHoldStartedAt;
  Timer? _heartChargeTimer;
  Timer? _latchSequenceTimer;
  Timer? _sortingRestartTimer;
  bool _heartCharged = false;
  bool _latchAcceptingInput = false;
  bool _sortingDragArmed = false;
  bool _sortingHandlingMiss = false;
  int _latchRound = 1;
  int _latchInputIndex = 0;
  int? _latchPreviewIndex;
  int _canopyMoves = 0;
  String _feedback = '等待操作';
  bool _didComplete = false;

  ExplorationInteractionType get _type => widget.definition.interactionType;
  int get _target => widget.definition.completionTarget;

  @override
  void initState() {
    super.initState();
    final random = math.Random(widget.seed);
    final generatedLatchOrder = <int>[];
    for (var index = 0; index < _target; index++) {
      var next = random.nextInt(4);
      if (index > 0 && next == generatedLatchOrder.last) {
        next = (next + 1 + random.nextInt(3)) % 4;
      }
      generatedLatchOrder.add(next);
    }
    _latchOrder = List.unmodifiable(generatedLatchOrder);
    _sortingSequence = List<bool>.generate(_target, (_) => random.nextBool());
    _ringTurns = List<int>.generate(3, (_) => 1 + random.nextInt(3));
    final weightPool = List<int>.generate(8, (index) => index + 2)
      ..shuffle(random);
    _cargoWeights = weightPool.take(6).toList(growable: false);
    final guaranteedSolution = List<int>.generate(
      _cargoWeights.length,
      (i) => i,
    )..shuffle(random);
    _cargoTargetWeight = guaranteedSolution
        .take(_target)
        .fold(0, (sum, index) => sum + _cargoWeights[index]);
    _canopyLit = List<bool>.filled(9, true);
    final canopyScramble = List<int>.generate(9, (index) => index)
      ..shuffle(random);
    for (final index in canopyScramble.take(4)) {
      _toggleCanopyState(index);
    }
    if (_canopyLit.every((lit) => lit)) {
      _toggleCanopyState(canopyScramble.first);
    }
    _canopyNodeJitter = List.generate(
      9,
      (_) => Offset(
        (random.nextDouble() - .5) * .036,
        (random.nextDouble() - .5) * .026,
      ),
    );
    _sealCenters = List<double>.generate(
      7,
      (index) => .08 + index * .14 + (random.nextDouble() - .5) * .025,
      growable: false,
    )..shuffle(random);
    final timberDirectionPool = <Offset>[
      const Offset(1, 0),
      const Offset(-1, 0),
      const Offset(.72, .70),
      const Offset(-.72, .70),
      const Offset(0, 1),
    ]..shuffle(random);
    _timberDirections = timberDirectionPool
        .take(_target.clamp(1, timberDirectionPool.length))
        .toList(growable: false);
    _rootRoutes = _generateRootRoutes(random);
    _rootNodeFactors = [
      for (final route in _rootRoutes) ...[route.first, route.second],
    ];
    _heartLeafFactors = _generateSeparatedFactors(
      random,
      count: 5,
      minX: .14,
      maxX: .86,
      minY: .13,
      maxY: .39,
      minimumDistance: .17,
    );
    _heartRelayFactors = _generatePolarFactors(
      random,
      count: 4,
      center: const Offset(.50, .52),
      minRadius: .17,
      maxRadius: .22,
    );
    _heartHazardFactors = _generateHeartHazards(
      random,
      occupied: [..._heartLeafFactors, ..._heartRelayFactors],
    );
    if (_type == ExplorationInteractionType.canopyResonance) {
      _progress = _canopyLit.where((lit) => lit).length;
      _feedback = '觀察相鄰葉脈，讓九枚葉片同時發亮';
    }
    _motion =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 2400),
          )
          ..addListener(_handleSortingMotion)
          ..repeat();
    _timberImpact = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _mechanicAnimation = Listenable.merge([_motion, _timberImpact]);
    if (_type == ExplorationInteractionType.latchSequence && widget.isActive) {
      _startLatchPreview();
    }
  }

  @override
  void didUpdateWidget(covariant ExplorationEncounterGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) {
      return;
    }
    if (_type == ExplorationInteractionType.latchSequence) {
      if (widget.isActive) {
        _startLatchPreview();
      } else {
        _latchSequenceTimer?.cancel();
        _latchAcceptingInput = false;
        _latchPreviewIndex = null;
      }
    }
    if (_type == ExplorationInteractionType.salvageSorting) {
      if (widget.isActive) {
        _restartSortingTrack();
      } else {
        _sortingRestartTimer?.cancel();
        _motion.stop();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = .5;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _heartChargeTimer?.cancel();
    _latchSequenceTimer?.cancel();
    _sortingRestartTimer?.cancel();
    _motion.dispose();
    _timberImpact.dispose();
    super.dispose();
  }

  List<({Offset first, Offset second, Offset control})> _generateRootRoutes(
    math.Random random,
  ) {
    for (var layoutAttempt = 0; layoutAttempt < 180; layoutAttempt++) {
      final points = <Offset>[];
      for (
        var pointAttempt = 0;
        pointAttempt < 240 && points.length < 6;
        pointAttempt++
      ) {
        final candidate = Offset(
          .12 + random.nextDouble() * .76,
          .20 + random.nextDouble() * .50,
        );
        if ((candidate - const Offset(.5, .51)).distance < .22) continue;
        if (points.any((point) => (point - candidate).distance < .17)) {
          continue;
        }
        points.add(candidate);
      }
      if (points.length < 6) continue;

      // 節點座標完全由 seed 隨機產生；以鄰近配對降低無解交叉，
      // 再用每組中央污染迫使玩家畫曲線繞行。
      points.sort((a, b) => a.dx.compareTo(b.dx));
      final routes = <({Offset first, Offset second, Offset control})>[];
      var valid = true;
      for (var pair = 0; pair < 3; pair++) {
        final first = points[pair * 2];
        final second = points[pair * 2 + 1];
        if ((first - second).distance < .23 ||
            _normalizedSegmentDistance(const Offset(.5, .51), first, second) <
                .21) {
          valid = false;
          break;
        }
        final midpoint = Offset.lerp(first, second, .5)!;
        final direction = second - first;
        final perpendicular = Offset(-direction.dy, direction.dx);
        final normalized = perpendicular / perpendicular.distance;
        final bend =
            (.13 + random.nextDouble() * .08) * (random.nextBool() ? 1 : -1);
        final control = Offset(
          (midpoint.dx + normalized.dx * bend).clamp(.09, .91),
          (midpoint.dy + normalized.dy * bend).clamp(.12, .84),
        );
        routes.add((first: first, second: second, control: control));
      }
      if (!valid) continue;

      final midpoints = [
        for (final route in routes) Offset.lerp(route.first, route.second, .5)!,
      ];
      if ((midpoints[0] - midpoints[1]).distance < .16 ||
          (midpoints[0] - midpoints[2]).distance < .16 ||
          (midpoints[1] - midpoints[2]).distance < .16) {
        continue;
      }
      routes.shuffle(random);
      return List.unmodifiable(routes);
    }

    // 極端 seed 的安全後備仍保證三組可解，實際只會在拒絕採樣失敗時使用。
    return const [
      (
        first: Offset(.13, .23),
        second: Offset(.28, .68),
        control: Offset(.08, .51),
      ),
      (
        first: Offset(.40, .18),
        second: Offset(.61, .69),
        control: Offset(.31, .53),
      ),
      (
        first: Offset(.73, .67),
        second: Offset(.88, .25),
        control: Offset(.94, .49),
      ),
    ];
  }

  List<Offset> _generateSeparatedFactors(
    math.Random random, {
    required int count,
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
    required double minimumDistance,
  }) {
    final result = <Offset>[];
    for (var attempt = 0; attempt < 240 && result.length < count; attempt++) {
      final candidate = Offset(
        minX + random.nextDouble() * (maxX - minX),
        minY + random.nextDouble() * (maxY - minY),
      );
      if (result.any(
        (point) => (point - candidate).distance < minimumDistance,
      )) {
        continue;
      }
      result.add(candidate);
    }
    while (result.length < count) {
      final index = result.length;
      result.add(
        Offset(
          minX + (maxX - minX) * ((index + .5) / count),
          index.isEven ? minY : maxY,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  List<Offset> _generatePolarFactors(
    math.Random random, {
    required int count,
    required Offset center,
    required double minRadius,
    required double maxRadius,
    double angleOffset = 0,
  }) {
    final startAngle = random.nextDouble() * math.pi * 2 + angleOffset;
    return List.unmodifiable([
      for (var index = 0; index < count; index++)
        center +
            Offset(
                  math.cos(startAngle + math.pi * 2 * index / count),
                  math.sin(startAngle + math.pi * 2 * index / count),
                ) *
                (minRadius + random.nextDouble() * (maxRadius - minRadius)),
    ]);
  }

  List<Offset> _generateHeartHazards(
    math.Random random, {
    required List<Offset> occupied,
  }) {
    final hazards = <Offset>[];
    for (var attempt = 0; attempt < 180 && hazards.length < 3; attempt++) {
      final candidate = Offset(
        .18 + random.nextDouble() * .64,
        .22 + random.nextDouble() * .48,
      );
      if ((candidate - const Offset(.50, .56)).distance < .13 ||
          occupied.any((point) => (point - candidate).distance < .13) ||
          hazards.any((point) => (point - candidate).distance < .17)) {
        continue;
      }
      hazards.add(candidate);
    }
    const fallback = [Offset(.28, .47), Offset(.72, .47), Offset(.50, .31)];
    for (final candidate in fallback) {
      if (hazards.length >= 3) break;
      if (occupied.any((point) => (point - candidate).distance < .11) ||
          hazards.any((point) => (point - candidate).distance < .14)) {
        continue;
      }
      hazards.add(candidate);
    }
    return List.unmodifiable(hazards);
  }

  double _normalizedSegmentDistance(Offset point, Offset start, Offset end) {
    final segment = end - start;
    final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
    if (lengthSquared == 0) return (point - start).distance;
    final projection =
        (((point - start).dx * segment.dx + (point - start).dy * segment.dy) /
                lengthSquared)
            .clamp(0.0, 1.0);
    return (point - (start + segment * projection)).distance;
  }

  void _handleSortingMotion() {
    if (_type != ExplorationInteractionType.salvageSorting ||
        !widget.isActive ||
        _didComplete ||
        _sortingDragArmed ||
        _sortingHandlingMiss ||
        _motion.value < .985) {
      return;
    }
    _sortingHandlingMiss = true;
    _motion.stop();
    _sortingLostCount += 1;
    HapticFeedback.mediumImpact();
    if (mounted) {
      setState(() {
        _feedback = _sortingLostCount >= 5
            ? '已有 5 件物資墜出輸送帶，分流系統停止'
            : '物資從底端墜落，已遺失 $_sortingLostCount / 5';
      });
    }
    if (_sortingLostCount >= 5) {
      widget.onFailed('已有 5 件物資未及時分流並墜出軌道，本次回收失敗。');
      return;
    }
    _sortingRestartTimer?.cancel();
    _sortingRestartTimer = Timer(const Duration(milliseconds: 360), () {
      if (mounted && widget.isActive && !_didComplete) {
        _restartSortingTrack();
      }
    });
  }

  void _advance(String feedback) {
    if (_didComplete) return;
    setState(() {
      _progress = math.min(_target, _progress + 1);
      _feedback = feedback;
    });
    if (_progress >= _target) {
      _didComplete = true;
      widget.onCompleted();
    }
  }

  void _tap(TapUpDetails details, Size size) {
    if (_didComplete) return;
    switch (_type) {
      case ExplorationInteractionType.cargoBalancing:
        _tapCargoBalance(details.localPosition, size);
      case ExplorationInteractionType.canopyResonance:
        _tapCanopy(details.localPosition, size);
      case ExplorationInteractionType.rootNetwork:
        _tapRootNode(details.localPosition, size);
      case ExplorationInteractionType.latchSequence:
        _tapLatch(details.localPosition, size);
      case ExplorationInteractionType.signalCalibration:
        _tapSignalRing(details.localPosition, size);
      case ExplorationInteractionType.sealSynchronization:
        _tapSealScanner();
      default:
        setState(() => _feedback = '這個區域需要滑動或拖曳操作');
    }
  }

  void _tapRootNode(Offset point, Size size) {
    final node = _nearestIndex(point, _rootNodes(size), radius: 44);
    if (node == null) {
      setState(() => _feedback = '請從彩色連接點開始畫線');
      return;
    }
    if (_removeCompletedRootPair(node ~/ 2)) return;
    setState(() => _feedback = '按住這個連接點，繞過污染後拖到同色另一端');
  }

  void _tapCanopy(Offset point, Size size) {
    final tapped = _nearestIndex(point, _canopyNodes(size), radius: 44);
    if (tapped == null) {
      setState(() => _feedback = '請輕觸一枚葉片');
      return;
    }
    _toggleCanopyState(tapped);
    final litCount = _canopyLit.where((lit) => lit).length;
    setState(() {
      _canopyMoves += 1;
      _progress = litCount;
      _feedback = litCount == _target
          ? '九枚葉脈已形成完整共鳴'
          : '目前亮起 $litCount 枚；再判讀相鄰葉片的變化';
    });
    if (litCount == _target && !_didComplete) {
      _didComplete = true;
      widget.onCompleted();
    }
  }

  void _toggleCanopyState(int index) {
    final row = index ~/ 3;
    final column = index % 3;
    for (final offset in const [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]) {
      final nextRow = row + offset.$1;
      final nextColumn = column + offset.$2;
      if (nextRow < 0 || nextRow >= 3 || nextColumn < 0 || nextColumn >= 3) {
        continue;
      }
      final nextIndex = nextRow * 3 + nextColumn;
      _canopyLit[nextIndex] = !_canopyLit[nextIndex];
    }
  }

  void _tapCargoBalance(Offset point, Size size) {
    final tapped = _nearestIndex(point, _cargoCenters(size), radius: 52);
    if (tapped == null) {
      setState(() => _feedback = '請輕觸任一貨箱查看配重');
      return;
    }

    if (_selectedCargo.contains(tapped)) {
      setState(() {
        _selectedCargo.remove(tapped);
        _progress = _selectedCargo.length;
        _feedback = '已卸下 ${_cargoWeights[tapped]} 格貨箱，可重新調整組合';
      });
      return;
    }
    if (_selectedCargo.length >= _target) {
      setState(() => _feedback = '升降台已放滿三箱，先取消一箱再更換');
      return;
    }

    _selectedCargo.add(tapped);
    final total = _selectedCargo.fold(
      0,
      (sum, index) => sum + _cargoWeights[index],
    );
    setState(() {
      _progress = _selectedCargo.length;
      if (_selectedCargo.length < _target) {
        _feedback = '已放上 ${_selectedCargo.length} / $_target 箱，繼續判斷整體配重';
      } else if (total == _cargoTargetWeight) {
        _feedback = '配重吻合，升降台已穩定';
      } else {
        _feedback = '配重未吻合，取消一箱重新組合';
      }
    });

    if (_selectedCargo.length == _target &&
        total == _cargoTargetWeight &&
        !_didComplete) {
      _didComplete = true;
      widget.onCompleted();
    }
  }

  void _tapLatch(Offset point, Size size) {
    if (!_latchAcceptingInput) {
      setState(() => _feedback = '先觀察卡榫閃動，播放結束後再輸入');
      return;
    }
    final nodes = _latchNodes(size);
    final tapped = _nearestIndex(point, nodes, radius: 42);
    if (tapped == null) {
      setState(() => _feedback = '請直接輕觸金屬卡榫');
      return;
    }
    if (tapped == _latchOrder[_latchInputIndex]) {
      _latchInputIndex += 1;
      if (_latchInputIndex < _latchRound) {
        setState(() {
          _feedback = '輸入 $_latchInputIndex / $_latchRound';
        });
        return;
      }
      _latchAcceptingInput = false;
      _progress = _latchRound;
      if (_latchRound >= _target) {
        setState(() => _feedback = '六步記憶序列完全吻合');
        _didComplete = true;
        widget.onCompleted();
        return;
      }
      setState(() {
        _feedback = '本輪正確，下一輪增加一步';
        _latchRound += 1;
        _latchInputIndex = 0;
      });
      _scheduleLatchReplay();
    } else {
      setState(() {
        _latchAcceptingInput = false;
        _latchInputIndex = 0;
        _feedback = '順序不符；已完成輪次保留，準備重播本輪';
      });
      _scheduleLatchReplay();
    }
  }

  void _scheduleLatchReplay() {
    _latchSequenceTimer?.cancel();
    _latchSequenceTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted && widget.isActive && !_didComplete) _startLatchPreview();
    });
  }

  void _startLatchPreview() {
    _latchSequenceTimer?.cancel();
    _latchAcceptingInput = false;
    _latchInputIndex = 0;
    var phase = 0;
    setState(() {
      _latchPreviewIndex = _latchOrder.first;
      _feedback = '觀察 $_latchRound 步卡榫序列';
    });
    _latchSequenceTimer = Timer.periodic(const Duration(milliseconds: 430), (
      timer,
    ) {
      if (!mounted || !widget.isActive || _didComplete) {
        timer.cancel();
        return;
      }
      phase += 1;
      if (phase >= _latchRound * 2) {
        timer.cancel();
        setState(() {
          _latchPreviewIndex = null;
          _latchAcceptingInput = true;
          _feedback = '輪到你：依序輸入 $_latchRound 步';
        });
        return;
      }
      setState(() {
        _latchPreviewIndex = phase.isEven ? _latchOrder[phase ~/ 2] : null;
      });
    });
  }

  void _tapSignalRing(Offset point, Size size) {
    final center = Offset(size.width / 2, size.height * .45);
    final distance = (point - center).distance;
    final radii = [62.0, 96.0, 130.0];
    int? ringIndex;
    var nearest = double.infinity;
    for (var index = 0; index < radii.length; index++) {
      final delta = (distance - radii[index]).abs();
      if (delta < nearest && delta <= 25) {
        nearest = delta;
        ringIndex = index;
      }
    }
    if (ringIndex == null) {
      setState(() => _feedback = '請輕觸任一訊號環');
      return;
    }
    setState(() {
      _ringTurns[ringIndex!] = (_ringTurns[ringIndex] + 1) % 8;
      _progress = _ringTurns.where((turns) => turns == 0).length;
      _feedback = _ringTurns[ringIndex] == 0
          ? '第 ${ringIndex + 1} 層已對齊'
          : '訊號環旋轉了一格';
    });
    if (_progress >= _target && !_didComplete) {
      _didComplete = true;
      widget.onCompleted();
    }
  }

  void _tapSealScanner() {
    if (_didComplete) return;
    final scanner = _motion.value;
    int? matchedIndex;
    var nearestDistance = double.infinity;
    for (var index = _progress; index < _sealCenters.length; index++) {
      final distance = (scanner - _sealCenters[index]).abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        matchedIndex = index;
      }
    }
    // 判定略寬於細金色區域，吸收手指落下與畫面更新間的時間差。
    if (matchedIndex != null && nearestDistance <= .06) {
      final matchedCenter = _sealCenters[matchedIndex];
      _sealCenters[matchedIndex] = _sealCenters[_progress];
      _sealCenters[_progress] = matchedCenter;
      _advance('這枚封存印記已鎖定，可等待任一金色區域');
      return;
    }
    setState(() => _feedback = '掃描波尚未進入金色區域，等待任一區域再輕觸');
  }

  void _panStart(DragStartDetails details, Size size) {
    _pointer = details.localPosition;
    _panDelta = Offset.zero;
    if (_type == ExplorationInteractionType.salvageSorting) {
      final parcelCenter = Offset(
        size.width * .50,
        size.height * (.14 + _motion.value * .66),
      );
      _sortingDragArmed = (details.localPosition - parcelCenter).distance <= 72;
      if (_sortingDragArmed) {
        _motion.stop();
        _feedback = '已抓住殘骸，依掃描顏色向正確方向滑動';
      } else {
        _feedback = '請從軌道上移動中的殘骸開始滑動';
      }
    }
    if (_type == ExplorationInteractionType.rootNetwork) {
      _activeRoot = _nearestIndex(
        details.localPosition,
        _rootNodes(size),
        radius: 38,
      );
      _activeRootPath.clear();
      final activeRoot = _activeRoot;
      if (activeRoot != null &&
          _removeCompletedRootPair(activeRoot ~/ 2, notify: false)) {
        _activeRoot = null;
        _feedback = '原有菌絲已拆除，再次從端點拖曳即可重畫';
      } else if (activeRoot != null) {
        _activeRootPath.add(_rootNodes(size)[activeRoot]);
        _feedback = '保持手指接觸，沿安全空隙自由畫線';
      } else {
        _feedback = '必須從彩色連接點開始畫線';
      }
    }
    setState(() {});
  }

  void _panUpdate(DragUpdateDetails details, Size size) {
    final previous = _pointer ?? details.localPosition;
    _pointer = details.localPosition;
    if (_type == ExplorationInteractionType.salvageSorting &&
        !_sortingDragArmed) {
      setState(() {});
      return;
    }
    _panDelta += details.delta;
    if (_type == ExplorationInteractionType.rootNetwork) {
      _updateRootDrawing(previous, details.localPosition, size);
    }
    switch (_type) {
      case ExplorationInteractionType.obstacleRouting:
        _updateOrderedPath(
          previous,
          details.localPosition,
          _cargoCheckpoints(size),
          threshold: 35,
          successFeedback: '安全節點已確認',
        );
      default:
        setState(() {});
    }
  }

  void _updateOrderedPath(
    Offset from,
    Offset to,
    List<Offset> points, {
    required double threshold,
    required String successFeedback,
  }) {
    while (_progress < points.length - 1) {
      final next = points[_progress + 1];
      if (_segmentDistance(next, from, to) > threshold) break;
      _advance(successFeedback);
    }
  }

  void _panEnd(DragEndDetails details, Size size) {
    if (_didComplete) return;
    switch (_type) {
      case ExplorationInteractionType.salvageSorting:
        _finishSortingSwipe();
      case ExplorationInteractionType.timberGuidance:
        _finishTimberSwipe();
      case ExplorationInteractionType.rootNetwork:
        if (_activeRoot != null) _finishRootLink(size);
      case ExplorationInteractionType.obstacleRouting:
        if (_progress < _target) {
          setState(() => _feedback = '進度已保留，從目前亮起的節點繼續');
        }
      default:
        break;
    }
    _pointer = null;
    _panDelta = Offset.zero;
    _sortingDragArmed = false;
    _activeRoot = null;
    _activeRootPath.clear();
    if (mounted) setState(() {});
  }

  void _panCancel() {
    if (_type == ExplorationInteractionType.rootNetwork &&
        _activeRootPath.isNotEmpty) {
      setState(() {
        _activeRoot = null;
        _activeRootPath.clear();
        _pointer = null;
        _feedback = '手指離開畫面，目前尚未完成的菌絲已取消';
      });
      return;
    }
    _pointer = null;
    _panDelta = Offset.zero;
    _activeRoot = null;
    if (_sortingDragArmed) {
      _sortingDragArmed = false;
      _restartSortingTrack();
    }
  }

  void _finishSortingSwipe() {
    if (!_sortingDragArmed) {
      setState(() => _feedback = '沒有抓到殘骸，請從移動中的物件開始滑動');
      return;
    }
    if (_panDelta.distance < 48) {
      setState(() => _feedback = '滑動距離太短，掃描結果仍保持在畫面上');
      _restartSortingTrack();
      return;
    }
    final shouldGoRight = _sortingSequence[_progress];
    final correct =
        (shouldGoRight && _panDelta.dx > 0) ||
        (!shouldGoRight && _panDelta.dx < 0);
    if (correct) {
      _advance(shouldGoRight ? '穩定物件已送入回收區' : '危險殘骸已安全排除');
      if (!_didComplete) _restartSortingTrack();
      return;
    }
    _mistakes += 1;
    setState(() {
      _feedback = _mistakes >= 2 ? '分流方向相反；光精靈已明顯降低輸送速度' : '分流方向相反，這一件會重新掃描';
    });
    _restartSortingTrack();
  }

  void _restartSortingTrack() {
    if (_didComplete || !widget.isActive) return;
    _sortingRestartTimer?.cancel();
    _sortingHandlingMiss = false;
    _motion.duration = Duration(
      milliseconds: _mistakes >= 2 || _sortingLostCount >= 2 ? 4100 : 2600,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion
        ..stop()
        ..value = .34;
      return;
    }
    _motion
      ..value = 0
      ..repeat();
  }

  void _finishTimberSwipe() {
    if (_panDelta.distance < 55) {
      setState(() => _feedback = '切口太短，沿木紋再滑一次');
      return;
    }
    final expected = _timberDirections[_progress % _timberDirections.length];
    final actual = _panDelta / _panDelta.distance;
    final agreement = actual.dx * expected.dx + actual.dy * expected.dy;
    if (agreement >= .48) {
      if (_progress == _target - 1) {
        HapticFeedback.heavyImpact();
        setState(() {
          _progress = _target;
          _feedback = '方向確認，枯木正倒向安全空地';
          _didComplete = true;
        });
        unawaited(_playTimberFall());
      } else {
        HapticFeedback.lightImpact();
        unawaited(_timberImpact.forward(from: 0));
        _advance('發光切痕已加深，木屑從切口剝落');
      }
    } else {
      HapticFeedback.selectionClick();
      setState(() => _feedback = '方向稍有偏差，既有切口不會消失');
    }
  }

  Future<void> _playTimberFall() async {
    if (!MediaQuery.disableAnimationsOf(context)) {
      await _timberImpact.forward(from: 0);
    }
    if (!mounted) return;
    widget.onCompleted();
  }

  void _finishRootLink(Size size) {
    final start = _activeRoot;
    final end = _pointer == null
        ? null
        : _nearestIndex(_pointer!, _rootNodes(size), radius: 42);
    if (start == null || end == null || start == end) {
      setState(() {
        _activeRootPath.clear();
        _feedback = '手指必須保持接觸直到同色端點，目前線條已取消';
      });
      return;
    }
    final pair = math.min(start, end) ~/ 2;
    final validPair = start ~/ 2 == end ~/ 2;
    if (!validPair) {
      setState(() {
        _activeRootPath.clear();
        _feedback = '兩端頻率不同，目前線條已取消';
      });
      return;
    }
    if (_linkedRootPairs.add(pair)) {
      final completedPath = List<Offset>.from(_activeRootPath);
      final targetNode = _rootNodes(size)[end];
      if (completedPath.isEmpty ||
          (completedPath.last - targetNode).distance > 1) {
        completedPath.add(targetNode);
      }
      _completedRootPaths[pair] = List.unmodifiable(completedPath);
      _activeRootPath.clear();
      _advance('同頻菌絲已接回');
    }
  }

  void _updateRootDrawing(Offset from, Offset to, Size size) {
    if (_activeRoot == null || _activeRootPath.isEmpty) return;
    final distance = (to - from).distance;
    final steps = math.max(1, (distance / 7).ceil());
    var previous = _activeRootPath.last;
    for (var step = 1; step <= steps; step++) {
      final point = Offset.lerp(from, to, step / steps)!;
      if (_rootSegmentTouchesPollution(previous, point, size)) {
        _cancelActiveRootLine('菌絲碰到污染，尚未完成的線條已立即消散');
        return;
      }
      if (_rootSegmentCrossesCompletedLine(previous, point)) {
        _cancelActiveRootLine('菌絲碰到異色線路，尚未完成的線條已立即消散');
        return;
      }
      _activeRootPath.add(point);
      previous = point;
    }

    final end = _nearestIndex(to, _rootNodes(size), radius: 40);
    if (end != null && end != _activeRoot && end ~/ 2 == _activeRoot! ~/ 2) {
      _pointer = to;
      _finishRootLink(size);
      _activeRoot = null;
    }
  }

  bool _rootSegmentTouchesPollution(Offset from, Offset to, Size size) {
    for (final zone in _rootPollutionZones(size)) {
      if (_segmentDistance(zone.center, from, to) <= zone.radius) return true;
    }
    return false;
  }

  List<({Offset center, double radius})> _rootPollutionZones(Size size) => [
    (center: Offset(size.width / 2, size.height * .51), radius: 69),
    for (final route in _rootRoutes)
      (
        center: Offset(
          size.width * (route.first.dx + route.second.dx) / 2,
          size.height * (route.first.dy + route.second.dy) / 2,
        ),
        radius: 24,
      ),
  ];

  bool _rootSegmentCrossesCompletedLine(Offset from, Offset to) {
    for (final path in _completedRootPaths.values) {
      for (var index = 1; index < path.length; index++) {
        if (_segmentsTouch(from, to, path[index - 1], path[index], 13)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _segmentsTouch(
    Offset a,
    Offset b,
    Offset c,
    Offset d,
    double tolerance,
  ) {
    final cross1 = _cross(b - a, c - a);
    final cross2 = _cross(b - a, d - a);
    final cross3 = _cross(d - c, a - c);
    final cross4 = _cross(d - c, b - c);
    final boundingBoxesOverlap =
        math.max(math.min(a.dx, b.dx), math.min(c.dx, d.dx)) <=
            math.min(math.max(a.dx, b.dx), math.max(c.dx, d.dx)) + tolerance &&
        math.max(math.min(a.dy, b.dy), math.min(c.dy, d.dy)) <=
            math.min(math.max(a.dy, b.dy), math.max(c.dy, d.dy)) + tolerance;
    if (boundingBoxesOverlap && cross1 * cross2 <= 0 && cross3 * cross4 <= 0) {
      return true;
    }
    return _segmentDistance(c, a, b) <= tolerance ||
        _segmentDistance(d, a, b) <= tolerance ||
        _segmentDistance(a, c, d) <= tolerance ||
        _segmentDistance(b, c, d) <= tolerance;
  }

  double _cross(Offset first, Offset second) =>
      first.dx * second.dy - first.dy * second.dx;

  void _cancelActiveRootLine(String feedback) {
    _activeRoot = null;
    _activeRootPath.clear();
    _pointer = null;
    setState(() => _feedback = feedback);
  }

  bool _removeCompletedRootPair(int pair, {bool notify = true}) {
    if (!_linkedRootPairs.remove(pair)) return false;
    _completedRootPaths.remove(pair);
    _progress = _linkedRootPairs.length;
    if (notify) {
      setState(() => _feedback = '已拆除這組菌絲，可從任一端點重新畫線');
    }
    return true;
  }

  List<Offset> _cargoCheckpoints(Size size) => [
    Offset(size.width * .12, size.height * .74),
    Offset(size.width * .28, size.height * .58),
    Offset(size.width * .50, size.height * .68),
    Offset(size.width * .68, size.height * .42),
    Offset(size.width * .86, size.height * .25),
  ];

  List<Offset> _cargoCenters(Size size) => [
    for (var row = 0; row < 2; row++)
      for (var column = 0; column < 3; column++)
        Offset(
          size.width * (.22 + column * .28),
          size.height * (.36 + row * .25),
        ),
  ];

  List<Offset> _latchNodes(Size size) => [
    Offset(size.width * .27, size.height * .34),
    Offset(size.width * .73, size.height * .34),
    Offset(size.width * .27, size.height * .61),
    Offset(size.width * .73, size.height * .61),
  ];

  List<Offset> _rootNodes(Size size) => [
    for (final factor in _rootNodeFactors)
      Offset(size.width * factor.dx, size.height * factor.dy),
  ];

  Offset _heartCenter(Size size) => Offset(size.width * .50, size.height * .56);

  List<Offset> _heartLeaves(Size size) => [
    for (final factor in _heartLeafFactors)
      Offset(size.width * factor.dx, size.height * factor.dy),
  ];

  List<Offset> _heartRelays(Size size) => [
    for (final factor in _heartRelayFactors)
      Offset(size.width * factor.dx, size.height * factor.dy),
  ];

  List<Offset> _heartHazards(Size size) => [
    for (final factor in _heartHazardFactors)
      Offset(size.width * factor.dx, size.height * factor.dy),
  ];

  List<Offset> _canopyNodes(Size size) => [
    for (var row = 0; row < 3; row++)
      for (var column = 0; column < 3; column++)
        Offset(
          size.width *
              (.24 + column * .26 + _canopyNodeJitter[row * 3 + column].dx),
          size.height *
              (.29 + row * .19 + _canopyNodeJitter[row * 3 + column].dy),
        ),
  ];

  void _heartPointerDown(PointerDownEvent event, Size size) {
    if (_didComplete || _type != ExplorationInteractionType.heartRestoration) {
      return;
    }

    if (_activatedHeartRelays.length < _heartRelayFactors.length) {
      final relay = _nearestIndex(
        event.localPosition,
        _heartRelays(size),
        radius: 48,
      );
      if (relay == null) {
        setState(() => _feedback = '先喚醒四枚外圍根脈節點，順序不限');
        return;
      }
      if (_activatedHeartRelays.add(relay)) {
        HapticFeedback.selectionClick();
      }
      setState(() {
        _progress = _activatedHeartRelays.length + _restoredHeartLeaves.length;
        _feedback = _activatedHeartRelays.length >= _heartRelayFactors.length
            ? '外圍根脈已接通，按住中央心根完成一次蓄光'
            : '根脈節點已喚醒 ${_activatedHeartRelays.length} / ${_heartRelayFactors.length}';
      });
      return;
    }

    if (_heartCharged) {
      if (_heartPointTouchesHazard(event.localPosition, size)) {
        _drainHeartCharge();
        return;
      }
      _pointer = event.localPosition;
      _tryRestoreHeartLeaf(event.localPosition, size);
      return;
    }

    if ((event.localPosition - _heartCenter(size)).distance > 68) {
      setState(() => _feedback = '外圍節點已接通；請按住中央心根完成蓄光');
      return;
    }
    _heartChargeTimer?.cancel();
    _heartHoldStartedAt = DateTime.now();
    _heartCharged = false;
    _pointer = event.localPosition;
    _feedback = '保持按住，等待金色光圈完整';
    _heartChargeTimer = Timer(const Duration(milliseconds: 950), () {
      if (!mounted || _heartHoldStartedAt == null || _didComplete) return;
      setState(() {
        _heartCharged = true;
        _heartHoldStartedAt = null;
        _feedback = '蓄光完成；避開黑色孢塵，依任意順序觸碰沉寂葉脈';
      });
    });
    setState(() {});
  }

  void _heartPointerMove(PointerMoveEvent event, Size size) {
    if (_type != ExplorationInteractionType.heartRestoration) {
      return;
    }
    final previous = _pointer ?? event.localPosition;
    _pointer = event.localPosition;
    if (_heartCharged) {
      if (_heartSegmentTouchesHazard(previous, event.localPosition, size)) {
        _drainHeartCharge();
        return;
      }
      _tryRestoreHeartLeaf(event.localPosition, size);
    } else if (_heartHoldStartedAt != null) {
      if ((event.localPosition - _heartCenter(size)).distance > 92) {
        _heartChargeTimer?.cancel();
        _heartHoldStartedAt = null;
        _pointer = null;
        setState(() => _feedback = '蓄光途中離開心根，請重新按住中央核心');
        return;
      }
      setState(() {});
    }
  }

  void _tryRestoreHeartLeaf(Offset point, Size size) {
    if (!_heartCharged) return;
    final leaf = _nearestIndex(point, _heartLeaves(size), radius: 58);
    if (leaf == null) return;
    if (_restoredHeartLeaves.contains(leaf)) {
      setState(() => _feedback = '這片葉脈已恢復，請選擇另一片沉寂葉脈');
      return;
    }

    _restoredHeartLeaves.add(leaf);
    HapticFeedback.lightImpact();
    setState(() {
      _progress = _activatedHeartRelays.length + _restoredHeartLeaves.length;
      _feedback = _progress >= _target
          ? '所有根脈與葉冠皆已恢復，心根正在重新呼吸'
          : '已恢復 ${_restoredHeartLeaves.length} / ${_heartLeafFactors.length} 片葉脈；蓄光仍在，可自由選擇下一片';
    });
    if (_progress >= _target && !_didComplete) {
      _didComplete = true;
      widget.onCompleted();
    }
  }

  void _heartPointerUp(PointerEvent event) {
    if (_type != ExplorationInteractionType.heartRestoration) {
      return;
    }
    if (_heartCharged) {
      _pointer = null;
      if (mounted) setState(() {});
      return;
    }
    if (_heartHoldStartedAt == null) return;
    _heartChargeTimer?.cancel();
    _heartHoldStartedAt = null;
    _pointer = null;
    setState(() => _feedback = '蓄能尚未完成，按住中央心根直到光圈完整');
  }

  bool _heartPointTouchesHazard(Offset point, Size size) =>
      _heartHazards(size).any((hazard) => (hazard - point).distance <= 34);

  bool _heartSegmentTouchesHazard(Offset from, Offset to, Size size) =>
      _heartHazards(
        size,
      ).any((hazard) => _segmentDistance(hazard, from, to) <= 34);

  void _drainHeartCharge() {
    _heartChargeTimer?.cancel();
    _heartHoldStartedAt = null;
    _heartCharged = false;
    _pointer = null;
    HapticFeedback.mediumImpact();
    setState(() {
      _feedback = '微光碰到孢塵而消散；已恢復的葉脈保留，請回核心重新蓄光';
    });
  }

  int? _nearestIndex(
    Offset point,
    List<Offset> candidates, {
    required double radius,
  }) {
    int? result;
    var distance = radius;
    for (var index = 0; index < candidates.length; index++) {
      final candidateDistance = (candidates[index] - point).distance;
      if (candidateDistance <= distance) {
        distance = candidateDistance;
        result = index;
      }
    }
    return result;
  }

  double _segmentDistance(Offset point, Offset start, Offset end) {
    final segment = end - start;
    final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
    if (lengthSquared == 0) return (point - start).distance;
    final projection =
        (((point - start).dx * segment.dx + (point - start).dy * segment.dy) /
                lengthSquared)
            .clamp(0.0, 1.0);
    return (point - (start + segment * projection)).distance;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final usesDirectPointer =
            _type == ExplorationInteractionType.heartRestoration;
        final handlesSealOnTouchDown =
            _type == ExplorationInteractionType.sealSynchronization;
        final blocksTapDuringPreview =
            _type == ExplorationInteractionType.latchSequence &&
            !_latchAcceptingInput;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: usesDirectPointer
              ? (event) => _heartPointerDown(event, size)
              : null,
          onPointerMove: usesDirectPointer
              ? (event) => _heartPointerMove(event, size)
              : null,
          onPointerUp: usesDirectPointer ? _heartPointerUp : null,
          onPointerCancel: usesDirectPointer ? _heartPointerUp : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: handlesSealOnTouchDown ? (_) => _tapSealScanner() : null,
            onTapUp:
                usesDirectPointer ||
                    handlesSealOnTouchDown ||
                    blocksTapDuringPreview
                ? null
                : (details) => _tap(details, size),
            onPanStart: usesDirectPointer
                ? null
                : (details) => _panStart(details, size),
            onPanUpdate: usesDirectPointer
                ? null
                : (details) => _panUpdate(details, size),
            onPanEnd: usesDirectPointer
                ? null
                : (details) => _panEnd(details, size),
            onPanCancel: usesDirectPointer ? null : _panCancel,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _mechanicAnimation,
                    builder: (context, child) => CustomPaint(
                      painter: _ExplorationMechanicPainter(
                        definition: widget.definition,
                        seed: widget.seed,
                        progress: _progress,
                        mistakes: _mistakes,
                        motion: _motion.value,
                        timberImpact: _timberImpact.value,
                        pointer: _pointer,
                        panDelta: _panDelta,
                        latchOrder: _latchOrder,
                        latchRound: _latchRound,
                        latchInputIndex: _latchInputIndex,
                        latchPreviewIndex: _latchPreviewIndex,
                        latchAcceptingInput: _latchAcceptingInput,
                        sortingSequence: _sortingSequence,
                        sortingLostCount: _sortingLostCount,
                        ringTurns: _ringTurns,
                        cargoWeights: _cargoWeights,
                        cargoTargetWeight: _cargoTargetWeight,
                        selectedCargo: Set<int>.unmodifiable(_selectedCargo),
                        canopyLit: List<bool>.unmodifiable(_canopyLit),
                        canopyMoves: _canopyMoves,
                        canopyNodeJitter: List<Offset>.unmodifiable(
                          _canopyNodeJitter,
                        ),
                        sealCenters: List<double>.unmodifiable(_sealCenters),
                        timberDirections: List<Offset>.unmodifiable(
                          _timberDirections,
                        ),
                        rootNodeFactors: List<Offset>.unmodifiable(
                          _rootNodeFactors,
                        ),
                        rootRoutes: List.unmodifiable(_rootRoutes),
                        heartLeafFactors: List<Offset>.unmodifiable(
                          _heartLeafFactors,
                        ),
                        heartRelayFactors: List<Offset>.unmodifiable(
                          _heartRelayFactors,
                        ),
                        heartHazardFactors: List<Offset>.unmodifiable(
                          _heartHazardFactors,
                        ),
                        linkedRootPairs: Set<int>.unmodifiable(
                          _linkedRootPairs,
                        ),
                        completedRootPaths: Map.unmodifiable({
                          for (final entry in _completedRootPaths.entries)
                            entry.key: List<Offset>.unmodifiable(entry.value),
                        }),
                        activeRootPath: List<Offset>.unmodifiable(
                          _activeRootPath,
                        ),
                        activeRoot: _activeRoot,
                        heartHoldStartedAt: _heartHoldStartedAt,
                        heartCharged: _heartCharged,
                        restoredHeartLeaves: Set<int>.unmodifiable(
                          _restoredHeartLeaves,
                        ),
                        activatedHeartRelays: Set<int>.unmodifiable(
                          _activatedHeartRelays,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: _MechanicProgressPanel(
                    feedback: _feedback,
                    progress: _progress,
                    target: _target,
                    forest:
                        widget.definition.visualTheme ==
                        ExplorationVisualTheme.forest,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MechanicProgressPanel extends StatelessWidget {
  final String feedback;
  final int progress;
  final int target;
  final bool forest;

  const _MechanicProgressPanel({
    required this.feedback,
    required this.progress,
    required this.target,
    required this.forest,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xE0141816),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  feedback,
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
                '$progress / $target',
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
              value: progress / target,
              backgroundColor: Colors.white10,
              color: forest ? const Color(0xFF8DB58A) : const Color(0xFF70C7C0),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExplorationMechanicPainter extends CustomPainter {
  final ExplorationEncounterDefinition definition;
  final int seed;
  final int progress;
  final int mistakes;
  final double motion;
  final double timberImpact;
  final Offset? pointer;
  final Offset panDelta;
  final List<int> latchOrder;
  final int latchRound;
  final int latchInputIndex;
  final int? latchPreviewIndex;
  final bool latchAcceptingInput;
  final List<bool> sortingSequence;
  final int sortingLostCount;
  final List<int> ringTurns;
  final List<int> cargoWeights;
  final int cargoTargetWeight;
  final Set<int> selectedCargo;
  final List<bool> canopyLit;
  final int canopyMoves;
  final List<Offset> canopyNodeJitter;
  final List<double> sealCenters;
  final List<Offset> timberDirections;
  final List<Offset> rootNodeFactors;
  final List<({Offset first, Offset second, Offset control})> rootRoutes;
  final List<Offset> heartLeafFactors;
  final List<Offset> heartRelayFactors;
  final List<Offset> heartHazardFactors;
  final Set<int> linkedRootPairs;
  final Map<int, List<Offset>> completedRootPaths;
  final List<Offset> activeRootPath;
  final int? activeRoot;
  final DateTime? heartHoldStartedAt;
  final bool heartCharged;
  final Set<int> restoredHeartLeaves;
  final Set<int> activatedHeartRelays;

  const _ExplorationMechanicPainter({
    required this.definition,
    required this.seed,
    required this.progress,
    required this.mistakes,
    required this.motion,
    required this.timberImpact,
    required this.pointer,
    required this.panDelta,
    required this.latchOrder,
    required this.latchRound,
    required this.latchInputIndex,
    required this.latchPreviewIndex,
    required this.latchAcceptingInput,
    required this.sortingSequence,
    required this.sortingLostCount,
    required this.ringTurns,
    required this.cargoWeights,
    required this.cargoTargetWeight,
    required this.selectedCargo,
    required this.canopyLit,
    required this.canopyMoves,
    required this.canopyNodeJitter,
    required this.sealCenters,
    required this.timberDirections,
    required this.rootNodeFactors,
    required this.rootRoutes,
    required this.heartLeafFactors,
    required this.heartRelayFactors,
    required this.heartHazardFactors,
    required this.linkedRootPairs,
    required this.completedRootPaths,
    required this.activeRootPath,
    required this.activeRoot,
    required this.heartHoldStartedAt,
    required this.heartCharged,
    required this.restoredHeartLeaves,
    required this.activatedHeartRelays,
  });

  Color get _glow => definition.visualTheme == ExplorationVisualTheme.forest
      ? const Color(0xFF8DB58A)
      : const Color(0xFF70C7C0);

  @override
  void paint(Canvas canvas, Size size) {
    _paintFrame(canvas, size);
    switch (definition.interactionType) {
      case ExplorationInteractionType.cargoBalancing:
        _paintCargoBalance(canvas, size);
      case ExplorationInteractionType.obstacleRouting:
        _paintCargoRoute(canvas, size);
      case ExplorationInteractionType.latchSequence:
        _paintLatches(canvas, size);
      case ExplorationInteractionType.signalCalibration:
        _paintSignalArray(canvas, size);
      case ExplorationInteractionType.salvageSorting:
        _paintSorting(canvas, size);
      case ExplorationInteractionType.sealSynchronization:
        _paintSealScanner(canvas, size);
      case ExplorationInteractionType.canopyResonance:
        _paintCanopyResonance(canvas, size);
      case ExplorationInteractionType.vineTracing:
        _paintVineTrace(canvas, size);
      case ExplorationInteractionType.timberGuidance:
        _paintTimber(canvas, size);
      case ExplorationInteractionType.rootNetwork:
        _paintRootNetwork(canvas, size);
      case ExplorationInteractionType.heartRestoration:
        _paintHeart(canvas, size);
      default:
        _paintUnsupported(canvas, size);
    }
  }

  void _paintCanopyResonance(Canvas canvas, Size size) {
    final nodes = [
      for (var row = 0; row < 3; row++)
        for (var column = 0; column < 3; column++)
          Offset(
            size.width *
                (.24 + column * .26 + canopyNodeJitter[row * 3 + column].dx),
            size.height *
                (.29 + row * .19 + canopyNodeJitter[row * 3 + column].dy),
          ),
    ];
    final canopyRect = Rect.fromLTWH(
      size.width * .10,
      size.height * .12,
      size.width * .80,
      size.height * .63,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(canopyRect, const Radius.circular(30)),
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -.35),
          radius: 1.15,
          colors: [Color(0x663C5942), Color(0xDD131A16)],
        ).createShader(canopyRect),
    );

    final branchPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF41382D);
    final veinPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = _glow.withValues(alpha: .20 + motion * .12);
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        final index = row * 3 + column;
        if (column < 2) {
          canvas.drawLine(nodes[index], nodes[index + 1], branchPaint);
          canvas.drawLine(nodes[index], nodes[index + 1], veinPaint);
        }
        if (row < 2) {
          canvas.drawLine(nodes[index], nodes[index + 3], branchPaint);
          canvas.drawLine(nodes[index], nodes[index + 3], veinPaint);
        }
      }
    }

    for (var index = 0; index < nodes.length; index++) {
      final lit = canopyLit[index];
      final center = nodes[index];
      if (lit) {
        canvas.drawCircle(
          center,
          34 + motion * 4,
          Paint()
            ..shader = RadialGradient(
              colors: [
                _glow.withValues(alpha: .34),
                _glow.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: center, radius: 40)),
        );
      }
      final leaf = Path()
        ..moveTo(center.dx, center.dy - 27)
        ..cubicTo(
          center.dx + 31,
          center.dy - 18,
          center.dx + 32,
          center.dy + 18,
          center.dx,
          center.dy + 29,
        )
        ..cubicTo(
          center.dx - 32,
          center.dy + 18,
          center.dx - 31,
          center.dy - 18,
          center.dx,
          center.dy - 27,
        )
        ..close();
      canvas.drawShadow(leaf, Colors.black, 7, false);
      canvas.drawPath(
        leaf,
        Paint()
          ..shader =
              LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: lit
                    ? const [Color(0xFFB3D19D), Color(0xFF4E8267)]
                    : const [Color(0xFF3E493B), Color(0xFF202820)],
              ).createShader(
                Rect.fromCenter(center: center, width: 64, height: 60),
              ),
      );
      canvas.drawLine(
        Offset(center.dx, center.dy - 20),
        Offset(center.dx, center.dy + 21),
        Paint()
          ..strokeWidth = 2
          ..color = lit ? const Color(0xFFE3D79F) : Colors.white12,
      );
    }
    _text(
      canvas,
      '輕觸會切換自身與相鄰葉片',
      Offset(size.width / 2, size.height * .80),
      Colors.white70,
      13,
    );
    _text(
      canvas,
      '已操作 $canopyMoves 次',
      Offset(size.width / 2, size.height * .09),
      const Color(0xFFC9B879),
      12,
    );
  }

  void _paintCargoBalance(Canvas canvas, Size size) {
    final centers = [
      for (var row = 0; row < 2; row++)
        for (var column = 0; column < 3; column++)
          Offset(
            size.width * (.22 + column * .28),
            size.height * (.36 + row * .25),
          ),
    ];
    final selectedTotal = selectedCargo.fold(
      0,
      (sum, index) => sum + cargoWeights[index],
    );

    final statusRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * .16),
        width: size.width * .72,
        height: 72,
      ),
      const Radius.circular(16),
    );
    canvas.drawRRect(statusRect, Paint()..color = const Color(0xFF292B29));
    canvas.drawRRect(
      statusRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFD2B56E).withValues(alpha: .62),
    );
    _text(
      canvas,
      '安全載重  $cargoTargetWeight 格',
      Offset(size.width / 2, size.height * .14),
      const Color(0xFFD8BD79),
      18,
    );
    _text(
      canvas,
      '選出三個貨箱',
      Offset(size.width / 2, size.height * .19),
      Colors.white60,
      12,
    );

    final crateWidth = size.width * .23;
    final crateHeight = math.min(82.0, size.height * .16);
    for (var index = 0; index < centers.length; index++) {
      final selected = selectedCargo.contains(index);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: centers[index],
          width: crateWidth,
          height: crateHeight,
        ),
        const Radius.circular(11),
      );
      if (selected) {
        canvas.drawRRect(
          rect.inflate(8 + motion * 2),
          Paint()..color = _glow.withValues(alpha: .14),
        );
      }
      canvas.drawRRect(
        rect,
        Paint()
          ..color = selected
              ? const Color(0xFF31514D)
              : const Color(0xFF514536),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 4 : 2
          ..color = selected ? _glow : const Color(0xFF8A765B),
      );
      canvas.drawLine(
        Offset(rect.left + 10, rect.top + 12),
        Offset(rect.right - 10, rect.bottom - 12),
        Paint()
          ..color = Colors.black26
          ..strokeWidth = 5,
      );
      canvas.drawLine(
        Offset(rect.right - 10, rect.top + 12),
        Offset(rect.left + 10, rect.bottom - 12),
        Paint()
          ..color = Colors.black26
          ..strokeWidth = 5,
      );
      _text(
        canvas,
        '${cargoWeights[index]}',
        centers[index],
        selected ? Colors.white : const Color(0xFFE0C98F),
        24,
      );
      if (selected) {
        canvas.drawCircle(
          Offset(rect.right - 7, rect.top + 7),
          11,
          Paint()..color = _glow,
        );
        _text(
          canvas,
          '✓',
          Offset(rect.right - 7, rect.top + 7),
          const Color(0xFF14201E),
          12,
        );
      }
    }

    final exact =
        selectedCargo.length == definition.completionTarget &&
        selectedTotal == cargoTargetWeight;
    _text(
      canvas,
      '已選 ${selectedCargo.length} / ${definition.completionTarget} 箱  ·  合計 $selectedTotal 格',
      Offset(size.width / 2, size.height * .76),
      exact ? _glow : Colors.white70,
      14,
    );
  }

  void _paintFrame(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * .04,
        size.height * .05,
        size.width * .92,
        size.height * .80,
      ),
      const Radius.circular(28),
    );
    canvas.save();
    canvas.clipRRect(rect);
    canvas.drawRect(
      rect.outerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: definition.visualTheme == ExplorationVisualTheme.forest
              ? const [Color(0xE526332B), Color(0xEE121816), Color(0xF20B0F0E)]
              : const [Color(0xE532302B), Color(0xEE191C1B), Color(0xF20C1010)],
        ).createShader(rect.outerRect),
    );
    final textureRandom = math.Random(seed);
    for (var index = 0; index < 18; index++) {
      final start = Offset(
        rect.left + textureRandom.nextDouble() * rect.width,
        rect.top + textureRandom.nextDouble() * rect.height,
      );
      final length = 18 + textureRandom.nextDouble() * 54;
      canvas.drawLine(
        start,
        start + Offset(length, (textureRandom.nextDouble() - .5) * 7),
        Paint()
          ..strokeWidth = .7 + textureRandom.nextDouble()
          ..color = Colors.white.withValues(
            alpha: .018 + textureRandom.nextDouble() * .024,
          ),
      );
    }
    canvas.restore();
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _glow.withValues(alpha: .20 + motion * .12),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.outerRect.deflate(8),
        const Radius.circular(21),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = Colors.white.withValues(alpha: .07),
    );
    for (final corner in [
      Offset(rect.left + 17, rect.top + 17),
      Offset(rect.right - 17, rect.top + 17),
      Offset(rect.left + 17, rect.bottom - 17),
      Offset(rect.right - 17, rect.bottom - 17),
    ]) {
      canvas.drawCircle(corner, 4.5, Paint()..color = const Color(0xFF625B4E));
      canvas.drawCircle(
        corner,
        1.4,
        Paint()..color = Colors.white.withValues(alpha: .24),
      );
    }
  }

  void _paintCargoRoute(Canvas canvas, Size size) {
    final points = [
      Offset(size.width * .12, size.height * .74),
      Offset(size.width * .28, size.height * .58),
      Offset(size.width * .50, size.height * .68),
      Offset(size.width * .68, size.height * .42),
      Offset(size.width * .86, size.height * .25),
    ];
    final obstacles = [
      Rect.fromLTWH(size.width * .05, size.height * .23, size.width * .36, 58),
      Rect.fromLTWH(size.width * .43, size.height * .48, size.width * .31, 64),
      Rect.fromLTWH(size.width * .62, size.height * .12, size.width * .28, 54),
    ];
    for (final obstacle in obstacles) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(obstacle, const Radius.circular(9)),
        Paint()..color = const Color(0xFF4A4035),
      );
      for (var x = obstacle.left + 10; x < obstacle.right; x += 20) {
        canvas.drawLine(
          Offset(x, obstacle.top + 7),
          Offset(x - 12, obstacle.bottom - 7),
          Paint()
            ..color = Colors.black26
            ..strokeWidth = 5,
        );
      }
    }
    final route = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      route.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF262D2B),
    );
    canvas.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = _glow.withValues(alpha: .38),
    );
    _paintOrderedNodes(canvas, points, progress, _glow);
    if (pointer != null) {
      canvas.drawCircle(
        pointer!,
        18 + motion * 4,
        Paint()..color = const Color(0xFFD5B56C),
      );
    }
  }

  void _paintLatches(Canvas canvas, Size size) {
    final nodes = [
      Offset(size.width * .27, size.height * .34),
      Offset(size.width * .73, size.height * .34),
      Offset(size.width * .27, size.height * .61),
      Offset(size.width * .73, size.height * .61),
    ];
    final panel = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * .48),
        width: size.width * .68,
        height: size.height * .48,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(panel, Paint()..color = const Color(0xFF302E2A));
    for (var index = 0; index < nodes.length; index++) {
      final previewed = latchPreviewIndex == index;
      canvas.save();
      canvas.translate(nodes[index].dx, nodes[index].dy);
      canvas.rotate(previewed ? math.pi / 10 * motion : 0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-31, -20, 62, 40),
          const Radius.circular(8),
        ),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: previewed
                ? const [Color(0xFFE1CC8F), Color(0xFF6AB7AE)]
                : const [Color(0xFF756346), Color(0xFF3F382F)],
          ).createShader(const Rect.fromLTWH(-31, -20, 62, 40)),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-31, -20, 62, 40),
          const Radius.circular(8),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = previewed ? Colors.white70 : Colors.white12,
      );
      canvas.restore();
      _text(
        canvas,
        '${index + 1}',
        nodes[index],
        previewed ? const Color(0xFF14201E) : Colors.white70,
        15,
      );
      if (previewed) {
        canvas.drawCircle(
          nodes[index],
          40 + motion * 6,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFFD4B76F),
        );
      }
    }
    _text(
      canvas,
      latchAcceptingInput
          ? '輸入 $latchInputIndex / $latchRound　完成輪次 $progress / ${definition.completionTarget}'
          : '觀察第 $latchRound 輪',
      Offset(size.width / 2, size.height * .18),
      const Color(0xFFD4B76F),
      13,
    );
  }

  void _paintSignalArray(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .45);
    final radii = [62.0, 96.0, 130.0];
    for (var index = 0; index < radii.length; index++) {
      final aligned = ringTurns[index] == 0;
      final start = -math.pi / 2 + ringTurns[index] * math.pi / 4;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radii[index]),
        start + .34,
        math.pi * 1.75,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = aligned ? 11 : 8
          ..strokeCap = StrokeCap.round
          ..color = aligned ? _glow : const Color(0xFFC0A25E),
      );
    }
    canvas.drawLine(
      Offset(center.dx, center.dy - 158),
      Offset(center.dx, center.dy - 38),
      Paint()
        ..color = _glow.withValues(alpha: .38 + motion * .32)
        ..strokeWidth = 5,
    );
    canvas.drawCircle(
      center,
      30 + motion * 5,
      Paint()..color = _glow.withValues(alpha: .25),
    );
    _text(
      canvas,
      '輕觸不同半徑的環',
      Offset(size.width / 2, size.height * .71),
      Colors.white70,
      14,
    );
  }

  void _paintSorting(Canvas canvas, Size size) {
    final belt = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * .36,
        size.height * .09,
        size.width * .28,
        size.height * .73,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(belt, Paint()..color = const Color(0xFF292725));
    final beltOffset = motion * 36;
    for (var y = belt.top - 20 + beltOffset; y < belt.bottom + 20; y += 36) {
      canvas.drawLine(
        Offset(belt.left + 10, y - 14),
        Offset(belt.right - 10, y + 14),
        Paint()
          ..color = Colors.white12
          ..strokeWidth = 3,
      );
    }
    canvas.drawLine(
      Offset(belt.left - 7, belt.bottom),
      Offset(belt.right + 7, belt.bottom),
      Paint()
        ..strokeWidth = 5
        ..color = const Color(0xFF8E5B54),
    );

    final hazardZone = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * .15, size.height * .63),
        width: size.width * .24,
        height: 118,
      ),
      const Radius.circular(14),
    );
    final recycleZone = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * .85, size.height * .63),
        width: size.width * .24,
        height: 118,
      ),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      hazardZone,
      Paint()..color = const Color(0xFF6E4541).withValues(alpha: .36),
    );
    canvas.drawRRect(
      recycleZone,
      Paint()..color = _glow.withValues(alpha: .22),
    );
    canvas.drawRRect(
      hazardZone,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFB97A71),
    );
    canvas.drawRRect(
      recycleZone,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _glow,
    );

    final good = sortingSequence[progress.clamp(0, sortingSequence.length - 1)];
    final center =
        Offset(size.width * .50, size.height * (.14 + motion * .66)) +
        panDelta * .38;
    final itemOpacity = (1 - ((motion - .90) / .10).clamp(0.0, 1.0)).clamp(
      .0,
      1.0,
    );
    canvas.drawCircle(
      center,
      48 + motion * 4,
      Paint()
        ..color = (good ? _glow : const Color(0xFF9B655E)).withValues(
          alpha: .24 * itemOpacity,
        ),
    );
    final parcel = Path()
      ..moveTo(center.dx, center.dy - 33)
      ..lineTo(center.dx + 30, center.dy - 14)
      ..lineTo(center.dx + 23, center.dy + 29)
      ..lineTo(center.dx - 27, center.dy + 25)
      ..lineTo(center.dx - 31, center.dy - 18)
      ..close();
    canvas.drawPath(
      parcel,
      Paint()
        ..color = (good ? const Color(0xFF4F7D76) : const Color(0xFF704945))
            .withValues(alpha: itemOpacity),
    );
    _text(
      canvas,
      good ? '穩定' : '危險',
      center,
      Colors.white.withValues(alpha: itemOpacity),
      14,
    );
    _text(
      canvas,
      mistakes >= 2 || sortingLostCount >= 2
          ? '輸送速度 58% · 光精靈輔助中'
          : '輸送速度 100%',
      Offset(size.width / 2, size.height * .055),
      mistakes >= 2 ? _glow : Colors.white60,
      12,
    );
    _text(canvas, '危險\n← 排除', hazardZone.center, const Color(0xFFB97A71), 14);
    _text(canvas, '回收 →\n穩定', recycleZone.center, _glow, 14);
    _text(
      canvas,
      '底端遺失 $sortingLostCount / 5',
      Offset(size.width / 2, size.height * .86),
      sortingLostCount >= 4 ? const Color(0xFFCA8077) : Colors.white60,
      13,
    );
  }

  void _paintSealScanner(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * .12,
      size.height * .30,
      size.width * .76,
      size.height * .30,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(22)),
      Paint()..color = const Color(0xFF252928),
    );
    for (var index = 0; index < sealCenters.length; index++) {
      final x = rect.left + rect.width * sealCenters[index];
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(x, rect.center.dy),
          width: rect.width * .065,
          height: rect.height,
        ),
        Paint()
          ..color = index < progress
              ? _glow.withValues(alpha: .24)
              : const Color(0xFFD3AF62).withValues(alpha: .18),
      );
      canvas.drawCircle(
        Offset(x, rect.center.dy),
        19,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = index < progress ? _glow : const Color(0xFFD3AF62),
      );
    }
    final scannerX = rect.left + rect.width * motion;
    canvas.drawLine(
      Offset(scannerX, rect.top - 22),
      Offset(scannerX, rect.bottom + 22),
      Paint()
        ..color = Colors.white.withValues(alpha: .75)
        ..strokeWidth = 4,
    );
    _text(
      canvas,
      '任選細金色區鎖定 $progress / ${definition.completionTarget}',
      Offset(size.width / 2, size.height * .68),
      Colors.white70,
      14,
    );
  }

  void _paintVineTrace(Canvas canvas, Size size) {
    final points = <Offset>[];
    for (var index = 0; index <= definition.completionTarget; index++) {
      final t = index / definition.completionTarget;
      points.add(
        Offset(
          size.width * (.12 + .76 * t),
          size.height * (.70 - .34 * t + math.sin(t * math.pi * 3) * .13),
        ),
      );
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var index = 1; index < points.length; index++) {
      path.quadraticBezierTo(
        (points[index - 1].dx + points[index].dx) / 2,
        points[index - 1].dy,
        points[index].dx,
        points[index].dy,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF344332),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = _glow.withValues(alpha: .42),
    );
    _paintOrderedNodes(canvas, points, progress, _glow);
    for (var index = 2; index < points.length; index += 3) {
      canvas.drawOval(
        Rect.fromCenter(
          center: points[index] + const Offset(0, -18),
          width: 25,
          height: 12,
        ),
        Paint()..color = const Color(0xFF67845F),
      );
    }
  }

  void _paintTimber(Canvas canvas, Size size) {
    final cutTarget = definition.completionTarget - 1;
    final choosingFallDirection = progress >= cutTarget;
    final falling = progress >= definition.completionTarget;
    final impactWave = math.sin(timberImpact * math.pi).clamp(0.0, 1.0);
    final fallProgress = falling
        ? Curves.easeInCubic.transform(timberImpact)
        : 0.0;
    final expected =
        timberDirections[progress.clamp(0, timberDirections.length - 1)];
    final fallSign = expected.dx.abs() > .15
        ? (expected.dx < 0 ? -1.0 : 1.0)
        : (seed.isEven ? -1.0 : 1.0);
    final groundY = size.height * .72;
    final safeCenter = Offset(
      size.width * (fallSign < 0 ? .22 : .78),
      groundY + 8,
    );

    canvas.drawOval(
      Rect.fromCenter(center: safeCenter, width: size.width * .32, height: 66),
      Paint()
        ..color = choosingFallDirection
            ? _glow.withValues(alpha: .12 + motion * .05)
            : Colors.white.withValues(alpha: .035),
    );
    canvas.drawOval(
      Rect.fromCenter(center: safeCenter, width: size.width * .32, height: 66),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = choosingFallDirection
            ? _glow.withValues(alpha: .70)
            : Colors.white12,
    );
    _text(
      canvas,
      '安全倒木區',
      safeCenter,
      choosingFallDirection ? _glow : Colors.white38,
      11,
    );

    final trunkHeight = size.height * .50;
    final trunkWidth = size.width * .27;
    final base = Offset(size.width / 2, groundY);
    final shake = !falling && impactWave > 0
        ? math.sin(motion * math.pi * 10) * impactWave * 3
        : 0.0;
    canvas.save();
    canvas.translate(base.dx + shake, base.dy);
    canvas.rotate(fallSign * 1.24 * fallProgress);
    canvas.translate(-base.dx, -base.dy);

    final trunkRect = Rect.fromLTWH(
      base.dx - trunkWidth / 2,
      base.dy - trunkHeight,
      trunkWidth,
      trunkHeight,
    );
    final trunk = RRect.fromRectAndRadius(
      trunkRect,
      Radius.elliptical(trunkWidth * .42, 30),
    );
    canvas.drawRRect(
      trunk.inflate(10),
      Paint()
        ..color = const Color(0xFF0A0E0C).withValues(alpha: .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawRRect(
      trunk,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF30271F),
            Color(0xFF705A43),
            Color(0xFF4B3B2E),
            Color(0xFF241E19),
          ],
          stops: [0, .32, .72, 1],
        ).createShader(trunkRect),
    );
    canvas.drawRRect(
      trunk,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFF9A7C58).withValues(alpha: .48),
    );

    for (var index = 0; index < 11; index++) {
      final x = trunkRect.left + 12 + (index % 5) * (trunkWidth - 24) / 4;
      final startY = trunkRect.top + 28 + (index * 37) % 110;
      final grain = Path()
        ..moveTo(x, startY)
        ..cubicTo(
          x - 10,
          startY + 42,
          x + 12,
          startY + 82,
          x - 3,
          math.min(trunkRect.bottom - 24, startY + 128),
        );
      canvas.drawPath(
        grain,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFC09A6B).withValues(alpha: .20),
      );
    }

    final branchPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 17
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF46372A);
    final leftBranch = Path()
      ..moveTo(base.dx - trunkWidth * .28, trunkRect.top + trunkHeight * .28)
      ..quadraticBezierTo(
        base.dx - trunkWidth,
        trunkRect.top + trunkHeight * .18,
        base.dx - trunkWidth * 1.28,
        trunkRect.top + trunkHeight * .05,
      );
    final rightBranch = Path()
      ..moveTo(base.dx + trunkWidth * .25, trunkRect.top + trunkHeight * .40)
      ..quadraticBezierTo(
        base.dx + trunkWidth,
        trunkRect.top + trunkHeight * .30,
        base.dx + trunkWidth * 1.25,
        trunkRect.top + trunkHeight * .18,
      );
    canvas
      ..drawPath(leftBranch, branchPaint)
      ..drawPath(rightBranch, branchPaint);

    final cutCenter = Offset(base.dx, base.dy - trunkHeight * .20);
    final completedCuts = math.min(progress, cutTarget);
    for (var index = 0; index < completedCuts; index++) {
      final y = cutCenter.dy - 20 + index * 12;
      final leftToRight = index.isEven;
      final start = Offset(
        leftToRight ? trunkRect.left + 10 : trunkRect.right - 10,
        y - 8,
      );
      final end = Offset(
        leftToRight ? trunkRect.right - 10 : trunkRect.left + 10,
        y + 8,
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF17130F),
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFD7BB77).withValues(
            alpha: index == completedCuts - 1 ? .58 + impactWave * .42 : .46,
          ),
      );
    }

    if (impactWave > .01) {
      for (var index = 0; index < 9; index++) {
        final angle = -math.pi + index * math.pi / 8;
        final distance = 22 + timberImpact * (28 + index % 3 * 9);
        final chipCenter =
            cutCenter + Offset(math.cos(angle), math.sin(angle)) * distance;
        canvas.drawRect(
          Rect.fromCenter(center: chipCenter, width: 6, height: 3),
          Paint()
            ..color = const Color(0xFFD0A96F).withValues(alpha: impactWave),
        );
      }
    }

    if (!falling) {
      _paintArrow(
        canvas,
        choosingFallDirection
            ? Offset(base.dx, base.dy - trunkHeight * .12)
            : Offset(base.dx, base.dy - trunkHeight * .52),
        choosingFallDirection ? Offset(fallSign, .12) : expected,
        choosingFallDirection ? _glow : const Color(0xFFD2B56F),
        size.shortestSide * (choosingFallDirection ? .19 : .14),
      );
    }
    canvas.restore();

    if (falling && timberImpact > .52) {
      final dustProgress = ((timberImpact - .52) / .48).clamp(0.0, 1.0);
      final landing = Offset(
        base.dx + fallSign * trunkHeight * .77,
        groundY + 5,
      );
      for (var index = 0; index < 7; index++) {
        final radius = 12 + dustProgress * (18 + index * 3);
        final center =
            landing +
            Offset(
              (index - 3) * 15.0,
              -math.sin(index * 1.7) * 10 * dustProgress,
            );
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..color = const Color(
              0xFF9D876A,
            ).withValues(alpha: (1 - dustProgress) * .30),
        );
      }
    }

    if (!falling) {
      for (var index = 0; index < 4; index++) {
        final done = index < completedCuts;
        final marker = Offset(
          size.width * (.35 + index * .10),
          size.height * .12,
        );
        canvas.drawCircle(
          marker,
          10,
          Paint()
            ..color = done ? const Color(0xFFD4B76F) : const Color(0xFF302D27),
        );
        if (done) {
          canvas.drawCircle(
            marker,
            15 + motion * 2,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = const Color(0xFFD4B76F).withValues(alpha: .34),
          );
        }
      }
    }

    _text(
      canvas,
      falling
          ? '枯木倒下 · 落地區域已清空'
          : choosingFallDirection
          ? '切口完成 · 朝安全空地滑動使枯木倒下'
          : '發光切痕 $completedCuts / $cutTarget · 沿箭頭切入',
      Offset(size.width / 2, size.height * .80),
      falling || choosingFallDirection ? _glow : Colors.white70,
      13,
    );
  }

  void _paintRootNetwork(Canvas canvas, Size size) {
    final nodes = [
      for (final factor in rootNodeFactors)
        Offset(size.width * factor.dx, size.height * factor.dy),
    ];
    final colors = [
      const Color(0xFF87B88C),
      const Color(0xFF87B88C),
      const Color(0xFFD1B46A),
      const Color(0xFFD1B46A),
      const Color(0xFF75B6B2),
      const Color(0xFF75B6B2),
    ];
    final center = Offset(size.width / 2, size.height * .51);
    final pollutionZones = <({Offset center, double radius})>[
      (center: center, radius: 64),
      for (final route in rootRoutes)
        (
          center: Offset(
            size.width * (route.first.dx + route.second.dx) / 2,
            size.height * (route.first.dy + route.second.dy) / 2,
          ),
          radius: 21,
        ),
    ];
    for (var index = 0; index < pollutionZones.length; index++) {
      final zone = pollutionZones[index];
      canvas.drawCircle(
        zone.center,
        zone.radius + motion * (index == 0 ? 5 : 2),
        Paint()
          ..shader =
              RadialGradient(
                colors: const [Color(0xFF452C43), Color(0xFF110D12)],
              ).createShader(
                Rect.fromCircle(center: zone.center, radius: zone.radius + 7),
              ),
      );
      canvas.drawCircle(
        zone.center,
        zone.radius * .45,
        Paint()..color = const Color(0xFF080709),
      );
    }
    for (final entry in completedRootPaths.entries) {
      final pair = entry.key;
      final path = _smoothFreehandPath(entry.value);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = colors[pair * 2].withValues(alpha: .18)
          ..strokeWidth = 17
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = colors[pair * 2]
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (activeRoot != null && activeRootPath.length >= 2) {
      final preview = _smoothFreehandPath(activeRootPath);
      canvas.drawPath(
        preview,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = colors[activeRoot!].withValues(alpha: .82)
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (var index = 0; index < nodes.length; index++) {
      canvas.drawCircle(
        nodes[index],
        29 + motion * 3,
        Paint()..color = colors[index].withValues(alpha: .24),
      );
      canvas.drawCircle(nodes[index], 18, Paint()..color = colors[index]);
    }
    _text(
      canvas,
      '自由畫線連接同色節點，避開所有污染與異色菌絲',
      Offset(size.width / 2, size.height * .16),
      Colors.white70,
      13,
    );
  }

  Path _smoothFreehandPath(List<Offset> points) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    if (points.length == 1) return path;
    for (var index = 1; index < points.length - 1; index++) {
      final current = points[index];
      final next = points[index + 1];
      final midpoint = Offset(
        (current.dx + next.dx) / 2,
        (current.dy + next.dy) / 2,
      );
      path.quadraticBezierTo(current.dx, current.dy, midpoint.dx, midpoint.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
    return path;
  }

  void _paintHeart(Canvas canvas, Size size) {
    final center = Offset(size.width * .50, size.height * .56);
    final leaves = [
      for (final factor in heartLeafFactors)
        Offset(size.width * factor.dx, size.height * factor.dy),
    ];
    final relays = [
      for (final factor in heartRelayFactors)
        Offset(size.width * factor.dx, size.height * factor.dy),
    ];
    final hazards = [
      for (final factor in heartHazardFactors)
        Offset(size.width * factor.dx, size.height * factor.dy),
    ];
    final chamber = Rect.fromCircle(
      center: center - Offset(0, size.height * .08),
      radius: size.shortestSide * .34,
    );
    canvas.drawOval(
      chamber,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _glow.withValues(alpha: .16 + motion * .05),
            const Color(0x00101A14),
          ],
        ).createShader(chamber),
    );
    for (final hazard in hazards) {
      canvas.drawCircle(
        hazard,
        35 + motion * 4,
        Paint()
          ..shader = RadialGradient(
            colors: const [
              Color(0xEE08070A),
              Color(0xAA3F2940),
              Color(0x003F2940),
            ],
            stops: [0, .54, 1],
          ).createShader(Rect.fromCircle(center: hazard, radius: 40)),
      );
      for (var mote = 0; mote < 4; mote++) {
        final angle = motion * math.pi * 2 + mote * math.pi / 2;
        canvas.drawCircle(
          hazard + Offset(math.cos(angle), math.sin(angle)) * (23 + mote * 2),
          2.5,
          Paint()..color = const Color(0xFF72506D),
        );
      }
    }
    final rootPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 13
      ..color = const Color(0xFF443A2E);
    final rootVeinPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.5
      ..color = _glow.withValues(alpha: .28);
    for (var index = 0; index < 5; index++) {
      final start = Offset(size.width * (.15 + index * .18), size.height * .78);
      final root = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          start.dx + (index.isEven ? 24 : -24),
          size.height * .69,
          center.dx + (index - 2) * 18,
          size.height * .67,
          center.dx,
          center.dy,
        );
      canvas.drawPath(root, rootPaint);
      canvas.drawPath(root, rootVeinPaint);
    }
    for (var index = 0; index < relays.length; index++) {
      final activated = activatedHeartRelays.contains(index);
      final relay = relays[index];
      canvas.drawLine(
        relay,
        center,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = activated ? 5 : 2
          ..color = activated
              ? _glow.withValues(alpha: .62)
              : Colors.white.withValues(alpha: .10),
      );
      canvas.drawCircle(
        relay,
        activated ? 24 + motion * 3 : 21,
        Paint()
          ..color = activated
              ? _glow.withValues(alpha: .22)
              : const Color(0xFF252D27),
      );
      canvas.drawCircle(
        relay,
        13,
        Paint()..color = activated ? _glow : const Color(0xFF75664C),
      );
      canvas.drawCircle(
        relay,
        21,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = activated ? const Color(0xFFD8C17D) : Colors.white24,
      );
    }
    for (var index = 0; index < leaves.length; index++) {
      final restored = restoredHeartLeaves.contains(index);
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..quadraticBezierTo(
          (center.dx + leaves[index].dx) / 2,
          center.dy - 80,
          leaves[index].dx,
          leaves[index].dy,
        );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = restored ? 10 : 5
          ..color = restored ? _glow : _glow.withValues(alpha: .24),
      );
      final leaf = Path()
        ..moveTo(leaves[index].dx, leaves[index].dy - 31)
        ..quadraticBezierTo(
          leaves[index].dx + 39,
          leaves[index].dy,
          leaves[index].dx,
          leaves[index].dy + 31,
        )
        ..quadraticBezierTo(
          leaves[index].dx - 39,
          leaves[index].dy,
          leaves[index].dx,
          leaves[index].dy - 31,
        );
      canvas.drawShadow(leaf, Colors.black, restored ? 10 : 5, false);
      canvas.drawPath(
        leaf,
        Paint()
          ..shader =
              LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: restored
                    ? const [Color(0xFFB5D49F), Color(0xFF4F846A)]
                    : const [Color(0xFF455041), Color(0xFF222A23)],
              ).createShader(
                Rect.fromCenter(center: leaves[index], width: 80, height: 70),
              ),
      );
      canvas.drawLine(
        leaves[index] - const Offset(0, 21),
        leaves[index] + const Offset(0, 21),
        Paint()
          ..strokeWidth = 2
          ..color = restored
              ? const Color(0xFFE5D9A2)
              : Colors.white.withValues(alpha: .10),
      );
    }
    final elapsed = heartHoldStartedAt == null
        ? 0.0
        : DateTime.now().difference(heartHoldStartedAt!).inMilliseconds / 950;
    final charge = heartCharged ? 1.0 : elapsed.clamp(0.0, 1.0);
    canvas.drawCircle(
      center,
      58 + motion * 5,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _glow.withValues(alpha: heartCharged ? .52 : .28),
            _glow.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: 64)),
    );
    final core = Path()
      ..moveTo(center.dx, center.dy - 38)
      ..lineTo(center.dx + 30, center.dy - 5)
      ..lineTo(center.dx + 18, center.dy + 34)
      ..lineTo(center.dx - 22, center.dy + 31)
      ..lineTo(center.dx - 32, center.dy - 7)
      ..close();
    canvas.drawShadow(core, _glow, heartCharged ? 18 : 8, false);
    canvas.drawPath(
      core,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: heartCharged
              ? const [Color(0xFFE5D6A0), Color(0xFF72BFA1)]
              : const [Color(0xFF6C715C), Color(0xFF294238)],
        ).createShader(Rect.fromCircle(center: center, radius: 42)),
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 52),
      -math.pi / 2,
      math.pi * 2 * charge,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFD2B56E),
    );
    if (pointer != null && (heartHoldStartedAt != null || heartCharged)) {
      canvas.drawLine(
        center,
        pointer!,
        Paint()
          ..color = _glow.withValues(alpha: .72)
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round,
      );
    }
    _text(
      canvas,
      activatedHeartRelays.length < relays.length
          ? '外圍根脈 ${activatedHeartRelays.length} / ${relays.length} · 任意順序喚醒'
          : heartCharged
          ? '蓄光穩定 · 避開孢塵，自由修復葉脈'
          : '根脈已接通 · 按住中央心根完成蓄光',
      Offset(size.width / 2, size.height * .74),
      Colors.white70,
      13,
    );
  }

  void _paintUnsupported(Canvas canvas, Size size) {
    _text(
      canvas,
      '探索訊號正在重新校準',
      Offset(size.width / 2, size.height / 2),
      Colors.white70,
      15,
    );
  }

  void _paintOrderedNodes(
    Canvas canvas,
    List<Offset> points,
    int completed,
    Color color,
  ) {
    for (var index = 0; index < points.length; index++) {
      final active = index <= completed;
      canvas.drawCircle(
        points[index],
        active ? 17 : 12,
        Paint()..color = active ? color : const Color(0xFF4A514D),
      );
      if (index == completed) {
        canvas.drawCircle(
          points[index],
          25 + motion * 5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = color.withValues(alpha: .65),
        );
      }
    }
  }

  void _paintArrow(
    Canvas canvas,
    Offset origin,
    Offset direction,
    Color color,
    double length,
  ) {
    final normalized = direction / direction.distance;
    final end = origin + normalized * length;
    canvas.drawLine(
      origin,
      end,
      Paint()
        ..color = color
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    final angle = math.atan2(normalized.dy, normalized.dx);
    final head = Path()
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
    canvas.drawPath(head, Paint()..color = color);
  }

  void _text(
    Canvas canvas,
    String text,
    Offset center,
    Color color,
    double fontSize,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 330);
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _ExplorationMechanicPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.motion != motion ||
      oldDelegate.timberImpact != timberImpact ||
      oldDelegate.pointer != pointer ||
      oldDelegate.panDelta != panDelta ||
      oldDelegate.mistakes != mistakes ||
      oldDelegate.latchRound != latchRound ||
      oldDelegate.latchInputIndex != latchInputIndex ||
      oldDelegate.latchPreviewIndex != latchPreviewIndex ||
      oldDelegate.latchAcceptingInput != latchAcceptingInput ||
      oldDelegate.sortingLostCount != sortingLostCount ||
      oldDelegate.ringTurns != ringTurns ||
      oldDelegate.selectedCargo.length != selectedCargo.length ||
      !oldDelegate.selectedCargo.containsAll(selectedCargo) ||
      oldDelegate.linkedRootPairs.length != linkedRootPairs.length ||
      oldDelegate.completedRootPaths.length != completedRootPaths.length ||
      oldDelegate.activeRootPath.length != activeRootPath.length ||
      oldDelegate.heartHoldStartedAt != heartHoldStartedAt ||
      oldDelegate.heartCharged != heartCharged ||
      oldDelegate.restoredHeartLeaves.length != restoredHeartLeaves.length ||
      oldDelegate.activatedHeartRelays.length != activatedHeartRelays.length;
}
