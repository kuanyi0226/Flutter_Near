import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum BastetGameStage { findMice, repairRifts, calmSwarm }

const bastetRiftTotal = 6;

List<Offset> buildBastetRiftPoints(int seed, int riftIndex) {
  final random = math.Random(seed + 104729 * (riftIndex + 1));
  final angle = random.nextDouble() * math.pi * 2;
  final direction = Offset(math.cos(angle), math.sin(angle));
  final normal = Offset(-direction.dy, direction.dx);
  final center = Offset(
    .46 + random.nextDouble() * .08,
    .46 + random.nextDouble() * .08,
  );
  final halfLength = .32 + random.nextDouble() * .04;
  final start = center - direction * halfLength;
  final end = center + direction * halfLength;
  return List.generate(15, (pointIndex) {
    final progress = pointIndex / 14;
    final edgeFade = math.sin(progress * math.pi);
    final jitter = (random.nextDouble() - .5) * .11 * edgeFade;
    final point = Offset.lerp(start, end, progress)! + normal * jitter;
    return Offset(point.dx.clamp(.08, .92), point.dy.clamp(.1, .9));
  });
}

class BastetRatDisasterGame extends StatefulWidget {
  final BastetGameStage stage;
  final int seed;
  final bool paused;
  final ValueChanged<int> onScoreChanged;
  final ValueChanged<String>? onFeedback;
  final VoidCallback? onStageCompleted;
  final VoidCallback? onFinaleStarted;

  const BastetRatDisasterGame({
    super.key,
    required this.stage,
    required this.seed,
    required this.paused,
    required this.onScoreChanged,
    this.onFeedback,
    this.onStageCompleted,
    this.onFinaleStarted,
  });

  @override
  State<BastetRatDisasterGame> createState() => _BastetRatDisasterGameState();
}

class _BastetRatDisasterGameState extends State<BastetRatDisasterGame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final math.Random _random = math.Random();
  List<_RunningMouse> _runningMice = const [];
  int _caughtMouseCount = 0;
  double _stageElapsedSeconds = 0;
  List<_StardustRift> _rifts = const [];
  int _sealedRiftCount = 0;
  Offset? _lastDragPoint;
  double _lastAnimationValue = 0;
  int _rhythmCycle = 0;
  int _resolvedRhythmCycle = -1;
  int _rhythmHits = 0;
  int _rhythmScore = 0;
  double _pawFlash = 0;
  double _missFlash = 0;
  int _timingResult = 0;
  double _bossHitFlash = 0;
  double _bossDefeatProgress = 0;
  bool _bossDefeated = false;
  bool _completionEmitted = false;
  Timer? _completionTimer;
  Timer? _nextRiftTimer;
  int _lastScore = -1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..addListener(_tick);
    _resetStage();
  }

  @override
  void didUpdateWidget(covariant BastetRatDisasterGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage || oldWidget.seed != widget.seed) {
      _resetStage();
    } else if (oldWidget.paused != widget.paused) {
      _syncAnimation();
    }
  }

  void _resetStage() {
    final random = math.Random(widget.seed + widget.stage.index * 7919);
    _caughtMouseCount = 0;
    _stageElapsedSeconds = 0;
    final simultaneousMouseCount = 3 + random.nextInt(3);
    _runningMice = List.generate(
      simultaneousMouseCount,
      (index) => _createRunningMouse(random: random, spawnTime: -(index * .18)),
    );
    _sealedRiftCount = 0;
    _rifts = widget.stage == BastetGameStage.repairRifts
        ? [_StardustRift(buildBastetRiftPoints(widget.seed, 0))]
        : const [];
    _lastDragPoint = null;
    _lastAnimationValue = 0;
    _rhythmCycle = 0;
    _resolvedRhythmCycle = -1;
    _rhythmHits = 0;
    _rhythmScore = 0;
    _pawFlash = 0;
    _missFlash = 0;
    _timingResult = 0;
    _bossHitFlash = 0;
    _bossDefeatProgress = 0;
    _bossDefeated = false;
    _completionEmitted = false;
    _completionTimer?.cancel();
    _nextRiftTimer?.cancel();
    _lastScore = -1;
    _controller.value = 0;
    _emitScore(0);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (!mounted) return;
    if (widget.paused) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  void _tick() {
    final value = _controller.value;
    if (value < _lastAnimationValue) _rhythmCycle++;
    if (widget.stage == BastetGameStage.calmSwarm &&
        _rhythmHits < 10 &&
        _resolvedRhythmCycle != _rhythmCycle &&
        .30 - value * .28 < .05) {
      _resolvedRhythmCycle = _rhythmCycle;
      _missFlash = 1;
      _timingResult = 1;
    }
    final elapsedSeconds = ((value - _lastAnimationValue + 1) % 1) * 1.25;
    if (widget.stage == BastetGameStage.findMice && !widget.paused) {
      _stageElapsedSeconds += elapsedSeconds;
      for (var index = 0; index < _runningMice.length; index++) {
        final mouse = _runningMice[index];
        if (_stageElapsedSeconds - mouse.spawnTime >= mouse.durationSeconds) {
          _runningMice[index] = _createRunningMouse(
            random: _random,
            spawnTime: _stageElapsedSeconds,
          );
        }
      }
    }
    _pawFlash = math.max(0, _pawFlash - elapsedSeconds * 2.6);
    _missFlash = math.max(0, _missFlash - elapsedSeconds * 3.5);
    _bossHitFlash = math.max(0, _bossHitFlash - elapsedSeconds * 4.2);
    if (_bossDefeated) {
      _bossDefeatProgress = math.min(
        1,
        _bossDefeatProgress + elapsedSeconds * 1.15,
      );
    }
    _lastAnimationValue = value;
    if (mounted) setState(() {});
  }

  _RunningMouse _createRunningMouse({
    required math.Random random,
    required double spawnTime,
  }) {
    return _RunningMouse(
      y: .22 + random.nextDouble() * .58,
      direction: random.nextBool() ? 1 : -1,
      durationSeconds: 2.2 + random.nextDouble() * 1.5,
      spawnTime: spawnTime,
      verticalWave: .008 + random.nextDouble() * .018,
      wavePhase: random.nextDouble() * math.pi * 2,
      scale: .82 + random.nextDouble() * .28,
    );
  }

  void _emitScore(int score) {
    if (_lastScore == score) return;
    _lastScore = score;
    widget.onScoreChanged(score);
  }

  void _handleTap(TapUpDetails details, Size size) {
    final normalized = Offset(
      details.localPosition.dx / size.width,
      details.localPosition.dy / size.height,
    );
    if (widget.stage == BastetGameStage.findMice) {
      for (var index = _runningMice.length - 1; index >= 0; index--) {
        final mouse = _runningMice[index];
        final mousePosition = mouse.positionAt(_stageElapsedSeconds);
        if ((mousePosition - normalized).distance <= .085) {
          HapticFeedback.lightImpact();
          setState(() {
            _caughtMouseCount = math.min(20, _caughtMouseCount + 1);
            _runningMice[index] = _createRunningMouse(
              random: _random,
              spawnTime: _stageElapsedSeconds + .10,
            );
          });
          _emitScore(
            (_caughtMouseCount * 30 / 20).round().clamp(0, 30).toInt(),
          );
          widget.onFeedback?.call(
            _caughtMouseCount == 1
                ? '抓到了。接下來還有更多鼠影會從兩側竄出。'
                : '命中了！已抓到 $_caughtMouseCount / 20 隻。',
          );
          if (_caughtMouseCount >= 20) {
            widget.onFeedback?.call('二十隻鼠影都抓到了，我們去處理裂縫。');
            _scheduleStageCompleted(const Duration(milliseconds: 520));
          }
          break;
        }
      }
      return;
    }

    if (widget.stage == BastetGameStage.calmSwarm) {
      final centerDistance = (normalized - const Offset(.5, .52)).distance;
      const targetRadius = .115;
      final movingRadius = .30 - _controller.value * .28;
      final timingOffset = movingRadius - targetRadius;
      if (_rhythmHits >= 10 ||
          centerDistance >= .34 ||
          _resolvedRhythmCycle == _rhythmCycle) {
        return;
      }

      if (timingOffset > .065) {
        HapticFeedback.selectionClick();
        setState(() {
          _missFlash = 1;
          _timingResult = -1;
        });
        widget.onFeedback?.call('再等一下，青色圓環還在靠近。這一拍還沒有消失。');
        return;
      }

      if (timingOffset.abs() <= .065) {
        final isPerfect = timingOffset.abs() <= .025;
        final gainedScore = isPerfect ? 4 : 2;
        _resolvedRhythmCycle = _rhythmCycle;
        HapticFeedback.lightImpact();
        setState(() {
          _rhythmHits = math.min(10, _rhythmHits + 1);
          _rhythmScore = math.min(40, _rhythmScore + gainedScore);
          _pawFlash = 1;
          _bossHitFlash = 1;
          _missFlash = 1;
          _timingResult = isPerfect ? 0 : (timingOffset > 0 ? -2 : 2);
        });
        _emitScore(_rhythmScore);
        if (_rhythmHits >= 10) {
          _bossDefeated = true;
          widget.onFinaleStarted?.call();
          widget.onFeedback?.call('最後一響命中了。鼠王身上的黑霧正在崩解。');
          _scheduleStageCompleted(const Duration(milliseconds: 1450));
        } else {
          widget.onFeedback?.call(
            isPerfect
                ? '就是現在。看，貓掌的光正在回應你。'
                : timingOffset > 0
                ? '稍微早了一點，但鈴聲接住了。下一拍再靠近些。'
                : '稍微晚了一點，仍然有回響。我們接住下一拍。',
          );
        }
      }
    }
  }

  Offset _normalizedPoint(Offset point, Size size) {
    return Offset(
      (point.dx / size.width).clamp(0, 1),
      (point.dy / size.height).clamp(0, 1),
    );
  }

  void _startRiftRepair(DragStartDetails details, Size size) {
    if (widget.stage != BastetGameStage.repairRifts) return;
    final point = _normalizedPoint(details.localPosition, size);
    final rift = _rifts.where((value) => !value.isSealed).firstOrNull;
    if (rift == null || !rift.beginTrace(point)) {
      _lastDragPoint = null;
      widget.onFeedback?.call('要從裂縫發光的任一端開始，才能把這一針固定住。');
      return;
    }
    _lastDragPoint = point;
    HapticFeedback.selectionClick();
    setState(() {});
  }

  void _continueRiftRepair(DragUpdateDetails details, Size size) {
    if (widget.stage != BastetGameStage.repairRifts) return;
    final previous = _lastDragPoint;
    if (previous == null) return;
    final point = _normalizedPoint(details.localPosition, size);
    _repairRiftsAlong(previous, point);
    _lastDragPoint = point;
  }

  void _repairRiftsAlong(Offset from, Offset to) {
    final rift = _rifts.where((value) => !value.isSealed).firstOrNull;
    if (rift == null || !rift.isTracing) return;
    var changed = false;
    var invalid = false;
    final sampleCount = math.max(1, (to - from).distance ~/ .007);
    for (var step = 1; step <= sampleCount; step++) {
      final result = rift.tracePoint(
        Offset.lerp(from, to, step / sampleCount)!,
      );
      changed = result == _RiftTraceResult.progressed || changed;
      if (result == _RiftTraceResult.invalid) {
        invalid = true;
        break;
      }
      if (result == _RiftTraceResult.sealed) {
        changed = true;
        break;
      }
    }
    if (invalid) {
      _lastDragPoint = null;
      HapticFeedback.selectionClick();
      widget.onFeedback?.call('手指偏離裂縫太遠了。回到任一端再試一次。');
    }
    if (!changed && !invalid) return;
    final sealedOne = rift.isSealed;
    if (sealedOne) {
      HapticFeedback.mediumImpact();
      _sealedRiftCount++;
    }
    setState(() {});
    _emitScore(_sealedRiftCount * 5);
    if (sealedOne) {
      _lastDragPoint = null;
      widget.onFeedback?.call(
        _sealedRiftCount == bastetRiftTotal
            ? '最後一道裂縫也縫好了。你的光很穩。'
            : '這一針固定住了。稍等，下一道黑痕正在浮現。',
      );
      if (_sealedRiftCount == bastetRiftTotal) {
        _scheduleStageCompleted(const Duration(milliseconds: 700));
      } else {
        _nextRiftTimer?.cancel();
        _nextRiftTimer = Timer(const Duration(milliseconds: 320), () {
          if (!mounted || widget.stage != BastetGameStage.repairRifts) return;
          setState(() {
            _rifts = [
              _StardustRift(
                buildBastetRiftPoints(widget.seed, _sealedRiftCount),
              ),
            ];
          });
        });
      }
    }
  }

  void _endRiftRepair() {
    _lastDragPoint = null;
    final rift = _rifts.where((value) => !value.isSealed).firstOrNull;
    if (rift == null || !rift.isTracing) return;
    rift.resetTrace();
    if (mounted) setState(() {});
    widget.onFeedback?.call('這一針還沒抵達另一端。重新從端點開始，我陪你慢慢來。');
  }

  void _scheduleStageCompleted(Duration delay) {
    if (_completionEmitted) return;
    _completionEmitted = true;
    _completionTimer?.cancel();
    _completionTimer = Timer(delay, () {
      if (mounted) widget.onStageCompleted?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: (details) => _handleTap(details, size),
          onPanStart: (details) => _startRiftRepair(details, size),
          onPanUpdate: (details) => _continueRiftRepair(details, size),
          onPanEnd: (_) => _endRiftRepair(),
          onPanCancel: _endRiftRepair,
          child: CustomPaint(
            size: size,
            painter: _BastetGamePainter(
              stage: widget.stage,
              runningMice: _runningMice,
              caughtMouseCount: _caughtMouseCount,
              stageElapsedSeconds: _stageElapsedSeconds,
              rifts: _rifts,
              sealedRiftCount: _sealedRiftCount,
              animation: _controller.value,
              rhythmHits: _rhythmHits,
              rhythmScore: _rhythmScore,
              pawFlash: _pawFlash,
              missFlash: _missFlash,
              rhythmRingVisible:
                  _rhythmHits < 10 && _resolvedRhythmCycle != _rhythmCycle,
              timingResult: _timingResult,
              bossHitFlash: _bossHitFlash,
              bossDefeatProgress: _bossDefeatProgress,
              bossDefeated: _bossDefeated,
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_tick);
    _completionTimer?.cancel();
    _nextRiftTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }
}

class _BastetGamePainter extends CustomPainter {
  final BastetGameStage stage;
  final List<_RunningMouse> runningMice;
  final int caughtMouseCount;
  final double stageElapsedSeconds;
  final List<_StardustRift> rifts;
  final int sealedRiftCount;
  final double animation;
  final int rhythmHits;
  final int rhythmScore;
  final double pawFlash;
  final double missFlash;
  final bool rhythmRingVisible;
  final int timingResult;
  final double bossHitFlash;
  final double bossDefeatProgress;
  final bool bossDefeated;

  const _BastetGamePainter({
    required this.stage,
    required this.runningMice,
    required this.caughtMouseCount,
    required this.stageElapsedSeconds,
    required this.rifts,
    required this.sealedRiftCount,
    required this.animation,
    required this.rhythmHits,
    required this.rhythmScore,
    required this.pawFlash,
    required this.missFlash,
    required this.rhythmRingVisible,
    required this.timingResult,
    required this.bossHitFlash,
    required this.bossDefeatProgress,
    required this.bossDefeated,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0x33070B10),
    );
    final spirit = Offset(size.width * .5, size.height * .52);
    if (stage == BastetGameStage.findMice) {
      final pulse = .78 + math.sin(animation * math.pi * 2) * .12;
      canvas.drawCircle(
        spirit,
        size.shortestSide * .09 * pulse,
        Paint()
          ..color = const Color(0x664FCAC3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      );
      canvas.drawCircle(
        spirit,
        size.shortestSide * .035,
        Paint()..color = const Color(0xFFE8D6A6),
      );
    }

    switch (stage) {
      case BastetGameStage.findMice:
        _paintRunningMice(canvas, size);
      case BastetGameStage.repairRifts:
        _paintRifts(canvas, size);
      case BastetGameStage.calmSwarm:
        _paintRhythm(canvas, size, spirit);
    }
  }

  void _paintRunningMice(Canvas canvas, Size size) {
    for (var index = 0; index < runningMice.length; index++) {
      final mouse = runningMice[index];
      final normalized = mouse.positionAt(stageElapsedSeconds);
      if (normalized.dx < -.12 || normalized.dx > 1.12) continue;
      final point = Offset(
        normalized.dx * size.width,
        normalized.dy * size.height,
      );
      final bob = math.sin(stageElapsedSeconds * 13 + index) * 2.2;
      _paintRat(
        canvas,
        point.translate(0, bob),
        mouse.scale,
        facingRight: mouse.direction > 0,
        auraPhase: index * .37,
      );
    }

    _paintCounter(
      canvas,
      size,
      text: '已抓到 $caughtMouseCount / 20',
      y: size.height - 48,
    );
  }

  void _paintRat(
    Canvas canvas,
    Offset point,
    double scale, {
    bool facingRight = true,
    double auraPhase = 0,
    double opacity = 1,
  }) {
    canvas.save();
    if (!facingRight) {
      canvas.translate(point.dx * 2, 0);
      canvas.scale(-1, 1);
    }
    final auraPulse =
        .84 + math.sin((animation + auraPhase) * math.pi * 2) * .12;
    canvas.drawOval(
      Rect.fromCenter(
        center: point.translate(-2 * scale, 1 * scale),
        width: 52 * scale * auraPulse,
        height: 34 * scale * auraPulse,
      ),
      Paint()
        ..color = const Color(0x9E120E1A).withValues(alpha: opacity * .62)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 11 * scale),
    );
    for (var wispIndex = 0; wispIndex < 3; wispIndex++) {
      final phase = (animation * 1.3 + auraPhase + wispIndex / 3) % 1;
      final angle = phase * math.pi * 2 + wispIndex * 1.7;
      final wisp = point.translate(
        math.cos(angle) * 19 * scale,
        math.sin(angle) * 9 * scale - phase * 11 * scale,
      );
      canvas.drawCircle(
        wisp,
        (3.2 - phase * 1.4) * scale,
        Paint()
          ..color = const Color(
            0xFF39204A,
          ).withValues(alpha: opacity * (.34 - phase * .2))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * scale),
      );
    }

    final body = Paint()..color = const Color(0xFF343136);
    body.color = body.color.withValues(alpha: opacity);
    canvas.drawOval(
      Rect.fromCenter(center: point, width: 34 * scale, height: 22 * scale),
      body,
    );
    canvas.drawCircle(point.translate(16 * scale, -4), 8 * scale, body);
    canvas.drawCircle(
      point.translate(18 * scale, -10),
      4 * scale,
      Paint()..color = const Color(0xFF8B695E).withValues(alpha: opacity),
    );
    canvas.drawCircle(
      point.translate(20 * scale, -5),
      1.8 * scale,
      Paint()..color = const Color(0xFFE0B967).withValues(alpha: opacity),
    );
    final tail = Path()
      ..moveTo(point.dx - 16 * scale, point.dy + 2)
      ..quadraticBezierTo(
        point.dx - 32 * scale,
        point.dy + 15,
        point.dx - 42 * scale,
        point.dy + 5,
      );
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFF95736C).withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  void _paintRifts(Canvas canvas, Size size) {
    for (final rift in rifts) {
      final path = Path();
      for (var index = 0; index < rift.points.length; index++) {
        final point = Offset(
          rift.points[index].dx * size.width,
          rift.points[index].dy * size.height,
        );
        if (index == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }

      if (rift.isSealed) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x8858D5CE)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 12
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFE5CB83)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      } else {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xAA321B49)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 15
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xF20A0710)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        _paintEscapingRats(canvas, size, rift);
      }

      for (final index in rift.coveredPoints) {
        if (rift.isSealed || index <= 0 || index >= rift.points.length - 1) {
          continue;
        }
        final point = Offset(
          rift.points[index].dx * size.width,
          rift.points[index].dy * size.height,
        );
        canvas.drawCircle(
          point,
          7,
          Paint()
            ..color = const Color(0xFF69D9D2)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        canvas.drawCircle(point, 2.5, Paint()..color = const Color(0xFFFFE4A1));
      }
      if (!rift.isSealed) _paintRiftEndpoints(canvas, size, rift);
    }

    _paintCounter(
      canvas,
      size,
      text: '已縫合 $sealedRiftCount / $bastetRiftTotal',
      y: size.height - 48,
    );
  }

  void _paintRiftEndpoints(Canvas canvas, Size size, _StardustRift rift) {
    final endpointIndexes = [0, rift.points.length - 1];
    for (final index in endpointIndexes) {
      final normalized = rift.points[index];
      final point = Offset(
        normalized.dx * size.width,
        normalized.dy * size.height,
      );
      final isDestination = rift.isTracing && index == rift.destinationIndex;
      final pulse = 1 + math.sin(animation * math.pi * 2 + index) * .12;
      canvas.drawCircle(
        point,
        (isDestination ? 15 : 12) * pulse,
        Paint()
          ..color =
              (isDestination
                      ? const Color(0xAAE5CB83)
                      : const Color(0x8858D5CE))
                  .withValues(alpha: isDestination ? .68 : .48)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(
        point,
        isDestination ? 5 : 4,
        Paint()
          ..color = isDestination
              ? const Color(0xFFFFE4A1)
              : const Color(0xFF73DDD5),
      );
    }
  }

  void _paintEscapingRats(Canvas canvas, Size size, _StardustRift rift) {
    if (rift.points.length < 3) return;
    final midpointIndex = rift.points.length ~/ 2;
    final center = Offset(
      rift.points[midpointIndex].dx * size.width,
      rift.points[midpointIndex].dy * size.height,
    );
    final before = rift.points[midpointIndex - 1];
    final after = rift.points[midpointIndex + 1];
    final tangent = Offset(
      (after.dx - before.dx) * size.width,
      (after.dy - before.dy) * size.height,
    );
    final tangentLength = math.max(.001, tangent.distance);
    final normal = Offset(-tangent.dy, tangent.dx) / tangentLength;

    for (var ratIndex = 0; ratIndex < 2; ratIndex++) {
      final progress = (animation * 1.35 + ratIndex * .53) % 1;
      final side = ratIndex.isEven ? 1.0 : -1.0;
      final runDistance = 9 + progress * 48;
      final sway = math.sin(progress * math.pi * 4 + ratIndex) * 7;
      final point =
          center +
          normal * runDistance * side +
          Offset(tangent.dx, tangent.dy) / tangentLength * sway;
      final fade = math.sin(progress * math.pi).clamp(0.0, 1.0);
      _paintRat(
        canvas,
        point,
        .42 + progress * .08,
        auraPhase: ratIndex * .41,
        opacity: fade,
      );
    }
  }

  void _paintRhythm(Canvas canvas, Size size, Offset spirit) {
    final targetRadius = size.shortestSide * .115;
    final movingRadius = size.shortestSide * (.30 - animation * .28);
    final fogPulse = 1 + math.sin(animation * math.pi * 2) * .08;
    canvas.drawCircle(
      spirit,
      size.shortestSide * .12 * fogPulse,
      Paint()
        ..color = const Color(0xCC08070D)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    for (var index = 0; index < 6; index++) {
      final angle = index * math.pi / 3 + animation * .4;
      final end =
          spirit +
          Offset(math.cos(angle), math.sin(angle)) * size.shortestSide * .18;
      canvas.drawLine(
        spirit,
        end,
        Paint()
          ..color = const Color(0x55321B49)
          ..strokeWidth = 12
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
    _paintRatKing(canvas, size, spirit);
    _paintSistrumSeal(canvas, spirit, size.shortestSide * .085);

    canvas.drawCircle(
      spirit,
      targetRadius,
      Paint()
        ..color = Color.lerp(
          const Color(0xFFE2C47B),
          timingResult.abs() == 1
              ? const Color(0xFFC8786E)
              : const Color(0xFF69D9D2),
          missFlash,
        )!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    if (rhythmRingVisible) {
      canvas.drawCircle(
        spirit,
        movingRadius,
        Paint()
          ..color = const Color(0xFF64CFCB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    if (pawFlash > 0) {
      _paintGlowingPaw(
        canvas,
        spirit,
        scale: .9 + pawFlash * .35,
        intensity: pawFlash,
      );
    }
    if (missFlash > 0) {
      final label = switch (timingResult) {
        -2 => '稍早  +2',
        -1 => '再等等',
        0 => '精準  +4',
        1 => '錯過',
        _ => '稍晚  +2',
      };
      final isMiss = timingResult.abs() == 1;
      final feedbackPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: isMiss
                ? Color.fromRGBO(225, 144, 128, missFlash)
                : Color.fromRGBO(111, 224, 215, missFlash),
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      feedbackPainter.paint(
        canvas,
        Offset(
          spirit.dx - feedbackPainter.width / 2,
          spirit.dy - targetRadius - 42,
        ),
      );
    }

    _paintCounter(
      canvas,
      size,
      text: '$rhythmHits / 10　·　$rhythmScore / 40',
      y: spirit.dy + targetRadius + 20,
    );
  }

  void _paintRatKing(Canvas canvas, Size size, Offset center) {
    final defeat = bossDefeatProgress.clamp(0.0, 1.0);
    final opacity = (1 - defeat * .78).clamp(0.0, 1.0);
    final scale = 1 - defeat * .48;
    final shake = math.sin(animation * math.pi * 22) * 9 * bossHitFlash;
    final bossCenter = center.translate(shake, defeat * 82);
    final unit = size.shortestSide / 390;

    canvas.save();
    canvas.translate(bossCenter.dx, bossCenter.dy);
    canvas.rotate(defeat * .24);
    canvas.scale(scale * unit, scale * unit);
    canvas.translate(-bossCenter.dx, -bossCenter.dy);

    final fogPaint = Paint()
      ..color = Color.fromRGBO(21, 9, 28, .82 * opacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    canvas.drawOval(
      Rect.fromCenter(center: bossCenter, width: 178, height: 190),
      fogPaint,
    );

    final tail = Path()
      ..moveTo(bossCenter.dx - 68, bossCenter.dy + 42)
      ..cubicTo(
        bossCenter.dx - 132,
        bossCenter.dy + 70,
        bossCenter.dx - 126,
        bossCenter.dy + 124,
        bossCenter.dx - 75,
        bossCenter.dy + 118,
      );
    canvas.drawPath(
      tail,
      Paint()
        ..color = Color.fromRGBO(103, 74, 81, opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round,
    );

    final bodyPaint = Paint()
      ..shader =
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.fromRGBO(81, 67, 75, opacity),
              Color.fromRGBO(33, 28, 36, opacity),
            ],
          ).createShader(
            Rect.fromCenter(center: bossCenter, width: 145, height: 174),
          );
    canvas.drawOval(
      Rect.fromCenter(
        center: bossCenter.translate(0, 30),
        width: 142,
        height: 170,
      ),
      bodyPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: bossCenter.translate(0, -40),
        width: 122,
        height: 104,
      ),
      Paint()..color = Color.fromRGBO(69, 57, 65, opacity),
    );
    for (final dx in [-43.0, 43.0]) {
      canvas.drawCircle(
        bossCenter.translate(dx, -82),
        24,
        Paint()..color = Color.fromRGBO(94, 67, 76, opacity),
      );
      canvas.drawCircle(
        bossCenter.translate(dx, -82),
        13,
        Paint()..color = Color.fromRGBO(38, 27, 34, opacity),
      );
    }
    for (final dx in [-23.0, 23.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: bossCenter.translate(dx, -48),
          width: 20,
          height: 11,
        ),
        Paint()
          ..color = Color.lerp(
            const Color(0xFFE1AD5E),
            const Color(0xFF72E0D7),
            bossHitFlash,
          )!
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    canvas.drawCircle(
      bossCenter.translate(0, -25),
      7,
      Paint()..color = Color.fromRGBO(194, 133, 126, opacity),
    );

    final crown = Path()
      ..moveTo(bossCenter.dx - 46, bossCenter.dy - 91)
      ..lineTo(bossCenter.dx - 35, bossCenter.dy - 125)
      ..lineTo(bossCenter.dx - 10, bossCenter.dy - 103)
      ..lineTo(bossCenter.dx + 10, bossCenter.dy - 132)
      ..lineTo(bossCenter.dx + 34, bossCenter.dy - 103)
      ..lineTo(bossCenter.dx + 47, bossCenter.dy - 124)
      ..lineTo(bossCenter.dx + 49, bossCenter.dy - 87)
      ..close();
    canvas.drawPath(
      crown,
      Paint()..color = Color.fromRGBO(171, 126, 59, opacity),
    );
    canvas.drawPath(
      crown,
      Paint()
        ..color = Color.fromRGBO(232, 194, 104, opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    if (bossHitFlash > 0) {
      for (var index = 0; index < 8; index++) {
        final angle = index * math.pi / 4 + .2;
        final start = Offset(
          bossCenter.dx + math.cos(angle) * 78,
          bossCenter.dy + math.sin(angle) * 78,
        );
        final end = Offset(
          bossCenter.dx + math.cos(angle) * (108 + 18 * bossHitFlash),
          bossCenter.dy + math.sin(angle) * (108 + 18 * bossHitFlash),
        );
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = Color.fromRGBO(104, 224, 215, bossHitFlash)
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    canvas.restore();

    final hpLeft = size.width * .20;
    final hpTop = math.max(24.0, center.dy - size.shortestSide * .34);
    final hpWidth = size.width * .60;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(hpLeft, hpTop, hpWidth, 8),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xAA211B20),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(hpLeft, hpTop, hpWidth * ((10 - rhythmHits) / 10), 8),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF8B5369),
    );
    if (bossDefeated) {
      _paintCounter(canvas, size, text: '鼠王的黑霧已被擊散', y: center.dy - 126);
    }
  }

  void _paintSistrumSeal(Canvas canvas, Offset center, double radius) {
    final paint = Paint()
      ..color = const Color(0xFFD8B86D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center.translate(0, -6), radius: radius),
      math.pi,
      math.pi,
      false,
      paint,
    );
    canvas.drawLine(
      center.translate(-radius, -6),
      center.translate(-radius * .75, radius * .72),
      paint,
    );
    canvas.drawLine(
      center.translate(radius, -6),
      center.translate(radius * .75, radius * .72),
      paint,
    );
    for (final dy in [-radius * .3, radius * .15, radius * .56]) {
      canvas.drawLine(
        center.translate(-radius * .82, dy),
        center.translate(radius * .82, dy),
        paint..strokeWidth = 2.5,
      );
    }
    canvas.drawLine(
      center.translate(0, radius * .72),
      center.translate(0, radius * 1.3),
      paint..strokeWidth = 5,
    );
  }

  void _paintGlowingPaw(
    Canvas canvas,
    Offset center, {
    required double scale,
    required double intensity,
  }) {
    canvas.drawCircle(
      center,
      52 * scale,
      Paint()
        ..color = Color.fromRGBO(91, 224, 214, .48 * intensity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    final pawPaint = Paint()
      ..color = Color.lerp(
        const Color(0xFFE9CA78),
        const Color(0xFFFFFFFF),
        intensity * .5,
      )!;
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, 10 * scale),
        width: 48 * scale,
        height: 40 * scale,
      ),
      pawPaint,
    );
    for (var index = 0; index < 4; index++) {
      canvas.drawCircle(
        center.translate((-27 + index * 18) * scale, -20 * scale),
        10 * scale,
        pawPaint,
      );
    }
  }

  void _paintCounter(
    Canvas canvas,
    Size size, {
    required String text,
    required double y,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xFFF2DFAD),
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(size.width / 2 - textPainter.width / 2, y),
    );
  }

  @override
  bool shouldRepaint(covariant _BastetGamePainter oldDelegate) => true;
}

class _RunningMouse {
  final double y;
  final int direction;
  final double durationSeconds;
  final double spawnTime;
  final double verticalWave;
  final double wavePhase;
  final double scale;

  const _RunningMouse({
    required this.y,
    required this.direction,
    required this.durationSeconds,
    required this.spawnTime,
    required this.verticalWave,
    required this.wavePhase,
    required this.scale,
  });

  Offset positionAt(double elapsedSeconds) {
    final progress = ((elapsedSeconds - spawnTime) / durationSeconds).clamp(
      0.0,
      1.0,
    );
    final eased = Curves.linear.transform(progress);
    final x = direction > 0 ? -.10 + eased * 1.20 : 1.10 - eased * 1.20;
    final wave = math.sin(progress * math.pi * 4 + wavePhase) * verticalWave;
    return Offset(x, (y + wave).clamp(.12, .88));
  }
}

class _StardustRift {
  final List<Offset> points;
  final Set<int> coveredPoints = <int>{};
  int? _traceDirection;
  int? _traceIndex;
  bool _sealed = false;

  _StardustRift(this.points);

  bool get isSealed => _sealed;
  bool get isTracing => _traceDirection != null && _traceIndex != null;
  int? get destinationIndex => !isTracing
      ? null
      : _traceDirection == 1
      ? points.length - 1
      : 0;

  bool beginTrace(Offset touchPoint) {
    if (_sealed || points.length < 2) return false;
    final firstDistance = (touchPoint - points.first).distance;
    final lastDistance = (touchPoint - points.last).distance;
    if (math.min(firstDistance, lastDistance) > .095) return false;
    final startsAtFirst = firstDistance <= lastDistance;
    _traceDirection = startsAtFirst ? 1 : -1;
    _traceIndex = startsAtFirst ? 0 : points.length - 1;
    coveredPoints
      ..clear()
      ..add(_traceIndex!);
    return true;
  }

  _RiftTraceResult tracePoint(Offset touchPoint) {
    final direction = _traceDirection;
    final currentIndex = _traceIndex;
    if (_sealed || direction == null || currentIndex == null) {
      return _RiftTraceResult.unchanged;
    }
    final nextIndex = currentIndex + direction;
    if (nextIndex < 0 || nextIndex >= points.length) {
      return _RiftTraceResult.unchanged;
    }
    final distanceFromPath = _distanceToSegment(
      touchPoint,
      points[currentIndex],
      points[nextIndex],
    );
    if (distanceFromPath > .125) {
      resetTrace();
      return _RiftTraceResult.invalid;
    }
    if (distanceFromPath > .095) {
      return _RiftTraceResult.unchanged;
    }
    if ((touchPoint - points[nextIndex]).distance > .072) {
      return _RiftTraceResult.unchanged;
    }
    _traceIndex = nextIndex;
    coveredPoints.add(nextIndex);
    if (nextIndex == destinationIndex) {
      _sealed = true;
      _traceDirection = null;
      _traceIndex = null;
      return _RiftTraceResult.sealed;
    }
    return _RiftTraceResult.progressed;
  }

  void resetTrace() {
    if (_sealed) return;
    _traceDirection = null;
    _traceIndex = null;
    coveredPoints.clear();
  }

  static double _distanceToSegment(Offset point, Offset start, Offset end) {
    final segment = end - start;
    final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
    if (lengthSquared == 0) return (point - start).distance;
    final projection =
        ((point.dx - start.dx) * segment.dx +
            (point.dy - start.dy) * segment.dy) /
        lengthSquared;
    final closest = start + segment * projection.clamp(0.0, 1.0);
    return (point - closest).distance;
  }
}

enum _RiftTraceResult { unchanged, progressed, invalid, sealed }
