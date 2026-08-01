import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../materials/regional_event_limits.dart';
import 'civilization_echo_models.dart';

enum CivilizationEchoCue {
  ordinary,
  ordinaryStop,
  special,
  ritual,
  objectRestored,
  hazardWarning,
  stageComplete,
  interrupted,
}

enum CivilizationEchoEffect { none, ordinary, special, ritual, hit }

enum EchoHazardPhase { warning, active, finished }

class EchoHazardState {
  final EchoHazardType type;
  final double x;
  final double radius;
  double elapsed;
  bool applied;

  EchoHazardState({
    required this.type,
    required this.x,
    required this.radius,
    this.elapsed = 0,
    this.applied = false,
  });

  EchoHazardPhase get phase {
    if (elapsed < 2.2) return EchoHazardPhase.warning;
    if (elapsed < 2.9) return EchoHazardPhase.active;
    return EchoHazardPhase.finished;
  }
}

enum EchoNatureEventType { butterfly, blueBird, pineconeSquirrel, fox, stag }

class EchoNatureEventState {
  final EchoNatureEventType type;
  final double phaseOffset;
  double x;
  double heightAboveGround;
  double direction;
  double speed;
  double elapsed;
  double directionChangeIn;

  EchoNatureEventState({
    required this.type,
    required this.x,
    required this.heightAboveGround,
    required this.direction,
    required this.speed,
    required this.phaseOffset,
    this.elapsed = 0,
    this.directionChangeIn = 0,
  });

  bool get isRare =>
      type == EchoNatureEventType.fox || type == EchoNatureEventType.stag;

  bool get isFlying =>
      type == EchoNatureEventType.butterfly ||
      type == EchoNatureEventType.blueBird;
}

class EchoSunbeamState {
  final int milestone;
  final double sourceX;
  final double x;
  final double fallAngle;
  final double phaseOffset;
  double elapsed;

  EchoSunbeamState({
    required this.milestone,
    required this.sourceX,
    required this.x,
    required this.fallAngle,
    required this.phaseOffset,
    this.elapsed = 0,
  });
}

/// 文明回響的本機遊戲狀態。
///
/// 場景每幀重繪與 HUD 更新刻意拆成兩條 Listenable：
/// - [sceneRepaint] 依照螢幕更新率重繪 Canvas。
/// - [hudRepaint] 約 15 FPS 更新冷卻、穩定度與儀式能量。
///
/// 這樣不會因為 60 FPS 遊戲迴圈而反覆 rebuild 整個 HUD、按鍵與 Overlay。
class CivilizationEchoController extends ChangeNotifier {
  final CivilizationEchoRun run;
  final ValueChanged<CivilizationEchoCue>? onCue;

  final ChangeNotifier sceneRepaint = ChangeNotifier();
  final ChangeNotifier hudRepaint = ChangeNotifier();

  late math.Random _random;
  final List<EchoHazardState> hazards = [];
  final List<EchoNatureEventState> natureEvents = [];
  final List<EchoSunbeamState> sunbeams = [];
  final Set<int> _triggeredSunbeamMilestones = {};
  List<CivilizationObjectState> objects = [];

  double playerX = 120;
  double playerVelocity = 0;
  double movement = 0;
  double movementBlend = 0;
  double walkDistance = 0;
  double stability;
  double ritualCharge = 0;
  double specialCooldown = 0;
  double animationClock = 0;
  double effectAge = 0;
  double invulnerability = 0;
  double restorationProgress = 0;

  double _hazardCountdown = 4.8;
  double _hudAccumulator = 0;
  double _stageCompletionDelay = 0;
  bool _disposed = false;
  int ritualWavesApplied = 0;

  bool facingRight = true;
  bool actionFacingRight = true;
  bool ordinaryHeld = false;
  bool paused = true;
  bool interrupted = false;
  bool stageCompleted = false;
  bool stageCompletionVisible = false;
  bool runCompleted = false;
  CivilizationEchoEffect effect = CivilizationEchoEffect.none;
  CivilizationObjectState? activeTarget;

  CivilizationEchoController({required this.run, this.onCue})
    : stability = run.character.maxStability {
    _random = math.Random(run.seed ^ run.stageIndex * 8191);
    _loadStage();
  }

  CivilizationStageDefinition get stage => run.stage;
  double get worldWidth => stage.worldWidth;

  CivilizationSkillDefinition get grandRitualSkill =>
      run.character.skill(CivilizationSkillType.grandRitual);

  bool get ritualReady => ritualCharge >= grandRitualSkill.chargeCost;

  bool get canAdvance =>
      stageCompleted && stageCompletionVisible && !runCompleted;

  bool get isVisuallyMoving =>
      playerVelocity.abs() > run.character.moveSpeed * .035;

  double get normalizedMoveSpeed =>
      (playerVelocity.abs() / run.character.moveSpeed)
          .clamp(0.0, 1.0)
          .toDouble();

  /// 依實際移動距離推進步態，避免角色停止時腳仍然動、或速度改變時滑行。
  double get walkPhase => (walkDistance / 170.0) % 1.0;

  double get currentEffectDuration => switch (effect) {
    CivilizationEchoEffect.ordinary => double.infinity,
    CivilizationEchoEffect.special =>
      run.character
              .skill(CivilizationSkillType.special)
              .castDuration
              .inMicroseconds /
          Duration.microsecondsPerSecond,
    CivilizationEchoEffect.ritual =>
      grandRitualSkill.castDuration.inMicroseconds /
          Duration.microsecondsPerSecond,
    CivilizationEchoEffect.hit => .68,
    CivilizationEchoEffect.none => 0,
  };

  double get effectProgress {
    final duration = currentEffectDuration;
    if (!duration.isFinite || duration <= 0) return 0;
    return (effectAge / duration).clamp(0.0, 1.0).toDouble();
  }

  bool isObjectUnlocked(CivilizationObjectState target) {
    if (!stage.finalStage) return true;
    for (final object in objects) {
      if (identical(object, target)) return true;
      if (object.spawn.required && !object.purified) return false;
    }
    return true;
  }

  void start() {
    if (_disposed) return;
    paused = false;
    _emitState();
  }

  void setMovement(double value) {
    if (_disposed) return;
    movement = value.clamp(-1.0, 1.0).toDouble();
    if (movement.abs() > .01 &&
        effect != CivilizationEchoEffect.ritual &&
        effect != CivilizationEchoEffect.hit) {
      facingRight = movement > 0;
      actionFacingRight = facingRight;
    }
    _emitHud(force: true);
  }

  void beginOrdinaryPurification() {
    if (paused || interrupted || stageCompleted || _disposed) return;
    ordinaryHeld = true;
    actionFacingRight = facingRight;
    playerVelocity = 0;
    effect = CivilizationEchoEffect.ordinary;
    effectAge = 0;
    onCue?.call(CivilizationEchoCue.ordinary);
    _emitScene();
    _emitHud(force: true);
  }

  void endOrdinaryPurification() {
    if (_disposed) return;
    final wasOrdinaryActive =
        ordinaryHeld || effect == CivilizationEchoEffect.ordinary;
    ordinaryHeld = false;
    activeTarget = null;
    if (effect == CivilizationEchoEffect.ordinary) {
      effect = CivilizationEchoEffect.none;
      effectAge = 0;
    }
    if (wasOrdinaryActive) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    _emitScene();
  }

  void useSpecial() {
    if (paused ||
        interrupted ||
        stageCompleted ||
        specialCooldown > 0 ||
        _disposed) {
      return;
    }
    final skill = run.character.skill(CivilizationSkillType.special);
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    ordinaryHeld = false;
    activeTarget = null;
    actionFacingRight = facingRight;
    playerVelocity = 0;
    specialCooldown = skill.cooldown.inMilliseconds / 1000;
    effect = CivilizationEchoEffect.special;
    effectAge = 0;
    onCue?.call(CivilizationEchoCue.special);

    _applySkillPulse(skill);
    _emitScene();
    _emitHud(force: true);
  }

  void useGrandRitual() {
    if (paused || interrupted || stageCompleted || !ritualReady || _disposed) {
      return;
    }
    final skill = grandRitualSkill;
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    ordinaryHeld = false;
    activeTarget = null;
    actionFacingRight = facingRight;
    movement = 0;
    playerVelocity = 0;
    ritualCharge = 0;
    ritualWavesApplied = 0;
    effect = CivilizationEchoEffect.ritual;
    effectAge = 0;
    onCue?.call(CivilizationEchoCue.ritual);

    // 萬櫻歸息不在按下瞬間結算。四波淨化會依技能資料於 update 中
    // 逐波套用，總淨化值平均分配，避免一次造成巨額淨化。
    if (skill.firstPulseDelay == Duration.zero) {
      _applyNextRitualWave(skill);
    }
    _emitScene();
    _emitHud(force: true);
  }

  void _applySkillPulse(
    CivilizationSkillDefinition skill, {
    double? amountOverride,
    bool generateRitualCharge = true,
  }) {
    if (skill.targeting == CivilizationSkillTargeting.singleTarget) {
      CivilizationObjectState? nearest;
      var nearestDistance = double.infinity;
      for (final object in objects) {
        if (object.purified || !isObjectUnlocked(object)) continue;
        final distance = (object.spawn.x - playerX).abs();
        if (distance > skill.range || distance >= nearestDistance) continue;
        nearest = object;
        nearestDistance = distance;
      }
      if (nearest != null) {
        _applyCleanse(
          nearest,
          amountOverride ?? skill.cleansePower,
          generateRitualCharge: generateRitualCharge,
        );
      }
      return;
    }

    var appliedTargets = 0;
    for (final object in objects) {
      if (object.purified ||
          !isObjectUnlocked(object) ||
          (object.spawn.x - playerX).abs() > skill.range) {
        continue;
      }
      _applyCleanse(
        object,
        amountOverride ?? skill.cleansePower,
        generateRitualCharge: generateRitualCharge,
      );
      appliedTargets += 1;
      if (skill.maxTargets > 0 && appliedTargets >= skill.maxTargets) break;
    }
  }

  void _tickGrandRitual() {
    final skill = grandRitualSkill;
    if (skill.delivery != CivilizationSkillDelivery.multiWave) return;

    while (ritualWavesApplied < skill.pulseCount) {
      final triggerSeconds =
          skill.firstPulseDelay.inMicroseconds /
              Duration.microsecondsPerSecond +
          ritualWavesApplied *
              skill.pulseInterval.inMicroseconds /
              Duration.microsecondsPerSecond;
      if (effectAge + .000001 < triggerSeconds) break;
      _applyNextRitualWave(skill);
      if (stageCompleted) break;
    }
  }

  void _applyNextRitualWave(CivilizationSkillDefinition skill) {
    if (ritualWavesApplied >= skill.pulseCount) return;
    _applySkillPulse(
      skill,
      amountOverride: skill.cleansePowerPerPulse,
      generateRitualCharge: false,
    );
    ritualWavesApplied += 1;
    _emitHud(force: true);
  }

  void update(double dt) {
    if (paused || _disposed) return;

    final safeDt = dt.clamp(0.0, 1 / 30).toDouble();
    animationClock += safeDt;
    effectAge += safeDt;
    specialCooldown = math.max(0.0, specialCooldown - safeDt);
    invulnerability = math.max(0.0, invulnerability - safeDt);
    _ageRestoredObjects(safeDt);
    _tickNatureEvents(safeDt);
    for (final sunbeam in sunbeams) {
      if (sunbeam.elapsed < 3.15) {
        sunbeam.elapsed = math.min(3.15, sunbeam.elapsed + safeDt);
      }
    }

    if (effect == CivilizationEchoEffect.ritual && !stageCompleted) {
      _tickGrandRitual();
    }

    if (interrupted) {
      _emitScene();
      _emitHud(dt: safeDt);
      return;
    }

    if (stageCompleted) {
      movement = 0;
      playerVelocity = _expApproach(playerVelocity, 0, 18, safeDt);
      movementBlend = _expApproach(movementBlend, 0, 12, safeDt);
      _updateEffectLifetime();
      _tickStageCompletionDelay(safeDt);
      final hasVisualTail =
          effect != CivilizationEchoEffect.none ||
          objects.any(
            (object) =>
                object.restorationAge.isFinite && object.restorationAge < 1.35,
          ) ||
          natureEvents.any((event) => !event.isRare);
      if (!stageCompletionVisible || hasVisualTail) _emitScene();
      _emitHud(dt: safeDt);
      return;
    }

    _tickMovement(safeDt);
    if (ordinaryHeld) _tickOrdinary(safeDt);
    _tickHazards(safeDt);
    _updateRestorationProgress();
    _updateEffectLifetime();

    _emitScene();
    _emitHud(dt: safeDt);
  }

  void _tickMovement(double dt) {
    final actionLocksMovement =
        ordinaryHeld ||
        effect == CivilizationEchoEffect.ritual ||
        effect == CivilizationEchoEffect.hit ||
        (effect == CivilizationEchoEffect.special && effectAge < .34);

    // 技能鎖定結束後，只要玩家仍按著方向鍵，
    // 就立刻依目前移動方向更新面向。
    //
    // 避免角色原本朝左施放大儀式，在儀式期間按住右鍵後，
    // 儀式結束雖然開始往右移動，貼圖卻仍短暫朝左。
    if (!actionLocksMovement && movement.abs() > .01) {
      facingRight = movement > 0;
      actionFacingRight = facingRight;
    }

    final targetVelocity = actionLocksMovement
        ? 0.0
        : movement * run.character.moveSpeed;
    final changingDirection =
        targetVelocity.abs() > .01 &&
        playerVelocity.abs() > .01 &&
        targetVelocity.sign != playerVelocity.sign;
    final response = changingDirection
        ? 17.0
        : targetVelocity.abs() < .01
        ? 14.0
        : 9.5;

    playerVelocity = _expApproach(playerVelocity, targetVelocity, response, dt);
    if (playerVelocity.abs() < .08) playerVelocity = 0;

    final previousX = playerX;
    final unclamped = playerX + playerVelocity * dt;
    playerX = unclamped.clamp(stage.minPlayerX, stage.maxPlayerX).toDouble();
    if ((playerX - unclamped).abs() > .001) playerVelocity = 0;

    final travelled = (playerX - previousX).abs();
    walkDistance += travelled;
    movementBlend = _expApproach(
      movementBlend,
      normalizedMoveSpeed,
      targetVelocity.abs() < .01 ? 12 : 8,
      dt,
    );
  }

  void _tickOrdinary(double dt) {
    final skill = run.character.skill(CivilizationSkillType.ordinary);
    CivilizationObjectState? nearest;
    var nearestDistance = double.infinity;

    for (final object in objects) {
      if (object.purified || !isObjectUnlocked(object)) continue;
      final distance = (object.spawn.x - playerX).abs();
      if (distance > skill.range || distance >= nearestDistance) continue;
      nearest = object;
      nearestDistance = distance;
    }

    activeTarget = nearest;
    final target = activeTarget;
    if (target == null) return;
    facingRight = target.spawn.x >= playerX;
    actionFacingRight = facingRight;
    _applyCleanse(target, skill.cleansePower * dt);
  }

  void _applyCleanse(
    CivilizationObjectState object,
    double amount, {
    bool generateRitualCharge = true,
  }) {
    if (object.purified || amount <= 0) return;

    final previous = object.pollutionRemaining;
    object.pollutionRemaining = math.max(
      0.0,
      object.pollutionRemaining - amount,
    );

    final cleaned = previous - object.pollutionRemaining;
    if (cleaned > 0 && generateRitualCharge) {
      ritualCharge = math.min(
        grandRitualSkill.chargeCost,
        ritualCharge + cleaned * .58,
      );
    }

    if (object.purified && !object.rewardRolled) {
      _finishObject(object);
    }
  }

  void _finishObject(CivilizationObjectState object) {
    object.rewardRolled = true;
    object.restorationAge = 0;
    run.experience += object.definition.experience;
    final table = run.dungeon.dropTableFor(object.definition.dropTableId);
    final seed =
        run.seed ^
        _stableHash('${stage.id}|${object.spawn.spawnId}|${table.id}');
    run.temporaryInventory.addAll(table.roll(seed));
    onCue?.call(CivilizationEchoCue.objectRestored);
    activeTarget = null;
    _spawnNatureEvents(object);
    _triggerSunbeamsIfNeeded();

    final allRequiredPurified = objects
        .where((value) => value.spawn.required)
        .every((value) => value.purified);
    if (!allRequiredPurified) {
      _emitHud(force: true);
      return;
    }

    // 所有必要物件剛完成淨化時立即播放關卡完成音效。
    // objectRestored 與 stageComplete 可能在同一幀觸發；
    // Audio 使用獨立播放器，因此兩者都會完整播放。
    onCue?.call(CivilizationEchoCue.stageComplete);

    stageCompleted = true;
    stageCompletionVisible = false;
    movement = 0;
    playerVelocity = 0;
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    ordinaryHeld = false;
    if (effect == CivilizationEchoEffect.ordinary) {
      effect = CivilizationEchoEffect.none;
      effectAge = 0;
    }
    if (stage.finalStage) {
      run.completed = true;
      runCompleted = true;
    }

    // 先完整播放大型淨化與恢復演出，再顯示結算 Overlay。
    final remainingEffect = effect == CivilizationEchoEffect.none
        ? 0.0
        : math.max(0.0, currentEffectDuration - effectAge);
    _stageCompletionDelay = effect == CivilizationEchoEffect.ritual
        ? remainingEffect + .45
        : math.max(1.15, remainingEffect + .2);
    _emitState();
  }

  void _tickStageCompletionDelay(double dt) {
    if (stageCompletionVisible) return;
    _stageCompletionDelay -= dt;
    if (_stageCompletionDelay > 0) return;
    stageCompletionVisible = true;
    _emitState();
  }

  void _tickHazards(double dt) {
    _hazardCountdown -= dt;
    if (_hazardCountdown <= 0 && stage.hazards.isNotEmpty) {
      final type = stage.hazards[_random.nextInt(stage.hazards.length)];
      final offset = (_random.nextDouble() * 420) - 210;
      final x = (playerX + offset)
          .clamp(stage.minPlayerX, stage.maxPlayerX)
          .toDouble();
      final radius = type == EchoHazardType.windGust ? 150.0 : 92.0;
      hazards.add(EchoHazardState(type: type, x: x, radius: radius));
      onCue?.call(CivilizationEchoCue.hazardWarning);
      _hazardCountdown = 5.0 + _random.nextDouble() * 3.2;
    }

    for (final hazard in hazards) {
      hazard.elapsed += dt;
      if (hazard.phase != EchoHazardPhase.active ||
          hazard.applied ||
          invulnerability > 0) {
        continue;
      }
      hazard.applied = true;
      if ((hazard.x - playerX).abs() <= hazard.radius) {
        _applyHazard(hazard);
      }
    }
    hazards.removeWhere((hazard) => hazard.phase == EchoHazardPhase.finished);
  }

  void _spawnNatureEvents(CivilizationObjectState object) {
    if (_random.nextDouble() < .10) {
      final type = EchoNatureEventType.values[_random.nextInt(3)];
      final direction = _random.nextBool() ? 1.0 : -1.0;
      final speed = switch (type) {
        EchoNatureEventType.butterfly => 30.0 + _random.nextDouble() * 16,
        EchoNatureEventType.blueBird => 72.0 + _random.nextDouble() * 28,
        EchoNatureEventType.pineconeSquirrel =>
          155.0 + _random.nextDouble() * 38,
        EchoNatureEventType.fox || EchoNatureEventType.stag => 0.0,
      };
      natureEvents.add(
        EchoNatureEventState(
          type: type,
          x: object.spawn.x,
          heightAboveGround: type == EchoNatureEventType.pineconeSquirrel
              ? 0
              : 38 * object.spawn.scale,
          direction: direction,
          speed: speed,
          phaseOffset: _random.nextDouble() * math.pi * 2,
        ),
      );
    }

    if (_random.nextDouble() < .005) {
      final type = _random.nextBool()
          ? EchoNatureEventType.fox
          : EchoNatureEventType.stag;
      natureEvents.add(
        EchoNatureEventState(
          type: type,
          x: object.spawn.x,
          heightAboveGround: 0,
          direction: _random.nextBool() ? 1 : -1,
          speed: type == EchoNatureEventType.fox
              ? 34 + _random.nextDouble() * 18
              : 25 + _random.nextDouble() * 13,
          phaseOffset: _random.nextDouble() * math.pi * 2,
          directionChangeIn: 2.4 + _random.nextDouble() * 4.2,
        ),
      );
    }
  }

  void _tickNatureEvents(double dt) {
    for (final event in natureEvents) {
      event.elapsed += dt;
      switch (event.type) {
        case EchoNatureEventType.butterfly:
          event.x +=
              event.direction * event.speed * dt +
              math.sin(event.elapsed * 3.1 + event.phaseOffset) * 10 * dt;
          event.heightAboveGround += (48 + event.elapsed * 8) * dt;
        case EchoNatureEventType.blueBird:
          event.x += event.direction * event.speed * dt;
          event.heightAboveGround += (76 + event.elapsed * 12) * dt;
        case EchoNatureEventType.pineconeSquirrel:
          event.x += event.direction * event.speed * dt;
        case EchoNatureEventType.fox:
        case EchoNatureEventType.stag:
          event.directionChangeIn -= dt;
          if (event.directionChangeIn <= 0) {
            event.direction = _random.nextBool() ? 1 : -1;
            event.directionChangeIn = 2.2 + _random.nextDouble() * 4.8;
          }
          event.x += event.direction * event.speed * dt;
          if (event.x <= stage.minPlayerX || event.x >= stage.maxPlayerX) {
            event.x = event.x
                .clamp(stage.minPlayerX, stage.maxPlayerX)
                .toDouble();
            event.direction *= -1;
            event.directionChangeIn = 2.4 + _random.nextDouble() * 3.4;
          }
      }
    }

    natureEvents.removeWhere((event) {
      final outsideHorizontalViewport =
          event.x < playerX - stage.horizontalPadding - 60 ||
          event.x > playerX + stage.horizontalPadding + 60;
      return switch (event.type) {
        EchoNatureEventType.butterfly || EchoNatureEventType.blueBird =>
          outsideHorizontalViewport || event.heightAboveGround > 500,
        EchoNatureEventType.pineconeSquirrel =>
          event.elapsed >= 5.2 ||
              event.x < stage.minPlayerX - 180 ||
              event.x > stage.maxPlayerX + 180,
        EchoNatureEventType.fox || EchoNatureEventType.stag => false,
      };
    });
  }

  void _triggerSunbeamsIfNeeded() {
    final requiredObjects = objects
        .where((object) => object.spawn.required)
        .toList(growable: false);
    if (requiredObjects.isEmpty) return;
    final purifiedCount = requiredObjects
        .where((object) => object.purified)
        .length;

    for (var milestone = 1; milestone <= 3; milestone++) {
      final threshold = (requiredObjects.length * milestone / 4).ceil();
      if (purifiedCount < threshold ||
          _triggeredSunbeamMilestones.contains(milestone)) {
        continue;
      }
      _triggeredSunbeamMilestones.add(milestone);
      const landingRatios = <double>[2.5 / 7, 4 / 7, 5.5 / 7];
      final centerX = stage.worldWidth * landingRatios[milestone - 1];
      final rayCount = 2 + _random.nextInt(3);
      final spacing = math.min(82.0, stage.worldWidth * .03);
      final fallAngle = -math.pi / 6 + _random.nextDouble() * math.pi / 3;
      for (var ray = 0; ray < rayCount; ray++) {
        final offset = (ray - (rayCount - 1) / 2) * spacing;
        sunbeams.add(
          EchoSunbeamState(
            milestone: milestone,
            sourceX: centerX + offset * .16,
            x: centerX + offset,
            fallAngle: fallAngle,
            phaseOffset: _random.nextDouble() * math.pi * 2,
            elapsed: -ray * .16,
          ),
        );
      }
    }
  }

  void _applyHazard(EchoHazardState hazard) {
    stability = math.max(
      0.0,
      stability - RegionalEventLimits.civilizationEchoHazardDamage,
    );
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    ordinaryHeld = false;
    activeTarget = null;
    movement = 0;
    playerVelocity = 0;
    effect = CivilizationEchoEffect.hit;
    effectAge = 0;
    invulnerability = 1.2;

    // 不再因危險事件流而擊退角色。
    // if (hazard.type == EchoHazardType.windGust ||
    //     hazard.type == EchoHazardType.leafWhirl) {
    //   final direction = playerX < hazard.x ? -1.0 : 1.0;
    //   playerX = (playerX + direction * 105)
    //       .clamp(stage.minPlayerX, stage.maxPlayerX)
    //       .toDouble();
    // }

    if (stability <= 0) {
      interrupted = true;
      paused = true;
      onCue?.call(CivilizationEchoCue.interrupted);
      _emitState();
    } else {
      _emitHud(force: true);
    }
  }

  void resumeAfterInterruption() {
    if (!interrupted || _disposed) return;
    stability = run.character.maxStability * .65;
    interrupted = false;
    paused = false;
    invulnerability = 2;
    hazards.clear();
    _hazardCountdown = 5;
    effect = CivilizationEchoEffect.none;
    effectAge = 0;
    ritualWavesApplied = 0;
    actionFacingRight = facingRight;
    _emitState();
  }

  void advanceStage() {
    if (!canAdvance || run.stageIndex + 1 >= run.dungeon.stages.length) return;
    run.stageIndex += 1;
    _random = math.Random(run.seed ^ run.stageIndex * 8191);
    _loadStage();
    paused = true;
    _emitState();
  }

  void pause() {
    if (_disposed) return;
    paused = true;
    movement = 0;
    playerVelocity = 0;
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    ordinaryHeld = false;
    activeTarget = null;
    if (effect == CivilizationEchoEffect.ordinary) {
      effect = CivilizationEchoEffect.none;
      effectAge = 0;
    }
    _emitState();
  }

  List<PurifiableObjectSpawn> _resolveStageSpawns(
    CivilizationStageDefinition definition,
  ) {
    final population = definition.population;
    if (definition.finalStage || population == null) {
      return List<PurifiableObjectSpawn>.of(definition.objects);
    }

    final random = math.Random(
      run.seed ^
          run.stageIndex * 8191 ^
          _stableHash('${definition.id}|population'),
    );
    final slotWidth = (population.maxX - population.minX) / population.count;
    final result = <PurifiableObjectSpawn>[];

    for (var index = 0; index < population.count; index++) {
      final slotCenter = population.minX + slotWidth * (index + .5);
      final jitter =
          (random.nextDouble() * 2 - 1) *
          slotWidth *
          population.horizontalJitterRatio;
      final x = (slotCenter + jitter)
          .clamp(population.minX, population.maxX)
          .toDouble();
      final objectId =
          population.objectIds[random.nextInt(population.objectIds.length)];
      final scale =
          population.minScale +
          random.nextDouble() * (population.maxScale - population.minScale);
      final groundOffsetY =
          population.minGroundOffsetY +
          random.nextDouble() *
              (population.maxGroundOffsetY - population.minGroundOffsetY);

      result.add(
        PurifiableObjectSpawn(
          spawnId: '${definition.id}_generated_$index',
          objectId: objectId,
          x: x,
          groundOffsetY: groundOffsetY,
          scale: scale,
        ),
      );
    }

    // 先畫道路較後方的物件，再畫較靠前的物件，允許自然的些微重疊。
    result.sort((a, b) {
      final byDepth = a.groundOffsetY.compareTo(b.groundOffsetY);
      return byDepth != 0 ? byDepth : a.x.compareTo(b.x);
    });
    return result;
  }

  void _loadStage() {
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    final definition = run.stage;
    final spawns = _resolveStageSpawns(definition);
    objects = spawns
        .map(
          (spawn) => CivilizationObjectState(
            spawn: spawn,
            definition: run.dungeon.objectFor(spawn.objectId),
          ),
        )
        .toList(growable: false);
    playerX = definition.resolvedPlayerStartX;
    playerVelocity = 0;
    movement = 0;
    movementBlend = 0;
    walkDistance = 0;
    activeTarget = null;
    ordinaryHeld = false;
    effect = CivilizationEchoEffect.none;
    effectAge = 0;
    ritualWavesApplied = 0;
    facingRight = true;
    actionFacingRight = true;
    hazards.clear();
    natureEvents.clear();
    sunbeams.clear();
    _triggeredSunbeamMilestones.clear();
    stageCompleted = false;
    stageCompletionVisible = false;
    runCompleted = false;
    restorationProgress = 0;
    _stageCompletionDelay = 0;
    _hazardCountdown = 4.8;
  }

  void _updateRestorationProgress() {
    if (objects.isEmpty) {
      restorationProgress = 1;
      return;
    }
    restorationProgress =
        objects.fold<double>(0, (sum, object) => sum + object.progress) /
        objects.length;
  }

  void _ageRestoredObjects(double dt) {
    for (final object in objects) {
      if (!object.restorationAge.isFinite) continue;
      object.restorationAge += dt;
    }
  }

  void _updateEffectLifetime() {
    if (effect == CivilizationEchoEffect.none ||
        effect == CivilizationEchoEffect.ordinary) {
      return;
    }
    if (effectAge >= currentEffectDuration) {
      effect = CivilizationEchoEffect.none;
      effectAge = 0;
    }
  }

  void _emitScene() {
    if (_disposed) return;
    sceneRepaint.notifyListeners();
  }

  void _emitHud({double dt = 0, bool force = false}) {
    if (_disposed) return;
    _hudAccumulator += dt;
    if (!force && _hudAccumulator < 1 / 15) return;
    _hudAccumulator = 0;
    hudRepaint.notifyListeners();
  }

  void _emitState() {
    if (_disposed) return;
    notifyListeners();
    hudRepaint.notifyListeners();
    sceneRepaint.notifyListeners();
  }

  static double _expApproach(
    double current,
    double target,
    double response,
    double dt,
  ) {
    final amount = 1 - math.exp(-response * dt);
    return current + (target - current) * amount;
  }

  static int _stableHash(String value) {
    var hash = 0x811C9DC5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }

  @override
  void dispose() {
    if (_disposed) return;
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    _disposed = true;
    sceneRepaint.dispose();
    hudRepaint.dispose();
    super.dispose();
  }
}
