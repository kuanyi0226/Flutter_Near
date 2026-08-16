import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class FeastBubbleEffect extends StatefulWidget {
  final int cheerCount;
  final Color bubbleColor;

  const FeastBubbleEffect({
    super.key,
    required this.cheerCount,
    required this.bubbleColor,
  });

  @override
  State<FeastBubbleEffect> createState() => _FeastBubbleEffectState();
}

class _FeastBubbleEffectState extends State<FeastBubbleEffect>
    with SingleTickerProviderStateMixin {
  final math.Random _random = math.Random();
  final ValueNotifier<Duration> _elapsed = ValueNotifier<Duration>(
    Duration.zero,
  );
  List<_BubbleMotion> _motions = <_BubbleMotion>[];
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _syncMotions();
    _ticker = createTicker((elapsed) {
      // ValueNotifier 只通知 CustomPainter，不觸發聊天室整棵 widget tree rebuild。
      _elapsed.value = elapsed;
    })..start();
  }

  @override
  void didUpdateWidget(covariant FeastBubbleEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cheerCount != widget.cheerCount) _syncMotions();
  }

  void _syncMotions() {
    final perSide = (1 + widget.cheerCount).clamp(1, 20).toInt();
    final target = perSide * 2;
    final next = List<_BubbleMotion>.of(_motions);
    final isInitialPopulation = next.isEmpty;
    final elapsedMs = _elapsed.value.inMicroseconds / 1000.0;

    while (next.length < target) {
      final index = next.length;
      final durationMs = 5200 + _random.nextInt(3600);
      final initialSpreadMs = target <= 1
          ? 0.0
          : (index / (target - 1)) * 2200.0;
      final spawnDelayMs = isInitialPopulation
          ? initialSpreadMs + _random.nextDouble() * 220.0
          : _random.nextDouble() * 900.0;
      next.add(
        _BubbleMotion(
          right: index.isOdd,
          durationMs: durationMs,
          spawnAtMs: elapsedMs + spawnDelayMs,
          seed: _random.nextDouble(),
        ),
      );
    }

    if (next.length > target) {
      next.removeRange(target, next.length);
    }
    _motions = next;
  }

  double _largeChance() =>
      (0.10 + (widget.cheerCount - 5) * 0.05).clamp(0.10, 0.35);

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return CustomPaint(
              size: Size(constraints.maxWidth, constraints.maxHeight),
              painter: _FeastBubblePainter(
                motions: _motions,
                elapsed: _elapsed,
                bubbleColor: widget.bubbleColor,
                largeChance: _largeChance(),
                canBeLarge: widget.cheerCount >= 5,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BubbleMotion {
  final bool right;
  final int durationMs;
  final double spawnAtMs;
  final double seed;

  const _BubbleMotion({
    required this.right,
    required this.durationMs,
    required this.spawnAtMs,
    required this.seed,
  });
}

class _FeastBubblePainter extends CustomPainter {
  final List<_BubbleMotion> motions;
  final ValueListenable<Duration> elapsed;
  final Color bubbleColor;
  final double largeChance;
  final bool canBeLarge;

  _FeastBubblePainter({
    required this.motions,
    required this.elapsed,
    required this.bubbleColor,
    required this.largeChance,
    required this.canBeLarge,
  }) : super(repaint: elapsed);

  double _fraction(double value) => value - value.floorToDouble();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final elapsedMs = elapsed.value.inMicroseconds / 1000.0;

    for (final motion in motions) {
      // 每個生命週期都從底部 t=0 開始；尚未到生成時間時完全不繪製，
      // 因此乾杯新增的泡泡不會憑空出現在半空。
      if (elapsedMs < motion.spawnAtMs) continue;
      final cyclePosition = (elapsedMs - motion.spawnAtMs) / motion.durationMs;
      final cycle = cyclePosition.floor();
      final t = cyclePosition - cycle;
      final cycleSeed = _fraction(motion.seed + cycle * .61803398875);
      final horizontalSeed = _fraction(motion.seed * .73 + cycle * .754877666);
      final swaySeed = _fraction(motion.seed * .37 + cycle * .56984029);
      final earlyBurstSeed = _fraction(
        motion.seed * .41 + cycle * .41421356237,
      );
      final bubbleSize = canBeLarge && cycleSeed < largeChance
          ? 27 + _fraction(cycleSeed * 11.0) * 8
          : 13 + _fraction(cycleSeed * 17.0) * 8;
      final wobble = math.sin((t * math.pi * 4) + swaySeed * 8) * 14;
      final sideBase = size.width * (motion.right ? .93 : .07);
      final x = sideBase + wobble + (horizontalSeed - .5) * size.width * .08;
      final y = size.height + bubbleSize - t * (size.height + bubbleSize + 40);

      // 泡泡越過螢幕中線後，部分生命週期有機會提早爆裂；其餘泡泡
      // 仍會一路漂浮到上方才破裂，避免所有泡泡在同一高度消失。
      final mayBurstAboveHalf = earlyBurstSeed < .45;
      final earlyBurstHeight =
          size.height * (.24 + _fraction(earlyBurstSeed * 13.0) * .22);
      final earlyBurstT =
          ((size.height + bubbleSize - earlyBurstHeight) /
                  (size.height + bubbleSize + 40))
              .clamp(.06, .95)
              .toDouble();
      final ruptureStart = mayBurstAboveHalf ? earlyBurstT : .95;
      const burstDurationMs = 120.0;
      final ruptureDuration = burstDurationMs / motion.durationMs;
      final ruptureProgress = t > ruptureStart
          ? ((t - ruptureStart) / ruptureDuration).clamp(0.0, 1.0).toDouble()
          : 0.0;
      // 本體不做淡出：爆裂初始短暫保留，接著直接消失，只留下放射狀破裂圖案。
      final bubbleOpacity = ruptureProgress < .10 ? 1.0 : 0.0;
      final burstOpacity = ruptureProgress > 0 && ruptureProgress < .82
          ? 1.0
          : 0.0;
      final scale = t < .06 ? (t / .06).clamp(0.0, 1.0) : 1.0;
      final drawnSize = bubbleSize * scale;
      if ((bubbleOpacity <= 0 && burstOpacity <= 0) || drawnSize <= 0) {
        continue;
      }

      canvas.save();
      canvas.translate(x - drawnSize / 2, y - drawnSize / 2);
      _BubblePainter.paintBubble(
        canvas,
        Size.square(drawnSize),
        bubbleColor,
        bubbleOpacity,
      );
      if (burstOpacity > 0) {
        _BubblePainter.paintRupture(
          canvas,
          Size.square(drawnSize),
          bubbleColor,
          ruptureProgress,
          swaySeed,
          burstOpacity,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _FeastBubblePainter oldDelegate) =>
      oldDelegate.motions != motions ||
      oldDelegate.bubbleColor != bubbleColor ||
      oldDelegate.largeChance != largeChance ||
      oldDelegate.canBeLarge != canBeLarge;
}

class _BubblePainter {
  static void paintBubble(
    Canvas canvas,
    Size size,
    Color color,
    double opacity,
  ) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.35, -.45),
        radius: .8,
        colors: [
          Colors.white.withOpacity(.72 * opacity),
          color.withOpacity(.58 * opacity),
          color.withOpacity(.20 * opacity),
        ],
        stops: const [.06, .34, 1],
      ).createShader(rect)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(size.center(Offset.zero), size.width / 2, paint);

    final rim = Paint()
      ..color = Colors.white.withOpacity(.48 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(size.center(Offset.zero), size.width / 2 - .7, rim);

    final highlight = Paint()
      ..color = Colors.white.withOpacity(.8 * opacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * .22,
        size.height * .13,
        size.width * .24,
        size.height * .13,
      ),
      highlight,
    );
  }

  static void paintRupture(
    Canvas canvas,
    Size size,
    Color color,
    double progress,
    double seed,
    double opacity,
  ) {
    final center = size.center(Offset.zero);
    // 破裂特效限制在泡泡本身大小內，只保留酒色放射線。
    final radius = size.width * .5;
    final radialLine = Paint()
      ..color = color.withOpacity(.94 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (1.0 + size.width * .035).clamp(1.0, 2.2).toDouble();
    for (var index = 0; index < 8; index++) {
      final angle = seed * math.pi * 2 + index * math.pi / 4;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final inner = center + direction * radius * (.18 + progress * .08);
      final outer = center + direction * radius * (.82 + progress * .15);
      canvas.drawLine(inner, outer, radialLine);
    }
  }
}
