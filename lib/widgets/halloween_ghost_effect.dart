import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class HalloweenGhostEffect extends StatefulWidget {
  const HalloweenGhostEffect({super.key});

  @override
  State<HalloweenGhostEffect> createState() => _HalloweenGhostEffectState();
}

class _HalloweenGhostEffectState extends State<HalloweenGhostEffect>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<Duration> _elapsed = ValueNotifier(Duration.zero);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) => _elapsed.value = elapsed)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _GhostPainter(_elapsed)),
    ),
  );
}

class _GhostPainter extends CustomPainter {
  final ValueListenable<Duration> elapsed;
  const _GhostPainter(this.elapsed) : super(repaint: elapsed);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final seconds = elapsed.value.inMilliseconds / 1000.0;
    for (var index = 0; index < 18; index++) {
      final seed = index * .61803398875;
      final period = 5.5 + (index % 5) * .7;
      final progress = (seconds / period + seed) % 1.0;
      final fromLeft = index.isEven;
      final verticalBase = ((index * 47) % 100) / 100;
      final x = fromLeft
          ? -50 + progress * (size.width + 100)
          : size.width + 50 - progress * (size.width + 100);
      final y =
          size.height * verticalBase +
          math.sin(progress * math.pi * 4 + index) * 26;
      final ghostSize = 24.0 + (index % 4) * 7;
      final opacity = math.sin(progress * math.pi).clamp(0.0, 1.0) * .48;
      _paintGhost(canvas, Offset(x, y), ghostSize, opacity);
    }
  }

  void _paintGhost(Canvas canvas, Offset center, double size, double opacity) {
    final body = Paint()
      ..color = const Color(0xFFC7E5DE).withValues(alpha: opacity);
    final eye = Paint()
      ..color = const Color(0xFF42504E).withValues(alpha: opacity * .9);
    final path = Path()
      ..moveTo(center.dx - size * .45, center.dy + size * .42)
      ..lineTo(center.dx - size * .45, center.dy - size * .02)
      ..arcToPoint(
        Offset(center.dx + size * .45, center.dy - size * .02),
        radius: Radius.circular(size * .45),
      )
      ..lineTo(center.dx + size * .45, center.dy + size * .42)
      ..quadraticBezierTo(
        center.dx + size * .28,
        center.dy + size * .24,
        center.dx + size * .12,
        center.dy + size * .42,
      )
      ..quadraticBezierTo(
        center.dx,
        center.dy + size * .24,
        center.dx - size * .12,
        center.dy + size * .42,
      )
      ..quadraticBezierTo(
        center.dx - size * .28,
        center.dy + size * .24,
        center.dx - size * .45,
        center.dy + size * .42,
      )
      ..close();
    canvas.drawPath(path, body);
    canvas.drawCircle(
      Offset(center.dx - size * .14, center.dy - size * .03),
      size * .045,
      eye,
    );
    canvas.drawCircle(
      Offset(center.dx + size * .14, center.dy - size * .03),
      size * .045,
      eye,
    );
  }

  @override
  bool shouldRepaint(covariant _GhostPainter oldDelegate) => false;
}
