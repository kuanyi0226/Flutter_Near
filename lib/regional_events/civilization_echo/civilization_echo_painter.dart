import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import 'civilization_echo_controller.dart';
import 'civilization_echo_models.dart';

part 'factory/factory_civilization_echo_painter.dart';

class CivilizationEchoPainter extends CustomPainter {
  final CivilizationEchoController controller;
  final ui.Image? background;
  final List<ui.Image?> characterSprites;
  final List<ui.Image?> objectSprites;
  final List<ui.Image?> effectSprites;
  final List<ui.Image?> animalSprites;
  final Map<String, ui.Image?> sceneEffectSprites;
  final List<ui.Image> guardianFrames;
  final List<Duration> guardianFrameDurations;
  static final Expando<_SunbeamVisibility> _sunbeamVisibility = Expando();
  final Map<EchoSunbeamState, _SunbeamGeometry> _sunbeamGeometryCache = {};
  final Paint _sunbeamMeshPaint = Paint()..isAntiAlias = true;
  final Paint _sunbeamLandingPaint = Paint()..isAntiAlias = true;
  double? _guardianScreenX;
  double? _guardianScreenY;
  double _guardianVelocityX = 0;
  double _guardianVelocityY = 0;
  double? _lastGuardianClock;

  CivilizationEchoPainter({
    required this.controller,
    required this.background,
    required this.characterSprites,
    required this.objectSprites,
    required this.effectSprites,
    required this.animalSprites,
    this.sceneEffectSprites = const {},
    this.guardianFrames = const [],
    this.guardianFrameDurations = const [],
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const List<double> _objectBeforeAnchorY = [
    1,
    1,
    1,
    1,
    1,
    .966,
    .936,
    .897,
    .931,
    1,
  ];

  static const List<double> _objectAfterAnchorY = [
    .946,
    .980,
    .951,
    .956,
    .995,
    .917,
    .863,
    .878,
    .883,
    .956,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final projection = _SceneProjection.create(
      size: size,
      controller: controller,
      background: background,
    );

    _paintBackground(canvas, size, projection);
    if (controller.isFactory) {
      _paintFactoryFarAtmosphere(canvas, size, projection);
      _paintFactoryRecoveryBackground(canvas, size, projection);
    } else {
      _paintFarAtmosphere(canvas, size);
      _paintSunbeams(canvas, size, projection);
    }
    _paintGroundEffects(canvas, size, projection);
    _paintObjects(canvas, size, projection);
    if (controller.isFactory) {
      _paintFactoryObjectMechanics(canvas, size, projection);
    } else {
      _paintNatureEvents(canvas, size, projection);
    }
    _paintHazards(canvas, size, projection);
    _paintCharacter(canvas, size, projection);
    _paintOrdinaryPurification(canvas, size, projection);
    _paintForegroundEffects(canvas, size, projection);
    if (controller.isFactory) {
      _paintFactoryForeground(canvas, size, projection);
    }
    _paintVignette(canvas, size);
  }

  void _paintBackground(Canvas canvas, Size size, _SceneProjection projection) {
    final image = background;
    if (image == null) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = AppColors.backgroundDark,
      );
      return;
    }

    canvas.drawImageRect(
      image,
      projection.backgroundSource,
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );

    if (controller.isFactory) {
      _paintFactoryBackgroundTone(canvas, size);
      return;
    }

    final unrestored = 1 - controller.restorationProgress;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = AppColors.backgroundDark.withValues(
          alpha: .07 + unrestored * .27,
        ),
    );

    final warmCenter = Offset(
      size.width * (.62 + controller.restorationProgress * .12),
      size.height * .39,
    );
    final warmGlow =
        RadialGradient(
          colors: [
            const Color(
              0xFFFFE7C0,
            ).withValues(alpha: .03 + controller.restorationProgress * .17),
            Colors.transparent,
          ],
          stops: const [0, 1],
        ).createShader(
          Rect.fromCircle(center: warmCenter, radius: size.width * .78),
        );
    canvas.drawRect(Offset.zero & size, Paint()..shader = warmGlow);

    final upperMist = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        const Color(0xFFDCE7E4).withValues(alpha: .16),
        Colors.transparent,
      ],
      stops: const [0, .42],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = upperMist);
  }

  void _paintFarAtmosphere(Canvas canvas, Size size) {
    final restored = controller.restorationProgress;
    final clock = controller.animationClock;

    final hazeShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.transparent,
        const Color(0xFFE7E2CF).withValues(alpha: .025 + restored * .035),
        Colors.transparent,
      ],
      stops: const [.18, .56, .88],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = hazeShader);

    final glowPaint = Paint()
      ..color = AppColors.accentPink.withValues(alpha: .035 + restored * .07)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    final crispPaint = Paint()
      ..color = const Color(0xFFFFF2DC).withValues(alpha: .12 + restored * .16);

    for (var index = 0; index < 18; index++) {
      final seedX = ((index * 43) % 101) / 101;
      final seedY = ((index * 29) % 83) / 100;
      final speed = .055 + (index % 5) * .008;
      final x =
          (size.width * seedX + math.sin(clock * speed + index) * 24) %
          size.width;
      final y =
          size.height * (.13 + seedY * .62) +
          math.cos(clock * (speed + .025) + index * 1.7) * 8;
      final radius = 1.0 + (index % 3) * .65;
      canvas.drawCircle(Offset(x, y), radius * 2.2, glowPaint);
      canvas.drawCircle(Offset(x, y), radius, crispPaint);
    }
  }

  void _paintSunbeams(Canvas canvas, Size size, _SceneProjection projection) {
    if (_sunbeamGeometryCache.length > controller.sunbeams.length) {
      final activeSunbeams = controller.sunbeams.toSet();
      _sunbeamGeometryCache.removeWhere(
        (sunbeam, _) => !activeSunbeams.contains(sunbeam),
      );
    }

    for (final sunbeam in controller.sunbeams) {
      final groundX = projection.worldToScreenX(sunbeam.x);
      final beamWidth = (size.width * .15).clamp(54.0, 82.0).toDouble();
      var geometry = _sunbeamGeometryCache[sunbeam];
      if (geometry == null ||
          !geometry.matches(size: size, worldScale: projection.worldScale)) {
        geometry = _buildSunbeamGeometry(
          size: size,
          projection: projection,
          sunbeam: sunbeam,
          beamWidth: beamWidth,
        );
        _sunbeamGeometryCache[sunbeam] = geometry;
      }

      final visibility = _sunbeamVisibility[sunbeam] ??= _SunbeamVisibility(
        lastClock: controller.animationClock,
      );
      final frameDelta = (controller.animationClock - visibility.lastClock)
          .clamp(0.0, 1 / 20)
          .toDouble();
      visibility.lastClock = controller.animationClock;

      final fullyOutsideViewport =
          groundX + geometry.bounds.right < -2 ||
          groundX + geometry.bounds.left > size.width + 2;
      if (fullyOutsideViewport) {
        visibility.reveal = 0;
        continue;
      }

      visibility.reveal = math.min(1.0, visibility.reveal + frameDelta / 2.1);
      final initialReveal = _smoothStep(0, 3.15, sunbeam.elapsed);
      final reveal = math.min(initialReveal, visibility.reveal);
      if (reveal <= .001) continue;

      final opacity = _smoothStep(0, .58, reveal);
      final fadeFilter = opacity >= .999
          ? null
          : ColorFilter.mode(
              Colors.white.withValues(alpha: opacity),
              BlendMode.modulate,
            );
      _sunbeamMeshPaint.colorFilter = fadeFilter;
      _sunbeamLandingPaint
        ..shader = geometry.landingShader
        ..colorFilter = fadeFilter;

      canvas.save();
      canvas.translate(groundX, 0);
      final revealBottom = ui.lerpDouble(
        geometry.topY,
        geometry.bottomY,
        _easeOutCubic(reveal),
      )!;
      canvas.clipRect(
        Rect.fromLTRB(
          geometry.bounds.left - 2,
          geometry.topY - 2,
          geometry.bounds.right + 2,
          revealBottom + 2,
        ),
      );
      canvas.drawVertices(
        geometry.vertices,
        BlendMode.srcOver,
        _sunbeamMeshPaint,
      );
      canvas.drawOval(geometry.landingRect, _sunbeamLandingPaint);
      canvas.restore();
    }
  }

  _SunbeamGeometry _buildSunbeamGeometry({
    required Size size,
    required _SceneProjection projection,
    required EchoSunbeamState sunbeam,
    required double beamWidth,
  }) {
    final topY = -size.height * .1;
    final bottom = Offset(0, projection.groundY + 12);
    final verticalDistance = bottom.dy - topY;
    final sourceDelta = (sunbeam.sourceX - sunbeam.x) * projection.worldScale;
    final top = Offset(
      sourceDelta - math.tan(sunbeam.fallAngle) * verticalDistance,
      topY,
    );
    final centerMidX =
        ui.lerpDouble(top.dx, bottom.dx, .5)! +
        math.sin(sunbeam.phaseOffset) * beamWidth * .06;

    const lateralPositions = <double>[-1, -.72, -.38, 0, .38, .72, 1];
    const lateralOpacities = <double>[0, .08, .42, 1, .42, .08, 0];
    const verticalPositions = <double>[0, .16, .42, .7, .9, 1];
    const verticalOpacities = <double>[.12, .58, 1, .78, .38, 0];
    final positions = <Offset>[];
    final colors = <Color>[];

    for (var row = 0; row < verticalPositions.length; row++) {
      final t = verticalPositions[row];
      final inverse = 1 - t;
      final centerX =
          inverse * inverse * top.dx +
          2 * inverse * t * centerMidX +
          t * t * bottom.dx;
      final y = ui.lerpDouble(top.dy, bottom.dy, t)!;
      final easedWidth = _smoothStep(0, 1, t);
      final halfWidth = ui.lerpDouble(
        beamWidth * .16,
        beamWidth * .52,
        easedWidth,
      )!;
      for (var column = 0; column < lateralPositions.length; column++) {
        final alpha = .19 * lateralOpacities[column] * verticalOpacities[row];
        positions.add(
          Offset(centerX + lateralPositions[column] * halfWidth, y),
        );
        colors.add(const Color(0xFFFFECAA).withValues(alpha: alpha));
      }
    }

    final indices = <int>[];
    final columns = lateralPositions.length;
    for (var row = 0; row < verticalPositions.length - 1; row++) {
      for (var column = 0; column < columns - 1; column++) {
        final topLeft = row * columns + column;
        final bottomLeft = topLeft + columns;
        indices.addAll([
          topLeft,
          bottomLeft,
          topLeft + 1,
          topLeft + 1,
          bottomLeft,
          bottomLeft + 1,
        ]);
      }
    }

    final meshLeft = positions.fold<double>(
      double.infinity,
      (value, point) => math.min(value, point.dx),
    );
    final meshRight = positions.fold<double>(
      double.negativeInfinity,
      (value, point) => math.max(value, point.dx),
    );

    final landingRect = Rect.fromCenter(
      center: bottom,
      width: beamWidth * 1.35,
      height: beamWidth * .28,
    );
    final left = math.min(meshLeft, landingRect.left);
    final right = math.max(meshRight, landingRect.right);
    return _SunbeamGeometry(
      size: size,
      worldScale: projection.worldScale,
      vertices: ui.Vertices(
        VertexMode.triangles,
        positions,
        colors: colors,
        indices: indices,
      ),
      bounds: Rect.fromLTRB(left, topY, right, bottom.dy),
      topY: topY,
      bottomY: bottom.dy,
      landingRect: landingRect,
      landingShader: const RadialGradient(
        colors: [
          Color.fromRGBO(255, 237, 178, .2),
          Color.fromRGBO(255, 237, 178, .05),
          Colors.transparent,
        ],
        stops: [0, .48, 1],
      ).createShader(landingRect),
    );
  }

  void _paintGroundEffects(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final effect = controller.effect;

    final playerX = projection.worldToScreenX(controller.playerX);
    final groundY = projection.groundY;

    if (effect == CivilizationEchoEffect.special &&
        _spriteAt(effectSprites, 1) != null) {
      final skill = controller.run.character.skill(
        CivilizationSkillType.special,
      );
      final targeted = skill.delivery == CivilizationSkillDelivery.multiPulse;
      final target = controller.visualSkillTarget;
      if (targeted && target != null) {
        _paintTargetedSpecial(canvas, size, projection, skill, target);
        return;
      }
      final progress = _easeOutCubic(controller.effectProgress);
      final fade = _oneShotOpacity(
        controller.effectProgress,
        fadeOutStart: .72,
      );
      final width = (size.width * (.42 + progress * .16))
          .clamp(180.0, 286.0)
          .toDouble();
      final centerX = playerX;
      final targetGround = Offset(centerX, groundY);
      final centerY = groundY - 4;
      final rect = Rect.fromCenter(
        center: Offset(centerX, centerY),
        width: width,
        height: width * .37,
      );
      _drawEffectSequence(
        canvas,
        row: 1,
        progress: progress,
        destination: rect,
        opacity: .82 * fade,
      );
      _drawGroundRings(
        canvas,
        center: targetGround,
        width: width,
        progress: progress,
        opacity: fade,
      );
    }

    if (effect == CivilizationEchoEffect.ritual &&
        _spriteAt(effectSprites, 2) != null) {
      final skill = controller.grandRitualSkill;
      if (skill.delivery == CivilizationSkillDelivery.chargedSingleTarget) {
        _paintChargedRitual(canvas, size, projection, skill);
        return;
      }
      final progress = controller.effectProgress;
      final entrance = _smoothStep(0, .2, progress);
      final exit = 1 - _smoothStep(.78, 1, progress);
      final opacity = entrance * exit;
      final width = (size.width * (1.03 + entrance * .15))
          .clamp(340.0, 570.0)
          .toDouble();
      final rect = Rect.fromCenter(
        center: Offset(playerX, groundY - 8),
        width: width,
        height: width * .42,
      );

      final ritualGlow = RadialGradient(
        colors: [
          const Color(0xFFFFF0D6).withValues(alpha: .22 * opacity),
          AppColors.accentPink.withValues(alpha: .10 * opacity),
          Colors.transparent,
        ],
        stops: const [0, .48, 1],
      ).createShader(Rect.fromCircle(center: rect.center, radius: width * .56));
      canvas.drawOval(
        Rect.fromCenter(
          center: rect.center,
          width: width * 1.08,
          height: rect.height * 1.34,
        ),
        Paint()..shader = ritualGlow,
      );

      _drawEffectSequence(
        canvas,
        row: 2,
        progress: _easeInOutCubic(progress),
        destination: rect,
        opacity: .88 * opacity,
      );
      _drawGroundRings(
        canvas,
        center: rect.center,
        width: width,
        progress: progress * 1.8,
        opacity: opacity,
        ritual: true,
      );
      _drawRitualPulses(
        canvas,
        center: rect.center,
        maximumWidth: width * 1.08,
      );

      final columnRect = Rect.fromCenter(
        center: Offset(playerX, groundY - size.height * .22),
        width: width * .34,
        height: size.height * .48,
      );
      final columnShader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          const Color(0xFFFFF4D8).withValues(alpha: .18 * opacity),
          AppColors.accentPink.withValues(alpha: .045 * opacity),
          Colors.transparent,
        ],
      ).createShader(columnRect);
      canvas.drawRect(columnRect, Paint()..shader = columnShader);
    }
  }

  void _paintTargetedSpecial(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
    CivilizationSkillDefinition skill,
    CivilizationObjectState target,
  ) {
    final progress = controller.effectProgress;
    final entrance = _smoothStep(0, .13, progress);
    final fade = entrance * (1 - _smoothStep(.82, 1, progress));
    final targetGround = Offset(
      projection.worldToScreenX(target.spawn.x),
      projection.groundY + target.spawn.groundOffsetY,
    );
    final visualHeight = (size.height * .47).clamp(320.0, 500.0).toDouble();
    final visualWidth = (visualHeight * .75)
        .clamp(size.width * .68, size.width * .88)
        .toDouble();
    final rect = Rect.fromLTWH(
      targetGround.dx - visualWidth * .5,
      // special_vfx 可見像素底線約在 cell 高度的 79%；以可見法陣
      // 對齊目標腳底，避免透明畫布留白讓法陣看似浮在半空。
      targetGround.dy - visualHeight * .79,
      visualWidth,
      visualHeight,
    );
    final eye = Offset(targetGround.dx, rect.top + visualHeight * .22);

    final auraRect = Rect.fromCenter(
      center: eye,
      width: visualWidth * 1.12,
      height: visualWidth * .78,
    );
    canvas.drawOval(
      auraRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF2C0).withValues(alpha: .18 * fade),
            const Color(0xFF63CFCB).withValues(alpha: .06 * fade),
            Colors.transparent,
          ],
        ).createShader(auraRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    final beamRect = Rect.fromLTRB(
      targetGround.dx - visualWidth * .105,
      eye.dy + visualHeight * .07,
      targetGround.dx + visualWidth * .105,
      targetGround.dy + 2,
    );
    canvas.drawRect(
      beamRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFFFAE8).withValues(alpha: .36 * fade),
            const Color(0xFFFFDE84).withValues(alpha: .18 * fade),
            const Color(0xFF73D7D2).withValues(alpha: .07 * fade),
            Colors.transparent,
          ],
          stops: const [0, .45, .78, 1],
        ).createShader(beamRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
    );

    final groundGlow = Rect.fromCenter(
      center: targetGround,
      width: visualWidth * .92,
      height: visualWidth * .21,
    );
    canvas.drawOval(
      groundGlow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF2C2).withValues(alpha: .28 * fade),
            const Color(0xFF5AC6C4).withValues(alpha: .09 * fade),
            Colors.transparent,
          ],
        ).createShader(groundGlow),
    );

    _drawEffectSequence(
      canvas,
      row: 1,
      progress: _easeInOutCubic(progress),
      destination: rect,
      opacity: .96 * fade,
    );
    _drawGroundRings(
      canvas,
      center: targetGround,
      width: visualWidth * .94,
      progress: progress * 1.18,
      opacity: .9 * fade,
      ritual: true,
    );

    final interval = math.max(
      .001,
      skill.pulseInterval.inMicroseconds / Duration.microsecondsPerSecond,
    );
    final pulsePhase = ((controller.effectAge / interval) % 1).toDouble();
    final pulseGlow = math.sin(pulsePhase * math.pi).clamp(0.0, 1.0);
    canvas.drawCircle(
      eye,
      visualWidth * (.07 + pulseGlow * .06),
      Paint()
        ..shader = ui.Gradient.radial(
          eye,
          visualWidth * .13,
          [
            const Color(0xFFFFFAE6).withValues(alpha: .36 * pulseGlow * fade),
            const Color(0xFFFFC95C).withValues(alpha: .08 * fade),
            Colors.transparent,
          ],
          const [0, .46, 1],
        ),
    );
  }

  void _paintChargedRitual(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
    CivilizationSkillDefinition skill,
  ) {
    final totalSeconds = math.max(
      .001,
      skill.castDuration.inMicroseconds / Duration.microsecondsPerSecond,
    );
    final chargeSeconds = math.max(
      .001,
      skill.firstPulseDelay.inMicroseconds / Duration.microsecondsPerSecond,
    );
    final chargeProgress = (controller.effectAge / chargeSeconds)
        .clamp(0.0, 1.0)
        .toDouble();
    final playerCenter = Offset(
      projection.worldToScreenX(controller.playerX),
      projection.groundY,
    );
    final impactAge = math.max(0.0, controller.effectAge - chargeSeconds);

    // 角色、祭壇、WebP 和沙塵維持俐落收尾。
    const primaryEndSeconds = .76;
    final primaryOpacity =
        1 -
        _smoothStep(
          primaryEndSeconds - .12,
          primaryEndSeconds,
          controller.effectAge,
        );

    // 四道光束與四個日輪使用獨立生命週期：
    // 0.88 秒以前保持完整可見，之後用完整 0.5 秒平滑淡出。
    //
    // 不使用 effectProgress，避免 castDuration 調整後淡出區間被壓縮；
    // 也不在淡出結束的同一幀清除 Effect，角色設定另留 0.08 秒安全尾端。
    const celestialFadeStartSeconds = .88;
    const celestialFadeEndSeconds = 1.38;
    final celestialOpacity =
        1 -
        _smoothStep(
          celestialFadeStartSeconds,
          celestialFadeEndSeconds,
          controller.effectAge,
        );

    final impactProgress = (impactAge / .24).clamp(0.0, 1.0).toDouble();
    final impact = controller.skillPulsesApplied > 0
        ? _smoothStep(0, .06, impactAge)
        : 0.0;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xFF0C1220).withValues(
          alpha: (.08 * chargeProgress + .22 * impact) * primaryOpacity,
        ),
    );

    final altarWidth = (size.width * .90).clamp(320.0, 520.0).toDouble();
    _drawGroundRings(
      canvas,
      center: playerCenter,
      width: altarWidth,
      progress: controller.effectAge * .28,
      opacity: .86 * primaryOpacity,
      ritual: true,
    );

    final altarGlowRect = Rect.fromCenter(
      center: playerCenter - const Offset(0, 3),
      width: altarWidth * .92,
      height: altarWidth * .25,
    );
    canvas.drawOval(
      altarGlowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFE297).withValues(alpha: .24 * primaryOpacity),
            const Color(0xFF37AFAE).withValues(alpha: .07 * primaryOpacity),
            Colors.transparent,
          ],
        ).createShader(altarGlowRect),
    );

    for (var step = 0; step < 3; step++) {
      final stepRect = Rect.fromCenter(
        center: playerCenter - Offset(0, step * 4.0),
        width: altarWidth * (.48 - step * .07),
        height: 10 + step * 2,
      );
      canvas.drawOval(
        stepRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = const Color(
            0xFFD9B564,
          ).withValues(alpha: (.42 - step * .08) * primaryOpacity),
      );
    }

    for (var index = 0; index < 22; index++) {
      final phase = (controller.animationClock * .13 + index / 22) % 1;
      final angle = index * 2.399 + controller.animationClock * .12;
      final radius = altarWidth * (.12 + (index % 5) * .055);
      final sand = Offset(
        playerCenter.dx + math.cos(angle) * radius,
        playerCenter.dy - phase * 218 + math.sin(angle) * 14,
      );
      canvas.drawCircle(
        sand,
        1 + index % 3 * .45,
        Paint()
          ..color = const Color(
            0xFFD7AD5E,
          ).withValues(alpha: (.16 + phase * .3) * primaryOpacity),
      );
    }

    final target = controller.visualSkillTarget;
    if (target == null) return;

    final targetGround = Offset(
      projection.worldToScreenX(target.spawn.x),
      projection.groundY + target.spawn.groundOffsetY,
    );
    final width = (size.width * .94).clamp(340.0, 540.0).toDouble();
    final visualHeight = math.min(size.height * .61, width / .75);

    _paintContinuousRitualSand(
      canvas,
      center: targetGround,
      width: width,
      elapsed: controller.effectAge,
      totalSeconds: totalSeconds,
      opacity: primaryOpacity,
      impactBoost: impact,
    );

    const sunOffsets = <Offset>[
      Offset(-.27, -.72),
      Offset(-.07, -.96),
      Offset(.21, -.8),
      Offset(.06, -.61),
    ];
    const sunScales = <double>[.09, .13, .075, .095];

    for (var index = 0; index < sunOffsets.length; index++) {
      final entrance = _smoothStep(
        .08 + index * .11,
        .30 + index * .10,
        chargeProgress,
      );
      final sunOpacity = entrance * celestialOpacity;
      if (sunOpacity <= .001) continue;

      final sun =
          targetGround +
          Offset(width * sunOffsets[index].dx, width * sunOffsets[index].dy);

      // 半徑只依出場進度變化，不依淡出透明度縮小。
      // 這樣離場時是純粹淡出，而不是縮小後突然消失。
      final radius = width * sunScales[index] * (.82 + entrance * .18);
      _drawDawnSunDisc(canvas, sun, radius, sunOpacity);

      if (controller.skillPulsesApplied == 0) {
        final focusEnd = targetGround - const Offset(0, 6);
        final focusPath = Path()
          ..moveTo(sun.dx, sun.dy + radius * .65)
          ..lineTo(focusEnd.dx, focusEnd.dy);
        canvas.drawPath(
          focusPath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .8 + index * .16
            ..color = const Color(
              0xFFFFE6A2,
            ).withValues(alpha: .28 * sunOpacity)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
      }
    }

    if (controller.skillPulsesApplied > 0 && celestialOpacity > .001) {
      for (var index = 0; index < 4; index++) {
        final xOffset = (index - 1.5) * width * .075;

        // 光束由螢幕頂端之外降下。
        final top = Offset(
          targetGround.dx + xOffset,
          -size.height * (.14 + index * .018),
        );
        final bottom = targetGround - const Offset(0, 4);

        // 寬度只取決於命中展開程度，不乘 celestialOpacity。
        // 淡出時只降低 alpha，避免光束先縮窄再被硬切。
        final beamHalfWidth = width * (.045 + index % 2 * .013) * impact;
        final beam = Path()
          ..moveTo(top.dx - beamHalfWidth * .38, top.dy)
          ..lineTo(bottom.dx - beamHalfWidth, bottom.dy)
          ..lineTo(bottom.dx + beamHalfWidth, bottom.dy)
          ..lineTo(top.dx + beamHalfWidth * .38, top.dy)
          ..close();

        final beamShader = ui.Gradient.linear(
          top,
          bottom,
          [
            const Color(
              0xFFFFF8DD,
            ).withValues(alpha: .48 * impact * celestialOpacity),
            const Color(
              0xFFFFE5A0,
            ).withValues(alpha: .22 * impact * celestialOpacity),
            const Color(
              0xFFBCEDE6,
            ).withValues(alpha: .08 * impact * celestialOpacity),
          ],
          const [0, .62, 1],
        );

        canvas.drawPath(
          beam,
          Paint()
            ..shader = beamShader
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
        canvas.drawPath(beam, Paint()..shader = beamShader);
      }
    }

    if (controller.skillPulsesApplied > 0) {
      final impactRect = Rect.fromCenter(
        center: targetGround,
        width: width * (.38 + (1 - impact) * .4),
        height: width * (.09 + (1 - impact) * .12),
      );
      canvas.drawOval(
        impactRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * impact
          ..color = const Color(
            0xFFFFE08F,
          ).withValues(alpha: .58 * impact * primaryOpacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
      );
      _paintRitualImpactSand(
        canvas,
        center: targetGround,
        width: width,
        progress: impactProgress,
        opacity: primaryOpacity,
      );
    }

    // 八格 WebP 依素材幀率快速播放；最後一格僅跟主要動畫淡出。
    final visual = controller.run.character.visual(skill.visualId);
    final visualSeconds = visual == null
        ? totalSeconds
        : math.max(
            .001,
            visual.frameDuration.inMicroseconds /
                Duration.microsecondsPerSecond *
                visual.frameCount,
          );
    final visualProgress = (controller.effectAge / visualSeconds)
        .clamp(0.0, 1.0)
        .toDouble();

    _drawEffectSequence(
      canvas,
      row: 2,
      progress: visualProgress,
      destination: Rect.fromCenter(
        center: targetGround + Offset(0, visualHeight * (.5 - .82)),
        width: width,
        height: visualHeight,
      ),
      opacity: .92 * primaryOpacity,
    );

    _drawGroundRings(
      canvas,
      center: targetGround,
      width: width * .90,
      progress: chargeProgress + controller.skillPulsesApplied * .3,
      opacity: primaryOpacity,
      ritual: true,
    );
  }

  void _drawDawnSunDisc(
    Canvas canvas,
    Offset center,
    double radius,
    double opacity,
  ) {
    canvas.drawCircle(
      center,
      radius * 1.8,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius * 1.8,
          [
            const Color(0xFFFFF1BB).withValues(alpha: .22 * opacity),
            const Color(0xFFD1A047).withValues(alpha: .07 * opacity),
            Colors.transparent,
          ],
          const [0, .52, 1],
        ),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFFFFDF89).withValues(alpha: .72 * opacity),
    );
    canvas.drawCircle(
      center,
      radius * .48,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius * .48,
          [
            const Color(0xFFFFF9E8).withValues(alpha: .78 * opacity),
            const Color(0xFFFFD77B).withValues(alpha: .32 * opacity),
            Colors.transparent,
          ],
          const [0, .56, 1],
        ),
    );
    canvas.drawCircle(
      center,
      radius * .58,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0xFF78D4D0).withValues(alpha: .3 * opacity),
    );
    for (var ray = 0; ray < 8; ray++) {
      final angle = ray * math.pi / 4 + controller.animationClock * .11;
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * radius * 1.08,
        center + Offset(math.cos(angle), math.sin(angle)) * radius * 1.34,
        Paint()
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFE19A).withValues(alpha: .48 * opacity),
      );
    }
  }

  void _paintContinuousRitualSand(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double elapsed,
    required double totalSeconds,
    required double opacity,
    required double impactBoost,
  }) {
    final life = (elapsed / totalSeconds).clamp(0.0, 1.0).toDouble();
    final entrance = _smoothStep(0, .10, life);
    final exit = 1 - _smoothStep(.91, 1, life);
    final baseOpacity = entrance * exit * opacity;
    if (baseOpacity <= .001) return;

    // 連續循環的四波沙浪；每一波都從中心往左右外翻，
    // 以柔霧與曲線沙帶形成體積，不依賴廉價的大量圓點。
    for (var wave = 0; wave < 4; wave++) {
      final cycle = (elapsed * (.72 + wave * .055) + wave * .23) % 1;
      final eased = _easeOutCubic(cycle);
      final waveOpacity =
          math.sin(cycle * math.pi) *
          baseOpacity *
          (.26 + impactBoost * .30) *
          (1 - wave * .09);

      final spread = width * (.10 + eased * (.28 + wave * .035));
      final lift = math.sin(cycle * math.pi) * (14 + wave * 5);
      final mistRect = Rect.fromCenter(
        center: center - Offset(0, 3 + lift * .38),
        width: spread * 2,
        height: width * (.045 + .045 * math.sin(cycle * math.pi)),
      );
      canvas.drawOval(
        mistRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFF8A5526).withValues(alpha: .32 * waveOpacity),
              const Color(0xFFB97835).withValues(alpha: .20 * waveOpacity),
              const Color(0xFFD3A15D).withValues(alpha: .08 * waveOpacity),
              Colors.transparent,
            ],
            stops: const [0, .36, .7, 1],
          ).createShader(mistRect)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );

      for (final side in const [-1.0, 1.0]) {
        final start = center + Offset(side * width * .025, -3);
        final end = center + Offset(side * spread, -lift * .72);
        final control = Offset(
          center.dx + side * spread * .48,
          center.dy - 12 - lift,
        );
        final ribbon = Path()
          ..moveTo(start.dx, start.dy)
          ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);

        canvas.drawPath(
          ribbon,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8 + wave * 2.2
            ..strokeCap = StrokeCap.round
            ..color = const Color(
              0xFF875126,
            ).withValues(alpha: .12 * waveOpacity)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
        canvas.drawPath(
          ribbon,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4 + wave * .28
            ..strokeCap = StrokeCap.round
            ..color = const Color(
              0xFFC58B49,
            ).withValues(alpha: .34 * waveOpacity),
        );
      }
    }

    // 細砂只作紋理，不作主要體積；固定公式確保每幀連續而不抖動。
    for (var index = 0; index < 30; index++) {
      final lane = index % 6;
      final cycle = (elapsed * (.58 + lane * .035) + index * .071) % 1;
      final side = index.isEven ? -1.0 : 1.0;
      final eased = _easeOutCubic(cycle);
      final distance = width * (.035 + eased * (.21 + lane * .018));
      final rise = math.sin(cycle * math.pi) * (10 + lane * 4.5);
      final drift = math.sin(elapsed * 2.1 + index * 1.37) * (3 + lane);
      final point = Offset(
        center.dx + side * distance + drift,
        center.dy - 3 - rise + cycle * cycle * 5,
      );
      final particleOpacity =
          math.sin(cycle * math.pi) * baseOpacity * (.24 + impactBoost * .28);

      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate(side * (.2 + cycle * .72) + index * .13);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 2.2 + lane * .42,
          height: .85 + (index % 3) * .34,
        ),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF70421E),
            const Color(0xFFD2A066),
            lane / 5,
          )!.withValues(alpha: particleOpacity),
      );
      canvas.restore();
    }
  }

  void _paintRitualImpactSand(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double progress,
    required double opacity,
  }) {
    final fade = (1 - _smoothStep(.62, 1, progress)) * opacity;
    if (fade <= .001) return;

    // 三波錯開的貼地沙塵霧，讓日光轟擊不是單一圈瞬間消失。
    for (var wave = 0; wave < 3; wave++) {
      final local = ((progress - wave * .11) / (1 - wave * .11))
          .clamp(0.0, 1.0)
          .toDouble();
      if (local <= 0) continue;
      final eased = _easeOutCubic(local);
      final waveFade =
          (1 - _smoothStep(.48, 1, local)) * fade * (1 - wave * .18);
      final mistRect = Rect.fromCenter(
        center: center - Offset(0, 5 + math.sin(local * math.pi) * 13),
        width: width * (.16 + eased * (.48 + wave * .08)),
        height: width * (.055 + eased * .10),
      );
      canvas.drawOval(
        mistRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFD19A48).withValues(alpha: .24 * waveFade),
              const Color(0xFF8D5B24).withValues(alpha: .11 * waveFade),
              Colors.transparent,
            ],
          ).createShader(mistRect)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }

    for (var index = 0; index < 34; index++) {
      final delay = (index % 3) * .07;
      final local = ((progress - delay) / (1 - delay))
          .clamp(0.0, 1.0)
          .toDouble();
      if (local <= 0) continue;
      final side = index.isEven ? -1.0 : 1.0;
      final lane = index ~/ 2;
      final speed = .72 + (index % 5) * .075;
      final eased = _easeOutCubic(local);
      final horizontal = width * (.055 + lane * .012) * eased * speed;
      final rise = math.sin(local * math.pi) * (22 + lane % 7 * 5);
      final fall = local * local * (7 + lane % 4 * 2);
      final particle = Offset(
        center.dx + side * horizontal,
        center.dy - rise + fall,
      );
      final particleFade =
          (1 - _smoothStep(.48, 1, local)) * fade * (.38 + index % 4 * .08);
      canvas.save();
      canvas.translate(particle.dx, particle.dy);
      canvas.rotate(side * (.25 + local * 1.1) + index * .17);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 3.0 + index % 4 * 1.2,
          height: 1.2 + index % 3 * .5,
        ),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF9B6428),
            const Color(0xFFFFE5A1),
            (index % 7) / 7,
          )!.withValues(alpha: particleFade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .55),
      );
      canvas.restore();
    }

    // 少量被日光照亮的粉塵停留更久，補上前景層。
    for (var index = 0; index < 12; index++) {
      final phase = (progress * .82 + index / 12).clamp(0.0, 1.0);
      final angle = index * 2.399;
      final radius = width * (.08 + phase * (.12 + index % 3 * .035));
      final point = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy - math.sin(phase * math.pi) * (30 + index % 5 * 7),
      );
      canvas.drawCircle(
        point,
        .8 + index % 3 * .45,
        Paint()
          ..color = const Color(
            0xFFFFEDB8,
          ).withValues(alpha: fade * math.sin(phase * math.pi) * .42)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .7),
      );
    }
  }

  void _paintObjects(Canvas canvas, Size size, _SceneProjection projection) {
    for (final object in controller.objects) {
      final x = projection.worldToScreenX(object.spawn.x);
      final visualWidth =
          _objectWorldWidth(object.definition) *
          projection.worldScale *
          object.spawn.scale;
      final width = visualWidth.clamp(82.0, 230.0).toDouble();
      if (x < -width * 1.25 || x > size.width + width * 1.25) continue;
      _paintObject(
        canvas,
        object,
        Offset(x, projection.groundY + object.spawn.groundOffsetY),
        width,
      );
    }
  }

  void _paintNatureEvents(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    for (final event in controller.natureEvents) {
      final sprite = _spriteAt(animalSprites, event.type.index);
      if (sprite == null) continue;
      final x = projection.worldToScreenX(event.x);
      final width = switch (event.type) {
        EchoNatureEventType.butterfly => 18.0,
        EchoNatureEventType.blueBird => 25.0,
        EchoNatureEventType.pineconeSquirrel => 53.0,
        EchoNatureEventType.fox => 90.0,
        EchoNatureEventType.stag => 128.0,
      };
      if (x < -width * 1.3 || x > size.width + width * 1.3) continue;

      final speed = switch (event.type) {
        EchoNatureEventType.butterfly => 7.0,
        EchoNatureEventType.blueBird => 9.0,
        EchoNatureEventType.pineconeSquirrel => 10.0,
        EchoNatureEventType.fox => 5.0,
        EchoNatureEventType.stag => 4.2,
      };
      final frame = ((event.elapsed * speed + event.phaseOffset) % 4).floor();
      final source = _atlasCell(
        sprite,
        columns: 4,
        rows: 1,
        column: frame,
        row: 0,
        inset: .75,
      );

      final entrance = _smoothStep(0, .22, event.elapsed);
      final fadeOut = switch (event.type) {
        EchoNatureEventType.butterfly || EchoNatureEventType.blueBird => 1.0,
        EchoNatureEventType.pineconeSquirrel =>
          1 - _smoothStep(4.55, 5.2, event.elapsed),
        EchoNatureEventType.fox || EchoNatureEventType.stag => 1.0,
      };
      final flutter = event.isFlying
          ? math.sin(event.elapsed * 4.1 + event.phaseOffset) * 5
          : 0.0;

      final bottom = projection.groundY - event.heightAboveGround + flutter;

      /// 飛行動物靠近畫面頂部時逐漸淡出。
      ///
      /// bottom >= 120：完全顯示
      /// bottom 介於 24～120：逐漸淡出
      /// bottom <= 24：完全透明
      final topFade = event.isFlying ? _smoothStep(24, 120, bottom) : 1.0;

      final opacity = entrance * fadeOut * topFade;
      final destination = event.isFlying
          ? Rect.fromCenter(
              center: Offset(x, bottom),
              width: width,
              height: width,
            )
          : Rect.fromLTWH(x - width * .5, bottom - width, width, width);

      if (!event.isFlying) {
        final shadow = Rect.fromCenter(
          center: Offset(x, projection.groundY + 2),
          width: width * .48,
          height: width * .075,
        );
        canvas.drawOval(
          shadow,
          Paint()
            ..color = Colors.black.withValues(alpha: .16 * opacity)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
        );
      }

      canvas.save();
      if (event.direction < 0) {
        canvas.translate(x * 2, 0);
        canvas.scale(-1, 1);
      }
      canvas.drawImageRect(
        sprite,
        source,
        destination,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true
          ..color = Colors.white.withValues(alpha: opacity),
      );
      canvas.restore();
    }
  }

  void _paintObject(
    Canvas canvas,
    CivilizationObjectState object,
    Offset ground,
    double width,
  ) {
    final index = object.definition.type.index;
    final sprite = _spriteAt(objectSprites, index);
    final rawProgress = object.progress.clamp(0.0, 1.0).toDouble();

    // 物件外觀轉場保留柔順曲線；血條使用真實線性進度。
    final visualProgress = _easeInOutCubic(rawProgress);
    final barProgress = rawProgress;

    final shadowOpacity = .13 + (1 - visualProgress) * .07;
    final shadowRect = Rect.fromCenter(
      center: ground + const Offset(0, 2),
      width: width * (.72 + visualProgress * .08),
      height: width * .105,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..color = Colors.black.withValues(alpha: shadowOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    if (sprite == null) {
      final color = Color.lerp(
        AppColors.bodyText,
        AppColors.accentPink,
        visualProgress,
      )!;
      canvas.drawOval(
        Rect.fromCenter(
          center: ground - Offset(0, width * .29),
          width: width,
          height: width * .62,
        ),
        Paint()..color = color.withValues(alpha: .76),
      );
      return;
    }

    final beforeSource = _atlasCell(
      sprite,
      columns: 2,
      rows: 1,
      column: 0,
      row: 0,
      inset: 1.25,
    );
    final afterSource = _atlasCell(
      sprite,
      columns: 2,
      rows: 1,
      column: 1,
      row: 0,
      inset: 1.25,
    );

    final height = width;
    final beforeAnchorY = index < _objectBeforeAnchorY.length
        ? _objectBeforeAnchorY[index]
        : object.definition.beforeAnchorY;
    final afterAnchorY = index < _objectAfterAnchorY.length
        ? _objectAfterAnchorY[index]
        : object.definition.afterAnchorY;
    final beforeDestination = _anchoredDestination(
      ground: ground,
      width: width,
      height: height,
      anchorY: beforeAnchorY,
    );
    final afterDestination = _anchoredDestination(
      ground: ground,
      width: width,
      height: height,
      anchorY: afterAnchorY,
    );

    if (visualProgress < .999) {
      canvas.drawImageRect(
        sprite,
        beforeSource,
        beforeDestination,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true
          ..color = Colors.white.withValues(alpha: 1 - visualProgress * .32),
      );
    }

    if (visualProgress > .001) {
      final revealTop = ui.lerpDouble(
        afterDestination.bottom,
        afterDestination.top,
        _smoothStep(.03, .94, visualProgress),
      )!;
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(
          afterDestination.left - 3,
          revealTop,
          afterDestination.right + 3,
          afterDestination.bottom + 3,
        ),
      );
      canvas.drawImageRect(
        sprite,
        afterSource,
        afterDestination,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true
          ..color = Colors.white.withValues(alpha: .32 + visualProgress * .68),
      );
      canvas.restore();

      if (visualProgress < .985) {
        final edgeOpacity = math
            .sin(visualProgress * math.pi)
            .clamp(0.0, 1.0)
            .toDouble();
        final restorationVisualId =
            controller.run.character.restorationVisualId;
        final edgeRect = Rect.fromCenter(
          center: Offset(ground.dx, revealTop),
          width: width * .82,
          height: restorationVisualId == 'dawn_sand' ? 8 : 14,
        );
        if (restorationVisualId == 'dawn_sand') {
          // 曙光祭司使用低矮金砂光緣，不繪製神櫻巫女的粉色上升帶與花瓣。
          final edgeShader = LinearGradient(
            colors: [
              Colors.transparent,
              const Color(0xFFD6A95F).withValues(alpha: .24 * edgeOpacity),
              const Color(0xFFFFE2A0).withValues(alpha: .44 * edgeOpacity),
              Colors.transparent,
            ],
            stops: const [0, .34, .66, 1],
          ).createShader(edgeRect);
          canvas.drawOval(
            edgeRect,
            Paint()
              ..shader = edgeShader
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
          );
        } else {
          final edgeShader = LinearGradient(
            colors: [
              Colors.transparent,
              const Color(0xFFFFF0D7).withValues(alpha: .65 * edgeOpacity),
              AppColors.accentPink.withValues(alpha: .36 * edgeOpacity),
              Colors.transparent,
            ],
            stops: const [0, .38, .62, 1],
          ).createShader(edgeRect);
          canvas.drawOval(edgeRect, Paint()..shader = edgeShader);
          _paintRevealPetals(
            canvas,
            object: object,
            center: Offset(ground.dx, revealTop),
            width: width,
            opacity: edgeOpacity,
          );
        }
      }
    }

    if (object.restorationAge.isFinite && object.restorationAge < 1.35) {
      final restorationVisualId = controller.run.character.restorationVisualId;
      if (restorationVisualId == 'dawn_sand') {
        _paintRestorationSandBurst(
          canvas,
          ground: ground,
          width: width,
          age: object.restorationAge,
          seed: object.spawn.spawnId.hashCode,
        );
      } else {
        _paintRestorationBurst(
          canvas,
          center: ground - Offset(0, width * .34),
          width: width,
          age: object.restorationAge,
          seed: object.spawn.spawnId.hashCode,
        );
      }
    }

    if (controller.activeTarget == object) {
      final pulse = .5 + .5 * math.sin(controller.animationClock * 5.2);
      final targetRect = Rect.fromCenter(
        center: ground + const Offset(0, 1),
        width: width * (.76 + pulse * .05),
        height: width * .15,
      );
      canvas.drawOval(
        targetRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = AppColors.accentPink.withValues(alpha: .48 + pulse * .28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }

    if (!controller.isObjectUnlocked(object)) {
      final veil = Rect.fromCenter(
        center: ground - Offset(0, width * .42),
        width: width * .72,
        height: width * .62,
      );
      canvas.drawOval(
        veil,
        Paint()..color = AppColors.backgroundDark.withValues(alpha: .38),
      );
      _paintCenteredText(
        canvas,
        text: '循序喚醒',
        center: veil.center,
        style: const TextStyle(
          color: AppColors.bodyText,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    if (!object.purified) {
      final top = math.min(beforeDestination.top, afterDestination.top);
      final bar = Rect.fromCenter(
        center: Offset(ground.dx, top - 11),
        width: width * .72,
        height: 4.5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(4)),
        Paint()..color = AppColors.backgroundDark.withValues(alpha: .58),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar.left, bar.top, bar.width * barProgress, bar.height),
          const Radius.circular(4),
        ),
        Paint()
          ..shader =
              (controller.run.character.restorationVisualId == 'dawn_sand'
                      ? const LinearGradient(
                          colors: [Color(0xFFD6A343), Color(0xFFFFE39A)],
                        )
                      : const LinearGradient(
                          colors: [Color(0xFFFFC6D6), Color(0xFFFFF1D2)],
                        ))
                  .createShader(bar),
      );
    }
  }

  ui.Image? _currentGuardianFrame() {
    if (guardianFrames.isEmpty) return null;
    if (guardianFrames.length == 1 || guardianFrameDurations.isEmpty) {
      return guardianFrames.first;
    }

    final frameCount = math.min(
      guardianFrames.length,
      guardianFrameDurations.length,
    );
    var totalMicroseconds = 0;
    for (var index = 0; index < frameCount; index++) {
      totalMicroseconds += math.max(
        1000,
        guardianFrameDurations[index].inMicroseconds,
      );
    }
    if (totalMicroseconds <= 0) return guardianFrames.first;

    var cursor =
        (controller.animationClock * Duration.microsecondsPerSecond).round() %
        totalMicroseconds;
    for (var index = 0; index < frameCount; index++) {
      final duration = math.max(
        1000,
        guardianFrameDurations[index].inMicroseconds,
      );
      if (cursor < duration) return guardianFrames[index];
      cursor -= duration;
    }
    return guardianFrames.first;
  }

  Offset _guardianFollowerCenter({
    required Offset foot,
    required double characterWidth,
    required double characterHeight,
    required bool characterFacingRight,
  }) {
    final targetX =
        foot.dx +
        (characterFacingRight ? -characterWidth * .43 : characterWidth * .56);
    final targetY =
        foot.dy -
        characterHeight * .70 +
        math.sin(controller.animationClock * 2.25) * 3.2;

    final previousClock = _lastGuardianClock;
    final dt = previousClock == null
        ? 1 / 60
        : (controller.animationClock - previousClock)
              .clamp(0.0, 1 / 20)
              .toDouble();
    _lastGuardianClock = controller.animationClock;

    if (_guardianScreenX == null || _guardianScreenY == null) {
      _guardianScreenX = targetX;
      _guardianScreenY = targetY;
      return Offset(targetX, targetY);
    }

    const stiffness = 54.0;
    const damping = 13.5;
    _guardianVelocityX += (targetX - _guardianScreenX!) * stiffness * dt;
    _guardianVelocityY += (targetY - _guardianScreenY!) * stiffness * dt;

    final dampingFactor = math.exp(-damping * dt);
    _guardianVelocityX *= dampingFactor;
    _guardianVelocityY *= dampingFactor;
    _guardianScreenX = _guardianScreenX! + _guardianVelocityX * dt;
    _guardianScreenY = _guardianScreenY! + _guardianVelocityY * dt;

    return Offset(_guardianScreenX!, _guardianScreenY!);
  }

  void _paintGuardianFollower(
    Canvas canvas, {
    required Offset center,
    required double characterWidth,
  }) {
    final frame = _currentGuardianFrame();
    if (frame == null) return;

    final width = (characterWidth * .31).clamp(34.0, 47.0).toDouble();
    final aspectRatio = frame.height / math.max(1, frame.width);
    final height = width * aspectRatio;
    final destination = Rect.fromCenter(
      center: center,
      width: width,
      height: height,
    );

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + height * .41),
        width: width * .58,
        height: width * .12,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: .16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawImageRect(
      frame,
      Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );
  }

  void _paintCharacter(Canvas canvas, Size size, _SceneProjection projection) {
    final foot = Offset(
      projection.worldToScreenX(controller.playerX),
      projection.groundY + 2,
    );
    final character = controller.run.character;
    final width = (size.width * character.renderWidthFactor)
        .clamp(character.minRenderWidth, character.maxRenderWidth)
        .toDouble();

    final motion = controller.movementBlend.clamp(0.0, 1.0).toDouble();
    final walkPhase = controller.walkPhase;
    final bob = -math.sin(walkPhase * math.pi).abs() * 1.5 * motion;
    final shadowWidth = width * (.46 - motion * .025);
    final shadowHeight = width * (.085 - motion * .006);
    canvas.drawOval(
      Rect.fromCenter(
        center: foot + const Offset(0, 1),
        width: shadowWidth,
        height: shadowHeight,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: .22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    var action = CivilizationCharacterAction.idle;
    if (controller.effect == CivilizationEchoEffect.hit) {
      action = CivilizationCharacterAction.hit;
    } else if (controller.effect == CivilizationEchoEffect.ritual) {
      action = CivilizationCharacterAction.ritual;
    } else if (controller.effect == CivilizationEchoEffect.special) {
      action = CivilizationCharacterAction.special;
    } else if (controller.effect == CivilizationEchoEffect.ordinary) {
      action = CivilizationCharacterAction.ordinary;
    } else if (controller.isVisuallyMoving) {
      action = CivilizationCharacterAction.walk;
    }
    final animation = character.action(action);
    final sprite = _spriteAt(characterSprites, action.index);

    if (sprite == null) {
      canvas.drawCircle(
        foot - Offset(0, width * 1.06),
        width * .18,
        Paint()..color = AppColors.titleText,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: foot - Offset(0, width * .54),
          width: width * .54,
          height: width,
        ),
        Paint()..color = AppColors.primaryBlue.withValues(alpha: .72),
      );
      return;
    }

    final frameDuration = math.max(
      .001,
      animation.frameDuration.inMicroseconds / Duration.microsecondsPerSecond,
    );
    final rawPosition = action == CivilizationCharacterAction.walk
        ? controller.walkPhase * animation.frameSequence.length
        : (action == CivilizationCharacterAction.idle ||
                  action == CivilizationCharacterAction.ordinary
              ? controller.animationClock / frameDuration
              : controller.effectAge / frameDuration);
    final sequenceIndex =
        action == CivilizationCharacterAction.idle ||
            action == CivilizationCharacterAction.walk ||
            action == CivilizationCharacterAction.ordinary
        ? rawPosition.floor() % animation.frameSequence.length
        : rawPosition
              .floor()
              .clamp(0, animation.frameSequence.length - 1)
              .toInt();
    final sourceFrame = animation.frameSequence[sequenceIndex];
    final sourceColumn = sourceFrame % animation.columns;
    final sourceRow = sourceFrame ~/ animation.columns;
    final source = _atlasCell(
      sprite,
      columns: animation.columns,
      rows: animation.rows,
      column: sourceColumn,
      row: sourceRow,
      inset: 1.0,
    );
    final cellAspect =
        (sprite.height / animation.rows) / (sprite.width / animation.columns);
    final height = width * cellAspect;
    final breathing = math.sin(controller.animationClock * 1.8) * .0025;
    final visualHeight = height * (1 + breathing);
    final destination = _anchoredDestination(
      ground: foot + Offset(0, bob),
      width: width,
      height: visualHeight,
      anchorX: animation.anchorXFor(sourceFrame),
      anchorY: animation.anchorYFor(sourceFrame),
    );

    final renderedFacingRight =
        controller.effect == CivilizationEchoEffect.special ||
            controller.effect == CivilizationEchoEffect.ritual
        ? controller.actionFacingRight
        : controller.facingRight;
    final sourceFacesRight = animation.sourceFacesRightFor(sourceFrame);
    final shouldMirror =
        !animation.isNeutralFacingFrame(sourceFrame) &&
        sourceFacesRight != renderedFacingRight;
    final sway = controller.isVisuallyMoving
        ? math.sin(walkPhase * math.pi * 2) * .006 * motion
        : 0.0;
    final guardianCenter = _guardianFollowerCenter(
      foot: foot,
      characterWidth: width,
      characterHeight: visualHeight,
      characterFacingRight: renderedFacingRight,
    );

    if (renderedFacingRight) {
      _paintGuardianFollower(
        canvas,
        center: guardianCenter,
        characterWidth: width,
      );
    }

    canvas.save();
    canvas.translate(foot.dx, foot.dy);
    canvas.rotate(sway);
    canvas.translate(-foot.dx, -foot.dy);
    if (shouldMirror) {
      canvas.translate(foot.dx * 2, 0);
      canvas.scale(-1, 1);
    }

    // 角色不再以透明度閃爍表達受擊，避免移動途中看起來忽明忽暗。
    // 受擊仍由 hit 動作與下方的無敵光環呈現。
    canvas.drawImageRect(
      sprite,
      source,
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true
        ..color = Colors.white,
    );
    canvas.restore();

    if (!renderedFacingRight) {
      _paintGuardianFollower(
        canvas,
        center: guardianCenter,
        characterWidth: width,
      );
    }

    if (controller.invulnerability > 0) {
      final aura =
          RadialGradient(
            colors: [
              Colors.transparent,
              AppColors.primaryBlue.withValues(alpha: .09),
              Colors.transparent,
            ],
            stops: const [0, .68, 1],
          ).createShader(
            Rect.fromCircle(
              center: foot - Offset(0, height * .46),
              radius: width,
            ),
          );
      canvas.drawCircle(
        foot - Offset(0, height * .46),
        width * .78,
        Paint()..shader = aura,
      );
    }
  }

  void _paintOrdinaryPurification(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    if (controller.effect != CivilizationEchoEffect.ordinary &&
        !controller.ordinaryWaveActive) {
      return;
    }
    final skill = controller.run.character.skill(
      CivilizationSkillType.ordinary,
    );
    if (skill.targeting == CivilizationSkillTargeting.directionalArea) {
      _paintDirectionalOrdinary(canvas, size, projection, skill);
      return;
    }
    if (_spriteAt(effectSprites, 0) == null) return;
    final target = controller.activeTarget;
    if (target == null) return;

    final playerFoot = Offset(
      projection.worldToScreenX(controller.playerX),
      projection.groundY,
    );
    final targetGround = Offset(
      projection.worldToScreenX(target.spawn.x),
      projection.groundY + target.spawn.groundOffsetY,
    );
    final direction = targetGround.dx >= playerFoot.dx ? 1.0 : -1.0;
    final start = playerFoot + Offset(direction * 27, -112);
    final end = targetGround - Offset(0, 62 * target.spawn.scale);
    final controlA = Offset(
      ui.lerpDouble(start.dx, end.dx, .33)!,
      math.min(start.dy, end.dy) - 24,
    );
    final controlB = Offset(
      ui.lerpDouble(start.dx, end.dx, .72)!,
      math.min(start.dy, end.dy) - 10,
    );

    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        controlA.dx,
        controlA.dy,
        controlB.dx,
        controlB.dy,
        end.dx,
        end.dy,
      );
    final beamShader = ui.Gradient.linear(
      start,
      end,
      [
        const Color(0xFFFFF3D9).withValues(alpha: .12),
        AppColors.accentPink.withValues(alpha: .72),
        const Color(0xFFFFE7B8).withValues(alpha: .55),
      ],
      const [0, .55, 1],
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..shader = beamShader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..shader = beamShader,
    );

    for (var index = 0; index < 8; index++) {
      final t = (controller.animationClock * .42 + index / 8) % 1;
      final point = _cubicPoint(start, controlA, controlB, end, t);
      final angle = controller.animationClock * 2.1 + index * 1.27;
      _drawPetal(
        canvas,
        center: point,
        length: 7.5 + (index % 3),
        angle: angle,
        opacity: .42 + .28 * math.sin(t * math.pi),
      );
    }

    final loop = (controller.effectAge * 1.35) % 1;
    final pulse = .93 + .08 * math.sin(controller.animationClock * 4.2);
    final targetWidth = 112.0 * target.spawn.scale * pulse;
    _drawEffectSequence(
      canvas,
      row: 0,
      progress: loop,
      destination: Rect.fromCenter(
        center: end + const Offset(0, 12),
        width: targetWidth,
        height: targetWidth,
      ),
      opacity: .76,
      loopLastToFirst: true,
    );
  }

  void _paintDirectionalOrdinary(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
    CivilizationSkillDefinition skill,
  ) {
    final traveling = skill.delivery == CivilizationSkillDelivery.travelingWave;
    if (traveling && !controller.ordinaryWaveActive) return;
    final direction = traveling
        ? (controller.ordinaryWaveFacingRight ? 1.0 : -1.0)
        : (controller.actionFacingRight ? 1.0 : -1.0);
    final foot = Offset(
      projection.worldToScreenX(
        traveling ? controller.ordinaryWaveOriginX : controller.playerX,
      ),
      projection.groundY,
    );
    final character = controller.run.character;
    final characterWidth = (size.width * character.renderWidthFactor)
        .clamp(character.minRenderWidth, character.maxRenderWidth)
        .toDouble();
    final ordinarySprite = _spriteAt(
      characterSprites,
      CivilizationCharacterAction.ordinary.index,
    );
    final ordinaryAnimation = character.action(
      CivilizationCharacterAction.ordinary,
    );
    final characterHeight = ordinarySprite == null
        ? characterWidth * 1.55
        : characterWidth *
              ((ordinarySprite.height / ordinaryAnimation.rows) /
                  (ordinarySprite.width / ordinaryAnimation.columns));
    // 曙光祭司的光波以角色實際繪製高度推算膝蓋位置，避免不同螢幕
    // 或角色縮放時重新跑回胸口／頸部。
    final kneeHeight = characterHeight * .285;
    final start = foot + Offset(direction * 24, -kneeHeight);
    final maximumLength = (skill.range * projection.worldScale * .75)
        .clamp(110.0, size.width * .62)
        .toDouble();
    final waveProgress = traveling
        ? controller.ordinaryWaveProgress
        : (controller.effectAge * .78) % 1;
    final eased = _easeInOutCubic(waveProgress);
    final front = start + Offset(direction * maximumLength * eased, 9 * eased);
    final visibleLength = traveling
        ? math.min(maximumLength * eased + 32, maximumLength * .52 + 54)
        : maximumLength;
    final tail = front - Offset(direction * visibleLength, 8 * eased);
    final halfTail = 11.0 + 6 * math.sin(waveProgress * math.pi);
    final halfFront = 34.0 + 13 * math.sin(waveProgress * math.pi);
    final flow = Path()
      ..moveTo(tail.dx, tail.dy - halfTail)
      ..quadraticBezierTo(
        ui.lerpDouble(tail.dx, front.dx, .62)!,
        tail.dy - halfFront * .72,
        front.dx,
        front.dy - halfFront,
      )
      ..quadraticBezierTo(
        front.dx + direction * 10,
        front.dy,
        front.dx,
        front.dy + halfFront,
      )
      ..quadraticBezierTo(
        ui.lerpDouble(tail.dx, front.dx, .62)!,
        tail.dy + halfFront * .72,
        tail.dx,
        tail.dy + halfTail,
      )
      ..close();
    final shader = ui.Gradient.linear(
      tail,
      front,
      [
        const Color(0xFFFFE9A8).withValues(alpha: .03),
        const Color(0xFFFFE8A3).withValues(alpha: .34),
        const Color(0xFFFFFAE7).withValues(alpha: .68),
      ],
      const [0, .56, 1],
    );
    final underGlow = Path()
      ..moveTo(tail.dx, tail.dy - halfTail * 1.35)
      ..quadraticBezierTo(
        ui.lerpDouble(tail.dx, front.dx, .58)!,
        tail.dy - halfFront,
        front.dx,
        front.dy - halfFront * 1.18,
      )
      ..quadraticBezierTo(
        front.dx + direction * 16,
        front.dy,
        front.dx,
        front.dy + halfFront * 1.18,
      )
      ..quadraticBezierTo(
        ui.lerpDouble(tail.dx, front.dx, .58)!,
        tail.dy + halfFront,
        tail.dx,
        tail.dy + halfTail * 1.35,
      )
      ..close();
    canvas.drawPath(
      underGlow,
      Paint()
        ..shader = ui.Gradient.linear(
          tail,
          front,
          [
            Colors.transparent,
            const Color(0xFFFFD77B).withValues(alpha: .12),
            const Color(0xFFFFF4C7).withValues(alpha: .28),
          ],
          const [0, .58, 1],
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
    );
    canvas.drawPath(
      flow,
      Paint()
        ..shader = shader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13),
    );
    canvas.drawPath(
      flow,
      Paint()
        ..shader = shader
        ..color = Colors.white.withValues(alpha: .78),
    );

    final launchFade = traveling
        ? (1 - _smoothStep(.12, .38, waveProgress))
        : 1.0;
    final sunRadius = 12.0 + 3 * math.sin(controller.animationClock * 2.4);
    canvas.drawCircle(
      start,
      sunRadius * 1.9,
      Paint()
        ..shader = ui.Gradient.radial(
          start,
          sunRadius * 1.9,
          [
            const Color(0xFFFFF5CF).withValues(alpha: .52 * launchFade),
            const Color(0xFFD6A94F).withValues(alpha: .16 * launchFade),
            Colors.transparent,
          ],
          const [0, .48, 1],
        ),
    );
    canvas.drawCircle(
      start,
      sunRadius,
      Paint()
        ..color = const Color(0xFFFFE8A0).withValues(alpha: .76 * launchFade),
    );

    for (var index = 0; index < 3; index++) {
      final phase = (waveProgress - index * .07).clamp(0.0, 1.0);
      final y =
          ui.lerpDouble(start.dy, front.dy, phase)! +
          math.sin(controller.animationClock * 2.2 + index) * 5;
      final x = ui.lerpDouble(start.dx, front.dx, phase)!;
      final tail = Offset(x - direction * 34, y - 2);
      canvas.drawLine(
        tail,
        Offset(x, y),
        Paint()
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF71D7D4).withValues(alpha: .48),
      );
    }

    for (var index = 0; index < 7; index++) {
      final phase = (waveProgress * 1.08 + index / 7) % 1;
      final drift = math.sin(controller.animationClock * 2.7 + index * 1.31);
      final point = Offset(
        ui.lerpDouble(tail.dx, front.dx, phase)!,
        ui.lerpDouble(tail.dy, front.dy, phase)! + drift * (5 + index % 3 * 2),
      );
      final streakLength = 15.0 + index % 4 * 5;
      canvas.drawLine(
        point - Offset(direction * streakLength, drift * 2),
        point,
        Paint()
          ..strokeWidth = index.isEven ? 1.5 : .85
          ..strokeCap = StrokeCap.round
          ..color = const Color(
            0xFFFFF0B2,
          ).withValues(alpha: .18 + .24 * math.sin(phase * math.pi))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .8),
      );
    }
    for (var index = 0; index < 12; index++) {
      final phase = (waveProgress * 1.22 + index / 12) % 1;
      final spread = ((index * 37) % 11 - 5) * 1.35;
      final point = Offset(
        ui.lerpDouble(tail.dx, front.dx, phase)!,
        ui.lerpDouble(tail.dy, front.dy, phase)! + spread,
      );
      canvas.drawCircle(
        point,
        .7 + index % 3 * .42,
        Paint()
          ..color = const Color(
            0xFFD6A34A,
          ).withValues(alpha: .12 + .28 * math.sin(phase * math.pi)),
      );
    }

    if (_spriteAt(effectSprites, 0) == null) return;
    final vfxWidth = (size.width * .48).clamp(164.0, 228.0).toDouble();
    final rect = Rect.fromCenter(
      center: front - Offset(direction * vfxWidth * .24, 0),
      width: vfxWidth,
      height: vfxWidth * (256 / 192),
    );
    canvas.save();
    if (direction < 0) {
      canvas.translate(rect.center.dx * 2, 0);
      canvas.scale(-1, 1);
    }
    _drawEffectSequence(
      canvas,
      row: 0,
      progress: waveProgress,
      destination: rect,
      opacity:
          .92 *
          math.sin((waveProgress * math.pi).clamp(.18, math.pi)).clamp(.0, 1.0),
      loopLastToFirst: false,
    );
    canvas.restore();
  }

  void _paintForegroundEffects(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final effect = controller.effect;
    final playerX = projection.worldToScreenX(controller.playerX);
    final groundY = projection.groundY;

    if (effect == CivilizationEchoEffect.ritual &&
        controller.grandRitualSkill.delivery ==
            CivilizationSkillDelivery.multiWave) {
      final progress = controller.effectProgress;
      final entrance = _smoothStep(0, .18, progress);
      final exit = 1 - _smoothStep(.82, 1, progress);
      final opacity = entrance * exit;
      final clock = controller.animationClock;

      final wash = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          AppColors.accentPink.withValues(alpha: .055 * opacity),
          Colors.transparent,
          Colors.transparent,
          AppColors.accentPink.withValues(alpha: .055 * opacity),
        ],
        stops: const [0, .26, .74, 1],
      ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, Paint()..shader = wash);

      for (var index = 0; index < 28; index++) {
        final side = index.isEven ? -1.0 : 1.0;
        final lane = index ~/ 2;
        final phase = (clock * (.10 + (index % 5) * .008) + lane * .071) % 1;
        final x =
            playerX + side * (72 + lane * 15 + math.sin(clock + index) * 9);
        if (x < -20 || x > size.width + 20) continue;
        final y = groundY + 18 - phase * size.height * .63;
        final centerDistance = (x - playerX).abs();
        if (centerDistance < 67 && y > groundY - 190) continue;
        _drawPetal(
          canvas,
          center: Offset(x, y),
          length: 7 + (index % 4) * 1.4,
          angle: clock * .72 + index * .91,
          opacity: opacity * (.22 + (index % 3) * .09),
        );
      }
    }

    if (effect == CivilizationEchoEffect.special &&
        controller.run.character
                .skill(CivilizationSkillType.special)
                .targeting ==
            CivilizationSkillTargeting.radialArea) {
      final progress = controller.effectProgress;
      final fade = _oneShotOpacity(progress, fadeOutStart: .7);
      for (var index = 0; index < 14; index++) {
        final angle = index * math.pi * 2 / 14 + progress * 1.35;
        final radius = 46 + _easeOutCubic(progress) * 82 + (index % 3) * 5;
        final center = Offset(
          playerX + math.cos(angle) * radius,
          groundY - 55 + math.sin(angle) * radius * .34,
        );
        _drawPetal(
          canvas,
          center: center,
          length: 7 + index % 4,
          angle: angle + math.pi * .5,
          opacity: .55 * fade,
        );
      }
    }

    if (effect == CivilizationEchoEffect.special &&
        controller.run.character
                .skill(CivilizationSkillType.special)
                .delivery ==
            CivilizationSkillDelivery.multiPulse) {
      final target = controller.visualSkillTarget;
      if (target != null) {
        _paintDawnTargetForeground(
          canvas,
          size,
          Offset(
            projection.worldToScreenX(target.spawn.x),
            groundY + target.spawn.groundOffsetY,
          ),
          ritual: false,
        );
      }
    }

    if (effect == CivilizationEchoEffect.ritual &&
        controller.grandRitualSkill.delivery ==
            CivilizationSkillDelivery.chargedSingleTarget) {
      _paintDawnRitualCasterForeground(canvas, size, Offset(playerX, groundY));
      final target = controller.visualSkillTarget;
      if (target != null) {
        _paintDawnTargetForeground(
          canvas,
          size,
          Offset(
            projection.worldToScreenX(target.spawn.x),
            groundY + target.spawn.groundOffsetY,
          ),
          ritual: true,
        );
      }
    }

    if (effect == CivilizationEchoEffect.hit) {
      final progress = controller.effectProgress;
      final radius = 34 + progress * 44;
      canvas.drawCircle(
        Offset(playerX, groundY - 82),
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - progress)
          ..color = AppColors.primaryBlue.withValues(
            alpha: (1 - progress) * .55,
          ),
      );
    }
  }

  void _paintDawnRitualCasterForeground(
    Canvas canvas,
    Size size,
    Offset ground,
  ) {
    final skill = controller.grandRitualSkill;
    final chargeSeconds = math.max(
      .001,
      skill.firstPulseDelay.inMicroseconds / Duration.microsecondsPerSecond,
    );
    final charge = (controller.effectAge / chargeSeconds)
        .clamp(0.0, 1.0)
        .toDouble();
    final progress = controller.effectProgress;
    final fade =
        _smoothStep(0, .12, progress) * (1 - _smoothStep(.84, 1, progress));
    final width = (size.width * .82).clamp(300.0, 500.0).toDouble();
    final clock = controller.animationClock;

    // 前景埃及符文弧，和角色下方的祭壇底盤分層繪製。
    for (var ring = 0; ring < 3; ring++) {
      final radiusX = width * (.18 + ring * .085);
      final radiusY = radiusX * .20;
      final rotation = clock * (ring.isEven ? .28 : -.22) + ring * .7;
      final alpha = fade * (.22 + charge * (.16 + ring * .05));
      for (var mark = 0; mark < 18 + ring * 6; mark++) {
        final angle = rotation + mark * math.pi * 2 / (18 + ring * 6);
        // 只畫靠近鏡頭的半圈，形成經過角色前方的層次。
        if (math.sin(angle) < -.05) continue;
        final center = Offset(
          ground.dx + math.cos(angle) * radiusX,
          ground.dy + math.sin(angle) * radiusY - 2,
        );
        final tangent = angle + math.pi * .5;
        final length = 4.0 + ring * 1.7 + (mark % 3) * .8;
        canvas.drawLine(
          center - Offset(math.cos(tangent), math.sin(tangent)) * length,
          center + Offset(math.cos(tangent), math.sin(tangent)) * length,
          Paint()
            ..strokeWidth = ring == 1 ? 1.45 : .9
            ..strokeCap = StrokeCap.round
            ..color =
                (ring == 1 ? const Color(0xFF75D1CE) : const Color(0xFFFFD77C))
                    .withValues(alpha: alpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .45),
        );
      }
    }

    // 黃沙以數條不同半徑的螺旋由腳邊盤升，避免只有零散亮點。
    for (var index = 0; index < 36; index++) {
      final lane = index % 6;
      final phase = (clock * (.16 + lane * .012) + index / 36) % 1;
      final angle = index * 2.19 + clock * (.62 + lane * .03);
      final radius = width * (.055 + lane * .018) * (1 - phase * .38);
      final center = Offset(
        ground.dx + math.cos(angle) * radius,
        ground.dy - 8 - phase * (155 + lane * 10) + math.sin(angle) * 8,
      );
      final particleFade =
          fade * math.sin(phase * math.pi) * (.22 + charge * .44);
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: 2.4 + lane % 3 * 1.1,
          height: 1.1 + lane % 2 * .55,
        ),
        Paint()
          ..color = Color.lerp(
            const Color(0xFFA96E27),
            const Color(0xFFFFE8A2),
            lane / 6,
          )!.withValues(alpha: particleFade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .55),
      );
    }

    final nearMist = Rect.fromCenter(
      center: ground + const Offset(0, 4),
      width: width * (.54 + charge * .22),
      height: width * .095,
    );
    canvas.drawOval(
      nearMist,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFD39A45).withValues(alpha: .16 * fade),
            const Color(0xFFFFE3A0).withValues(alpha: .07 * fade),
            Colors.transparent,
          ],
        ).createShader(nearMist)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  void _paintDawnTargetForeground(
    Canvas canvas,
    Size size,
    Offset ground, {
    required bool ritual,
  }) {
    final progress = controller.effectProgress;
    final entrance = _smoothStep(0, ritual ? .16 : .1, progress);
    final fade = entrance * (1 - _smoothStep(.84, 1, progress));
    final width = size.width * (ritual ? .92 : .72);
    final impact = ritual && controller.skillPulsesApplied == 0
        ? 0.0
        : ritual
        ? (1 - _smoothStep(.18, .86, math.max(0.0, controller.effectAge - 1)))
        : .55 + .45 * math.sin(controller.animationClock * 8.4).abs();

    final glyphCount = ritual ? 12 : 8;
    for (var index = 0; index < glyphCount; index++) {
      final phase =
          (controller.animationClock * (ritual ? .13 : .18) +
              index / glyphCount) %
          1;
      final side = index.isEven ? -1.0 : 1.0;
      final lane = index ~/ 2;
      final x =
          ground.dx +
          side * width * (.12 + lane * .055) +
          math.sin(controller.animationClock * .7 + index) * 5;
      final y = ground.dy - 18 - phase * (ritual ? 230 : 165);
      final glyphFade = fade * math.sin(phase * math.pi) * (.48 + impact * .42);
      _drawDawnGlyph(
        canvas,
        Offset(x, y),
        6.5 + index % 3 * 1.4,
        glyphFade,
        index,
      );
    }

    final sandCount = ritual ? 28 : 16;
    for (var index = 0; index < sandCount; index++) {
      final lane = index % 7;
      final phase =
          (controller.animationClock * (.16 + lane * .008) +
              index / sandCount) %
          1;
      final side = index.isEven ? -1.0 : 1.0;
      final spread = width * (.08 + lane * .045) * (ritual ? 1 : .72);
      final center = Offset(
        ground.dx + side * spread + math.sin(index * 1.7 + phase * 5) * 7,
        ground.dy - 5 - phase * (ritual ? 185 : 104),
      );
      final rect = Rect.fromCenter(
        center: center,
        width: 3.2 + lane % 3 * 1.1,
        height: 1.2 + lane % 2 * .5,
      );
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(index * .71 + phase * 1.2);
      canvas.translate(-center.dx, -center.dy);
      canvas.drawOval(
        rect,
        Paint()
          ..color =
              Color.lerp(
                const Color(0xFFFFEDBD),
                const Color(0xFFAE7930),
                lane / 8,
              )!.withValues(
                alpha: fade * math.sin(phase * math.pi) * (.28 + impact * .3),
              )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .7),
      );
      canvas.restore();
    }

    if (impact > .01) {
      final impactRect = Rect.fromCenter(
        center: ground,
        width: width * (.32 + (1 - impact) * .52),
        height: width * (.075 + (1 - impact) * .08),
      );
      canvas.drawOval(
        impactRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ritual ? 3.2 : 2.1
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              const Color(0xFFFFF0BF).withValues(alpha: .72 * impact * fade),
              const Color(0xFF75D1CE).withValues(alpha: .22 * impact * fade),
              Colors.transparent,
            ],
          ).createShader(impactRect)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
  }

  void _drawDawnGlyph(
    Canvas canvas,
    Offset center,
    double size,
    double opacity,
    int variant,
  ) {
    if (opacity <= .001) return;
    final glyph = Path();
    if (variant.isEven) {
      glyph
        ..moveTo(center.dx - size * .55, center.dy)
        ..quadraticBezierTo(
          center.dx,
          center.dy - size * .62,
          center.dx + size * .55,
          center.dy,
        )
        ..quadraticBezierTo(
          center.dx,
          center.dy + size * .48,
          center.dx - size * .55,
          center.dy,
        )
        ..moveTo(center.dx, center.dy - size * .55)
        ..lineTo(center.dx, center.dy + size * .65);
    } else {
      glyph
        ..moveTo(center.dx - size * .5, center.dy - size * .45)
        ..lineTo(center.dx + size * .36, center.dy - size * .45)
        ..lineTo(center.dx - size * .18, center.dy + size * .5)
        ..lineTo(center.dx + size * .5, center.dy + size * .5);
    }
    canvas.drawPath(
      glyph,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFFFE6A0).withValues(alpha: opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .45),
    );
  }

  void _paintHazards(Canvas canvas, Size size, _SceneProjection projection) {
    for (final hazard in controller.hazards) {
      final x = projection.worldToScreenX(hazard.effectiveX);
      if (x < -hazard.radius * projection.worldScale ||
          x > size.width + hazard.radius * projection.worldScale) {
        continue;
      }
      _paintHazard(
        canvas,
        hazard,
        x,
        projection.groundY,
        projection.worldScale,
      );
    }
  }

  void _paintHazard(
    Canvas canvas,
    EchoHazardState hazard,
    double x,
    double groundY,
    double worldScale,
  ) {
    if (hazard.definition != null) {
      _paintFactoryHazard(canvas, hazard, x, groundY, worldScale);
      return;
    }
    final type = hazard.type;
    if (type == null) return;
    final warning = hazard.phase == EchoHazardPhase.warning;
    final progress = warning
        ? (hazard.elapsed / 1.35).clamp(0.0, 1.0).toDouble()
        : 1.0;
    final color = type == EchoHazardType.coldMist
        ? AppColors.primaryBlue
        : AppColors.accentPink;
    final radius = (hazard.radius * worldScale).clamp(54.0, 180.0).toDouble();
    final warningRect = Rect.fromCenter(
      center: Offset(x, groundY - 3),
      width: radius * 2,
      height: 18,
    );

    final pulse = .5 + .5 * math.sin(controller.animationClock * 6.2);
    canvas.drawOval(
      warningRect,
      Paint()
        ..color = color.withValues(alpha: warning ? .045 + pulse * .035 : .17),
    );
    canvas.drawOval(
      warningRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = warning ? 1.7 + progress : 2.2
        ..color = color.withValues(alpha: .34 + progress * .34),
    );

    if (warning) {
      final path = Path()
        ..moveTo(x - 9, groundY - 58)
        ..lineTo(x, groundY - 41)
        ..lineTo(x + 9, groundY - 58);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: .72 + pulse * .2),
      );
      return;
    }

    final particlePaint = Paint()
      ..color = color.withValues(alpha: .42)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    for (var index = 0; index < 10; index++) {
      final dx = (index - 4.5) * radius / 5.4;
      final dy = math.sin(index * 1.7 + controller.animationClock * 7.6) * 17;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x + dx, groundY - 40 + dy),
          width: 10,
          height: 4.5,
        ),
        particlePaint,
      );
    }
  }

  void _drawRitualPulses(
    Canvas canvas, {
    required Offset center,
    required double maximumWidth,
  }) {
    final skill = controller.grandRitualSkill;
    const visualDuration = .82;
    final firstDelay =
        skill.firstPulseDelay.inMicroseconds / Duration.microsecondsPerSecond;
    final interval =
        skill.pulseInterval.inMicroseconds / Duration.microsecondsPerSecond;

    for (var index = 0; index < skill.pulseCount; index++) {
      final start = firstDelay + interval * index;
      final local = (controller.effectAge - start) / visualDuration;
      if (local < 0 || local > 1) continue;
      final eased = _easeOutCubic(local);
      final fade = math.sin(local * math.pi).clamp(0.0, 1.0).toDouble();
      final ringWidth = maximumWidth * (.22 + eased * .78);
      final ringRect = Rect.fromCenter(
        center: center,
        width: ringWidth,
        height: ringWidth * .29,
      );
      canvas.drawOval(
        ringRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8 * (1 - local) + .8
          ..color = const Color(0xFFFFF4D8).withValues(alpha: .62 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
      );
      canvas.drawOval(
        ringRect.inflate(2.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = AppColors.accentPink.withValues(alpha: .34 * fade),
      );
    }
  }

  void _drawGroundRings(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double progress,
    required double opacity,
    bool ritual = false,
  }) {
    final ringCount = ritual ? 4 : 2;
    for (var index = 0; index < ringCount; index++) {
      final phase = (progress + index / ringCount) % 1;
      final ringWidth = width * (.42 + phase * .56);
      final ringHeight = ringWidth * (ritual ? .31 : .28);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: ringWidth, height: ringHeight),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ritual ? 1.8 : 1.4
          ..color = const Color(
            0xFFFFF0CF,
          ).withValues(alpha: opacity * (1 - phase) * (ritual ? .34 : .42)),
      );
    }
  }

  void _drawEffectSequence(
    Canvas canvas, {
    required int row,
    required double progress,
    required Rect destination,
    required double opacity,
    bool loopLastToFirst = false,
  }) {
    final sprite = _spriteAt(effectSprites, row);
    if (sprite == null || opacity <= .001) return;

    final skillType = CivilizationSkillType.values[row];
    final skill = controller.run.character.skill(skillType);
    final visual = controller.run.character.visual(skill.visualId);
    if (visual == null) return;
    final lastFrame = visual.frameCount - 1;

    final clamped = (progress * lastFrame)
        .clamp(0.0, lastFrame.toDouble())
        .toDouble();
    final first = clamped.floor();
    var second = first + 1;
    if (second > lastFrame) second = loopLastToFirst ? 0 : lastFrame;
    final blend = _smoothStep(0, 1, clamped - first);

    final firstSource = _atlasCell(
      sprite,
      columns: visual.columns,
      rows: visual.rows,
      column: first % visual.columns,
      row: first ~/ visual.columns,
      inset: 1.0,
    );
    final isDawnVisual = visual.visualId.startsWith('dawn_');
    final easedBlend = isDawnVisual
        ? .5 - math.cos(blend * math.pi) * .5
        : blend;
    final firstOpacity = isDawnVisual
        ? math.cos(easedBlend * math.pi * .5)
        : 1 - easedBlend * .72;
    final secondOpacity = isDawnVisual
        ? math.sin(easedBlend * math.pi * .5)
        : easedBlend;
    canvas.drawImageRect(
      sprite,
      firstSource,
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true
        ..color = Colors.white.withValues(alpha: opacity * firstOpacity),
    );

    if (second == first || easedBlend <= .001) return;
    final secondSource = _atlasCell(
      sprite,
      columns: visual.columns,
      rows: visual.rows,
      column: second % visual.columns,
      row: second ~/ visual.columns,
      inset: 1.0,
    );
    canvas.drawImageRect(
      sprite,
      secondSource,
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true
        ..color = Colors.white.withValues(alpha: opacity * secondOpacity),
    );
  }

  void _paintRevealPetals(
    Canvas canvas, {
    required CivilizationObjectState object,
    required Offset center,
    required double width,
    required double opacity,
  }) {
    final seed = object.spawn.spawnId.hashCode;
    for (var index = 0; index < 7; index++) {
      final angle =
          seed * .0001 + index * .91 + controller.animationClock * .38;
      final radius = width * (.12 + ((seed >> (index % 12)) & 7) / 55);
      final p = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius * .26,
      );
      _drawPetal(
        canvas,
        center: p,
        length: 5.5 + index % 3,
        angle: angle + .8,
        opacity: .24 * opacity,
      );
    }
  }

  void _paintRestorationBurst(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double age,
    required int seed,
  }) {
    final progress = (age / 1.35).clamp(0.0, 1.0).toDouble();
    final opacity = (1 - _smoothStep(.45, 1, progress))
        .clamp(0.0, 1.0)
        .toDouble();
    final radius = width * (.22 + _easeOutCubic(progress) * .55);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - progress)
        ..color = const Color(0xFFFFE9BB).withValues(alpha: .46 * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    for (var index = 0; index < 12; index++) {
      final angle = index * math.pi * 2 / 12 + seed * .00003;
      final wobble = math.sin(controller.animationClock * 1.2 + index) * 5;
      final p = Offset(
        center.dx + math.cos(angle) * (radius + wobble),
        center.dy + math.sin(angle) * (radius * .58 + wobble * .2),
      );
      _drawPetal(
        canvas,
        center: p,
        length: 6 + index % 4,
        angle: angle + progress * 1.2,
        opacity: .5 * opacity,
      );
    }
  }

  void _paintRestorationSandBurst(
    Canvas canvas, {
    required Offset ground,
    required double width,
    required double age,
    required int seed,
  }) {
    final progress = (age / 1.35).clamp(0.0, 1.0).toDouble();
    final expansion = _easeOutCubic(progress);
    final fade = (1 - _smoothStep(.48, 1, progress)).clamp(0.0, 1.0).toDouble();
    if (fade <= .001) return;

    // 沙塵貼著地面向外展開；後層先走、較明亮的前層稍晚追上，
    // 讓它看起來像被溫暖氣流推開，而不是一圈均勻的圓點。
    for (var layer = 0; layer < 3; layer++) {
      final layerProgress = (progress - layer * .045).clamp(0.0, 1.0);
      final radius =
          width * (.22 + _easeOutCubic(layerProgress) * (.5 + layer * .09));
      final ringRect = Rect.fromCenter(
        center: ground - Offset(0, 2 + layer * 1.5),
        width: radius * 2,
        height: radius * (.28 + layer * .025),
      );
      final ringShader = ui.Gradient.radial(
        ringRect.center,
        radius,
        [
          Colors.transparent,
          const Color(0xFFFFE3A1).withValues(alpha: .05 * fade),
          const Color(0xFFD5A754).withValues(alpha: (.2 - layer * .035) * fade),
          Colors.transparent,
        ],
        const [.42, .66, .86, 1],
      );
      canvas.drawOval(
        ringRect,
        Paint()
          ..shader = ringShader
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.2 + layer),
      );
    }

    for (var index = 0; index < 22; index++) {
      final signed = index.isEven ? -1.0 : 1.0;
      final lane = index ~/ 2;
      final speed = .7 + (lane % 5) * .055;
      final local = (progress * speed).clamp(0.0, 1.0);
      final radial = width * (.18 + _easeOutCubic(local) * (.34 + lane * .027));
      final seededPhase = (seed & 0xFF) * .013 + index * 1.73;
      final x = ground.dx + signed * radial;
      final lift = math.sin(local * math.pi) * (9 + lane % 4 * 2.4);
      final y = ground.dy - 3 - lift + math.sin(seededPhase) * 2.2;
      final particleFade = fade * math.sin(local * math.pi).clamp(0.0, 1.0);
      final particleRect = Rect.fromCenter(
        center: Offset(x, y),
        width: 3.4 + lane % 3 * 1.1,
        height: 1.3 + lane % 2 * .55,
      );
      canvas.drawOval(
        particleRect,
        Paint()
          ..color = Color.lerp(
            const Color(0xFFFFEBC1),
            const Color(0xFFB9873B),
            (lane % 5) / 5,
          )!.withValues(alpha: .48 * particleFade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .65),
      );
    }

    // 少量象形文字光片沿著沙環散開，數量克制，避免變成廉價亮片。
    for (var index = 0; index < 5; index++) {
      final angle = -math.pi + index * math.pi / 4 + seed * .00007;
      final radius = width * (.25 + expansion * (.34 + index * .025));
      final center = Offset(
        ground.dx + math.cos(angle) * radius,
        ground.dy - 7 + math.sin(angle).abs() * -9,
      );
      final glyphOpacity = fade * math.sin(progress * math.pi).clamp(0.0, 1.0);
      final glyph = Path()
        ..moveTo(center.dx - 3, center.dy)
        ..quadraticBezierTo(center.dx, center.dy - 4, center.dx + 3, center.dy)
        ..moveTo(center.dx, center.dy - 4)
        ..lineTo(center.dx, center.dy + 3);
      canvas.drawPath(
        glyph,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round
          ..color = const Color(
            0xFFFFE2A0,
          ).withValues(alpha: .42 * glyphOpacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
      );
    }
  }

  void _drawPetal(
    Canvas canvas, {
    required Offset center,
    required double length,
    required double angle,
    required double opacity,
  }) {
    if (opacity <= .001) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: length,
      height: length * .48,
    );
    final shader = LinearGradient(
      colors: [
        const Color(0xFFFFF1F3).withValues(alpha: opacity),
        const Color(0xFFF4A9BE).withValues(alpha: opacity * .86),
      ],
    ).createShader(rect);
    canvas.drawOval(rect, Paint()..shader = shader);
    canvas.restore();
  }

  void _paintVignette(Canvas canvas, Size size) {
    final bottomGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.transparent,
        AppColors.backgroundDark.withValues(alpha: .08),
        AppColors.backgroundDark.withValues(alpha: .38),
      ],
      stops: const [.62, .82, 1],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = bottomGradient);

    final edgeVignette = RadialGradient(
      colors: [
        Colors.transparent,
        AppColors.backgroundDark.withValues(alpha: .16),
      ],
      stops: const [.64, 1],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = edgeVignette);
  }

  static Rect _anchoredDestination({
    required Offset ground,
    required double width,
    required double height,
    double anchorX = .5,
    required double anchorY,
  }) {
    return Rect.fromLTWH(
      ground.dx - width * anchorX,
      ground.dy - height * anchorY,
      width,
      height,
    );
  }

  static Rect _atlasCell(
    ui.Image image, {
    required int columns,
    required int rows,
    required int column,
    required int row,
    double inset = 0,
  }) {
    final cellWidth = image.width / columns;
    final cellHeight = image.height / rows;
    return Rect.fromLTRB(
      column * cellWidth + inset,
      row * cellHeight + inset,
      (column + 1) * cellWidth - inset,
      (row + 1) * cellHeight - inset,
    );
  }

  static ui.Image? _spriteAt(List<ui.Image?> sprites, int index) {
    if (index < 0 || index >= sprites.length) return null;
    return sprites[index];
  }

  static double _objectWorldWidth(PurifiableObjectDefinition definition) {
    return switch (definition.type) {
      PurifiableObjectType.leafPile => 43,
      PurifiableObjectType.flowerBush => 47,
      PurifiableObjectType.muddyStone => 46,
      PurifiableObjectType.twigPile => 48,
      PurifiableObjectType.frostShrub => 48,
      PurifiableObjectType.treeStump => 58,
      PurifiableObjectType.fallenLog => 65,
      PurifiableObjectType.smallPond => 68,
      PurifiableObjectType.ancientRoot => 72,
      PurifiableObjectType.ancientCore => 86,
      PurifiableObjectType.rustedToolRack ||
      PurifiableObjectType.stalledConveyorTerminal ||
      PurifiableObjectType.dustboundPartsPile ||
      PurifiableObjectType.failedWorkLight ||
      PurifiableObjectType.leakingValve ||
      PurifiableObjectType.jammedPressureTank ||
      PurifiableObjectType.pollutedFilterVat ||
      PurifiableObjectType.blockedDrainagePump ||
      PurifiableObjectType.unbalancedRobotArm ||
      PurifiableObjectType.pollutedGearTower ||
      PurifiableObjectType.runawayDistributionPanel ||
      PurifiableObjectType.tangledCableBundle ||
      PurifiableObjectType.coreCoolingPump ||
      PurifiableObjectType.unbalancedEnergyValves ||
      PurifiableObjectType.coreSafetyConsole ||
      PurifiableObjectType.unstableIndustrialCore => definition.worldWidth,
    };
  }

  static Offset _cubicPoint(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double t,
  ) {
    final u = 1 - t;
    final tt = t * t;
    final uu = u * u;
    final uuu = uu * u;
    final ttt = tt * t;
    return Offset(
      uuu * p0.dx + 3 * uu * t * p1.dx + 3 * u * tt * p2.dx + ttt * p3.dx,
      uuu * p0.dy + 3 * uu * t * p1.dy + 3 * u * tt * p2.dy + ttt * p3.dy,
    );
  }

  static void _paintCenteredText(
    Canvas canvas, {
    required String text,
    required Offset center,
    required TextStyle style,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width * .5, painter.height * .5),
    );
  }

  static double _smoothStep(double edge0, double edge1, double value) {
    if (edge0 == edge1) return value >= edge1 ? 1 : 0;
    final x = ((value - edge0) / (edge1 - edge0)).clamp(0.0, 1.0).toDouble();
    return x * x * (3 - 2 * x);
  }

  static double _easeOutCubic(double value) {
    final x = value.clamp(0.0, 1.0).toDouble();
    final inverse = 1 - x;
    return 1 - inverse * inverse * inverse;
  }

  static double _easeInOutCubic(double value) {
    final x = value.clamp(0.0, 1.0).toDouble();
    return x < .5
        ? 4 * x * x * x
        : (1 - math.pow(-2 * x + 2, 3) / 2).toDouble();
  }

  static double _oneShotOpacity(
    double progress, {
    required double fadeOutStart,
  }) {
    final fadeIn = _smoothStep(0, .12, progress);
    final fadeOut = 1 - _smoothStep(fadeOutStart, 1, progress);
    return fadeIn * fadeOut;
  }

  @override
  bool shouldRepaint(covariant CivilizationEchoPainter oldDelegate) {
    return oldDelegate.controller != controller ||
        oldDelegate.background != background ||
        oldDelegate.characterSprites != characterSprites ||
        oldDelegate.objectSprites != objectSprites ||
        oldDelegate.effectSprites != effectSprites ||
        oldDelegate.animalSprites != animalSprites ||
        oldDelegate.guardianFrames != guardianFrames ||
        oldDelegate.guardianFrameDurations != guardianFrameDurations;
  }
}

class _SunbeamGeometry {
  final Size size;
  final double worldScale;
  final ui.Vertices vertices;
  final Rect bounds;
  final double topY;
  final double bottomY;
  final Rect landingRect;
  final ui.Shader landingShader;

  const _SunbeamGeometry({
    required this.size,
    required this.worldScale,
    required this.vertices,
    required this.bounds,
    required this.topY,
    required this.bottomY,
    required this.landingRect,
    required this.landingShader,
  });

  bool matches({required Size size, required double worldScale}) {
    return this.size == size && (this.worldScale - worldScale).abs() < .0001;
  }
}

class _SunbeamVisibility {
  double reveal = 0;
  double lastClock;

  _SunbeamVisibility({required this.lastClock});
}

class _SceneProjection {
  final double cameraX;
  final double visibleWorldWidth;
  final double worldScale;
  final double groundY;
  final Rect backgroundSource;

  const _SceneProjection({
    required this.cameraX,
    required this.visibleWorldWidth,
    required this.worldScale,
    required this.groundY,
    required this.backgroundSource,
  });

  factory _SceneProjection.create({
    required Size size,
    required CivilizationEchoController controller,
    required ui.Image? background,
  }) {
    final worldWidth = math.max(1.0, controller.worldWidth);
    double visibleWorldWidth;
    Rect source;

    if (background != null) {
      final sourceWidth = math.min(
        background.width.toDouble(),
        background.height * size.aspectRatio,
      );
      final calculatedVisibleWidth =
          (worldWidth * sourceWidth / background.width)
              .clamp(math.min(235.0, worldWidth), worldWidth)
              .toDouble();
      // 角色永遠固定在螢幕正中央。可視世界寬度受關卡邊界保留距離
      // 限制，避免鏡頭置中時讀取到背景圖外。
      visibleWorldWidth = math.min(
        calculatedVisibleWidth,
        math.max(220.0, controller.stage.horizontalPadding * 2 - 2),
      );
      final cameraX = controller.playerX - visibleWorldWidth * .5;
      final worldToImage = background.width / worldWidth;
      final exactSourceWidth = visibleWorldWidth * worldToImage;
      final sourceX = (cameraX * worldToImage)
          .clamp(0.0, math.max(0.0, background.width - exactSourceWidth))
          .toDouble();
      source = Rect.fromLTWH(
        sourceX,
        0,
        exactSourceWidth,
        background.height.toDouble(),
      );
      return _SceneProjection(
        cameraX: cameraX,
        visibleWorldWidth: visibleWorldWidth,
        worldScale: size.width / visibleWorldWidth,
        groundY: size.height * controller.stage.groundYRatio,
        backgroundSource: source,
      );
    }

    visibleWorldWidth = math.min(
      worldWidth,
      math.min(360.0, controller.stage.horizontalPadding * 2 - 2),
    );
    final cameraX = controller.playerX - visibleWorldWidth * .5;
    source = Rect.fromLTWH(0, 0, size.width, size.height);
    return _SceneProjection(
      cameraX: cameraX,
      visibleWorldWidth: visibleWorldWidth,
      worldScale: size.width / visibleWorldWidth,
      groundY: size.height * controller.stage.groundYRatio,
      backgroundSource: source,
    );
  }

  double worldToScreenX(double worldX) => (worldX - cameraX) * worldScale;
}
