import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum ThorStormStage { repairGrid, chargeSpirit, defeatGiant }

class ThorStormOutageGame extends StatefulWidget {
  final ThorStormStage stage;
  final int seed;
  final bool paused;
  final ValueChanged<int> onScoreChanged;
  final ValueChanged<String>? onFeedback;
  final VoidCallback? onStageCompleted;
  final VoidCallback? onFinaleStarted;

  const ThorStormOutageGame({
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
  State<ThorStormOutageGame> createState() => _ThorStormOutageGameState();
}

class _ThorStormOutageGameState extends State<ThorStormOutageGame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_CircuitTile> _tiles = [];
  List<int> _circuitPath = const [];
  final List<_ChargeOrb> _orbs = [];
  final List<_ImpactShard> _impactShards = [];
  final Set<int> _repairedRodIndices = {};
  Offset _spirit = const Offset(.5, .82);
  double _spiritTargetX = .5;
  double _slowRemainingSeconds = 0;
  int _gridTaps = 0;
  int _chargeScore = 0;
  int _bossPhase = 0;
  int _hammerHits = 0;
  int _litNodes = 0;
  int _lastScore = -1;
  double _lastAnimationValue = 0;
  double _bossHitPulse = 0;
  double _bossShake = 0;
  double _bossDefeatProgress = 0;
  double _hammerFlight = 0;
  double _nodeChargeProgress = 0;
  double _nodeChargeHold = 0;
  Offset _hammerPullPoint = const Offset(.5, .84);
  Offset _hammerImpactPoint = const Offset(.5, .38);
  Offset _hammerTarget = const Offset(.5, .38);
  bool _isHammerAiming = false;
  bool _hammerHitTarget = false;
  bool _hammerReturning = false;
  bool _hammerImpactHandled = false;
  bool _completionEmitted = false;
  bool _didPrecacheBoss = false;
  Timer? _completionTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..addListener(_tick);
    _resetStage();
  }

  @override
  void didUpdateWidget(covariant ThorStormOutageGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage || oldWidget.seed != widget.seed) {
      _resetStage();
    } else if (oldWidget.paused != widget.paused) {
      _syncAnimation();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didPrecacheBoss) return;
    _didPrecacheBoss = true;
    precacheImage(
      const AssetImage('assets/img/regional_events/thor_storm_giant.webp'),
      context,
    );
  }

  void _resetStage() {
    _completionTimer?.cancel();
    final circuit = _buildCircuit(
      widget.seed ^
          DateTime.now().microsecondsSinceEpoch ^
          identityHashCode(this),
    );
    _tiles
      ..clear()
      ..addAll(circuit.tiles);
    _circuitPath = circuit.path;
    final sourceTile = _tiles[_circuitPath.first];
    for (var rotation = 0; rotation < 4 && _isCircuitSolved; rotation++) {
      sourceTile.currentQuarter = (sourceTile.currentQuarter + 1) % 4;
    }
    _orbs
      ..clear()
      ..addAll(_buildOrbs(widget.seed));
    _impactShards.clear();
    _repairedRodIndices.clear();
    _spirit = const Offset(.5, .82);
    _spiritTargetX = .5;
    _slowRemainingSeconds = 0;
    _gridTaps = 0;
    _chargeScore = 0;
    _bossPhase = 0;
    _hammerHits = 0;
    _litNodes = 0;
    _lastScore = -1;
    _lastAnimationValue = 0;
    _bossHitPulse = 0;
    _bossShake = 0;
    _bossDefeatProgress = 0;
    _hammerFlight = 0;
    _nodeChargeProgress = 0;
    _nodeChargeHold = 0;
    _hammerPullPoint = const Offset(.5, .84);
    _hammerImpactPoint = const Offset(.5, .38);
    _hammerTarget = _createHammerTarget(0);
    _isHammerAiming = false;
    _hammerHitTarget = false;
    _hammerReturning = false;
    _hammerImpactHandled = false;
    _completionEmitted = false;
    _controller.value = 0;
    _emitScore(0);
    _syncAnimation();
  }

  Offset _createHammerTarget(int hitCount) {
    final targetRandom = math.Random(
      widget.seed ^
          DateTime.now().microsecondsSinceEpoch ^
          (hitCount + 1) * 0x7A0B,
    );
    return Offset(
      .45 + targetRandom.nextDouble() * .10,
      .36 + targetRandom.nextDouble() * .04,
    );
  }

  _CircuitBoard _buildCircuit(int seed) {
    final random = math.Random(seed ^ 0x51E7A);
    final points = _randomHamiltonianPath(random);
    final path = points
        .map((point) => point.x * 4 + point.y)
        .toList(growable: false);
    final tiles = List<_CircuitTile?>.filled(16, null);

    for (var pathIndex = 0; pathIndex < points.length; pathIndex++) {
      final point = points[pathIndex];
      final directions = <int>[];
      if (pathIndex > 0) {
        directions.add(_directionBetween(point, points[pathIndex - 1]));
      }
      if (pathIndex < points.length - 1) {
        directions.add(_directionBetween(point, points[pathIndex + 1]));
      }
      final shape = directions.length == 1
          ? _CircuitShape.end
          : (directions.first - directions.last).abs() == 2
          ? _CircuitShape.straight
          : _CircuitShape.corner;
      final target = _targetQuarter(shape, directions);
      var current = random.nextInt(4);
      final tile = _CircuitTile(
        shape: shape,
        targetQuarter: target,
        currentQuarter: current,
      );
      if (tile.isCorrect) {
        current = (current + 1) % 4;
        tile.currentQuarter = current;
      }
      tiles[point.x * 4 + point.y] = tile;
    }
    return _CircuitBoard(
      tiles: tiles.cast<_CircuitTile>(),
      path: List.unmodifiable(path),
    );
  }

  List<math.Point<int>> _randomHamiltonianPath(math.Random random) {
    final edgePoints = <math.Point<int>>[
      for (var row = 0; row < 4; row++)
        for (var column = 0; column < 4; column++)
          if (row == 0 || row == 3 || column == 0 || column == 3)
            math.Point(row, column),
    ];
    for (var attempt = 0; attempt < 24; attempt++) {
      final start = edgePoints[random.nextInt(edgePoints.length)];
      final path = <math.Point<int>>[start];
      final visited = <math.Point<int>>{start};

      bool search(math.Point<int> current) {
        if (path.length == 16) return true;
        final neighbours =
            <math.Point<int>>[
              math.Point(current.x, current.y + 1),
              math.Point(current.x + 1, current.y),
              math.Point(current.x, current.y - 1),
              math.Point(current.x - 1, current.y),
            ].where((point) {
              return point.x >= 0 &&
                  point.x < 4 &&
                  point.y >= 0 &&
                  point.y < 4 &&
                  !visited.contains(point);
            }).toList();
        neighbours.shuffle(random);
        neighbours.sort((a, b) {
          int freeNeighbours(math.Point<int> point) {
            return [
              math.Point(point.x, point.y + 1),
              math.Point(point.x + 1, point.y),
              math.Point(point.x, point.y - 1),
              math.Point(point.x - 1, point.y),
            ].where((candidate) {
              return candidate.x >= 0 &&
                  candidate.x < 4 &&
                  candidate.y >= 0 &&
                  candidate.y < 4 &&
                  !visited.contains(candidate);
            }).length;
          }

          return freeNeighbours(a).compareTo(freeNeighbours(b));
        });
        for (final next in neighbours) {
          visited.add(next);
          path.add(next);
          if (search(next)) return true;
          path.removeLast();
          visited.remove(next);
        }
        return false;
      }

      if (search(start)) return path;
    }
    return const [
      math.Point<int>(0, 0),
      math.Point<int>(0, 1),
      math.Point<int>(0, 2),
      math.Point<int>(0, 3),
      math.Point<int>(1, 3),
      math.Point<int>(1, 2),
      math.Point<int>(1, 1),
      math.Point<int>(1, 0),
      math.Point<int>(2, 0),
      math.Point<int>(2, 1),
      math.Point<int>(2, 2),
      math.Point<int>(2, 3),
      math.Point<int>(3, 3),
      math.Point<int>(3, 2),
      math.Point<int>(3, 1),
      math.Point<int>(3, 0),
    ];
  }

  int _directionBetween(math.Point<int> from, math.Point<int> to) {
    if (to.y > from.y) return 0;
    if (to.x > from.x) return 1;
    if (to.y < from.y) return 2;
    return 3;
  }

  int _targetQuarter(_CircuitShape shape, List<int> directions) {
    if (shape == _CircuitShape.end) return directions.single;
    if (shape == _CircuitShape.straight) {
      return directions.contains(0) ? 0 : 1;
    }
    for (var quarter = 0; quarter < 4; quarter++) {
      if (directions.contains(quarter) &&
          directions.contains((quarter + 1) % 4)) {
        return quarter;
      }
    }
    return 0;
  }

  List<_ChargeOrb> _buildOrbs(int seed) {
    final random = math.Random(seed ^ 0xA11CE);
    return List.generate(12, (index) {
      final roll = random.nextDouble();
      final kind = roll < .20
          ? _OrbKind.stardust
          : roll < .48
          ? _OrbKind.faith
          : _OrbKind.electricity;
      return _ChargeOrb(
        x: .08 + random.nextDouble() * .84,
        y: -.08 - random.nextDouble() * 1.15,
        speed: .17 + random.nextDouble() * .11,
        kind: kind,
      );
    });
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
    final delta = ((value - _lastAnimationValue + 1) % 1) * 1.6;
    _lastAnimationValue = value;
    _bossHitPulse = math.max(0, _bossHitPulse - delta * 2.5);
    _bossShake = math.max(0, _bossShake - delta * 3.7);
    for (final shard in _impactShards) {
      shard.life = math.max(0, shard.life - delta * 1.4);
    }
    _impactShards.removeWhere((shard) => shard.life <= 0);
    if (_bossPhase == 4) {
      _bossDefeatProgress = math.min(1, _bossDefeatProgress + delta * .72);
    }
    if (widget.stage == ThorStormStage.defeatGiant && _bossPhase == 2) {
      if (_hammerReturning) {
        _hammerFlight = math.max(0, _hammerFlight - delta * 1.9);
        if (_hammerFlight <= 0) {
          _hammerReturning = false;
          if (_hammerHitTarget) {
            if (_hammerHits >= 3) {
              _bossPhase = 3;
              _nodeChargeProgress = 0;
              _nodeChargeHold = 0;
              _emitScore(30);
              widget.onFeedback?.call('三次雷擊都命中了。等能量球覆滿藍色圓環，再點亮導電節點。');
            } else {
              _bossPhase = 1;
              _hammerPullPoint = const Offset(.5, .84);
              _hammerTarget = _createHammerTarget(_hammerHits);
              _hammerHitTarget = false;
              widget.onFeedback?.call(
                '第 $_hammerHits 次雷擊已召回。重新向後拉，還要命中 ${3 - _hammerHits} 次。',
              );
            }
          } else {
            _bossPhase = 1;
            _hammerPullPoint = const Offset(.5, .84);
            widget.onFeedback?.call('沒有命中也不扣分。重新向後拉，瞄準巨人身上的光圈。');
          }
        }
      } else if (_hammerFlight < 1) {
        _hammerFlight = math.min(1, _hammerFlight + delta * 1.65);
        if (_hammerFlight >= 1 && !_hammerImpactHandled) {
          _hammerImpactHandled = true;
          if (_hammerHitTarget) {
            _hammerHits++;
            _registerBossHit();
            _emitScore(10 + _hammerHits * 5);
            HapticFeedback.heavyImpact();
            widget.onFeedback?.call('第 $_hammerHits／3 次命中。輕觸妙爾尼爾，把雷電召回手中。');
          } else {
            _hammerReturning = true;
            HapticFeedback.lightImpact();
            widget.onFeedback?.call('差一點。妙爾尼爾會自動回來，不會扣分。');
          }
        }
      }
    }
    if (widget.stage == ThorStormStage.defeatGiant && _bossPhase == 3) {
      if (_nodeChargeProgress < 1) {
        _nodeChargeProgress = math.min(1, _nodeChargeProgress + delta * .62);
      } else {
        _nodeChargeHold += delta;
        if (_nodeChargeHold >= .55) {
          _nodeChargeProgress = 0;
          _nodeChargeHold = 0;
        }
      }
    }
    if (widget.stage == ThorStormStage.chargeSpirit) {
      _advanceChargeSpirit(delta);
      _advanceOrbs(delta);
    }
    if (mounted) setState(() {});
  }

  void _advanceChargeSpirit(double delta) {
    if (_slowRemainingSeconds > 0) {
      _slowRemainingSeconds = math.max(0, _slowRemainingSeconds - delta);
    }

    final speedPerSecond = _slowRemainingSeconds > 0 ? .22 : 1.15;
    final difference = _spiritTargetX - _spirit.dx;
    final maxStep = speedPerSecond * delta;
    final nextX = difference.abs() <= maxStep
        ? _spiritTargetX
        : _spirit.dx + difference.sign * maxStep;
    _spirit = Offset(nextX.clamp(.08, .92), .82);
  }

  void _advanceOrbs(double delta) {
    for (final orb in _orbs) {
      orb.y += orb.speed * delta;
      final distance = (Offset(orb.x, orb.y) - _spirit).distance;

      if (orb.kind == _OrbKind.electricity && distance < .085) {
        _chargeScore = math.min(30, _chargeScore + 1);
        _emitScore(_chargeScore);
        HapticFeedback.selectionClick();
        widget.onFeedback?.call('接住藍色能量球，蓄電 +1。');
        _respawnOrb(orb);
      } else if (orb.kind == _OrbKind.faith && distance < .085) {
        _chargeScore = math.min(30, _chargeScore + 2);
        _emitScore(_chargeScore);
        HapticFeedback.mediumImpact();
        widget.onFeedback?.call('金色信仰能量匯入核心，蓄電 +2。');
        _respawnOrb(orb);
      } else if (orb.kind == _OrbKind.stardust && distance < .09) {
        _slowRemainingSeconds = 3;
        HapticFeedback.heavyImpact();
        widget.onFeedback?.call('碰到星塵球了！光精靈移動速度大幅降低 3 秒。');
        _respawnOrb(orb);
      } else if (orb.y > 1.08) {
        _respawnOrb(orb);
      }

      if (_chargeScore >= 30) {
        _scheduleStageCompleted(const Duration(milliseconds: 480));
      }
    }
  }

  void _respawnOrb(_ChargeOrb orb) {
    final salt = (_chargeScore + _gridTaps + _litNodes + 1) * 7919;
    final random = math.Random(widget.seed ^ salt ^ orb.hashCode);
    orb.y = -.10 - random.nextDouble() * .55;
    orb.x = .08 + random.nextDouble() * .84;
  }

  void _emitScore(int score) {
    if (_lastScore == score) return;
    _lastScore = score;
    widget.onScoreChanged(score);
  }

  void _scheduleStageCompleted(Duration delay) {
    if (_completionEmitted) return;
    _completionEmitted = true;
    _completionTimer?.cancel();
    _completionTimer = Timer(delay, () {
      if (mounted) widget.onStageCompleted?.call();
    });
  }

  void _handleTap(TapUpDetails details, Size size) {
    if (widget.paused || _completionEmitted) return;
    final point = Offset(
      details.localPosition.dx / size.width,
      details.localPosition.dy / size.height,
    );
    switch (widget.stage) {
      case ThorStormStage.repairGrid:
        _rotateCircuitAt(point);
      case ThorStormStage.chargeSpirit:
        setState(() => _spiritTargetX = point.dx.clamp(.08, .92));
      case ThorStormStage.defeatGiant:
        _handleBossTap(point);
    }
  }

  void _handlePanStart(DragStartDetails details, Size size) {
    if (widget.paused || _completionEmitted) return;
    final point = Offset(
      details.localPosition.dx / size.width,
      details.localPosition.dy / size.height,
    );
    if (widget.stage == ThorStormStage.chargeSpirit) {
      setState(() => _spiritTargetX = point.dx.clamp(.08, .92));
      return;
    }
    if (widget.stage == ThorStormStage.defeatGiant &&
        _bossPhase == 1 &&
        (point - const Offset(.5, .84)).distance < .16) {
      setState(() {
        _isHammerAiming = true;
        _hammerPullPoint = const Offset(.5, .84);
      });
      widget.onFeedback?.call('按住妙爾尼爾向後拉，讓預測落點對準巨人身上的光圈。');
    }
  }

  void _handlePanUpdate(DragUpdateDetails details, Size size) {
    if (widget.paused || _completionEmitted) return;
    final point = Offset(
      details.localPosition.dx / size.width,
      details.localPosition.dy / size.height,
    );
    if (widget.stage == ThorStormStage.chargeSpirit) {
      setState(() => _spiritTargetX = point.dx.clamp(.08, .92));
      return;
    }
    if (widget.stage == ThorStormStage.defeatGiant &&
        _bossPhase == 1 &&
        _isHammerAiming) {
      setState(() {
        _hammerPullPoint = Offset(
          point.dx.clamp(.30, .70),
          point.dy.clamp(.84, .99),
        );
      });
    }
  }

  void _handlePanEnd(DragEndDetails details) {
    if (widget.paused ||
        widget.stage != ThorStormStage.defeatGiant ||
        _bossPhase != 1 ||
        !_isHammerAiming) {
      return;
    }
    final pullDistance = (_hammerPullPoint - const Offset(.5, .84)).distance;
    if (pullDistance < .07) {
      setState(() {
        _isHammerAiming = false;
        _hammerPullPoint = const Offset(.5, .84);
      });
      widget.onFeedback?.call('再向後拉遠一點，放開手指才會彈射。');
      return;
    }
    final impact = _predictedHammerImpact;
    setState(() {
      _isHammerAiming = false;
      _hammerImpactPoint = impact;
      _hammerHitTarget = (impact - _hammerTarget).distance <= .07;
      _bossPhase = 2;
      _hammerFlight = .01;
      _hammerImpactHandled = false;
      _hammerReturning = false;
    });
    widget.onFeedback?.call('妙爾尼爾出手了。看準巨人身上的雷光標記！');
  }

  void _cancelHammerAim() {
    if (!_isHammerAiming) return;
    setState(() {
      _isHammerAiming = false;
      _hammerPullPoint = const Offset(.5, .84);
    });
  }

  Offset get _predictedHammerImpact {
    const origin = Offset(.5, .84);
    final raw = origin + (origin - _hammerPullPoint) * 3.3;
    return Offset(raw.dx.clamp(.08, .92), raw.dy.clamp(.24, .68));
  }

  void _rotateCircuitAt(Offset point) {
    const left = .08;
    const top = .27;
    const width = .80;
    const height = .50;
    if (point.dx < left ||
        point.dx > left + width ||
        point.dy < top ||
        point.dy > top + height) {
      return;
    }
    final column = ((point.dx - left) / (width / 4)).floor().clamp(0, 3);
    final row = ((point.dy - top) / (height / 4)).floor().clamp(0, 3);
    final index = row * 4 + column;
    setState(() {
      _tiles[index].currentQuarter = (_tiles[index].currentQuarter + 1) % 4;
      _gridTaps++;
      if (_gridTaps % 8 == 0 && !_isCircuitSolved) {
        final wrongIndex = _circuitPath.firstWhere(
          (pathIndex) => !_tiles[pathIndex].isCorrect,
          orElse: () => -1,
        );
        if (wrongIndex >= 0) {
          _tiles[wrongIndex].currentQuarter = _tiles[wrongIndex].targetQuarter;
          widget.onFeedback?.call('這一格交給我。電流已替你校準一段，不必重來。');
        }
      }
    });
    final powered = _poweredCircuitIndices;
    _emitScore((powered.length * 30 / _tiles.length).floor());
    HapticFeedback.selectionClick();
    if (_isCircuitSolved) {
      _emitScore(30);
      widget.onFeedback?.call('電流抵達光精靈核心。站點重新聽見自己的心跳。');
      _scheduleStageCompleted(const Duration(milliseconds: 650));
    }
  }

  Set<int> get _poweredCircuitIndices {
    if (_circuitPath.isEmpty) return const {};
    final powered = <int>{_circuitPath.first};
    final pending = <int>[_circuitPath.first];
    while (pending.isNotEmpty) {
      final index = pending.removeLast();
      final row = index ~/ 4;
      final column = index % 4;
      for (final direction in _tileDirections(_tiles[index])) {
        final nextRow = row + const [0, 1, 0, -1][direction];
        final nextColumn = column + const [1, 0, -1, 0][direction];
        if (nextRow < 0 || nextRow >= 4 || nextColumn < 0 || nextColumn >= 4) {
          continue;
        }
        final nextIndex = nextRow * 4 + nextColumn;
        if (!_tileDirections(_tiles[nextIndex]).contains((direction + 2) % 4)) {
          continue;
        }
        if (powered.add(nextIndex)) pending.add(nextIndex);
      }
    }
    return powered;
  }

  List<int> _tileDirections(_CircuitTile tile) {
    return switch (tile.shape) {
      _CircuitShape.end => [tile.currentQuarter],
      _CircuitShape.straight => [
        tile.currentQuarter,
        (tile.currentQuarter + 2) % 4,
      ],
      _CircuitShape.corner => [
        tile.currentQuarter,
        (tile.currentQuarter + 1) % 4,
      ],
    };
  }

  bool get _isCircuitSolved =>
      _poweredCircuitIndices.contains(_circuitPath.last);

  Offset _safeSpiritPoint(Offset point) {
    return Offset(point.dx.clamp(.08, .92), .82);
  }

  void _handleBossTap(Offset point) {
    if (_bossPhase == 0) {
      const rodX = [.20, .50, .80];
      for (var index = 0; index < rodX.length; index++) {
        if (_repairedRodIndices.contains(index)) continue;
        final tappedVisibleRod =
            (point.dx - rodX[index]).abs() <= .105 &&
            point.dy >= .66 &&
            point.dy <= .88;
        if (tappedVisibleRod) {
          setState(() => _repairedRodIndices.add(index));
          _emitScore(_repairedRodIndices.length * 3);
          HapticFeedback.mediumImpact();
          if (_repairedRodIndices.length == 3) {
            setState(() => _bossPhase = 1);
            _emitScore(10);
          }
          return;
        }
      }
      return;
    }
    if (_bossPhase == 1) {
      if ((point - const Offset(.5, .84)).distance < .18) {
        widget.onFeedback?.call('按住妙爾尼爾向後拉，瞄準光圈後放開手指。');
      } else {
        widget.onFeedback?.call('妙爾尼爾在畫面下方。要按住向後拉，不能只點一下。');
      }
      return;
    }
    if (_bossPhase == 2 && _hammerFlight >= 1 && _hammerHitTarget) {
      if ((point - _hammerImpactPoint).distance < .18) {
        setState(() => _hammerReturning = true);
      } else {
        widget.onFeedback?.call('輕觸停在光圈內的妙爾尼爾，把它召回手中。');
      }
      return;
    }
    if (_bossPhase == 3) {
      const nodes = [
        Offset(.22, .64),
        Offset(.38, .51),
        Offset(.62, .51),
        Offset(.78, .64),
        Offset(.50, .35),
      ];
      final target = nodes[_litNodes];
      if ((point - target).distance >= .09) {
        widget.onFeedback?.call('請點擊目前有藍色圓環標記的導電節點。');
        return;
      }
      if (_nodeChargeProgress < .88) {
        widget.onFeedback?.call('再等一下。青色能量球覆滿藍色圓環時再點擊。');
        return;
      }
      if ((point - target).distance < .09) {
        setState(() => _litNodes++);
        _nodeChargeProgress = 0;
        _nodeChargeHold = 0;
        _registerBossHit();
        _emitScore(30 + _litNodes * 2);
        HapticFeedback.heavyImpact();
        if (_litNodes == nodes.length) {
          setState(() => _bossPhase = 4);
          _emitScore(40);
          widget.onFinaleStarted?.call();
          widget.onFeedback?.call('最後一擊命中。赫朗格尼爾的雷暴軀殼正在崩解。');
          _scheduleStageCompleted(const Duration(milliseconds: 1900));
        } else {
          widget.onFeedback?.call('節奏命中。等下一顆青色能量球覆滿圓環。');
        }
      }
    }
  }

  void _registerBossHit() {
    final random = math.Random(
      widget.seed + _litNodes * 97 + _hammerHits * 389 + _bossPhase * 997,
    );
    setState(() {
      _bossHitPulse = 1;
      _bossShake = 1;
      _impactShards
        ..clear()
        ..addAll(
          List.generate(
            12,
            (index) => _ImpactShard(
              angle: random.nextDouble() * math.pi * 2,
              distance: .04 + random.nextDouble() * .1,
              life: 1,
            ),
          ),
        );
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.stage == ThorStormStage.defeatGiant)
                _buildBossSprite(size),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _handleTap(details, size),
                onPanStart: (details) => _handlePanStart(details, size),
                onPanUpdate: (details) => _handlePanUpdate(details, size),
                onPanEnd: _handlePanEnd,
                onPanCancel: _cancelHammerAim,
                child: SizedBox.expand(
                  child: CustomPaint(
                    painter: _ThorStormPainter(
                      stage: widget.stage,
                      animation: _controller.value,
                      tiles: _tiles,
                      circuitPath: _circuitPath,
                      poweredCircuitIndices: _poweredCircuitIndices,
                      orbs: _orbs,
                      spirit: _spirit,
                      chargeScore: _chargeScore,
                      slowRemainingSeconds: _slowRemainingSeconds,
                      bossPhase: _bossPhase,
                      repairedRodIndices: _repairedRodIndices,
                      hammerHits: _hammerHits,
                      litNodes: _litNodes,
                      nodeChargeProgress: _nodeChargeProgress,
                      bossHitPulse: _bossHitPulse,
                      bossShake: _bossShake,
                      bossDefeatProgress: _bossDefeatProgress,
                      hammerFlight: _hammerFlight,
                      hammerPullPoint: _hammerPullPoint,
                      hammerImpactPoint: _hammerImpactPoint,
                      hammerTarget: _hammerTarget,
                      isHammerAiming: _isHammerAiming,
                      hammerHitTarget: _hammerHitTarget,
                      hammerReturning: _hammerReturning,
                      impactShards: _impactShards,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBossSprite(Size size) {
    final flash = Curves.easeOut.transform(_bossHitPulse.clamp(0, 1));
    final shakeX = math.sin(_controller.value * math.pi * 18) * 10 * _bossShake;
    return IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -.15),
        child: Transform.translate(
          offset: Offset(shakeX, _bossDefeatProgress * size.height * .11),
          child: Transform.scale(
            scaleX: 1 - _bossDefeatProgress * .28,
            scaleY: 1 - _bossDefeatProgress * .58,
            alignment: Alignment.bottomCenter,
            child: Opacity(
              opacity: (1 - _bossDefeatProgress * .92).clamp(0, 1),
              child: SizedBox(
                width: size.width * .68,
                height: size.height * .56,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/img/regional_events/thor_storm_giant.webp',
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomCenter,
                    ),
                    if (flash > 0)
                      Opacity(
                        opacity: flash * .72,
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.mode(
                            Color(0xFFD7FFFF),
                            BlendMode.srcATop,
                          ),
                          child: Image.asset(
                            'assets/img/regional_events/thor_storm_giant.webp',
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _completionTimer?.cancel();
    _controller
      ..removeListener(_tick)
      ..dispose();
    super.dispose();
  }
}

enum _CircuitShape { end, straight, corner }

class _CircuitBoard {
  final List<_CircuitTile> tiles;
  final List<int> path;

  const _CircuitBoard({required this.tiles, required this.path});
}

class _CircuitTile {
  final _CircuitShape shape;
  final int targetQuarter;
  int currentQuarter;

  _CircuitTile({
    required this.shape,
    required this.targetQuarter,
    required this.currentQuarter,
  });

  bool get isCorrect => shape == _CircuitShape.straight
      ? currentQuarter.isEven == targetQuarter.isEven
      : currentQuarter == targetQuarter;
}

enum _OrbKind { electricity, faith, stardust }

class _ChargeOrb {
  double x;
  double y;
  final double speed;
  final _OrbKind kind;

  _ChargeOrb({
    required this.x,
    required this.y,
    required this.speed,
    required this.kind,
  });
}

class _ImpactShard {
  final double angle;
  final double distance;
  double life;

  _ImpactShard({
    required this.angle,
    required this.distance,
    required this.life,
  });
}

class _ThorStormPainter extends CustomPainter {
  final ThorStormStage stage;
  final double animation;
  final List<_CircuitTile> tiles;
  final List<int> circuitPath;
  final Set<int> poweredCircuitIndices;
  final List<_ChargeOrb> orbs;
  final Offset spirit;
  final int chargeScore;
  final double slowRemainingSeconds;
  final int bossPhase;
  final Set<int> repairedRodIndices;
  final int hammerHits;
  final int litNodes;
  final double nodeChargeProgress;
  final double bossHitPulse;
  final double bossShake;
  final double bossDefeatProgress;
  final double hammerFlight;
  final Offset hammerPullPoint;
  final Offset hammerImpactPoint;
  final Offset hammerTarget;
  final bool isHammerAiming;
  final bool hammerHitTarget;
  final bool hammerReturning;
  final List<_ImpactShard> impactShards;

  const _ThorStormPainter({
    required this.stage,
    required this.animation,
    required this.tiles,
    required this.circuitPath,
    required this.poweredCircuitIndices,
    required this.orbs,
    required this.spirit,
    required this.chargeScore,
    required this.slowRemainingSeconds,
    required this.bossPhase,
    required this.repairedRodIndices,
    required this.hammerHits,
    required this.litNodes,
    required this.nodeChargeProgress,
    required this.bossHitPulse,
    required this.bossShake,
    required this.bossDefeatProgress,
    required this.hammerFlight,
    required this.hammerPullPoint,
    required this.hammerImpactPoint,
    required this.hammerTarget,
    required this.isHammerAiming,
    required this.hammerHitTarget,
    required this.hammerReturning,
    required this.impactShards,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = stage == ThorStormStage.defeatGiant
            ? const Color(0x33100E12)
            : const Color(0x56100E12),
    );
    switch (stage) {
      case ThorStormStage.repairGrid:
        _paintGrid(canvas, size);
      case ThorStormStage.chargeSpirit:
        _paintCharge(canvas, size);
      case ThorStormStage.defeatGiant:
        _paintBoss(canvas, size);
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * .08,
      size.height * .27,
      size.width * .80,
      size.height * .50,
    );
    final cell = Size(rect.width / 4, rect.height / 4);
    final header = TextPainter(
      text: TextSpan(
        text:
            '電流覆蓋 ${((poweredCircuitIndices.length / tiles.length) * 100).round()}%',
        style: const TextStyle(
          color: Color(0xFFD9D2C8),
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    header.paint(canvas, Offset(size.width * .09, size.height * .205));

    for (var index = 0; index < tiles.length; index++) {
      final row = index ~/ 4;
      final col = index % 4;
      final tileRect = Rect.fromLTWH(
        rect.left + col * cell.width + 3,
        rect.top + row * cell.height + 3,
        cell.width - 6,
        cell.height - 6,
      );
      final tile = tiles[index];
      final powered = poweredCircuitIndices.contains(index);
      final isEndpoint =
          index == circuitPath.first || index == circuitPath.last;
      final isSource = index == circuitPath.first;
      final endpointColor = isSource
          ? const Color(0xFFF0CA72)
          : const Color(0xFF7DE7E0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(tileRect, const Radius.circular(12)),
        Paint()
          ..color = isEndpoint
              ? endpointColor.withValues(alpha: .22)
              : powered
              ? const Color(0xE11B3E40)
              : const Color(0xE8272526),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(tileRect, const Radius.circular(12)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isEndpoint || powered ? 2.2 : 1
          ..color = isEndpoint
              ? endpointColor
              : powered
              ? const Color(0xFF70E2DC)
              : const Color(0xA66A625C),
      );
      _paintCircuit(
        canvas,
        tileRect.center,
        tile,
        tileRect.shortestSide * .47,
        powered: powered,
      );
      if (powered) {
        final pulse =
            .5 + .5 * math.sin((animation + index * .12) * math.pi * 2);
        canvas.drawCircle(
          tileRect.center,
          4 + pulse * 3,
          Paint()..color = const Color(0xFFDBF9ED).withValues(alpha: .7),
        );
      }
      if (isEndpoint) {
        canvas.drawCircle(
          tileRect.center,
          tileRect.shortestSide * .18,
          Paint()..color = endpointColor,
        );
        final icon = TextPainter(
          text: TextSpan(
            text: isSource ? '⚡' : '◉',
            style: const TextStyle(fontSize: 15),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        icon.paint(
          canvas,
          tileRect.center - Offset(icon.width / 2, icon.height / 2),
        );
        final endpointLabel = TextPainter(
          text: TextSpan(
            text: isSource ? '電源' : '光精靈核心',
            style: TextStyle(
              color: endpointColor,
              fontSize: 9,
              fontWeight: FontWeight.w800,
            ),
          ),
          maxLines: 1,
          ellipsis: '…',
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: tileRect.width - 12);
        final labelRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(
              tileRect.center.dx,
              tileRect.top + endpointLabel.height / 2 + 7,
            ),
            width: endpointLabel.width + 10,
            height: endpointLabel.height + 4,
          ),
          const Radius.circular(6),
        );
        canvas.drawRRect(labelRect, Paint()..color = const Color(0xD9171819));
        endpointLabel.paint(
          canvas,
          Offset(
            tileRect.center.dx - endpointLabel.width / 2,
            tileRect.top + 5,
          ),
        );
      }
    }
  }

  void _paintCircuit(
    Canvas canvas,
    Offset center,
    _CircuitTile tile,
    double radius, {
    required bool powered,
  }) {
    final quarter = tile.currentQuarter;
    final directions = switch (tile.shape) {
      _CircuitShape.end => [quarter],
      _CircuitShape.straight => [quarter, quarter + 2],
      _CircuitShape.corner => [quarter, quarter + 1],
    };
    final points = <Offset>[];
    for (final rawDirection in directions) {
      final direction = rawDirection % 4;
      final angle = direction * math.pi / 2;
      points.add(center + Offset(math.cos(angle), math.sin(angle)) * radius);
    }
    final path = Path()
      ..moveTo(points.first.dx, points.first.dy)
      ..lineTo(center.dx, center.dy);
    if (points.length > 1) {
      path.lineTo(points.last.dx, points.last.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 10
        ..color = const Color(0xFF594C3B),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = powered ? 3.6 : 2.2
        ..color = powered ? const Color(0xFFA6FFF4) : const Color(0xFFD0AB63),
    );
    if (powered) {
      final sparkProgress =
          (animation * 2 + center.dx * .001 + center.dy * .001) % 1;
      final target = points.length == 1
          ? Offset.lerp(points.first, center, sparkProgress)!
          : sparkProgress < .5
          ? Offset.lerp(points.first, center, sparkProgress * 2)!
          : Offset.lerp(center, points.last, (sparkProgress - .5) * 2)!;
      canvas.drawCircle(target, 3.6, Paint()..color = const Color(0xFFF1FFFF));
    }
  }

  void _paintCharge(Canvas canvas, Size size) {
    final spiritPoint = Offset(spirit.dx * size.width, spirit.dy * size.height);
    final fieldRect = Rect.fromLTWH(
      size.width * .07,
      size.height * .27,
      size.width * .86,
      size.height * .61,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(fieldRect, const Radius.circular(24)),
      Paint()..color = const Color(0x6B10191C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(fieldRect, const Radius.circular(24)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x665FD4CD),
    );
    final movementLane = Rect.fromLTWH(
      fieldRect.left + 12,
      size.height * .755,
      fieldRect.width - 24,
      size.height * .13,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(movementLane, const Radius.circular(20)),
      Paint()..color = const Color(0x281C6967),
    );
    canvas.drawLine(
      Offset(movementLane.left + 12, spiritPoint.dy + 30),
      Offset(movementLane.right - 12, spiritPoint.dy + 30),
      Paint()
        ..strokeWidth = 2
        ..color = const Color(0x557DE7E0),
    );
    for (var index = 0; index < 7; index++) {
      final x = fieldRect.left + (index + .5) * fieldRect.width / 7;
      canvas.drawLine(
        Offset(x, fieldRect.top + 14),
        Offset(x, fieldRect.bottom - 14),
        Paint()
          ..strokeWidth = 1
          ..color = const Color(0x185FE1DA),
      );
    }
    for (final orb in orbs) {
      final point = Offset(orb.x * size.width, orb.y * size.height);
      final color = switch (orb.kind) {
        _OrbKind.electricity => const Color(0xFF7CE9E4),
        _OrbKind.faith => const Color(0xFFF0CE74),
        _OrbKind.stardust => const Color(0xFF43354F),
      };
      final radius = orb.kind == _OrbKind.stardust ? 15.0 : 11.0;
      canvas.drawLine(
        point.translate(0, -radius * 3.2),
        point,
        Paint()
          ..strokeWidth = radius * .55
          ..strokeCap = StrokeCap.round
          ..shader =
              LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0),
                  color.withValues(alpha: .5),
                ],
              ).createShader(
                Rect.fromLTWH(
                  point.dx - radius,
                  point.dy - radius * 3.2,
                  radius * 2,
                  radius * 3.2,
                ),
              ),
      );
      canvas.drawCircle(
        point,
        radius * 2.5,
        Paint()..color = color.withValues(alpha: .12),
      );
      if (orb.kind == _OrbKind.stardust) {
        final shard = Path();
        for (var index = 0; index < 16; index++) {
          final angle = index * math.pi / 8;
          final distance = index.isEven ? radius : radius * .58;
          final vertex =
              point + Offset(math.cos(angle), math.sin(angle)) * distance;
          if (index == 0) {
            shard.moveTo(vertex.dx, vertex.dy);
          } else {
            shard.lineTo(vertex.dx, vertex.dy);
          }
        }
        shard.close();
        canvas.drawPath(shard, Paint()..color = color);
        canvas.drawCircle(
          point.translate(-4, -3),
          3,
          Paint()..color = const Color(0xFF1A121F),
        );
      } else if (orb.kind == _OrbKind.faith) {
        final diamond = Path()
          ..moveTo(point.dx, point.dy - radius)
          ..lineTo(point.dx + radius * .75, point.dy)
          ..lineTo(point.dx, point.dy + radius)
          ..lineTo(point.dx - radius * .75, point.dy)
          ..close();
        canvas.drawPath(diamond, Paint()..color = color);
        canvas.drawCircle(point, 3.5, Paint()..color = const Color(0xFFFFF5CE));
      } else {
        canvas.drawCircle(point, radius, Paint()..color = color);
        final bolt = Path()
          ..moveTo(point.dx - 2, point.dy - 10)
          ..lineTo(point.dx + 5, point.dy - 2)
          ..lineTo(point.dx, point.dy)
          ..lineTo(point.dx + 3, point.dy + 10);
        canvas.drawPath(
          bolt,
          Paint()
            ..color = const Color(0xFFECFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
    final pulse = 1 + math.sin(animation * math.pi * 2) * .08;
    canvas.drawCircle(
      spiritPoint,
      42 * pulse,
      Paint()..color = const Color(0x2876E6DE),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: spiritPoint.translate(-24, 2),
        width: 31,
        height: 18,
      ),
      Paint()..color = const Color(0x8879E9E0),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: spiritPoint.translate(24, 2),
        width: 31,
        height: 18,
      ),
      Paint()..color = const Color(0x8879E9E0),
    );
    canvas.drawCircle(
      spiritPoint,
      22,
      Paint()..color = const Color(0xFFB9F6E9),
    );
    canvas.drawCircle(
      spiritPoint.translate(-6, -5),
      7,
      Paint()..color = const Color(0xFFF7E4A3),
    );
    final label = TextPainter(
      text: TextSpan(
        text: '蓄電分數  $chargeScore / 30',
        style: const TextStyle(
          color: Color(0xFFE9D18C),
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(
      canvas,
      Offset((size.width - label.width) / 2, size.height * .205),
    );
    final progressRect = Rect.fromLTWH(
      size.width * .20,
      size.height * .245,
      size.width * .60,
      8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(progressRect, const Radius.circular(8)),
      Paint()..color = const Color(0x665A615E),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          progressRect.left,
          progressRect.top,
          progressRect.width * (chargeScore / 30).clamp(0, 1),
          progressRect.height,
        ),
        const Radius.circular(8),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF78E9E2), Color(0xFFF0CE74)],
        ).createShader(progressRect),
    );

    if (slowRemainingSeconds > 0) {
      final slowLabel = TextPainter(
        text: TextSpan(
          text: '星塵干擾：移動降速 ${slowRemainingSeconds.ceil()} 秒',
          style: const TextStyle(
            color: Color(0xFFE2A9F2),
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      slowLabel.paint(
        canvas,
        Offset((size.width - slowLabel.width) / 2, size.height * .875),
      );
      canvas.drawCircle(
        spiritPoint,
        48,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = const Color(0xAA8D62A5),
      );
    }
  }

  void _paintBoss(Canvas canvas, Size size) {
    final pulse = math.sin(animation * math.pi * 2);
    final giantCenter = Offset(size.width * .5, size.height * .43);
    final damageProgress = hammerHits / 3 * .36 + litNodes / 5 * .64;
    final health = (1 - damageProgress).clamp(0.0, 1.0);
    final barRect = Rect.fromLTWH(
      size.width * .18,
      size.height * .205,
      size.width * .64,
      9,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(barRect, const Radius.circular(8)),
      Paint()..color = const Color(0xAA272323),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(barRect.left, barRect.top, barRect.width * health, 9),
        const Radius.circular(8),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF70E9E2), Color(0xFFE6BE67)],
        ).createShader(barRect),
    );
    final bossLabel = TextPainter(
      text: const TextSpan(
        text: '赫朗格尼爾 · 星塵雷暴軀殼',
        style: TextStyle(
          color: Color(0xFFDCD7CF),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    bossLabel.paint(
      canvas,
      Offset((size.width - bossLabel.width) / 2, barRect.top - 20),
    );

    for (var index = 0; index < 4; index++) {
      final phase = animation * math.pi * 2 + index * 1.4;
      final start = Offset(
        size.width * (.15 + index * .23),
        size.height * (.31 + math.sin(phase) * .025),
      );
      final end = giantCenter + Offset((index - 1.5) * 34, -48 + index * 12);
      _paintElectricArc(canvas, start, end, const Color(0x557DEDE4), phase);
    }

    if (bossHitPulse > 0) {
      canvas.drawCircle(
        giantCenter,
        72 + (1 - bossHitPulse) * 74,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7 * bossHitPulse
          ..color = const Color(0xFFD8FFFF).withValues(alpha: bossHitPulse),
      );
      canvas.drawCircle(
        giantCenter,
        55,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFDFFFFF).withValues(alpha: bossHitPulse * .75),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: giantCenter, radius: 90)),
      );
      for (final shard in impactShards) {
        final direction = Offset(math.cos(shard.angle), math.sin(shard.angle));
        final start = giantCenter + direction * (42 + (1 - shard.life) * 52);
        final end = giantCenter + direction * (80 + shard.distance * 260);
        canvas.drawLine(
          start,
          end,
          Paint()
            ..strokeWidth = 2.6 * shard.life
            ..color = const Color(0xFFB5FFF8).withValues(alpha: shard.life),
        );
      }
    }
    if (bossDefeatProgress > 0) {
      for (var index = 0; index < 18; index++) {
        final angle = index * math.pi * 2 / 18;
        final distance = 36 + bossDefeatProgress * (70 + index % 4 * 18);
        final fragment =
            giantCenter +
            Offset(
              math.cos(angle) * distance,
              math.sin(angle) * distance + bossDefeatProgress * 45,
            );
        canvas.save();
        canvas.translate(fragment.dx, fragment.dy);
        canvas.rotate(angle + bossDefeatProgress * 3);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: 5 + index % 3 * 2,
            height: 12 + index % 4 * 3,
          ),
          Paint()
            ..color = Color.lerp(
              const Color(0xFF817466),
              const Color(0xFF79E8DF),
              index.isEven ? .7 : .2,
            )!.withValues(alpha: 1 - bossDefeatProgress),
        );
        canvas.restore();
      }
    }

    _paintBossControls(canvas, size, pulse);
    if (bossPhase == 4) {
      final text = TextPainter(
        text: TextSpan(
          text: bossDefeatProgress < .75 ? '雷暴軀殼崩解中' : '赫朗格尼爾已被擊敗',
          style: const TextStyle(
            color: Color(0xFFEED88F),
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        Offset((size.width - text.width) / 2, size.height * .16),
      );
    }
  }

  void _paintElectricArc(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color,
    double phase,
  ) {
    final path = Path()..moveTo(start.dx, start.dy);
    const segments = 7;
    for (var index = 1; index < segments; index++) {
      final progress = index / segments;
      final base = Offset.lerp(start, end, progress)!;
      final normal = Offset(-(end - start).dy, (end - start).dx);
      final normalized = normal.distance == 0
          ? Offset.zero
          : normal / normal.distance;
      final jitter = math.sin(phase * 3 + index * 2.7) * 8;
      final point = base + normalized * jitter;
      path.lineTo(point.dx, point.dy);
    }
    path.lineTo(end.dx, end.dy);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..color = color,
    );
  }

  void _paintBossControls(Canvas canvas, Size size, double pulse) {
    final phaseText = switch (bossPhase) {
      0 => '步驟 1／4　輕觸修復三座避雷柱',
      1 when isHammerAiming => '第 ${hammerHits + 1}／3 擊　向後拉並瞄準光圈',
      1 => '步驟 2／4　第 ${hammerHits + 1}／3 擊：按住妙爾尼爾向後拉',
      2 when hammerFlight >= 1 && hammerHitTarget =>
        '第 $hammerHits／3 擊命中　輕觸妙爾尼爾召回',
      2 when hammerReturning && !hammerHitTarget => '未命中，妙爾尼爾正在自動返回',
      2 => '妙爾尼爾飛行中',
      3 => '步驟 4／4　依序點亮青色導電節點',
      _ => '雷暴核心正在崩解',
    };
    final phaseLabel = TextPainter(
      text: TextSpan(
        text: phaseText,
        style: const TextStyle(
          color: Color(0xFFF0D893),
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: size.width * .82);
    final phaseRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        (size.width - phaseLabel.width) / 2 - 13,
        size.height * .645,
        phaseLabel.width + 26,
        phaseLabel.height + 14,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(phaseRect, Paint()..color = const Color(0xCC171A1B));
    canvas.drawRRect(
      phaseRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x665FD5CE),
    );
    phaseLabel.paint(
      canvas,
      Offset((size.width - phaseLabel.width) / 2, size.height * .645 + 7),
    );

    const rodX = [.20, .50, .80];
    for (var index = 0; index < rodX.length; index++) {
      final repaired = repairedRodIndices.contains(index);
      final x = size.width * rodX[index];
      final y = size.height * .755;
      final color = repaired
          ? const Color(0xFF7BE8E0)
          : const Color(0xFFC29B58);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, y + 35),
            width: size.width * .19,
            height: 38,
          ),
          const Radius.circular(9),
        ),
        Paint()
          ..color = repaired
              ? const Color(0xCC173735)
              : const Color(0xCC30281E),
      );
      canvas.drawLine(
        Offset(x, y + 28),
        Offset(x, y - 37),
        Paint()
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
      for (var ring = 0; ring < 3; ring++) {
        canvas.drawLine(
          Offset(x - 11, y - 12 + ring * 13),
          Offset(x + 11, y - 12 + ring * 13),
          Paint()
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: .85),
        );
      }
      canvas.drawCircle(
        Offset(x, y - 42),
        10 + (repaired ? pulse.abs() * 4 : pulse.abs() * 2),
        Paint()..color = color,
      );
      if (!repaired && bossPhase == 0) {
        canvas.drawCircle(
          Offset(x, y - 42),
          18 + pulse.abs() * 4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color.withValues(alpha: .72),
        );
      }
    }
    if (bossPhase == 1 || bossPhase == 2) {
      final origin = Offset(size.width * .5, size.height * .84);
      final target = Offset(
        hammerTarget.dx * size.width,
        hammerTarget.dy * size.height,
      );
      canvas.drawCircle(
        target,
        21 + pulse.abs() * 4,
        Paint()..color = const Color(0x227DF5EC),
      );
      canvas.drawCircle(
        target,
        19,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFE9D27E),
      );
      canvas.drawCircle(target, 5, Paint()..color = const Color(0xFFEFFFFB));

      Offset point;
      double rotation;
      if (bossPhase == 1) {
        point = isHammerAiming
            ? Offset(
                hammerPullPoint.dx * size.width,
                math.min(hammerPullPoint.dy, .87) * size.height,
              )
            : origin;
        rotation = isHammerAiming ? (hammerPullPoint.dx - .5) * math.pi : 0;
        if (isHammerAiming) {
          final rawImpact =
              const Offset(.5, .84) +
              (const Offset(.5, .84) - hammerPullPoint) * 3.3;
          final predicted = Offset(
            rawImpact.dx.clamp(.08, .92) * size.width,
            rawImpact.dy.clamp(.24, .68) * size.height,
          );
          canvas.drawLine(
            origin.translate(-15, 5),
            point,
            Paint()
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFFB58E51),
          );
          canvas.drawLine(
            origin.translate(15, 5),
            point,
            Paint()
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFFB58E51),
          );
          for (var index = 1; index <= 9; index++) {
            final progress = index / 10;
            final marker = Offset.lerp(origin, predicted, progress)!;
            canvas.drawCircle(
              marker.translate(
                0,
                -math.sin(progress * math.pi) * size.height * .07,
              ),
              index == 9 ? 5 : 2.5,
              Paint()
                ..color = index == 9
                    ? const Color(0xFFF4D77D)
                    : const Color(0x997DEDE4),
            );
          }
        }
      } else {
        final impact = Offset(
          hammerImpactPoint.dx * size.width,
          hammerImpactPoint.dy * size.height,
        );
        final progress = hammerFlight.clamp(0.0, 1.0);
        point = Offset.lerp(
          origin,
          impact,
          progress,
        )!.translate(0, -math.sin(progress * math.pi) * size.height * .08);
        rotation = (hammerReturning ? -1 : 1) * progress * math.pi * 2.5;
      }
      canvas.drawCircle(
        point,
        46 + pulse.abs() * 7,
        Paint()..color = const Color(0x267DEDE4),
      );
      _paintHammer(canvas, point, rotation);
    }
    if (bossPhase == 3) {
      const nodes = [
        Offset(.22, .64),
        Offset(.38, .51),
        Offset(.62, .51),
        Offset(.78, .64),
        Offset(.50, .35),
      ];
      for (var index = 0; index < nodes.length; index++) {
        final point = Offset(
          nodes[index].dx * size.width,
          nodes[index].dy * size.height,
        );
        final done = index < litNodes;
        final active = index == litNodes;
        if (active) {
          const ringRadius = 25.0;
          final energyRadius = 5 + nodeChargeProgress * 23;
          canvas.drawCircle(
            point,
            ringRadius + 6,
            Paint()..color = const Color(0x1757B8E8),
          );
          canvas.drawCircle(
            point,
            ringRadius,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = const Color(0xFF65BDEB),
          );
          canvas.drawCircle(
            point,
            energyRadius,
            Paint()
              ..color = nodeChargeProgress >= .88
                  ? const Color(0xFFD5FFF8)
                  : const Color(0xFF70E9E2),
          );
          if (nodeChargeProgress >= .88) {
            canvas.drawCircle(
              point,
              ringRadius + 5 + pulse.abs() * 4,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3
                ..color = const Color(0xFFD9FFFF),
            );
          }
        } else {
          canvas.drawCircle(
            point,
            13,
            Paint()
              ..color = done
                  ? const Color(0xFF6DE2DA)
                  : const Color(0x665A615E),
          );
          canvas.drawCircle(
            point,
            18,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = const Color(0x445C6F6D),
          );
        }
      }
    }
  }

  void _paintHammer(Canvas canvas, Offset point, double rotation) {
    canvas.save();
    canvas.translate(point.dx, point.dy);
    canvas.rotate(rotation);
    canvas.drawCircle(
      Offset.zero,
      43,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x557DF5EC), Color(0x007DF5EC)],
        ).createShader(const Rect.fromLTWH(-43, -43, 86, 86)),
    );
    final head = Path()
      ..moveTo(-34, -20)
      ..lineTo(27, -20)
      ..lineTo(35, -11)
      ..lineTo(31, 18)
      ..lineTo(-30, 18)
      ..lineTo(-37, 8)
      ..close();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-35, -21, 70, 42),
        const Radius.circular(7),
      ),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD0D8D4), Color(0xFF596563)],
        ).createShader(const Rect.fromLTWH(-35, -21, 70, 42)),
    );
    canvas.drawPath(
      head,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFEECE79),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-27, -13, 54, 26),
        const Radius.circular(4),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFBDFCF3),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-14, -5)
        ..lineTo(-3, -11)
        ..lineTo(1, -1)
        ..lineTo(13, -8)
        ..lineTo(6, 8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFB9FFF7),
    );
    canvas.drawRect(
      const Rect.fromLTWH(-5, 17, 10, 50),
      Paint()..color = const Color(0xFF765846),
    );
    for (var index = 0; index < 4; index++) {
      canvas.drawLine(
        Offset(-7, 27 + index * 10),
        Offset(7, 22 + index * 10),
        Paint()
          ..strokeWidth = 2
          ..color = const Color(0xFFD1B16B),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ThorStormPainter oldDelegate) => true;
}
