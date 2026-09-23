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
  final EchoHazardType? type;
  final CivilizationHazardDefinition? definition;
  final double x;
  final double radius;
  final double direction;
  double elapsed;
  bool applied;

  EchoHazardState({
    required this.type,
    required this.x,
    required this.radius,
    this.definition,
    this.direction = 1,
    this.elapsed = 0,
    this.applied = false,
  });

  EchoHazardState.factoryHazard({
    required CivilizationHazardDefinition definition,
    required this.x,
    required this.direction,
  }) : type = null,
       definition = definition,
       radius = definition.radius,
       elapsed = 0,
       applied = false;

  double get warningSeconds =>
      (definition?.warningDuration.inMicroseconds ?? 2200000) /
      Duration.microsecondsPerSecond;

  double get activeSeconds =>
      (definition?.activeDuration.inMicroseconds ?? 700000) /
      Duration.microsecondsPerSecond;

  double get effectiveX {
    final hazard = definition;
    if (hazard == null ||
        hazard.shape != CivilizationHazardShape.movingRectangle ||
        elapsed <= warningSeconds) {
      return x;
    }
    return x + direction * hazard.movementSpeed * (elapsed - warningSeconds);
  }

  EchoHazardPhase get phase {
    if (elapsed < warningSeconds) return EchoHazardPhase.warning;
    if (elapsed < warningSeconds + activeSeconds) {
      return EchoHazardPhase.active;
    }
    return EchoHazardPhase.finished;
  }
}

class CivilizationRecoveryEventState {
  final CivilizationRecoveryEventDefinition definition;
  final String? sourceSpawnId;
  final double phaseOffset;
  double worldX;
  double direction;
  double elapsed;
  double movementTargetX;
  double movementSpeed;
  double movementPauseRemaining;

  CivilizationRecoveryEventState({
    required this.definition,
    required this.worldX,
    required this.sourceSpawnId,
    required this.direction,
    required this.phaseOffset,
    double? movementTargetX,
    this.movementSpeed = 0,
    this.movementPauseRemaining = 0,
    this.elapsed = 0,
  }) : movementTargetX = movementTargetX ?? worldX;

  bool get finished =>
      !definition.persistent &&
      elapsed >= definition.duration.inMilliseconds / 1000;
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
  final List<CivilizationRecoveryEventState> recoveryEventStates = [];
  final Set<int> _triggeredSunbeamMilestones = {};
  final Set<String> _triggeredRecoveryEventIds = {};
  final Set<int> triggeredBossPhases = {};
  List<CivilizationObjectState> objects = [];

  double playerX = 120;
  double playerVelocity = 0;
  double guardianX = 82;
  double guardianVelocity = 0;
  double movement = 0;
  double movementBlend = 0;
  double walkDistance = 0;
  double stability;
  double ritualCharge = 0;
  double specialCooldown = 0;
  double animationClock = 0;
  double effectAge = 0;
  double ordinaryWaveAge = 0;
  double ordinaryWaveOriginX = 0;
  double invulnerability = 0;
  double restorationProgress = 0;

  double _hazardCountdown = 4.8;
  double _hudAccumulator = 0;
  double _stageCompletionDelay = 0;
  double _recoveryMessageRemaining = 0;
  String? _recoveryMessage;
  bool _disposed = false;
  int ritualWavesApplied = 0;
  int skillPulsesApplied = 0;
  int ordinaryWaveIndex = 0;
  final Set<String> _ordinaryWaveHits = <String>{};

  bool facingRight = true;
  bool actionFacingRight = true;
  bool ordinaryHeld = false;
  bool ordinaryWaveActive = false;
  bool ordinaryWaveFacingRight = true;
  bool paused = true;
  bool interrupted = false;
  bool stageCompleted = false;
  bool stageCompletionVisible = false;
  bool _stageHadDrop = false;
  bool runCompleted = false;
  CivilizationEchoEffect effect = CivilizationEchoEffect.none;
  CivilizationObjectState? activeTarget;
  CivilizationObjectState? lockedSkillTarget;

  CivilizationEchoController({required this.run, this.onCue})
    : stability = run.character.maxStability {
    _random = math.Random(run.seed ^ run.stageIndex * 8191);
    _loadStage();
  }

  CivilizationStageDefinition get stage => run.stage;
  double get worldWidth => stage.worldWidth;
  bool get isFactory => run.dungeon.sceneKind == CivilizationSceneKind.factory;
  String? get recoveryMessage =>
      _recoveryMessageRemaining > 0 ? _recoveryMessage : null;

  bool hasSceneEffect(String id) => recoveryEventStates.any(
    (state) => state.definition.sceneEffectId == id && !state.finished,
  );

  CivilizationSkillDefinition get grandRitualSkill =>
      run.character.skill(CivilizationSkillType.grandRitual);

  bool get ritualReady => ritualCharge >= grandRitualSkill.chargeCost;

  CivilizationObjectState? get visualSkillTarget =>
      lockedSkillTarget ?? activeTarget;

  double get ordinaryWaveProgress {
    final skill = run.character.skill(CivilizationSkillType.ordinary);
    if (skill.delivery != CivilizationSkillDelivery.travelingWave) return 0;
    final duration =
        skill.travelDuration.inMicroseconds / Duration.microsecondsPerSecond;
    if (duration <= 0) return 0;
    return (ordinaryWaveAge / duration).clamp(0.0, 1.0).toDouble();
  }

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
    CivilizationEchoEffect.ordinary =>
      ordinaryHeld
          ? double.infinity
          : run.character
                    .skill(CivilizationSkillType.ordinary)
                    .castDuration
                    .inMicroseconds /
                Duration.microsecondsPerSecond,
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
    final bossSpawnId = stage.bossSpawnId;
    if (bossSpawnId != null) {
      if (target.spawn.spawnId != bossSpawnId) return true;
      return objects
          .where(
            (object) =>
                object.spawn.required && object.spawn.spawnId != bossSpawnId,
          )
          .every((object) => object.purified);
    }
    if (!stage.sequentialUnlock) return true;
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
    if (movement.abs() > .01 && !_movementLocked) {
      facingRight = movement > 0;
      actionFacingRight = facingRight;
    }
    _emitHud(force: true);
  }

  void beginOrdinaryPurification() {
    if (paused || interrupted || stageCompleted || _disposed) return;
    final skill = run.character.skill(CivilizationSkillType.ordinary);
    if (skill.delivery == CivilizationSkillDelivery.travelingWave) {
      _launchOrdinaryWave();
      return;
    }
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
    final skill = run.character.skill(CivilizationSkillType.ordinary);
    if (skill.delivery == CivilizationSkillDelivery.travelingWave) return;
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

  /// 單次點擊型普通淨化的明確入口。保留 begin/end API 給神櫻巫女的
  /// 按住型技能，UI 依 delivery 選擇呼叫方式。
  void useOrdinaryPurification() => beginOrdinaryPurification();

  void _launchOrdinaryWave() {
    if (ordinaryWaveActive) return;
    ordinaryHeld = false;
    ordinaryWaveActive = true;
    ordinaryWaveAge = 0;
    ordinaryWaveIndex += 1;
    ordinaryWaveOriginX = playerX;
    ordinaryWaveFacingRight = facingRight;
    _ordinaryWaveHits.clear();
    activeTarget = null;
    actionFacingRight = facingRight;
    playerVelocity = 0;
    effect = CivilizationEchoEffect.ordinary;
    effectAge = 0;
    onCue?.call(CivilizationEchoCue.ordinary);
    _emitScene();
    _emitHud(force: true);
  }

  void _interruptOrdinaryCast({bool cancelWave = false}) {
    final castWasActive =
        ordinaryHeld || effect == CivilizationEchoEffect.ordinary;
    ordinaryHeld = false;
    activeTarget = null;
    if (effect == CivilizationEchoEffect.ordinary) {
      effect = CivilizationEchoEffect.none;
      effectAge = 0;
    }
    if (cancelWave) _resetOrdinaryWave();
    if (castWasActive) onCue?.call(CivilizationEchoCue.ordinaryStop);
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
    final target = skill.delivery == CivilizationSkillDelivery.multiPulse
        ? _selectTarget(skill)
        : null;
    if (skill.delivery == CivilizationSkillDelivery.multiPulse &&
        target == null) {
      return;
    }
    _interruptOrdinaryCast();
    lockedSkillTarget = target;
    skillPulsesApplied = 0;
    if (target != null) {
      facingRight = target.spawn.x >= playerX;
    }
    actionFacingRight = facingRight;
    playerVelocity = 0;
    specialCooldown = skill.cooldown.inMilliseconds / 1000;
    effect = CivilizationEchoEffect.special;
    effectAge = 0;
    onCue?.call(CivilizationEchoCue.special);

    if (skill.delivery == CivilizationSkillDelivery.instant) {
      _applySkillPulse(skill);
    } else if (skill.delivery == CivilizationSkillDelivery.multiPulse &&
        skill.firstPulseDelay == Duration.zero) {
      _applyNextLockedPulse(skill);
    }
    _emitScene();
    _emitHud(force: true);
  }

  void useGrandRitual() {
    if (paused || interrupted || stageCompleted || !ritualReady || _disposed) {
      return;
    }
    final skill = grandRitualSkill;
    final target =
        skill.delivery == CivilizationSkillDelivery.chargedSingleTarget
        ? _selectTarget(skill)
        : null;
    if (skill.delivery == CivilizationSkillDelivery.chargedSingleTarget &&
        target == null) {
      return;
    }
    _interruptOrdinaryCast();
    lockedSkillTarget = target;
    if (target != null) {
      facingRight = target.spawn.x >= playerX;
    }
    actionFacingRight = facingRight;
    movement = 0;
    playerVelocity = 0;
    ritualCharge = 0;
    ritualWavesApplied = 0;
    skillPulsesApplied = 0;
    effect = CivilizationEchoEffect.ritual;
    effectAge = 0;
    onCue?.call(CivilizationEchoCue.ritual);

    // 萬櫻歸息不在按下瞬間結算。四波淨化會依技能資料於 update 中
    // 逐波套用，總淨化值平均分配，避免一次造成巨額淨化。
    if (skill.delivery == CivilizationSkillDelivery.multiWave &&
        skill.firstPulseDelay == Duration.zero) {
      _applyNextRitualWave(skill);
    } else if (skill.delivery ==
            CivilizationSkillDelivery.chargedSingleTarget &&
        skill.firstPulseDelay == Duration.zero) {
      _applyNextLockedPulse(skill, generateRitualCharge: false);
    }
    _emitScene();
    _emitHud(force: true);
  }

  void _applySkillPulse(
    CivilizationSkillDefinition skill, {
    double? amountOverride,
    bool generateRitualCharge = true,
  }) {
    if (skill.targeting == CivilizationSkillTargeting.singleTarget ||
        skill.targeting ==
            CivilizationSkillTargeting.highestPollutionSingleTarget) {
      final target = _selectTarget(skill);
      if (target != null) {
        _applyCleanse(
          target,
          amountOverride ?? skill.cleansePower,
          generateRitualCharge: generateRitualCharge,
        );
      }
      return;
    }

    if (skill.targeting == CivilizationSkillTargeting.directionalArea) {
      _applyDirectionalCleanse(
        skill,
        amountOverride ?? skill.cleansePower,
        generateRitualCharge: generateRitualCharge,
      );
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

  CivilizationObjectState? _selectTarget(CivilizationSkillDefinition skill) {
    CivilizationObjectState? selected;
    var bestDistance = double.infinity;
    var highestPollution = -1.0;
    for (final object in objects) {
      if (object.purified || !isObjectUnlocked(object)) continue;
      final distance = (object.spawn.x - playerX).abs();
      if (distance > skill.range) continue;
      if (skill.targeting ==
          CivilizationSkillTargeting.highestPollutionSingleTarget) {
        final pollution = object.pollutionRemaining;
        if (pollution < highestPollution ||
            (pollution == highestPollution && distance >= bestDistance)) {
          continue;
        }
        highestPollution = pollution;
        bestDistance = distance;
        selected = object;
      } else if (distance < bestDistance) {
        bestDistance = distance;
        selected = object;
      }
    }
    return selected;
  }

  void _applyDirectionalCleanse(
    CivilizationSkillDefinition skill,
    double amount, {
    required bool generateRitualCharge,
  }) {
    final direction = actionFacingRight ? 1.0 : -1.0;
    var appliedTargets = 0;
    for (final object in objects) {
      if (object.purified || !isObjectUnlocked(object)) continue;
      final forwardDistance = (object.spawn.x - playerX) * direction;
      if (forwardDistance < -18 || forwardDistance > skill.range) continue;
      _applyCleanse(object, amount, generateRitualCharge: generateRitualCharge);
      appliedTargets += 1;
      if (skill.maxTargets > 0 && appliedTargets >= skill.maxTargets) break;
    }
  }

  void _tickGrandRitual() {
    final skill = grandRitualSkill;
    if (skill.delivery == CivilizationSkillDelivery.chargedSingleTarget) {
      final target = lockedSkillTarget;
      if (skillPulsesApplied == 0 &&
          (target == null || target.purified || !isObjectUnlocked(target))) {
        _refundChargedRitualIfNeeded();
        effect = CivilizationEchoEffect.none;
        effectAge = 0;
        lockedSkillTarget = null;
        movement = 0;
        _emitHud(force: true);
        return;
      }
      _tickLockedPulses(skill, generateRitualCharge: false);
      return;
    }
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

  void _tickSpecial() {
    final skill = run.character.skill(CivilizationSkillType.special);
    if (skill.delivery != CivilizationSkillDelivery.multiPulse) return;
    _tickLockedPulses(skill);
  }

  void _tickLockedPulses(
    CivilizationSkillDefinition skill, {
    bool generateRitualCharge = true,
  }) {
    final target = lockedSkillTarget;
    if (target == null || target.purified || !isObjectUnlocked(target)) return;
    while (skillPulsesApplied < skill.pulseCount) {
      final triggerSeconds =
          skill.firstPulseDelay.inMicroseconds /
              Duration.microsecondsPerSecond +
          skillPulsesApplied *
              skill.pulseInterval.inMicroseconds /
              Duration.microsecondsPerSecond;
      if (effectAge + .000001 < triggerSeconds) break;
      _applyNextLockedPulse(skill, generateRitualCharge: generateRitualCharge);
      if (target.purified || stageCompleted) break;
    }
  }

  void _applyNextLockedPulse(
    CivilizationSkillDefinition skill, {
    bool generateRitualCharge = true,
  }) {
    if (skillPulsesApplied >= skill.pulseCount) return;
    final target = lockedSkillTarget;
    if (target == null || target.purified || !isObjectUnlocked(target)) return;
    _applyCleanse(
      target,
      skill.cleansePowerPerPulse,
      generateRitualCharge: generateRitualCharge,
    );
    skillPulsesApplied += 1;
    if (effect == CivilizationEchoEffect.ritual) {
      ritualWavesApplied = skillPulsesApplied;
    }
    _emitHud(force: true);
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
    _tickGuardianFollow(safeDt);
    effectAge += safeDt;
    specialCooldown = math.max(0.0, specialCooldown - safeDt);
    invulnerability = math.max(0.0, invulnerability - safeDt);
    _ageRestoredObjects(safeDt);
    _tickNatureEvents(safeDt);
    _tickRecoveryEvents(safeDt);
    for (final sunbeam in sunbeams) {
      if (sunbeam.elapsed < 3.15) {
        sunbeam.elapsed = math.min(3.15, sunbeam.elapsed + safeDt);
      }
    }

    if (effect == CivilizationEchoEffect.ritual && !stageCompleted) {
      _tickGrandRitual();
    } else if (effect == CivilizationEchoEffect.special && !stageCompleted) {
      _tickSpecial();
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
    if (ordinaryWaveActive) {
      _tickTravelingOrdinaryWave(
        run.character.skill(CivilizationSkillType.ordinary),
        safeDt,
      );
    }
    _tickHazards(safeDt);
    _updateRestorationProgress();
    _updateEffectLifetime();

    _emitScene();
    _emitHud(dt: safeDt);
  }

  void _tickGuardianFollow(double dt) {
    const followDistance = 38.0;
    const springStrength = 30.0;
    const damping = 10.5;

    final targetX = playerX - followDistance;
    final acceleration =
        (targetX - guardianX) * springStrength - guardianVelocity * damping;
    guardianVelocity += acceleration * dt;
    guardianX += guardianVelocity * dt;

    if ((targetX - guardianX).abs() < .02 && guardianVelocity.abs() < .02) {
      guardianX = targetX;
      guardianVelocity = 0;
    }
  }

  void _tickMovement(double dt) {
    final actionLocksMovement = _movementLocked;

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
        : movement * run.character.moveSpeed * _temporaryMoveMultiplier;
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

  double get _temporaryMoveMultiplier {
    var multiplier = 1.0;
    for (final hazard in hazards) {
      final definition = hazard.definition;
      if (definition == null ||
          definition.temporaryMoveMultiplier >= 1 ||
          hazard.phase != EchoHazardPhase.active ||
          !_hazardContainsPlayer(hazard)) {
        continue;
      }
      multiplier = math.min(multiplier, definition.temporaryMoveMultiplier);
    }
    return multiplier;
  }

  bool get _movementLocked {
    if (effect == CivilizationEchoEffect.hit) return true;
    if (ordinaryHeld || effect == CivilizationEchoEffect.ordinary) {
      return run.character.skill(CivilizationSkillType.ordinary).locksMovement;
    }
    if (effect == CivilizationEchoEffect.special) {
      final skill = run.character.skill(CivilizationSkillType.special);
      if (!skill.locksMovement) return false;
      final lock = skill.movementLockDuration == Duration.zero
          ? skill.castDuration
          : skill.movementLockDuration;
      return effectAge < lock.inMicroseconds / Duration.microsecondsPerSecond;
    }
    if (effect == CivilizationEchoEffect.ritual) {
      return grandRitualSkill.locksMovement;
    }
    return false;
  }

  void _tickOrdinary(double dt) {
    final skill = run.character.skill(CivilizationSkillType.ordinary);
    if (skill.targeting == CivilizationSkillTargeting.directionalArea) {
      activeTarget = null;
      _applyDirectionalCleanse(
        skill,
        skill.cleansePower * dt,
        generateRitualCharge: true,
      );
      return;
    }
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

  void _tickTravelingOrdinaryWave(
    CivilizationSkillDefinition skill,
    double dt,
  ) {
    activeTarget = null;
    final duration = math.max(
      .001,
      skill.travelDuration.inMicroseconds / Duration.microsecondsPerSecond,
    );
    ordinaryWaveAge = math.min(duration, ordinaryWaveAge + dt);
    final frontDistance = skill.range * ordinaryWaveProgress;
    final direction = ordinaryWaveFacingRight ? 1.0 : -1.0;

    final candidates =
        objects
            .where((object) {
              if (object.purified || !isObjectUnlocked(object)) return false;
              final forwardDistance =
                  (object.spawn.x - ordinaryWaveOriginX) * direction;
              return forwardDistance >= -18 && forwardDistance <= frontDistance;
            })
            .toList(growable: false)
          ..sort((a, b) {
            final aDistance = (a.spawn.x - ordinaryWaveOriginX) * direction;
            final bDistance = (b.spawn.x - ordinaryWaveOriginX) * direction;
            return aDistance.compareTo(bDistance);
          });

    for (final object in candidates) {
      if (!_ordinaryWaveHits.add(object.spawn.spawnId)) continue;
      _applyCleanse(object, skill.cleansePower);
      if (stageCompleted) return;
    }

    // 單次點擊只生成一道光波；光波完成前不接受下一次點擊。
    if (ordinaryWaveAge >= duration) {
      ordinaryWaveActive = false;
      _ordinaryWaveHits.clear();
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
  }

  void _resetOrdinaryWave() {
    ordinaryWaveAge = 0;
    ordinaryWaveActive = false;
    ordinaryWaveOriginX = playerX;
    ordinaryWaveFacingRight = facingRight;
    _ordinaryWaveHits.clear();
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
    _checkBossPhases(object);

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
    final drops = table.roll(seed);
    if (drops.isNotEmpty) _stageHadDrop = true;
    run.temporaryInventory.addAll(drops);
    onCue?.call(CivilizationEchoCue.objectRestored);
    if (identical(activeTarget, object)) activeTarget = null;
    if (isFactory) {
      _triggerFactoryRecoveryEvents(object);
    } else {
      _spawnNatureEvents(object);
      _triggerSunbeamsIfNeeded();
    }

    final allRequiredPurified = objects
        .where((value) => value.spawn.required)
        .every((value) => value.purified);
    if (!allRequiredPurified) {
      _emitHud(force: true);
      return;
    }

    if (!_stageHadDrop) {
      final stageItemIds = objects
          .expand(
            (value) => run.dungeon
                .dropTableFor(value.definition.dropTableId)
                .entries
                .map((entry) => entry.itemId),
          )
          .toSet()
          .toList();
      if (stageItemIds.isNotEmpty) {
        run.temporaryInventory.addAll({
          stageItemIds[_random.nextInt(stageItemIds.length)]: 1,
        });
        _stageHadDrop = true;
      }
    }

    // 所有必要物件剛完成淨化時立即播放關卡完成音效。
    // objectRestored 與 stageComplete 可能在同一幀觸發；
    // Audio 使用獨立播放器，因此兩者都會完整播放。
    onCue?.call(CivilizationEchoCue.stageComplete);

    stageCompleted = true;
    stageCompletionVisible = false;
    movement = 0;
    playerVelocity = 0;
    hazards.clear();
    _interruptOrdinaryCast(cancelWave: true);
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
    if (isFactory) {
      _tickFactoryHazards(dt);
      return;
    }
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

  void _tickFactoryHazards(double dt) {
    final bossSpawnId = stage.bossSpawnId;
    if (bossSpawnId != null) {
      final boss = objects.cast<CivilizationObjectState?>().firstWhere(
        (object) => object?.spawn.spawnId == bossSpawnId,
        orElse: () => null,
      );
      if (boss != null && !isObjectUnlocked(boss)) {
        hazards.clear();
        _hazardCountdown = 1;
        return;
      }
    }
    if (_hazardCountdown <= 0 && stage.hazardIds.isNotEmpty) {
      final candidates = stage.hazardIds
          .map(run.dungeon.hazardFor)
          .where(
            (definition) =>
                definition.repeatable ||
                !_triggeredRecoveryEventIds.contains('hazard:${definition.id}'),
          )
          .toList(growable: false);
      if (candidates.isNotEmpty) {
        final definition = candidates[_random.nextInt(candidates.length)];
        final boss = stage.bossSpawnId == null
            ? null
            : objects.cast<CivilizationObjectState?>().firstWhere(
                (object) => object?.spawn.spawnId == stage.bossSpawnId,
                orElse: () => null,
              );
        final x = definition.centeredOnBoss && boss != null
            ? boss.spawn.x
            : (playerX + _random.nextDouble() * 420 - 210)
                  .clamp(stage.minPlayerX, stage.maxPlayerX)
                  .toDouble();
        hazards.add(
          EchoHazardState.factoryHazard(
            definition: definition,
            x: x,
            direction: _random.nextBool() ? 1 : -1,
          ),
        );
        if (!definition.repeatable) {
          _triggeredRecoveryEventIds.add('hazard:${definition.id}');
        }
        onCue?.call(CivilizationEchoCue.hazardWarning);
      }
      _hazardCountdown = stage.finalStage
          ? 4.4 + _random.nextDouble() * 2.2
          : 5.2 + _random.nextDouble() * 3.0;
    }

    for (final hazard in hazards) {
      hazard.elapsed += dt;
      if (hazard.phase != EchoHazardPhase.active ||
          hazard.applied ||
          invulnerability > 0) {
        continue;
      }
      hazard.applied = true;
      if (_hazardContainsPlayer(hazard)) _applyHazard(hazard);
    }
    hazards.removeWhere((hazard) => hazard.phase == EchoHazardPhase.finished);
  }

  bool _hazardContainsPlayer(EchoHazardState hazard) {
    final definition = hazard.definition;
    if (definition == null) {
      return (hazard.x - playerX).abs() <= hazard.radius;
    }
    final distance = (hazard.effectiveX - playerX).abs();
    return switch (definition.shape) {
      CivilizationHazardShape.multipleCircles =>
        distance <= definition.radius ||
            (distance - definition.radius * 1.7).abs() <= definition.radius,
      CivilizationHazardShape.ring => distance <= definition.radius,
      CivilizationHazardShape.circle => distance <= definition.radius,
      CivilizationHazardShape.rectangle ||
      CivilizationHazardShape.line ||
      CivilizationHazardShape.movingRectangle =>
        distance <= math.max(definition.radius, definition.width * .5),
    };
  }

  void _triggerFactoryRecoveryEvents(CivilizationObjectState sourceObject) {
    final stageEvents = stage.recoveryEventIds
        .map((id) => run.dungeon.recoveryEvents[id])
        .whereType<CivilizationRecoveryEventDefinition>()
        .toList(growable: false);

    final milestoneObjects = stage.milestoneSpawnIds.isEmpty
        ? objects
              .where((object) => object.spawn.required)
              .toList(growable: false)
        : objects
              .where(
                (object) =>
                    stage.milestoneSpawnIds.contains(object.spawn.spawnId),
              )
              .toList(growable: false);
    final purifiedCount = milestoneObjects
        .where((object) => object.purified)
        .length;
    for (final event in stageEvents.where(
      (event) => event.trigger == CivilizationRecoveryTrigger.progressMilestone,
    )) {
      final milestone = event.milestone ?? 0;
      final threshold = (milestoneObjects.length * milestone / 4).ceil();
      if (milestone > 0 && purifiedCount >= threshold) {
        _activateRecoveryEvent(event, sourceObject: sourceObject);
      }
    }

    final rare = stageEvents
        .where(
          (event) =>
              event.trigger ==
                  CivilizationRecoveryTrigger.purifiedObjectChance &&
              event.rarity == CivilizationRecoveryRarity.rare &&
              !_triggeredRecoveryEventIds.contains(event.id),
        )
        .toList(growable: false);
    final common = stageEvents
        .where(
          (event) =>
              event.trigger ==
                  CivilizationRecoveryTrigger.purifiedObjectChance &&
              event.rarity == CivilizationRecoveryRarity.common &&
              !_triggeredRecoveryEventIds.contains(event.id),
        )
        .toList(growable: false);
    final roll = _random.nextDouble();
    final rareChance = rare.isEmpty ? 0.0 : rare.first.probability;
    final commonChance = common.isEmpty ? 0.0 : common.first.probability;
    if (rare.isNotEmpty && roll < rareChance) {
      _activateRecoveryEvent(
        rare[_random.nextInt(rare.length)],
        sourceObject: sourceObject,
      );
    } else if (common.isNotEmpty && roll < rareChance + commonChance) {
      _activateRecoveryEvent(
        common[_random.nextInt(common.length)],
        sourceObject: sourceObject,
      );
    }
  }

  void _activateRecoveryEvent(
    CivilizationRecoveryEventDefinition event, {
    required CivilizationObjectState sourceObject,
  }) {
    if (!event.repeatable && !_triggeredRecoveryEventIds.add(event.id)) return;
    final milestone = event.milestone;
    final worldX = milestone == null
        ? sourceObject.spawn.x
        : stage.worldWidth *
              switch (milestone) {
                1 => .25,
                2 => .50,
                _ => .75,
              };
    final fartherSideDirection = sourceObject.spawn.x < stage.worldWidth * .5
        ? -1.0
        : 1.0;
    final isRoamingFactoryEvent = switch (event.sceneEffectId) {
      'factory_maintenance_robot' ||
      'factory_floor_sweeper' ||
      'factory_cat_passing' => true,
      _ => false,
    };
    final initialDirection = isRoamingFactoryEvent
        ? (_random.nextBool() ? 1.0 : -1.0)
        : fartherSideDirection;
    final initialX = isRoamingFactoryEvent
        ? (worldX - initialDirection * (105 + _random.nextDouble() * 45))
              .clamp(36.0, stage.worldWidth - 36.0)
              .toDouble()
        : worldX;
    final targetDistance = 95 + _random.nextDouble() * 85;
    final movementTargetX = (worldX + initialDirection * targetDistance)
        .clamp(36.0, stage.worldWidth - 36.0)
        .toDouble();
    final movementSpeed = switch (event.sceneEffectId) {
      'factory_maintenance_robot' => 42.0 + _random.nextDouble() * 12,
      'factory_floor_sweeper' => 34.0 + _random.nextDouble() * 10,
      'factory_cat_passing' => 48.0 + _random.nextDouble() * 18,
      _ => 0.0,
    };
    recoveryEventStates.add(
      CivilizationRecoveryEventState(
        definition: event,
        worldX: initialX,
        sourceSpawnId: sourceObject.spawn.spawnId,
        direction: initialDirection,
        phaseOffset: _random.nextDouble(),
        movementTargetX: movementTargetX,
        movementSpeed: movementSpeed,
      ),
    );
    _recoveryMessage = event.message;
    _recoveryMessageRemaining = event.rarity == CivilizationRecoveryRarity.rare
        ? 5
        : 3.8;
    _emitState();
  }

  void _tickRecoveryEvents(double dt) {
    if (recoveryEventStates.isEmpty && _recoveryMessageRemaining <= 0) return;
    for (final state in recoveryEventStates) {
      state.elapsed += dt;
      _tickFactoryRoamingRecoveryEvent(state, dt);
    }
    recoveryEventStates.removeWhere((state) => state.finished);
    if (_recoveryMessageRemaining > 0) {
      _recoveryMessageRemaining = math.max(0, _recoveryMessageRemaining - dt);
      if (_recoveryMessageRemaining == 0) _emitState();
    }
  }

  void _tickFactoryRoamingRecoveryEvent(
    CivilizationRecoveryEventState state,
    double dt,
  ) {
    if (state.movementSpeed <= 0) return;

    if (state.movementPauseRemaining > 0) {
      state.movementPauseRemaining = math.max(
        0,
        state.movementPauseRemaining - dt,
      );
      return;
    }

    final delta = state.movementTargetX - state.worldX;
    if (delta.abs() <= 3) {
      state.movementPauseRemaining = switch (state.definition.sceneEffectId) {
        'factory_cat_passing' => .18 + _random.nextDouble() * .55,
        'factory_maintenance_robot' => .45 + _random.nextDouble() * 1.15,
        'factory_floor_sweeper' => .25 + _random.nextDouble() * .75,
        _ => 0.0,
      };
      final roamRadius = switch (state.definition.sceneEffectId) {
        'factory_cat_passing' => 150.0,
        'factory_maintenance_robot' => 125.0,
        'factory_floor_sweeper' => 165.0,
        _ => 100.0,
      };
      final sourceX = _sourceObjectX(state.sourceSpawnId) ?? state.worldX;
      var nextX = (sourceX + (_random.nextDouble() * 2 - 1) * roamRadius)
          .clamp(36.0, stage.worldWidth - 36.0)
          .toDouble();
      if ((nextX - state.worldX).abs() < 42) {
        nextX = (state.worldX + state.direction * 70)
            .clamp(36.0, stage.worldWidth - 36.0)
            .toDouble();
      }
      state.movementTargetX = nextX;
      return;
    }

    state.direction = delta.isNegative ? -1.0 : 1.0;
    final step = math.min(delta.abs(), state.movementSpeed * dt);
    state.worldX += state.direction * step;
  }

  double? _sourceObjectX(String? spawnId) {
    if (spawnId == null) return null;
    for (final object in objects) {
      if (object.spawn.spawnId == spawnId) return object.spawn.x;
    }
    return null;
  }

  void _checkBossPhases(CivilizationObjectState object) {
    final boss = run.dungeon.bosses[object.definition.id];
    if (boss == null) return;
    final ratio = object.pollutionRemaining / object.definition.pollution;
    for (final phase in boss.phases) {
      if (ratio <= phase.remainingPollutionRatio) {
        triggeredBossPhases.add(phase.phase);
      }
    }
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
      stability -
          (hazard.definition?.stabilityLoss ??
              RegionalEventLimits.civilizationEchoHazardDamage),
    );
    if (effect == CivilizationEchoEffect.ritual) {
      _refundChargedRitualIfNeeded();
    }
    // 受擊只打斷祭司當下姿勢；已離杖的光波仍依原起點與方向完成。
    _interruptOrdinaryCast();
    lockedSkillTarget = null;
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
    skillPulsesApplied = 0;
    lockedSkillTarget = null;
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
    // 生命週期暫停會凍結 update；恢復後讓已生成的光波接續前進。
    _interruptOrdinaryCast();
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
    _interruptOrdinaryCast(cancelWave: true);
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
    guardianX = playerX - 38;
    guardianVelocity = 0;
    movement = 0;
    movementBlend = 0;
    walkDistance = 0;
    activeTarget = null;
    lockedSkillTarget = null;
    effect = CivilizationEchoEffect.none;
    effectAge = 0;
    ritualWavesApplied = 0;
    skillPulsesApplied = 0;
    facingRight = true;
    actionFacingRight = true;
    hazards.clear();
    natureEvents.clear();
    sunbeams.clear();
    recoveryEventStates.clear();
    _triggeredSunbeamMilestones.clear();
    _triggeredRecoveryEventIds.clear();
    triggeredBossPhases.clear();
    _recoveryMessage = null;
    _recoveryMessageRemaining = 0;
    stageCompleted = false;
    stageCompletionVisible = false;
    _stageHadDrop = false;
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
    if (isFactory) {
      final total = objects.fold<double>(
        0,
        (sum, object) => sum + object.definition.pollution,
      );
      final remaining = objects.fold<double>(
        0,
        (sum, object) => sum + object.pollutionRemaining,
      );
      restorationProgress = total <= 0 ? 1 : 1 - remaining / total;
    } else {
      restorationProgress =
          objects.fold<double>(0, (sum, object) => sum + object.progress) /
          objects.length;
    }
  }

  void _ageRestoredObjects(double dt) {
    for (final object in objects) {
      if (!object.restorationAge.isFinite) continue;
      object.restorationAge += dt;
    }
  }

  void _updateEffectLifetime() {
    if (effect == CivilizationEchoEffect.none || ordinaryHeld) {
      return;
    }
    final duration = currentEffectDuration;
    if (duration <= 0 || effectAge >= duration) {
      effect = CivilizationEchoEffect.none;
      effectAge = 0;
      lockedSkillTarget = null;
      skillPulsesApplied = 0;
    }
  }

  void _refundChargedRitualIfNeeded() {
    final skill = grandRitualSkill;
    if (skill.delivery != CivilizationSkillDelivery.chargedSingleTarget ||
        !skill.refundChargeIfTargetLost ||
        skillPulsesApplied > 0) {
      return;
    }
    ritualCharge = math.max(ritualCharge, skill.chargeCost);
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
    if (ordinaryHeld ||
        ordinaryWaveActive ||
        effect == CivilizationEchoEffect.ordinary) {
      onCue?.call(CivilizationEchoCue.ordinaryStop);
    }
    _disposed = true;
    sceneRepaint.dispose();
    hudRepaint.dispose();
    super.dispose();
  }
}
