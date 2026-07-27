import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../classes/station.dart';
import '../../materials/app_colors.dart';

class StationExpeditionScene extends StatefulWidget {
  const StationExpeditionScene({
    super.key,
    required this.stations,
    required this.onStationTap,
    required this.onOpenStationList,
    required this.onBack,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
  });

  final List<Station> stations;
  final ValueChanged<Station> onStationTap;
  final VoidCallback onOpenStationList;
  final VoidCallback onBack;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  State<StationExpeditionScene> createState() => _StationExpeditionSceneState();
}

class _StationExpeditionSceneState extends State<StationExpeditionScene>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _fadeDuration = Duration(milliseconds: 1250);

  late final AnimationController _ambientController;
  final math.Random _random = math.Random();
  final Map<String, _BeaconVisual> _beacons = {};
  final Map<String, Timer> _removalTimers = {};
  final Map<String, Timer> _revealTimers = {};
  double _manualLookOffset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    )..repeat();
    _syncStations(widget.stations, animateNew: true);
  }

  @override
  void didUpdateWidget(covariant StationExpeditionScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameStationIds(oldWidget.stations, widget.stations)) {
      _syncStations(widget.stations, animateNew: true);
    }
  }

  bool _sameStationIds(List<Station> before, List<Station> after) {
    if (before.length != after.length) return false;
    final beforeIds = before.map((station) => station.id).toSet();
    return after.every((station) => beforeIds.contains(station.id));
  }

  void _syncStations(List<Station> stations, {required bool animateNew}) {
    final incoming = {for (final station in stations) station.id: station};
    final removedIds = _beacons.keys
        .where((stationId) => !incoming.containsKey(stationId))
        .toList(growable: false);

    for (final stationId in removedIds) {
      final visual = _beacons[stationId];
      if (visual == null || !visual.isVisible) continue;
      visual.isVisible = false;
      _revealTimers.remove(stationId)?.cancel();
      _removalTimers.remove(stationId)?.cancel();
      _removalTimers[stationId] = Timer(_fadeDuration, () {
        _removalTimers.remove(stationId);
        if (!mounted || incoming.containsKey(stationId)) return;
        setState(() => _beacons.remove(stationId));
      });
    }

    for (final station in stations) {
      final existing = _beacons[station.id];
      if (existing != null) {
        existing.station = station;
        existing.isVisible = true;
        _removalTimers.remove(station.id)?.cancel();
        continue;
      }

      _beacons[station.id] = _BeaconVisual(
        station: station,
        layoutSeed: _random.nextDouble(),
        xJitter: (_random.nextDouble() - 0.5) * 0.025,
        yJitter: (_random.nextDouble() - 0.5) * 0.012,
        panoramaOffset: -_manualLookOffset,
        isVisible: !animateNew,
      );

      if (animateNew) {
        _revealTimers[station.id] = Timer(
          Duration(milliseconds: 90 + _random.nextInt(260)),
          () {
            _revealTimers.remove(station.id);
            if (!mounted ||
                !widget.stations.any((item) => item.id == station.id)) {
              return;
            }
            setState(() {
              final visual = _beacons[station.id];
              if (visual != null) visual.isVisible = true;
            });
          },
        );
      }
    }

    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_ambientController.isAnimating) _ambientController.repeat();
    } else if (_ambientController.isAnimating) {
      _ambientController.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final timer in _removalTimers.values) {
      timer.cancel();
    }
    for (final timer in _revealTimers.values) {
      timer.cancel();
    }
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && _ambientController.isAnimating) {
      _ambientController.stop();
    } else if (!reduceMotion && !_ambientController.isAnimating) {
      _ambientController.repeat();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final markerWidth = _markerWidth(size, _beacons.length);
        final panoramaWidth = _panoramaWidth(size);
        final maximumLookOffset =
            (panoramaWidth - size.width) / 2 - size.width * 0.22;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: reduceMotion
              ? null
              : (details) {
                  setState(() {
                    _manualLookOffset = (_manualLookOffset + details.delta.dx)
                        .clamp(-maximumLookOffset, maximumLookOffset);
                  });
                },
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildPanorama(size, reduceMotion),
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _ambientController,
                    builder: (context, child) => CustomPaint(
                      painter: _StardustStormPainter(
                        progress: reduceMotion
                            ? 0.34
                            : _ambientController.value,
                        foreground: false,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xFF111416).withValues(alpha: 0.24),
                        Colors.transparent,
                        const Color(0xFF1A0E08).withValues(alpha: 0.2),
                        const Color(0xFF07090A).withValues(alpha: 0.74),
                      ],
                      stops: const [0, 0.28, 0.68, 1],
                    ),
                  ),
                ),
              ),
              _buildBeaconLayer(
                size: size,
                markerWidth: markerWidth,
                reduceMotion: reduceMotion,
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _ambientController,
                      builder: (context, child) => CustomPaint(
                        painter: _StardustStormPainter(
                          progress: reduceMotion
                              ? 0.34
                              : _ambientController.value,
                          foreground: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: Image.asset(
                  'assets/img/station_expedition/rover_cockpit_overlay.webp',
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
              _buildVignette(),
              _buildTopControls(context),
              _buildStatusPanel(context),
              if (widget.errorMessage == null && !widget.isLoading)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: MediaQuery.paddingOf(context).bottom + 22,
                  child: const IgnorePointer(
                    child: Text(
                      '左右滑動環視  ·  點擊避難所進站',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF9EB8B7),
                        fontSize: 11,
                        letterSpacing: 1.2,
                        shadows: [Shadow(color: Colors.black, blurRadius: 8)],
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

  Widget _buildPanorama(Size size, bool reduceMotion) {
    return AnimatedBuilder(
      animation: _ambientController,
      builder: (context, child) {
        final panoramaWidth = _panoramaWidth(size);
        final travel = size.width * 0.2;
        final ambientOffset = reduceMotion
            ? 0.0
            : math.sin(_ambientController.value * math.pi * 2) * travel * 0.42;
        return Transform.translate(
          offset: Offset(_manualLookOffset + ambientOffset, 0),
          child: OverflowBox(
            minWidth: panoramaWidth,
            maxWidth: panoramaWidth,
            alignment: Alignment.center,
            child: Image.asset(
              'assets/img/station_expedition/wasteland_panorama.webp',
              width: panoramaWidth,
              height: size.height,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) =>
                  const ColoredBox(color: Color(0xFF17130F)),
            ),
          ),
        );
      },
    );
  }

  double _panoramaWidth(Size size) {
    return math.max(size.width * 2.4, size.height * 2.0);
  }

  double _markerWidth(Size size, int count) {
    if (count <= 4) return (size.width * 0.31).clamp(110.0, 142.0);
    final rows = (count / 3).ceil().clamp(2, 5);
    final widthLimit = size.width / 3.45;
    final heightLimit = size.height * 0.4 / (rows * 1.58);
    return math.min(widthLimit, heightLimit).clamp(72.0, 110.0);
  }

  List<Offset> _layoutSlots({
    required int count,
    required Size size,
    required double markerWidth,
  }) {
    if (count <= 0) return const [];

    // y 代表燈塔底座接觸地面的座標。預留底部駕駛艙、提示文字與
    // 站名標籤的空間，避免最下排站點被遮住。
    final double minimumGroundY = size.height * 0.43;
    final double maximumGroundY = math.min(
      size.height * 0.69,
      size.height - markerWidth * 0.52 - 112,
    );

    if (count == 1) {
      return const [Offset(0.5, 0.61)];
    }

    // 5、6 個站點使用兩欄，給長站名更完整的水平空間；
    // 數量更多時才改用三欄，並將每一排平均配置在安全高度內。
    final int columns = count <= 6 ? 2 : 3;
    final int rows = (count / columns).ceil();
    final double left = columns == 2 ? 0.28 : 0.17;
    final double right = columns == 2 ? 0.72 : 0.83;

    final slots = <Offset>[];
    for (var index = 0; index < count; index++) {
      final int row = index ~/ columns;
      final int itemsInRow = math.min(columns, count - row * columns);
      final int column = index % columns;

      final double x;
      if (itemsInRow == 1) {
        x = 0.5;
      } else if (itemsInRow == 2) {
        x = column == 0 ? left : right;
      } else {
        x = left + column * ((right - left) / (itemsInRow - 1));
      }

      final double groundY = rows == 1
          ? (minimumGroundY + maximumGroundY) / 2
          : minimumGroundY +
                row * ((maximumGroundY - minimumGroundY) / (rows - 1));

      slots.add(Offset(x, groundY / size.height));
    }

    return slots;
  }

  Widget _buildBeaconLayer({
    required Size size,
    required double markerWidth,
    required bool reduceMotion,
  }) {
    return AnimatedBuilder(
      animation: _ambientController,
      builder: (context, child) {
        final travel = size.width * 0.2;
        final ambientOffset = reduceMotion
            ? 0.0
            : math.sin(_ambientController.value * math.pi * 2) * travel * 0.42;
        final parallaxOffset = _manualLookOffset + ambientOffset;
        final visuals = _beacons.values.toList(growable: false)
          ..sort((a, b) => a.layoutSeed.compareTo(b.layoutSeed));
        final slots = _layoutSlots(
          count: visuals.length,
          size: size,
          markerWidth: markerWidth,
        );
        return Transform.translate(
          offset: Offset(parallaxOffset, 0),
          child: Stack(
            clipBehavior: Clip.none,
            children: visuals
                .asMap()
                .entries
                .map((entry) {
                  final visual = entry.value;
                  final baseSlot = slots[entry.key];
                  final bool crowded = visuals.length > 4;
                  final slot = Offset(
                    (baseSlot.dx +
                            (crowded ? visual.xJitter * 0.28 : visual.xJitter))
                        .clamp(0.12, 0.88),
                    (baseSlot.dy +
                            (crowded ? visual.yJitter * 0.2 : visual.yJitter))
                        .clamp(0.40, 0.69),
                  );
                  final markerHeight = markerWidth * 1.72;
                  final perspectiveScale = 0.86 + (slot.dy - 0.43) * 0.42;
                  final pulsePhase =
                      _ambientController.value *
                          math.pi *
                          (5.4 + visual.layoutSeed * 2.8) +
                      visual.layoutSeed * math.pi * 2;
                  final pulse = 0.5 + math.sin(pulsePhase) * 0.5;
                  return AnimatedPositioned(
                    key: ValueKey('station-beacon-${visual.station.id}'),
                    duration: const Duration(milliseconds: 850),
                    curve: Curves.easeOutCubic,
                    left:
                        size.width * slot.dx +
                        visual.panoramaOffset -
                        markerWidth / 2,
                    // dy represents the foundation contact point on the ground.
                    top: size.height * slot.dy - markerHeight + 28,
                    width: markerWidth,
                    height: markerHeight,
                    child: _StationBeaconMarker(
                      station: visual.station,
                      isVisible: visual.isVisible,
                      scale: perspectiveScale,
                      pulse: pulse,
                      fadeDuration: _fadeDuration,
                      onTap: () => widget.onStationTap(visual.station),
                    ),
                  );
                })
                .toList(growable: false),
          ),
        );
      },
    );
  }

  Widget _buildVignette() {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 0.92,
            colors: [Colors.transparent, Color(0xB8000000)],
            stops: [0.48, 1],
          ),
        ),
      ),
    );
  }

  Widget _buildTopControls(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return Positioned(
      left: 12,
      right: 12,
      top: topPadding + 8,
      child: Row(
        children: [
          _CockpitButton(
            tooltip: '返回',
            onTap: widget.onBack,
            child: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '地表巡航',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    letterSpacing: 2.2,
                    shadows: [Shadow(color: Colors.black, blurRadius: 10)],
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'STARDUST EXPEDITION VEHICLE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF7AA9A9),
                    fontSize: 8,
                    letterSpacing: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _CockpitButton(
            key: const Key('station-list-button'),
            tooltip: '條列附近站點',
            onTap: widget.onOpenStationList,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.view_list_rounded, size: 20),
                const SizedBox(width: 5),
                Text(
                  '${widget.stations.length}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPanel(BuildContext context) {
    final String message;
    final IconData icon;
    if (widget.isLoading) {
      message = '正在穿越星塵風暴，搜尋可停靠訊號…';
      icon = Icons.radar_rounded;
    } else if (widget.errorMessage != null) {
      message = widget.errorMessage!;
      icon = Icons.location_off_rounded;
    } else if (widget.stations.isEmpty) {
      message = '風暴中暫時沒有可辨識的避難所\n系統每十秒重新掃描一次';
      icon = Icons.blur_on_rounded;
    } else {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: 28,
      right: 28,
      top: MediaQuery.sizeOf(context).height * 0.38,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 340),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
          decoration: BoxDecoration(
            color: const Color(0xD9181B1C),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x6674AFAC)),
            boxShadow: const [
              BoxShadow(color: Color(0x99000000), blurRadius: 24),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.isLoading)
                const SizedBox.square(
                  dimension: 27,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF7ECBC6),
                  ),
                )
              else
                Icon(icon, color: const Color(0xFF8BB5B2), size: 29),
              const SizedBox(height: 11),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFD3D9D7),
                  height: 1.5,
                  fontSize: 13,
                ),
              ),
              if (widget.errorMessage != null && widget.onRetry != null) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重啟定位掃描'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF0C17D),
                    side: const BorderSide(color: Color(0xFF8C6943)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StationBeaconMarker extends StatelessWidget {
  const _StationBeaconMarker({
    required this.station,
    required this.isVisible,
    required this.scale,
    required this.pulse,
    required this.fadeDuration,
    required this.onTap,
  });

  final Station station;
  final bool isVisible;
  final double scale;
  final double pulse;
  final Duration fadeDuration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: isVisible ? 1 : 0,
      duration: fadeDuration,
      curve: isVisible ? Curves.easeOutCubic : Curves.easeInCubic,
      child: AnimatedScale(
        scale: isVisible ? scale : scale * 0.72,
        duration: fadeDuration,
        curve: Curves.easeOutCubic,
        child: Semantics(
          button: true,
          label: '進入${station.nameZh}',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('station-marker-${station.id}'),
              onTap: isVisible ? onTap : null,
              borderRadius: BorderRadius.circular(20),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final glowSize = width * (0.24 + pulse * 0.045);
                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        bottom: 31,
                        child: Image.asset(
                          'assets/img/station_expedition/station_beacon.webp',
                          fit: BoxFit.contain,
                          alignment: Alignment.bottomCenter,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.cell_tower_rounded,
                                color: Color(0xFF74CBC6),
                                size: 68,
                              ),
                        ),
                      ),
                      Positioned(
                        top: width * 0.56,
                        child: IgnorePointer(
                          child: Container(
                            width: glowSize,
                            height: glowSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(
                                0xFFBFFFFA,
                              ).withValues(alpha: 0.11 + pulse * 0.17),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF58E4DC,
                                  ).withValues(alpha: 0.28 + pulse * 0.5),
                                  blurRadius: 14 + pulse * 22,
                                  spreadRadius: 1 + pulse * 4,
                                ),
                                BoxShadow(
                                  color: const Color(
                                    0xFFFF9A4D,
                                  ).withValues(alpha: 0.12 + pulse * 0.2),
                                  blurRadius: 12 + pulse * 12,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 2,
                        right: 2,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(7, 5, 7, 6),
                          decoration: BoxDecoration(
                            color: const Color(0xE8191D1D),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0x9A6DBDB7)),
                            boxShadow: const [
                              BoxShadow(color: Colors.black54, blurRadius: 9),
                            ],
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            height: 16,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Text(
                                station.nameZh,
                                maxLines: 1,
                                softWrap: false,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: const Color(0xFFF1D8AE),
                                  fontWeight: FontWeight.w700,
                                  fontSize: width < 95 ? 8.5 : 10.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!isVisible)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              gradient: const LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  Color(0x00A56839),
                                  Color(0xE6A56839),
                                  Color(0x00A56839),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CockpitButton extends StatelessWidget {
  const _CockpitButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xD91B2021),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: Color(0x666CA8A6)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: IconTheme(
              data: const IconThemeData(color: Color(0xFFD4E3E0)),
              child: DefaultTextStyle(
                style: const TextStyle(color: Color(0xFFD4E3E0)),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BeaconVisual {
  _BeaconVisual({
    required this.station,
    required this.layoutSeed,
    required this.xJitter,
    required this.yJitter,
    required this.panoramaOffset,
    required this.isVisible,
  });

  Station station;
  final double layoutSeed;
  final double xJitter;
  final double yJitter;
  final double panoramaOffset;
  bool isVisible;
}

class _StardustStormPainter extends CustomPainter {
  const _StardustStormPainter({
    required this.progress,
    required this.foreground,
  });

  final double progress;
  final bool foreground;

  @override
  void paint(Canvas canvas, Size size) {
    if (!foreground) {
      final horizonPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            const Color(0xFF9C552F).withValues(alpha: 0.08),
            const Color(0xFF754022).withValues(alpha: 0.24),
            const Color(0xFF3D2118).withValues(alpha: 0.13),
            Colors.transparent,
          ],
          stops: const [0, 0.34, 0.58, 0.8, 1],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, horizonPaint);

      for (var band = 0; band < 5; band++) {
        final phase = progress * math.pi * 2 + band * 1.7;
        final y = size.height * (0.48 + band * 0.075) + math.sin(phase) * 18;
        final path = Path()
          ..moveTo(-size.width * 0.2, y)
          ..cubicTo(
            size.width * 0.18,
            y - 28 - band * 4,
            size.width * 0.62,
            y + 24,
            size.width * 1.25,
            y - 8,
          );
        final bandPaint = Paint()
          ..color = const Color(
            0xFFB25F2E,
          ).withValues(alpha: 0.055 + band * 0.018)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 28 + band * 13
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
        canvas.drawPath(path, bandPaint);
      }
    }

    final particleCount = foreground ? 58 : 118;
    for (var i = 0; i < particleCount; i++) {
      final seed = i * 19.731;
      final speed = (foreground ? 0.78 : 0.34) + (i % 9) * 0.045;
      final phase = (progress * speed + seed * 0.013) % 1.0;
      final baseX = ((math.sin(seed) + 1) / 2) * size.width;
      final x =
          (baseX + phase * size.width * 1.35) % (size.width * 1.18) -
          size.width * 0.09;
      final yBias = math.pow((math.cos(seed * 0.67) + 1) / 2, 0.58).toDouble();
      final y =
          size.height * ((foreground ? 0.31 : 0.2) + yBias * 0.59) +
          math.sin(progress * math.pi * 2 + seed) * (foreground ? 22 : 13);
      final length = foreground ? 18.0 + (i % 8) * 5.2 : 7.0 + (i % 7) * 3.2;
      final alpha = foreground ? 0.14 + (i % 5) * 0.032 : 0.1 + (i % 5) * 0.026;
      final paint = Paint()
        ..color =
            (i % 8 == 0 ? const Color(0xFFE7A056) : const Color(0xFFB7774A))
                .withValues(alpha: alpha)
        ..strokeWidth = foreground ? 1.4 + (i % 4) * 0.72 : 0.8 + (i % 4) * 0.45
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(x - length, y + (foreground ? 6 : 2.5)),
        Offset(x, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StardustStormPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.foreground != foreground;
  }
}
