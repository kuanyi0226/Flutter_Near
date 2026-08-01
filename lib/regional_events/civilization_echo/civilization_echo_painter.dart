import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import 'civilization_echo_controller.dart';
import 'civilization_echo_models.dart';

class CivilizationEchoPainter extends CustomPainter {
  final CivilizationEchoController controller;
  final ui.Image? background;
  final List<ui.Image?> characterSprites;
  final List<ui.Image?> objectSprites;
  final List<ui.Image?> effectSprites;
  final List<ui.Image?> animalSprites;
  static final Expando<_SunbeamVisibility> _sunbeamVisibility = Expando();
  final Map<EchoSunbeamState, _SunbeamGeometry> _sunbeamGeometryCache = {};
  final Paint _sunbeamMeshPaint = Paint()..isAntiAlias = true;
  final Paint _sunbeamLandingPaint = Paint()..isAntiAlias = true;

  CivilizationEchoPainter({
    required this.controller,
    required this.background,
    required this.characterSprites,
    required this.objectSprites,
    required this.effectSprites,
    required this.animalSprites,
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
    _paintFarAtmosphere(canvas, size);
    _paintSunbeams(canvas, size, projection);
    _paintGroundEffects(canvas, size, projection);
    _paintObjects(canvas, size, projection);
    _paintNatureEvents(canvas, size, projection);
    _paintHazards(canvas, size, projection);
    _paintMiko(canvas, size, projection);
    _paintOrdinaryPurification(canvas, size, projection);
    _paintForegroundEffects(canvas, size, projection);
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
      final progress = _easeOutCubic(controller.effectProgress);
      final fade = _oneShotOpacity(
        controller.effectProgress,
        fadeOutStart: .72,
      );
      final width = (size.width * (.42 + progress * .16))
          .clamp(180.0, 286.0)
          .toDouble();
      final rect = Rect.fromCenter(
        center: Offset(playerX, groundY - 4),
        width: width,
        height: width * .37,
      );
      _drawEffectSequence(
        canvas,
        row: 1,
        framePosition: progress * 3,
        destination: rect,
        opacity: .82 * fade,
      );
      _drawGroundRings(
        canvas,
        center: rect.center,
        width: width,
        progress: progress,
        opacity: fade,
      );
    }

    if (effect == CivilizationEchoEffect.ritual &&
        _spriteAt(effectSprites, 2) != null) {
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
        framePosition: _easeInOutCubic(progress) * 3,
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

  void _paintObjects(Canvas canvas, Size size, _SceneProjection projection) {
    for (final object in controller.objects) {
      final x = projection.worldToScreenX(object.spawn.x);
      final visualWidth =
          _objectWorldWidth(object.definition.type) *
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
    final beforeDestination = _anchoredDestination(
      ground: ground,
      width: width,
      height: height,
      anchorY: _objectBeforeAnchorY[index],
    );
    final afterDestination = _anchoredDestination(
      ground: ground,
      width: width,
      height: height,
      anchorY: _objectAfterAnchorY[index],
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
        final edgeRect = Rect.fromCenter(
          center: Offset(ground.dx, revealTop),
          width: width * .82,
          height: 14,
        );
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

    if (object.restorationAge.isFinite && object.restorationAge < 1.35) {
      _paintRestorationBurst(
        canvas,
        center: ground - Offset(0, width * .34),
        width: width,
        age: object.restorationAge,
        seed: object.spawn.spawnId.hashCode,
      );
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
          ..shader = const LinearGradient(
            colors: [Color(0xFFFFC6D6), Color(0xFFFFF1D2)],
          ).createShader(bar),
      );
    }
  }

  void _paintMiko(Canvas canvas, Size size, _SceneProjection projection) {
    final foot = Offset(
      projection.worldToScreenX(controller.playerX),
      projection.groundY + 2,
    );
    final width = (size.width * .292).clamp(106.0, 142.0).toDouble();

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

    final animation = controller.run.character.animation;
    var spriteIndex = 0;
    var sourceColumn = 0;
    var sourceColumns = 1;
    var originalFrame = animation.idleFrame;
    if (controller.effect == CivilizationEchoEffect.hit) {
      spriteIndex = 5;
      originalFrame = animation.hitFrame;
    } else if (controller.effect == CivilizationEchoEffect.ritual) {
      spriteIndex = 4;
      originalFrame = animation.ritualFrame;
    } else if (controller.effect == CivilizationEchoEffect.special) {
      spriteIndex = 3;
      originalFrame = animation.specialFrame;
    } else if (controller.ordinaryHeld) {
      spriteIndex = 2;
      originalFrame = animation.ordinaryFrame;
    } else if (controller.isVisuallyMoving) {
      spriteIndex = 1;
      sourceColumns = animation.walkFrames.length;
      sourceColumn = (controller.walkPhase * sourceColumns)
          .floor()
          .clamp(0, sourceColumns - 1)
          .toInt();
      originalFrame = animation.walkFrames[sourceColumn];
    }
    final sprite = _spriteAt(characterSprites, spriteIndex);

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
        Paint()..color = AppColors.accentPink.withValues(alpha: .72),
      );
      return;
    }

    final source = _atlasCell(
      sprite,
      columns: sourceColumns,
      rows: 1,
      column: sourceColumn,
      row: 0,
      inset: 1.0,
    );
    final cellAspect = sprite.height / (sprite.width / sourceColumns);
    final height = width * cellAspect;
    final breathing = math.sin(controller.animationClock * 1.8) * .0025;
    final visualHeight = height * (1 + breathing);
    final destination = _anchoredDestination(
      ground: foot + Offset(0, bob),
      width: width,
      height: visualHeight,
      anchorX: animation.anchorXFor(originalFrame),
      anchorY: animation.anchorYFor(originalFrame),
    );

    final renderedFacingRight =
        controller.effect == CivilizationEchoEffect.special ||
            controller.effect == CivilizationEchoEffect.ritual
        ? controller.actionFacingRight
        : controller.facingRight;
    final sourceFacesRight = animation.sourceFacesRightFor(originalFrame);
    final shouldMirror =
        !animation.isNeutralFacingFrame(originalFrame) &&
        sourceFacesRight != renderedFacingRight;
    final sway = controller.isVisuallyMoving
        ? math.sin(walkPhase * math.pi * 2) * .006 * motion
        : 0.0;

    canvas.save();
    canvas.translate(foot.dx, foot.dy);
    canvas.rotate(sway);
    canvas.translate(-foot.dx, -foot.dy);
    if (shouldMirror) {
      canvas.translate(foot.dx * 2, 0);
      canvas.scale(-1, 1);
    }

    final hitOpacity = controller.effect == CivilizationEchoEffect.hit
        ? .58 + .42 * math.sin(controller.effectAge * 34).abs()
        : 1.0;
    canvas.drawImageRect(
      sprite,
      source,
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true
        ..color = Colors.white.withValues(alpha: hitOpacity),
    );
    canvas.restore();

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
    if (controller.effect != CivilizationEchoEffect.ordinary ||
        _spriteAt(effectSprites, 0) == null) {
      return;
    }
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
      framePosition: loop * 3,
      destination: Rect.fromCenter(
        center: end + const Offset(0, 12),
        width: targetWidth,
        height: targetWidth,
      ),
      opacity: .76,
      loopLastToFirst: true,
    );
  }

  void _paintForegroundEffects(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final effect = controller.effect;
    final playerX = projection.worldToScreenX(controller.playerX);
    final groundY = projection.groundY;

    if (effect == CivilizationEchoEffect.ritual) {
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

    if (effect == CivilizationEchoEffect.special) {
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

  void _paintHazards(Canvas canvas, Size size, _SceneProjection projection) {
    for (final hazard in controller.hazards) {
      final x = projection.worldToScreenX(hazard.x);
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
    final warning = hazard.phase == EchoHazardPhase.warning;
    final progress = warning
        ? (hazard.elapsed / 1.35).clamp(0.0, 1.0).toDouble()
        : 1.0;
    final color = hazard.type == EchoHazardType.coldMist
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
    required double framePosition,
    required Rect destination,
    required double opacity,
    bool loopLastToFirst = false,
  }) {
    final sprite = _spriteAt(effectSprites, row);
    if (sprite == null || opacity <= .001) return;

    final clamped = framePosition.clamp(0.0, 3.0).toDouble();
    final first = clamped.floor();
    var second = first + 1;
    if (second > 3) second = loopLastToFirst ? 0 : 3;
    final blend = _smoothStep(0, 1, clamped - first);

    final firstSource = _atlasCell(
      sprite,
      columns: 4,
      rows: 1,
      column: first,
      row: 0,
      inset: 1.0,
    );
    canvas.drawImageRect(
      sprite,
      firstSource,
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true
        ..color = Colors.white.withValues(alpha: opacity * (1 - blend * .72)),
    );

    if (second == first || blend <= .001) return;
    final secondSource = _atlasCell(
      sprite,
      columns: 4,
      rows: 1,
      column: second,
      row: 0,
      inset: 1.0,
    );
    canvas.drawImageRect(
      sprite,
      secondSource,
      destination,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true
        ..color = Colors.white.withValues(alpha: opacity * blend),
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

  static double _objectWorldWidth(PurifiableObjectType type) {
    return switch (type) {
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
        oldDelegate.animalSprites != animalSprites;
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
        groundY: size.height * .735,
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
      groundY: size.height * .735,
      backgroundSource: source,
    );
  }

  double worldToScreenX(double worldX) => (worldX - cameraX) * worldScale;
}
