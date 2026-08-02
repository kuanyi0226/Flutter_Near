part of '../civilization_echo_painter.dart';

extension _FactoryCivilizationEchoPainting on CivilizationEchoPainter {
  void _paintFactoryBackgroundTone(Canvas canvas, Size size) {
    final restored = controller.restorationProgress;
    final skylightCount = _factorySkylightCount;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(
          0xFF172027,
        ).withValues(alpha: .24 * (1 - restored)),
    );
    final warmth = RadialGradient(
      center: const Alignment(.35, -.16),
      radius: 1.05,
      colors: [
        const Color(0xFFFFD98B).withValues(alpha: .02 + restored * .13),
        const Color(0xFF89D2CE).withValues(alpha: restored * .035),
        Colors.transparent,
      ],
      stops: const [0, .48, 1],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = warmth);

    const milestoneBrightness = [0.0, .08, .18, .30];
    final brightness = milestoneBrightness[skylightCount.clamp(0, 3)];
    if (brightness > 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = const Color(0xFFFFE7B7).withValues(alpha: brightness * .55),
      );
    }
  }

  int get _factorySkylightCount => controller.recoveryEventStates
      .where(
        (state) =>
            state.definition.sceneEffectId.startsWith('factory_skylight_') &&
            !state.finished,
      )
      .length
      .clamp(0, 3);

  void _paintFactoryFarAtmosphere(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final clock = controller.animationClock;
    final unrestored = 1 - controller.restorationProgress;
    final fogMultiplier = _factorySkylightCount >= 2 ? .55 : 1.0;
    final smokePaint = Paint()
      ..color = const Color(
        0xFF8D9994,
      ).withValues(alpha: (.025 + unrestored * .045) * fogMultiplier)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    for (var index = 0; index < 10; index++) {
      final x =
          ((index * 0.173 + clock * (.002 + index % 3 * .0008)) % 1) *
          size.width;
      final y = size.height * (.18 + (index * 37 % 43) / 100);
      final width = 52.0 + index % 4 * 18;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y + math.sin(clock * .22 + index) * 8),
          width: width,
          height: width * .42,
        ),
        smokePaint,
      );
    }

    final dustPaint = Paint()
      ..color = const Color(0xFFD8C69F).withValues(alpha: .14);
    for (var index = 0; index < 18; index++) {
      final x =
          ((index * 73.0 + clock * (2.4 + index % 3)) % (size.width + 24)) - 12;
      final y = size.height * (.16 + (index * 29 % 57) / 100);
      canvas.drawCircle(
        Offset(x, y + math.sin(clock * .38 + index * .8) * 5),
        .55 + index % 3 * .3,
        dustPaint,
      );
    }
  }

  void _paintFactoryRecoveryBackground(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final clock = controller.animationClock;
    final ground = projection.groundY;

    final skylights = controller.recoveryEventStates
        .where(
          (state) =>
              state.definition.sceneEffectId.startsWith('factory_skylight_'),
        )
        .toList(growable: false);
    for (final state in skylights) {
      final milestone = state.definition.milestone ?? 1;
      final centerX = projection.worldToScreenX(state.worldX);
      if (centerX < -size.width * .45 || centerX > size.width * 1.45) {
        continue;
      }
      _paintFactorySkylight(
        canvas,
        size: size,
        ground: ground,
        centerX: centerX,
        milestone: milestone,
        clock: clock,
        phaseOffset: state.phaseOffset,
      );
    }

    if (controller.stage.finalStage && controller.stageCompleted) {
      CivilizationObjectState? boss;
      for (final object in controller.objects) {
        if (object.definition.isBoss) boss = object;
      }
      final age = boss?.restorationAge ?? 0;
      for (var index = 0; index < 5; index++) {
        if (age < index * .16) continue;
        final light = Offset(
          size.width * (.18 + index * .16),
          size.height * .28,
        );
        canvas.drawCircle(
          light,
          3.2,
          Paint()..color = const Color(0xFFFFD789).withValues(alpha: .86),
        );
        canvas.drawCircle(
          light,
          28,
          Paint()
            ..shader = ui.Gradient.radial(light, 28, [
              const Color(0xFFFFD789).withValues(alpha: .16),
              Colors.transparent,
            ]),
        );
      }
    }
  }

  void _paintFactorySkylight(
    Canvas canvas, {
    required Size size,
    required double ground,
    required double centerX,
    required int milestone,
    required double clock,
    required double phaseOffset,
  }) {
    final index = (milestone - 1).clamp(0, 2);
    const leans = [.12, 0.0, -.11];
    const widths = [.38, .33, .36];
    const speeds = [.055, .046, .061];
    final width = size.width * widths[index];
    final lean = size.width * leans[index];
    final topY = -size.height * .08;
    final bottomY = ground + 8;

    Path beam(double widthScale) {
      final halfTop = width * widthScale * .28;
      final halfBottom = width * widthScale * .52;
      return Path()
        ..moveTo(centerX - lean - halfTop, topY)
        ..quadraticBezierTo(
          centerX - lean * .45 - halfBottom * .9,
          size.height * .42,
          centerX - halfBottom,
          bottomY,
        )
        ..lineTo(centerX + halfBottom, bottomY)
        ..quadraticBezierTo(
          centerX - lean * .45 + halfBottom * .9,
          size.height * .42,
          centerX - lean + halfTop,
          topY,
        )
        ..close();
    }

    canvas.drawPath(
      beam(1.18),
      Paint()
        ..color = const Color(0xFFFFD797).withValues(alpha: .055)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30),
    );
    canvas.drawPath(
      beam(.82),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFD9B96E).withValues(alpha: .105),
            const Color(0xFFE3C881).withValues(alpha: .065),
            Colors.transparent,
          ],
          stops: const [0, .62, 1],
        ).createShader(Rect.fromLTWH(centerX - width, topY, width * 2, bottomY))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawPath(
      beam(.42),
      Paint()
        ..color = const Color(0xFFFFF1CF).withValues(alpha: .085)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
    );

    for (var dust = 0; dust < 15; dust++) {
      final phase = (clock * speeds[index] + phaseOffset + dust * .071) % 1;
      final y = ui.lerpDouble(topY + 24, ground - 14, phase)!;
      final localWidth = width * (.18 + phase * .27);
      final x =
          centerX -
          lean * (1 - phase) +
          math.sin(dust * 2.37 + phaseOffset * 11) * localWidth;
      final fade = math.sin(phase * math.pi);
      canvas.drawCircle(
        Offset(x, y),
        .6 + dust % 3 * .35,
        Paint()..color = const Color(0xFFFFE7BC).withValues(alpha: .16 * fade),
      );
    }

    final landing = Offset(centerX, ground + 1);
    canvas.drawOval(
      Rect.fromCenter(
        center: landing,
        width: width * .96,
        height: 26 + index * 3,
      ),
      Paint()
        ..shader = ui.Gradient.radial(landing, width * .5, [
          const Color(0xFFFFE0A0).withValues(alpha: .16),
          Colors.transparent,
        ])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
  }

  void _paintFactoryObjectMechanics(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final clock = controller.animationClock;
    for (final object in controller.objects) {
      final x = projection.worldToScreenX(object.spawn.x);
      if (x < -150 || x > size.width + 150) continue;
      final ground = Offset(x, projection.groundY + object.spawn.groundOffsetY);
      final progress = object.progress.clamp(0.0, 1.0).toDouble();
      final width =
          (CivilizationEchoPainter._objectWorldWidth(object.definition) *
                  projection.worldScale *
                  object.spawn.scale)
              .clamp(82.0, 230.0)
              .toDouble();

      switch (object.definition.type) {
        case PurifiableObjectType.stalledConveyorTerminal:
          if (progress > .55) {
            final belt = Rect.fromCenter(
              center: ground - Offset(0, width * .38),
              width: width * .72,
              height: 5,
            );
            for (var index = 0; index < 5; index++) {
              final dx = ((clock * 18 + index * belt.width / 5) % belt.width);
              canvas.drawRect(
                Rect.fromLTWH(belt.left + dx, belt.top, 4, belt.height),
                Paint()..color = const Color(0xFFE3C78D).withValues(alpha: .34),
              );
            }
          }
          break;
        case PurifiableObjectType.failedWorkLight:
          // 第一關不再使用世界座標上的局部照明。過去角色靠近燈箱時，
          // 這個大範圍光暈會進入畫面，造成整體忽亮；離開後又忽暗。
          // 物件本身的淨化前後圖仍正常顯示，只取消影響畫面亮度的光暈。
          break;
        case PurifiableObjectType.leakingValve:
        case PurifiableObjectType.jammedPressureTank:
          final clean = progress > .7;
          _paintFactorySteam(
            canvas,
            origin: ground - Offset(0, width * .62),
            width: width * .24,
            clock: clock,
            clean: clean,
            opacity: clean ? .13 : .22,
          );
          break;
        case PurifiableObjectType.pollutedFilterVat:
        case PurifiableObjectType.blockedDrainagePump:
        case PurifiableObjectType.coreCoolingPump:
          if (progress > .42) {
            for (var index = 0; index < 5; index++) {
              final phase = (clock * .22 + index / 5) % 1;
              canvas.drawCircle(
                ground - Offset(width * (.25 - phase * .5), width * .35),
                1.3 + index % 2,
                Paint()..color = const Color(0xFFB7EEE8).withValues(alpha: .28),
              );
            }
          }
          break;
        case PurifiableObjectType.pollutedGearTower:
          final speed = ui.lerpDouble(.22, .72, progress)!;
          _paintFactoryGear(
            canvas,
            center: ground - Offset(0, width * .43),
            radius: width * .16,
            angle: clock * speed,
            opacity: .44,
          );
          break;
        case PurifiableObjectType.runawayDistributionPanel:
          if (progress < .72 && ((clock * 2.7).floor().isEven)) {
            _paintFactoryArc(
              canvas,
              start: ground - Offset(width * .18, width * .55),
              end: ground - Offset(-width * .2, width * .32),
              phase: clock,
              opacity: .42 * (1 - progress),
            );
          }
          break;
        case PurifiableObjectType.unstableIndustrialCore:
          _paintFactoryBossMechanics(canvas, ground, width, object);
          break;
        case PurifiableObjectType.rustedToolRack:
        case PurifiableObjectType.dustboundPartsPile:
        case PurifiableObjectType.unbalancedRobotArm:
        case PurifiableObjectType.tangledCableBundle:
        case PurifiableObjectType.unbalancedEnergyValves:
        case PurifiableObjectType.coreSafetyConsole:
        case PurifiableObjectType.leafPile:
        case PurifiableObjectType.flowerBush:
        case PurifiableObjectType.muddyStone:
        case PurifiableObjectType.twigPile:
        case PurifiableObjectType.frostShrub:
        case PurifiableObjectType.treeStump:
        case PurifiableObjectType.fallenLog:
        case PurifiableObjectType.smallPond:
        case PurifiableObjectType.ancientRoot:
        case PurifiableObjectType.ancientCore:
          break;
      }
    }
  }

  void _paintFactoryBossMechanics(
    Canvas canvas,
    Offset ground,
    double width,
    CivilizationObjectState object,
  ) {
    final progress = object.progress.clamp(0.0, 1.0).toDouble();
    final clock = controller.animationClock;
    final phase1 = controller.triggeredBossPhases.contains(1);
    final phase2 = controller.triggeredBossPhases.contains(2);
    final phase3 = controller.triggeredBossPhases.contains(3);
    final rotationSpeed = phase1 ? .72 : .22 + math.sin(clock * .8).abs() * .16;
    _paintFactoryGear(
      canvas,
      center: ground - Offset(width * .20, width * .38),
      radius: width * .105,
      angle: clock * rotationSpeed,
      opacity: .5,
    );
    _paintFactoryGear(
      canvas,
      center: ground - Offset(-width * .22, width * .36),
      radius: width * .08,
      angle: -clock * rotationSpeed,
      opacity: .42,
    );

    final core = ground - Offset(0, width * .45);
    final pulse = .72 + math.sin(clock * (phase3 ? 1.5 : 2.8)) * .18;
    final color = phase3 ? const Color(0xFFFFD78B) : const Color(0xFFD68352);
    canvas.drawCircle(
      core,
      width * (.14 + progress * .025),
      Paint()
        ..shader = ui.Gradient.radial(core, width * .18, [
          color.withValues(alpha: .24 * pulse),
          Colors.transparent,
        ]),
    );

    if (!phase2) {
      _paintFactorySteam(
        canvas,
        origin: ground - Offset(width * .31, width * .68),
        width: width * .28,
        clock: clock,
        clean: false,
        opacity: .2 * (1 - progress * .55),
      );
    }
    if (phase2) {
      final pipe = Rect.fromLTWH(
        ground.dx - width * .31,
        ground.dy - width * .18,
        width * .62,
        3,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pipe, const Radius.circular(3)),
        Paint()..color = const Color(0xFF9ADAD6).withValues(alpha: .38),
      );
    }
  }

  void _paintFactoryHazard(
    Canvas canvas,
    EchoHazardState hazard,
    double x,
    double groundY,
    double worldScale,
  ) {
    final definition = hazard.definition!;
    final warning = hazard.phase == EchoHazardPhase.warning;
    final warningProgress = (hazard.elapsed / hazard.warningSeconds)
        .clamp(0.0, 1.0)
        .toDouble();
    final pulse = .55 + .45 * math.sin(controller.animationClock * 6.4).abs();
    final warningColor =
        definition.visualId.contains('electric') ||
            definition.visualId.contains('conductive') ||
            definition.visualId.contains('energy')
        ? const Color(0xFF9ED9E3)
        : const Color(0xFFC98B65);
    final radius = (definition.radius * worldScale)
        .clamp(46.0, 220.0)
        .toDouble();
    final alpha = warning ? .12 + .14 * pulse : .28;
    final sprite = sceneEffectSprites[definition.visualId];

    void drawZone(Rect rect, {bool ring = false}) {
      canvas.drawOval(
        rect.inflate(7 + warningProgress * 5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..color = warningColor.withValues(alpha: alpha * .18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawOval(
        rect,
        Paint()
          ..style = ring ? PaintingStyle.stroke : PaintingStyle.fill
          ..strokeWidth = 2.2
          ..color = warningColor.withValues(alpha: alpha),
      );
      canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 + warningProgress * 1.2
          ..color = warningColor.withValues(alpha: .48 + .3 * pulse),
      );
    }

    void drawMainSprite(
      double centerX, {
      double widthScale = 1,
      double? localGroundY,
    }) {
      if (sprite == null) return;
      final source = CivilizationEchoPainter._atlasCell(
        sprite,
        columns: 2,
        rows: 1,
        column: warning ? 0 : 1,
        row: 0,
        inset: .75,
      );

      double spriteScale = 1;
      double anchorX = .5;
      double groundInset = 0;
      double warningLift = 0;

      switch (definition.visualId) {
        case 'factory_falling_bolt':
        case 'factory_core_debris':
          spriteScale = .72;
          anchorX = .5;
          warningLift = 72 + warningProgress * 30;
          break;
        case 'factory_conveyor_shake':
        case 'factory_moving_rail':
          spriteScale = 1.30;
          anchorX = .50;
          groundInset = -1;
          break;
        case 'factory_steam_burst':
        case 'factory_overheat_columns':
          spriteScale = .92;
          anchorX = .50;
          groundInset = 1;
          break;
        case 'factory_pressure_wave':
        case 'factory_core_pressure_wave':
          spriteScale = 1.18;
          anchorX = .50;
          groundInset = 0;
          break;
        case 'factory_slippery_floor':
        case 'factory_conductive_floor':
          spriteScale = 1.28;
          anchorX = .50;
          groundInset = 3;
          break;
        case 'factory_arm_sweep':
        case 'factory_arm_blockade':
          spriteScale = 1.22;
          anchorX = definition.visualId == 'factory_arm_sweep' ? .35 : .50;
          groundInset = 0;
          break;
        case 'factory_electric_arc':
        case 'factory_energy_arc_chain':
          spriteScale = .98;
          anchorX = .50;
          groundInset = 2;
          break;
      }

      final width = (radius * 1.42 * widthScale * spriteScale)
          .clamp(72.0, 250.0)
          .toDouble();
      final height = width * source.height / source.width;
      final objectGround = localGroundY ?? groundY;
      final bottom = objectGround + groundInset - warningLift;
      final destination = Rect.fromLTWH(
        centerX - width * anchorX,
        bottom - height,
        width,
        height,
      );
      canvas.drawImageRect(
        sprite,
        source,
        destination,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true
          ..color = Colors.white.withValues(alpha: warning ? .72 : .96),
      );

      if (warningLift == 0) {
        // 地面接觸陰影能清楚表達物件落點，避免任何危險素材看起來浮空。
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(centerX, objectGround + 1),
            width: math.min(width * .72, radius * 1.55),
            height: math.max(5, math.min(14, width * .075)),
          ),
          Paint()
            ..color = Colors.black.withValues(alpha: warning ? .10 : .18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
      }
    }

    void drawWarningMarker(double centerX) {
      if (!warning) return;
      final markerY = groundY - 54 - math.sin(warningProgress * math.pi) * 5;
      final marker = Path()
        ..moveTo(centerX - 10, markerY - 8)
        ..lineTo(centerX, markerY + 7)
        ..lineTo(centerX + 10, markerY - 8);
      canvas.drawPath(
        marker,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = warningColor.withValues(alpha: .62 + pulse * .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .8),
      );
    }

    switch (definition.shape) {
      case CivilizationHazardShape.circle:
        drawZone(
          Rect.fromCenter(
            center: Offset(x, groundY - 2),
            width: radius * 2,
            height: 20,
          ),
        );
        drawMainSprite(x);
        drawWarningMarker(x);
        if (!warning) {
          _paintFactoryHazardBurst(
            canvas,
            id: definition.visualId,
            x: x,
            groundY: groundY,
            radius: radius,
          );
        }
        break;
      case CivilizationHazardShape.rectangle:
      case CivilizationHazardShape.movingRectangle:
        final width =
            (math.max(definition.width, definition.radius * 2) * worldScale)
                .clamp(90.0, 280.0)
                .toDouble();
        final rect = Rect.fromCenter(
          center: Offset(x, groundY - 2),
          width: width,
          height: 22,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(5)),
          Paint()..color = warningColor.withValues(alpha: alpha),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = warningColor.withValues(alpha: .66),
        );
        drawMainSprite(x, widthScale: 1.18);
        drawWarningMarker(x);
        if (!warning) {
          _paintFactoryHazardBurst(
            canvas,
            id: definition.visualId,
            x: x,
            groundY: groundY,
            radius: radius,
          );
        }
        break;
      case CivilizationHazardShape.line:
        final width = (definition.width * worldScale)
            .clamp(120.0, 320.0)
            .toDouble();
        final rect = Rect.fromCenter(
          center: Offset(x, groundY - 2),
          width: width,
          height: 18,
        );
        canvas.drawRect(
          rect,
          Paint()..color = warningColor.withValues(alpha: alpha),
        );
        if (!warning) {
          _paintFactoryArc(
            canvas,
            start: Offset(rect.left, groundY - 38),
            end: Offset(rect.right, groundY - 38),
            phase: controller.animationClock,
            opacity: .72,
          );
        }
        drawMainSprite(x, widthScale: 1.24);
        drawWarningMarker(x);
        if (!warning) {
          _paintFactoryHazardBurst(
            canvas,
            id: definition.visualId,
            x: x,
            groundY: groundY,
            radius: radius,
          );
        }
        break;
      case CivilizationHazardShape.ring:
        final expanded = radius * (warning ? .35 + warningProgress * .65 : 1);
        drawZone(
          Rect.fromCenter(
            center: Offset(x, groundY - 3),
            width: expanded * 2,
            height: expanded * .32,
          ),
          ring: true,
        );
        drawMainSprite(x, widthScale: 1.05);
        drawWarningMarker(x);
        if (!warning) {
          _paintFactoryHazardBurst(
            canvas,
            id: definition.visualId,
            x: x,
            groundY: groundY,
            radius: radius,
          );
        }
        break;
      case CivilizationHazardShape.multipleCircles:
        for (final offset in const [-1.7, 0.0, 1.7]) {
          final centerX = x + offset * radius;
          drawZone(
            Rect.fromCenter(
              center: Offset(centerX, groundY - 2),
              width: radius * 1.3,
              height: 18,
            ),
          );
          drawMainSprite(centerX, widthScale: .66);
          drawWarningMarker(centerX);
          if (!warning && definition.visualId.contains('overheat')) {
            _paintFactorySteam(
              canvas,
              origin: Offset(centerX, groundY - 10),
              width: radius * .72,
              clock: controller.animationClock + offset,
              clean: true,
              opacity: .3,
            );
          }
        }
        if (!warning && !definition.visualId.contains('overheat')) {
          for (var index = 0; index < 2; index++) {
            _paintFactoryArc(
              canvas,
              start: Offset(x + (index - 1) * radius * 1.7, groundY - 34),
              end: Offset(x + index * radius * 1.7, groundY - 31),
              phase: controller.animationClock + index * .7,
              opacity: .78,
            );
          }
        }
        break;
    }
  }

  void _paintFactoryHazardBurst(
    Canvas canvas, {
    required String id,
    required double x,
    required double groundY,
    required double radius,
  }) {
    final clock = controller.animationClock;
    if (id.contains('steam')) {
      _paintFactorySteam(
        canvas,
        origin: Offset(x, groundY - 12),
        width: radius * .78,
        clock: clock,
        clean: true,
        opacity: .31,
      );
    }
    if (id.contains('pressure')) {
      for (var ring = 0; ring < 3; ring++) {
        final phase = (clock * 1.7 + ring / 3) % 1;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, groundY - 2),
            width: radius * (.6 + phase * 2.2),
            height: radius * (.10 + phase * .24),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 - phase * 1.2
            ..color = const Color(
              0xFFD8B27E,
            ).withValues(alpha: (1 - phase) * .48)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        );
      }
    }
    if (id.contains('electric') ||
        id.contains('conductive') ||
        id.contains('energy')) {
      for (var arc = 0; arc < 3; arc++) {
        final start = Offset(
          x - radius * .72 + arc * radius * .20,
          groundY - 16 - arc * 10,
        );
        final end = Offset(
          x + radius * .60 - arc * radius * .12,
          groundY - 38 + arc * 8,
        );
        _paintFactoryArc(
          canvas,
          start: start,
          end: end,
          phase: clock + arc * .41,
          opacity: .62 - arc * .10,
        );
      }
    }
    if (id.contains('bolt') ||
        id.contains('debris') ||
        id.contains('shake') ||
        id.contains('rail') ||
        id.contains('arm')) {
      for (var index = 0; index < 9; index++) {
        final angle = index * math.pi * 2 / 9 + clock * .16;
        final distance = radius * (.24 + index % 4 * .09);
        final point = Offset(
          x + math.cos(angle) * distance,
          groundY - 10 - math.sin(angle).abs() * distance * .42,
        );
        canvas.drawCircle(
          point,
          1.2 + index % 3 * .55,
          Paint()
            ..color = const Color(
              0xFFE5AF64,
            ).withValues(alpha: .48 - index % 3 * .07)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .8),
        );
      }
    }
    if (id.contains('slippery')) {
      for (var ripple = 0; ripple < 3; ripple++) {
        final phase = (clock * .72 + ripple / 3) % 1;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, groundY),
            width: radius * (.35 + phase),
            height: 5 + phase * 8,
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(
              0xFFB9E1DC,
            ).withValues(alpha: (1 - phase) * .40),
        );
      }
    }
  }

  void _paintFactoryForeground(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    final clock = controller.animationClock;
    if (controller.stage.id == 'factory_steam_pipeline' ||
        controller.stage.id == 'factory_industrial_core') {
      for (var index = 0; index < 6; index++) {
        final x = size.width * ((index * .21 + .07) % 1);
        _paintFactorySteam(
          canvas,
          origin: Offset(x, projection.groundY + 8),
          width: 28 + index % 3 * 9,
          clock: clock + index * .7,
          clean: controller.restorationProgress > .58,
          opacity: .045,
        );
      }
    }
    if (controller.stage.id == 'factory_assembly_core') {
      for (var index = 0; index < 10; index++) {
        final phase = (clock * .16 + index / 10) % 1;
        final point = Offset(
          size.width * (.18 + (index * 37 % 67) / 100),
          size.height * (.28 + phase * .42),
        );
        canvas.drawCircle(
          point,
          .8 + index % 3 * .4,
          Paint()
            ..color = const Color(
              0xFFE4B267,
            ).withValues(alpha: .22 * math.sin(phase * math.pi)),
        );
      }
    }
    _paintFactoryRecoveryEvents(canvas, size, projection);
  }

  void _paintFactoryRecoveryEvents(
    Canvas canvas,
    Size size,
    _SceneProjection projection,
  ) {
    for (final state in controller.recoveryEventStates) {
      final id = state.definition.sceneEffectId;
      if (id.startsWith('factory_skylight_') || state.finished) continue;
      final sprite = sceneEffectSprites[id];
      final supportsFallback =
          id == 'factory_worker_echo' || id == 'factory_shift_handover';
      if (sprite == null && !supportsFallback) continue;

      final targetX = projection.worldToScreenX(state.worldX);

      // 不再手動依畫面左右邊界停止繪製。工廠事件數量很少，持續繪製的
      // 成本可忽略；讓 Canvas 自然裁切畫面外區域，才能保證掃地機器人
      // 不會因鏡頭移動或估算寬度不足而在畫面內突然消失、重新出現。

      var sourceGroundOffsetY = 0.0;
      final sourceSpawnId = state.sourceSpawnId;
      if (sourceSpawnId != null) {
        for (final object in controller.objects) {
          if (object.spawn.spawnId == sourceSpawnId) {
            sourceGroundOffsetY = object.spawn.groundOffsetY;
            break;
          }
        }
      }
      final ground = projection.groundY + sourceGroundOffsetY + 2;

      // 一般事件固定完整顯示。工人事件會在各自的 Painter 內只套用
      // 一次 entrance；避免外層與內層重複相乘，導致實際透明度低到
      // 看起來像完全沒有生成。
      const opacity = 1.0;

      switch (id) {
        case 'factory_maintenance_robot':
          _paintFactoryMaintenanceRobot(
            canvas,
            sprite: sprite!,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            direction: state.direction,
            phase: state.phaseOffset,
            moving: state.movementPauseRemaining <= 0,
          );
          break;
        case 'factory_floor_sweeper':
          _paintFactoryFloorSweeper(
            canvas,
            sprite: sprite!,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            direction: state.direction,
            phase: state.phaseOffset,
            moving: state.movementPauseRemaining <= 0,
          );
          break;
        case 'factory_gentle_steam_release':
          _paintFactorySteamReleaseEvent(
            canvas,
            sprite: sprite!,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            phase: state.phaseOffset,
          );
          break;
        case 'factory_follow_work_light':
          _paintFactoryFollowWorkLight(
            canvas,
            sprite: sprite!,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            phase: state.phaseOffset,
            screenTop: 0,
            size: size,
          );
          break;
        case 'factory_worker_echo':
          _paintFactoryWorkerEcho(
            canvas,
            sprite: sprite,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            direction: state.direction,
            phase: state.phaseOffset,
          );
          break;
        case 'factory_cat_passing':
          _paintFactoryCatPassing(
            canvas,
            sprite: sprite!,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            direction: state.direction,
            phase: state.phaseOffset,
            moving: state.movementPauseRemaining <= 0,
          );
          break;
        case 'factory_shift_handover':
          _paintFactoryShiftHandover(
            canvas,
            sprite: sprite,
            targetX: targetX,
            ground: ground,
            elapsed: state.elapsed,
            opacity: opacity,
            direction: state.direction,
            phase: state.phaseOffset,
          );
          break;
      }
    }
  }

  void _paintFactoryMaintenanceRobot(
    Canvas canvas, {
    required ui.Image sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double direction,
    required double phase,
    required bool moving,
  }) {
    final x = targetX;
    final columns = _factoryAtlasColumns(sprite, preferredColumns: 3);
    final movingFrameCount = math.min(2, columns).toInt();
    final idleFrame =
        1 + ((controller.animationClock * 1.7 + phase) % 2).floor();
    final frame = columns == 1
        ? 0
        : moving
        ? ((controller.animationClock * 4.2 + phase) % movingFrameCount).floor()
        : idleFrame.clamp(0, columns - 1).toInt();
    _paintFactoryGroundShadow(canvas, Offset(x, ground + 1), 54, opacity);
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: frame,
      x: x,
      bottom: ground,
      width: 78,
      opacity: opacity,
      mirror: direction < 0,
      columns: columns,
    );
    if (!moving) {
      final scanPhase = (controller.animationClock * .42 + phase) % 1;
      final scanX = ui.lerpDouble(x - 26, x + 26, scanPhase)!;
      canvas.drawLine(
        Offset(scanX, ground - 72),
        Offset(scanX, ground - 7),
        Paint()
          ..strokeWidth = 1.4
          ..color = const Color(0xFF9CE7DF).withValues(alpha: .46 * opacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
      canvas.drawCircle(
        Offset(x + (direction < 0 ? -9 : 9), ground - 53),
        8,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(x + (direction < 0 ? -9 : 9), ground - 53),
            8,
            [
              const Color(0xFF9CE7DF).withValues(alpha: .55 * opacity),
              Colors.transparent,
            ],
          ),
      );
    }
  }

  void _paintFactoryFloorSweeper(
    Canvas canvas, {
    required ui.Image sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double direction,
    required double phase,
    required bool moving,
  }) {
    final x = targetX;
    final columns = _factoryAtlasColumns(sprite, preferredColumns: 3);

    // 有些清掃機素材是單張圖，而不是三欄圖集。舊寫法固定切三欄，
    // 會輪播到透明區域，看起來就像突然消失後又出現。
    final frame = columns == 1
        ? 0
        : moving
        ? ((controller.animationClock * 4.8 + phase) % columns).floor()
        : 0;
    final headingLeft = direction < 0;
    final bob = moving
        ? math.sin(controller.animationClock * 8 + phase) * 1.2
        : 0.0;
    _paintFactoryGroundShadow(canvas, Offset(x, ground + 1), 65, opacity);
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: frame,
      x: x,
      bottom: ground + bob,
      width: 86,
      opacity: opacity,
      mirror: headingLeft,
      columns: columns,
    );
    if (!moving) return;
    for (var index = 0; index < 6; index++) {
      final dustPhase =
          (controller.animationClock * .34 + phase + index / 6) % 1;
      final side = headingLeft ? 1.0 : -1.0;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            x + side * (22 + dustPhase * 45),
            ground - 4 - dustPhase * 15,
          ),
          width: 12 + dustPhase * 16,
          height: 5 + dustPhase * 7,
        ),
        Paint()
          ..color = const Color(
            0xFFB6AA91,
          ).withValues(alpha: opacity * (1 - dustPhase) * .20)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
  }

  void _paintFactorySteamReleaseEvent(
    Canvas canvas, {
    required ui.Image sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double phase,
  }) {
    final x = targetX + 54;
    _paintFactoryGroundShadow(canvas, Offset(x, ground + 1), 48, opacity);
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: elapsed < .8
          ? 0
          : elapsed < 1.6
          ? 1
          : 2,
      x: x,
      bottom: ground,
      width: 74,
      opacity: opacity,
    );
    _paintFactorySteam(
      canvas,
      origin: Offset(x + 4, ground - 54),
      width: 42,
      clock: controller.animationClock + phase * 7,
      clean: true,
      opacity: .22 * opacity,
    );
    for (var index = 0; index < 4; index++) {
      final steamPhase =
          (controller.animationClock * (.17 + index * .012) +
              phase +
              index * .19) %
          1;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            x + 10 + steamPhase * 92,
            ground - 57 - math.sin(steamPhase * math.pi) * 26,
          ),
          width: 24 + steamPhase * 34,
          height: 11 + steamPhase * 18,
        ),
        Paint()
          ..color = const Color(
            0xFFE7EEE7,
          ).withValues(alpha: opacity * (1 - steamPhase) * .11)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
  }

  void _paintFactoryFollowWorkLight(
    Canvas canvas, {
    required Size size,
    required ui.Image sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double phase,
    required double screenTop,
  }) {
    final drop = CivilizationEchoPainter._easeOutCubic(
      (elapsed / 3.2).clamp(0.0, 1.0).toDouble(),
    );
    final availableHeight = ground - screenTop;
    final targetLampBottom = ground - availableHeight * (2 / 3);

    final lampBottom = ui.lerpDouble(screenTop - 70, targetLampBottom, drop)!;
    final cableEndY = lampBottom - 62;
    final sway = math.sin(controller.animationClock * .72 + phase * 8) * 3.5;

    // 鋼索與吊燈保留，但取消投射到地面的大片光束與地面光暈。
    // 過去這兩層會隨鏡頭靠近燈源而讓整個畫面變亮，離開時又變暗。
    canvas.drawLine(
      Offset(targetX, screenTop - 2),
      Offset(targetX + sway, cableEndY),
      Paint()
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF555C5D).withValues(alpha: .86 * opacity),
    );
    canvas.drawLine(
      Offset(targetX + 2, screenTop - 2),
      Offset(targetX + sway + 2, cableEndY),
      Paint()
        ..strokeWidth = .8
        ..color = const Color(0xFFB0A88F).withValues(alpha: .34 * opacity),
    );

    final columns = _factoryAtlasColumns(sprite, preferredColumns: 3);
    final frame = columns == 1
        ? 0
        : elapsed < .7
        ? 0
        : elapsed < 1.4
        ? math.min(1, columns - 1).toInt()
        : columns - 1;
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: frame,
      x: targetX + sway,
      bottom: lampBottom,
      width: 92,
      opacity: opacity,
      columns: columns,
    );

    // 不再額外繪製任何世界座標光暈；亮燈狀態只由素材本身呈現。
  }

  void _paintFactoryWorkerEcho(
    Canvas canvas, {
    required ui.Image? sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double direction,
    required double phase,
  }) {
    final reveal = CivilizationEchoPainter._smoothStep(0, 1.8, elapsed);
    final x = targetX + direction * 72;
    final bottom = ground + (1 - reveal) * 14;
    final ghostOpacity = opacity * reveal * .62;

    _paintFactoryGhostAura(
      canvas,
      center: Offset(x, bottom - 54),
      width: 112,
      opacity: ghostOpacity,
    );
    _paintFactoryGroundShadow(
      canvas,
      Offset(x, ground + 1),
      52,
      ghostOpacity * .30,
    );

    if (sprite == null) {
      _paintFactoryWorkerFallback(
        canvas,
        centerX: x,
        bottom: bottom,
        opacity: ghostOpacity,
        direction: direction,
      );
      return;
    }

    final columns = _factoryAtlasColumns(sprite, preferredColumns: 3);
    final frame = columns == 1
        ? 0
        : ((controller.animationClock * 1.2 + phase) % columns).floor();
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: frame,
      x: x,
      bottom: bottom,
      width: 104,
      opacity: ghostOpacity,
      mirror: direction > 0,
      memoryTint: true,
      columns: columns,
    );
  }

  void _paintFactoryCatPassing(
    Canvas canvas, {
    required ui.Image sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double direction,
    required double phase,
    required bool moving,
  }) {
    final x = targetX;
    final headingLeft = direction < 0;
    final columns = _factoryAtlasColumns(sprite, preferredColumns: 2);
    final frame = columns == 1
        ? 0
        : moving
        ? ((controller.animationClock * 4.2 + phase) % columns).floor()
        : 0;
    _paintFactoryGroundShadow(canvas, Offset(x, ground + 1), 40, opacity);
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: frame,
      x: x,
      bottom: ground,
      width: 66,
      opacity: opacity,
      // 貓素材原圖朝左，因此往右走時才需要鏡像。
      mirror: !headingLeft,
      columns: columns,
    );
    if (!moving) return;
    for (var index = 0; index < 4; index++) {
      final footPhase =
          (controller.animationClock * .13 + phase + index * .21) % 1;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            x + (headingLeft ? 1 : -1) * (16 + footPhase * 42),
            ground - 1 + (index.isEven ? -2 : 2),
          ),
          width: 5,
          height: 2.7,
        ),
        Paint()
          ..color = const Color(
            0xFFD7C7A3,
          ).withValues(alpha: opacity * (1 - footPhase) * .26),
      );
    }
  }

  void _paintFactoryShiftHandover(
    Canvas canvas, {
    required ui.Image? sprite,
    required double targetX,
    required double ground,
    required double elapsed,
    required double opacity,
    required double direction,
    required double phase,
  }) {
    final reveal = CivilizationEchoPainter._smoothStep(0, 2.0, elapsed);
    final x = targetX + direction * 62;
    final bottom = ground + (1 - reveal) * 12;
    final ghostOpacity = opacity * reveal * .58;

    _paintFactoryGhostAura(
      canvas,
      center: Offset(x, bottom - 50),
      width: 146,
      opacity: ghostOpacity,
    );
    _paintFactoryGroundShadow(
      canvas,
      Offset(x, ground + 1),
      92,
      ghostOpacity * .26,
    );

    if (sprite == null) {
      _paintFactoryHandoverFallback(
        canvas,
        centerX: x,
        bottom: bottom,
        opacity: ghostOpacity,
        direction: direction,
      );
      return;
    }

    final columns = _factoryAtlasColumns(sprite, preferredColumns: 3);
    final frame = columns == 1
        ? 0
        : ((controller.animationClock * .8 + phase) % columns).floor();
    _paintFactoryAtlasSprite(
      canvas,
      sprite: sprite,
      frame: frame,
      x: x,
      bottom: bottom,
      width: 136,
      opacity: ghostOpacity,
      mirror: direction > 0,
      memoryTint: true,
      columns: columns,
    );
  }

  void _paintFactoryGhostAura(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double opacity,
  }) {
    if (opacity <= .001) return;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: width, height: width * .92),
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          width * .52,
          [
            const Color(0xFFC8E8E3).withValues(alpha: opacity * .18),
            const Color(0xFF9FCAC7).withValues(alpha: opacity * .07),
            Colors.transparent,
          ],
          const [0, .56, 1],
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
  }

  void _paintFactoryWorkerFallback(
    Canvas canvas, {
    required double centerX,
    required double bottom,
    required double opacity,
    required double direction,
  }) {
    final tint = const Color(0xFFC8E2DE).withValues(alpha: opacity);
    final head = Offset(centerX, bottom - 76);
    canvas.drawCircle(head, 9, Paint()..color = tint);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - 14, bottom - 66, 28, 44),
      const Radius.circular(10),
    );
    canvas.drawRRect(body, Paint()..color = tint);
    final armEnd = Offset(centerX + direction * 24, bottom - 47);
    canvas.drawLine(
      Offset(centerX + direction * 7, bottom - 53),
      armEnd,
      Paint()
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = tint,
    );
    canvas.drawLine(
      Offset(centerX - 7, bottom - 23),
      Offset(centerX - 10, bottom),
      Paint()
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = tint,
    );
    canvas.drawLine(
      Offset(centerX + 7, bottom - 23),
      Offset(centerX + 10, bottom),
      Paint()
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = tint,
    );
  }

  void _paintFactoryHandoverFallback(
    Canvas canvas, {
    required double centerX,
    required double bottom,
    required double opacity,
    required double direction,
  }) {
    final tint = const Color(0xFFC8E2DE).withValues(alpha: opacity);
    final leftX = centerX - 24;
    final rightX = centerX + 24;
    for (final x in [leftX, rightX]) {
      canvas.drawCircle(Offset(x, bottom - 70), 8, Paint()..color = tint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 12, bottom - 61, 24, 40),
          const Radius.circular(9),
        ),
        Paint()..color = tint,
      );
      canvas.drawLine(
        Offset(x - 6, bottom - 22),
        Offset(x - 8, bottom),
        Paint()
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = tint,
      );
      canvas.drawLine(
        Offset(x + 6, bottom - 22),
        Offset(x + 8, bottom),
        Paint()
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = tint,
      );
    }
    canvas.drawLine(
      Offset(leftX + 9, bottom - 48),
      Offset(centerX - 2, bottom - 43),
      Paint()
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = tint,
    );
    canvas.drawLine(
      Offset(rightX - 9, bottom - 48),
      Offset(centerX + 2, bottom - 43),
      Paint()
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = tint,
    );
    canvas.drawCircle(
      Offset(centerX, bottom - 43),
      4,
      Paint()..color = const Color(0xFFFFE0A0).withValues(alpha: opacity * .8),
    );
  }

  void _paintFactoryMemoryDust(
    Canvas canvas, {
    required Offset center,
    required double progress,
    required double opacity,
    required double phase,
  }) {
    final dissolve = CivilizationEchoPainter._smoothStep(.65, 1, progress);
    for (var index = 0; index < 12; index++) {
      final angle = phase * math.pi * 2 + index * .91;
      final radius = 12 + dissolve * (20 + index % 4 * 9);
      final point = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius * .62 - dissolve * 18,
      );
      canvas.drawCircle(
        point,
        .65 + index % 3 * .35,
        Paint()
          ..color = const Color(
            0xFFE9D9B8,
          ).withValues(alpha: opacity * (.08 + dissolve * .24)),
      );
    }
  }

  void _paintFactoryGroundShadow(
    Canvas canvas,
    Offset center,
    double width,
    double opacity,
  ) {
    canvas.drawOval(
      Rect.fromCenter(center: center, width: width, height: width * .12),
      Paint()
        ..color = Colors.black.withValues(alpha: opacity * .18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
  }

  int _factoryAtlasColumns(ui.Image sprite, {required int preferredColumns}) {
    if (preferredColumns <= 1) return 1;
    final aspectRatio = sprite.width / math.max(1, sprite.height);

    // 圖集通常會明顯比單張事件圖寬。若比例不足，就視為單張圖，
    // 避免固定切欄後輪播到透明區域。
    final minimumAtlasRatio = preferredColumns == 2 ? 1.45 : 1.85;
    return aspectRatio >= minimumAtlasRatio ? preferredColumns : 1;
  }

  void _paintFactoryAtlasSprite(
    Canvas canvas, {
    required ui.Image sprite,
    required int frame,
    required double x,
    required double bottom,
    required double width,
    required double opacity,
    bool mirror = false,
    bool memoryTint = false,
    int columns = 3,
  }) {
    if (opacity <= .001) return;
    final source = CivilizationEchoPainter._atlasCell(
      sprite,
      columns: columns,
      rows: 1,
      column: frame.clamp(0, columns - 1).toInt(),
      row: 0,
      inset: .75,
    );
    final height = width * source.height / source.width;
    final destination = Rect.fromLTWH(
      x - width * .5,
      bottom - height,
      width,
      height,
    );
    canvas.save();
    if (mirror) {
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
        ..colorFilter = memoryTint
            ? const ColorFilter.mode(Color(0xFFD7D6C2), BlendMode.modulate)
            : null
        ..color = Colors.white.withValues(alpha: opacity),
    );
    canvas.restore();
  }

  void _paintFactoryGear(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double angle,
    required double opacity,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, radius * .13)
      ..color = const Color(0xFFC3A979).withValues(alpha: opacity);
    canvas.drawCircle(Offset.zero, radius * .66, paint);
    for (var tooth = 0; tooth < 10; tooth++) {
      final a = tooth * math.pi * 2 / 10;
      canvas.drawLine(
        Offset(math.cos(a) * radius * .72, math.sin(a) * radius * .72),
        Offset(math.cos(a) * radius, math.sin(a) * radius),
        paint,
      );
    }
    canvas.drawCircle(Offset.zero, radius * .18, paint);
    canvas.restore();
  }

  void _paintFactorySteam(
    Canvas canvas, {
    required Offset origin,
    required double width,
    required double clock,
    required bool clean,
    required double opacity,
  }) {
    final color = clean ? const Color(0xFFE9F0EA) : const Color(0xFF7B817D);
    for (var index = 0; index < 5; index++) {
      final phase = (clock * (.14 + index * .008) + index * .17) % 1;
      final center = Offset(
        origin.dx + math.sin(phase * math.pi * 2 + index) * width * .28,
        origin.dy - phase * width * 2.1,
      );
      final radius = width * (.22 + phase * .24);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: radius * 1.6, height: radius),
        Paint()
          ..color = color.withValues(alpha: opacity * (1 - phase))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
  }

  void _paintFactoryArc(
    Canvas canvas, {
    required Offset start,
    required Offset end,
    required double phase,
    required double opacity,
  }) {
    final path = Path()..moveTo(start.dx, start.dy);
    const segments = 7;
    for (var index = 1; index < segments; index++) {
      final t = index / segments;
      final base = Offset.lerp(start, end, t)!;
      final jitter = math.sin(phase * 17 + index * 2.7) * 6;
      path.lineTo(base.dx, base.dy + jitter);
    }
    path.lineTo(end.dx, end.dy);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFBCECF1).withValues(alpha: opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );
  }
}
