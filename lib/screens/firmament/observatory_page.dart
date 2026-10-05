// ============================================================================
// observatory_page.dart
// ============================================================================

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

import '../../classes/station.dart';
import '../../services/crash_reporting_service.dart';
import '../../services/firmament_service.dart';
import '../../services/station_service.dart';

// ============================================================================
// 3D Math & Projections for Macro View
// ============================================================================

vm.Vector3 latLonToVector3(double latDeg, double lonDeg, double radius) {
  final double lat = latDeg * math.pi / 180.0;
  final double lon = lonDeg * math.pi / 180.0;
  final double x = radius * math.cos(lat) * math.sin(lon);
  final double y = radius * math.sin(lat);
  final double z = radius * math.cos(lat) * math.cos(lon);
  return vm.Vector3(x, y, z);
}

double computeEarthRadius(Size size, double scale) {
  final double minDim = math.min(size.width, size.height);
  final double base = minDim * 0.15;
  final double clampedScale = scale.clamp(1.0, 3.0);
  final double radius = base * clampedScale;
  final double maxRadius = minDim / 2 - 16;
  return radius > maxRadius ? maxRadius : radius;
}

// ============================================================================
// Simplified Continent Outlines for 3D Globe View
// ============================================================================
const List<List<List<double>>> kContinentOutlines = [
  // Taiwan
  [
    [25.3, 121.5],
    [24.0, 120.3],
    [22.0, 120.7],
    [22.0, 121.0],
    [24.0, 121.8],
    [25.3, 121.5],
  ],
  // North America
  [
    [71, -156],
    [60, -140],
    [49, -125],
    [32, -117],
    [25, -97],
    [30, -81],
    [45, -67],
    [60, -65],
    [71, -70],
    [71, -156],
  ],
  // South America
  [
    [12, -72],
    [5, -77],
    [-18, -70],
    [-33, -71],
    [-55, -68],
    [-34, -58],
    [-23, -43],
    [-3, -40],
    [5, -52],
    [12, -72],
  ],
  // Africa
  [
    [37, -6],
    [35, 10],
    [31, 32],
    [12, 43],
    [-1, 42],
    [-26, 33],
    [-34, 19],
    [-17, 12],
    [4, 9],
    [15, -17],
    [37, -6],
  ],
  // Europe
  [
    [71, 25],
    [60, 30],
    [55, 38],
    [45, 29],
    [37, 23],
    [40, 15],
    [45, 9],
    [50, 0],
    [58, 5],
    [71, 25],
  ],
  // Asia
  [
    [77, 104],
    [70, 160],
    [55, 163],
    [40, 140],
    [35, 129],
    [22, 113],
    [8, 98],
    [20, 73],
    [35, 61],
    [45, 48],
    [55, 50],
    [70, 60],
    [77, 104],
  ],
  // Australia
  [
    [-11, 131],
    [-12, 142],
    [-27, 153],
    [-38, 147],
    [-35, 138],
    [-32, 115],
    [-20, 113],
    [-11, 131],
  ],
];

// ============================================================================
// Main Page
// ============================================================================

class ObservatoryPage extends StatefulWidget {
  const ObservatoryPage({super.key});

  @override
  State<ObservatoryPage> createState() => _ObservatoryPageState();
}

class _ObservatoryPageState extends State<ObservatoryPage>
    with SingleTickerProviderStateMixin {
  static const String _openFreeMapStyleUrl =
      'https://tiles.openfreemap.org/styles/dark';

  List<Station> _stations = [];
  bool _loading = true;

  // View State Variables
  bool _is3DView = false;
  Station? _selectedStation;
  late final AnimationController _pulseController;
  late final Future<Style?> _mapStyle;
  final MapController _mapController = MapController();

  // 2D Map State
  double _mapZoom = 7.5;
  LatLng _mapCenter = const LatLng(23.5, 121.0);
  Key _mapKey = UniqueKey();

  // 3D Globe State
  double _globeScale = 1.0;
  double _gestureBaseScale = 1.0;
  double _rotationX = 23.5 * math.pi / 180.0;
  double _rotationY = -121.0 * math.pi / 180.0;
  static const double _maxRotationX = 1.45;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    _mapStyle = _loadMapStyle();

    _loadData();
  }

  Future<Style?> _loadMapStyle() async {
    try {
      return await StyleReader(uri: _openFreeMapStyleUrl).read();
    } catch (error, stackTrace) {
      debugPrint('Error loading observatory map style: $error');
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'observatory',
        operation: 'load_map_style',
      );
      return null;
    }
  }

  Future<void> _loadData() async {
    try {
      await StationService.ensureLoaded();
      List<Station> stations = await FirmamentService.getVisitedStations();

      if (mounted) {
        setState(() {
          _stations = stations;
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading stations: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  // --- 3D Globe Gesture Handlers ---
  void _onScaleStart(ScaleStartDetails details) {
    _gestureBaseScale = _globeScale;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    setState(() {
      _globeScale = (_gestureBaseScale * details.scale).clamp(0.5, 3.0);
      const double sensitivity = 0.005;

      _rotationY += details.focalPointDelta.dx * sensitivity;
      _rotationX -= details.focalPointDelta.dy * sensitivity;
      _rotationX = _rotationX.clamp(-_maxRotationX, _maxRotationX);

      // Transition from 3D Globe -> 2D Map
      if (_globeScale >= 2.5) {
        _is3DView = false;
        _mapZoom = 4.5;
        _mapCenter = LatLng(
          _rotationX * 180.0 / math.pi,
          -_rotationY * 180.0 / math.pi,
        );
        _mapKey = UniqueKey();
      }
    });
  }

  void _onGlobeTapUp(TapUpDetails details, Size size) {
    Station? hitStation;
    double bestDistance = double.infinity;
    final Offset center = size.center(Offset.zero);
    final double radius = computeEarthRadius(size, _globeScale);
    final vm.Matrix4 rot = vm.Matrix4.identity()
      ..rotateX(_rotationX)
      ..rotateY(_rotationY);

    for (final station in _stations) {
      final vm.Vector3 point = latLonToVector3(
        station.lat,
        station.lon,
        radius,
      );
      final vm.Vector3 transformed = rot.transform3(point);

      if (transformed.z <= 0) continue;

      final Offset pos = Offset(
        center.dx + transformed.x,
        center.dy - transformed.y,
      );
      final double distance = (pos - details.localPosition).distance;

      // Increased hit radius slightly to make tapping on the 3D globe more forgiving
      if (distance < 35.0 && distance < bestDistance) {
        bestDistance = distance;
        hitStation = station;
      }
    }

    if (hitStation != null) {
      setState(() => _selectedStation = hitStation);
    } else {
      setState(() => _selectedStation = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF030A12),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.cyanAccent),
            )
          : Stack(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 600),
                  child: _is3DView ? _build3DGlobe() : _buildFlutterMap(),
                ),

                Positioned(
                  top: 50,
                  left: 16,
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new,
                      color: Colors.white70,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _build3DGlobe() {
    return LayoutBuilder(
      key: const ValueKey('globe_view'),
      builder: (context, constraints) {
        final Size size = constraints.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onTapUp: (details) => _onGlobeTapUp(details, size),
          child: RepaintBoundary(
            child: SizedBox.expand(
              child: CustomPaint(
                isComplex: true,
                painter: EarthMistPainter(
                  stations: _stations,
                  rotationX: _rotationX,
                  rotationY: _rotationY,
                  scale: _globeScale,
                  pulse: _pulseController,
                  selectedStation: _selectedStation,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFlutterMap() {
    return FlutterMap(
      key: _mapKey,
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _mapCenter,
        initialZoom: _mapZoom,
        minZoom: 2.0,
        maxZoom: 18.0,
        // Locks North to the top to prevent rotation disorientation
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: (tapPosition, point) {
          if (_selectedStation != null) {
            setState(() => _selectedStation = null);
          }
        },
        onPositionChanged: (camera, hasGesture) {
          final double? currentZoom = camera.zoom;
          final LatLng? currentCenter = camera.center;

          if (hasGesture &&
              currentZoom != null &&
              currentZoom <= 3.5 &&
              currentCenter != null) {
            setState(() {
              _is3DView = true;
              _globeScale = 2.0;
              _rotationX = currentCenter.latitude * math.pi / 180.0;
              _rotationY = -currentCenter.longitude * math.pi / 180.0;
            });
          }
        },
      ),
      children: [
        FutureBuilder<Style?>(
          future: _mapStyle,
          builder: (context, snapshot) {
            final style = snapshot.data;
            if (style == null) return const SizedBox.shrink();

            return VectorTileLayer(
              theme: style.theme,
              sprites: style.sprites,
              tileProviders: style.providers,
            );
          },
        ),

        // The New Dynamic Stardust Mist Overlay Layer[cite: 18]
        MistOverlayLayer(stations: _stations, pulse: _pulseController),

        // Markers layer[cite: 18]
        MarkerLayer(
          markers: _stations
              .map((station) => _buildStationMarker(station))
              .toList(),
        ),

        RichAttributionWidget(
          attributions: [
            TextSourceAttribution(
              'OpenFreeMap',
              onTap: () => launchUrl(Uri.parse('https://openfreemap.org')),
            ),
            TextSourceAttribution(
              '© OpenStreetMap contributors',
              onTap: () => launchUrl(
                Uri.parse('https://www.openstreetmap.org/copyright'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Marker _buildStationMarker(Station station) {
    final bool isSelected = _selectedStation?.id == station.id;

    return Marker(
      point: LatLng(station.lat, station.lon),
      // Keep width/height large enough for the name tag
      width: 250,
      height: 150,
      alignment: Alignment.center,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 🌟 修正點擊誤判：將 GestureDetector 只包在「發光核心」上[cite: 7]
          // 這個 Container 會作為點擊的熱區 (約 45x45 大小)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _selectedStation = isSelected ? null : station;
              });
            },
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final double pulseT =
                    (math.sin(_pulseController.value * 2 * math.pi) + 1) / 2;
                return Container(
                  width: 45, // 確保熱區足夠手指點擊
                  height: 45,
                  alignment: Alignment.center,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 6 + (8 * pulseT),
                        height: 6 + (8 * pulseT),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.cyanAccent.withOpacity(0.35),
                        ),
                      ),
                      Container(
                        width: 3.5,
                        height: 3.5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.cyanAccent.withOpacity(0.9),
                              blurRadius: 5,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Name Tag Popup
          if (isSelected)
            Positioned(
              bottom: 85,
              child: IgnorePointer(
                // 防止標籤擋住其他站點的點擊
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: value,
                      child: Opacity(
                        opacity: value.clamp(0.0, 1.0),
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF021014).withOpacity(0.85),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.cyanAccent.withOpacity(0.6),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.cyanAccent.withOpacity(0.2),
                          blurRadius: 5,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'TARGET LOCATED',
                          style: TextStyle(
                            color: Colors.cyanAccent.withOpacity(0.7),
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2.0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          station.nameZh,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// 🌟 New: Dynamic Stardust Mist Layer for 2D Map
// ============================================================================
class MistOverlayLayer extends StatelessWidget {
  final List<Station> stations;
  final Animation<double> pulse;

  const MistOverlayLayer({
    super.key,
    required this.stations,
    required this.pulse,
  });

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, child) {
        return CustomPaint(
          size: Size(camera.size.x, camera.size.y),
          painter: _MistOverlayPainter(
            camera: camera,
            stations: stations,
            pulseT: pulse.value,
          ),
        );
      },
    );
  }
}

class _MistOverlayPainter extends CustomPainter {
  final MapCamera camera;
  final List<Station> stations;
  final double pulseT;

  _MistOverlayPainter({
    required this.camera,
    required this.stations,
    required this.pulseT,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 開啟混合圖層[cite: 18]
    canvas.saveLayer(rect, Paint());

    // 🌟 修改處 2：整體不要那麼黑，改用深邃的星空藍，且利用高不透明度(0.92)將彩色底圖壓暗成黑色街景
    canvas.drawColor(
      const ui.Color.fromARGB(255, 0, 0, 0).withOpacity(0.92),
      BlendMode.srcOver,
    );

    final double pulseSin = (math.sin(pulseT * 2 * math.pi) + 1) / 2;

    // FlutterMap 每縮放一級 (Zoom - 1)，地理面積會變成原本的一半 (2 的次方)[cite: 18]
    final double scaleFactor = math.pow(2, camera.zoom - 13).toDouble();

    // 在每個站點的螢幕座標上「挖洞」，透出底層的彩色街道
    for (final s in stations) {
      final math.Point pt = camera.latLngToScreenPoint(LatLng(s.lat, s.lon));
      final offset = Offset(pt.x.toDouble(), pt.y.toDouble());

      // 🌟 修改處 3：擴大淨化範圍，讓彩色地圖透出來的面積更廣、更有成就感
      // clamp(60.0, 350.0) 確保縮到最小也有 60px，放大時有 350px 的廣闊淨化區
      final double baseRadius = (65.0 * scaleFactor).clamp(25.0, 120.0);

      // 加上呼吸燈的微幅變化[cite: 18]
      final double dynamicRadius = baseRadius + (15.0 * pulseSin);

      final Paint clearPaint = Paint()
        ..blendMode = BlendMode.dstOut
        ..shader = ui.Gradient.radial(
          offset,
          dynamicRadius,
          [Colors.black.withOpacity(1.0), Colors.black.withOpacity(0.0)],
          [0.1, 1.0],
        );

      canvas.drawCircle(offset, dynamicRadius, clearPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MistOverlayPainter oldDelegate) => true;
}

// ============================================================================
// 3D Globe Painter
// ============================================================================

class EarthMistPainter extends CustomPainter {
  final List<Station> stations;
  final double rotationX;
  final double rotationY;
  final double scale;
  final Animation<double> pulse;
  final Station? selectedStation;

  EarthMistPainter({
    required this.stations,
    required this.rotationX,
    required this.rotationY,
    required this.scale,
    required this.pulse,
    this.selectedStation,
  }) : super(repaint: pulse);

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = computeEarthRadius(size, scale);
    final vm.Matrix4 rot = vm.Matrix4.identity()
      ..rotateX(rotationX)
      ..rotateY(rotationY);

    _drawSphere(canvas, center, radius);
    _drawContinents(canvas, center, radius, rot);
    _drawStations(canvas, center, radius, rot);
  }

  void _drawSphere(Canvas canvas, Offset center, double radius) {
    final Paint spherePaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFF000000), Color(0xFF000C0E), Color(0xFF001518)],
        stops: [0.0, 0.8, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, spherePaint);

    final Paint glowPaint = Paint()
      ..color = Colors.cyanAccent.withOpacity(0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 14);
    canvas.drawCircle(center, radius, glowPaint);
  }

  Offset? _project(
    double latDeg,
    double lonDeg,
    Offset center,
    double radius,
    vm.Matrix4 rot,
  ) {
    final vm.Vector3 point = latLonToVector3(latDeg, lonDeg, radius);
    final vm.Vector3 t = rot.transform3(point);
    if (t.z <= 0) return null;
    return Offset(center.dx + t.x, center.dy - t.y);
  }

  void _drawContinents(
    Canvas canvas,
    Offset center,
    double radius,
    vm.Matrix4 rot,
  ) {
    final Paint outlinePaint = Paint()
      ..color = Colors.cyanAccent.withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final polygon in kContinentOutlines) {
      final ui.Path path = ui.Path();
      bool started = false;
      for (final vertex in polygon) {
        final Offset? p = _project(vertex[0], vertex[1], center, radius, rot);
        if (p == null) {
          started = false;
          continue;
        }
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(path, outlinePaint);
    }
  }

  void _drawStations(
    Canvas canvas,
    Offset center,
    double radius,
    vm.Matrix4 rot,
  ) {
    final double pulseT = (math.sin(pulse.value * 2 * math.pi) + 1) / 2;

    for (final station in stations) {
      final vm.Vector3 point = latLonToVector3(
        station.lat,
        station.lon,
        radius,
      );
      final vm.Vector3 transformed = rot.transform3(point);

      if (transformed.z <= 0) continue;

      final double depth = (transformed.z / radius).clamp(0.25, 1.0);
      final Offset pos = Offset(
        center.dx + transformed.x,
        center.dy - transformed.y,
      );

      final double haloRadius = 18.0 * depth * (0.6 + 0.5 * pulseT);

      // Render glowing dot
      canvas.drawCircle(
        pos,
        haloRadius,
        Paint()
          ..color = Colors.cyanAccent.withOpacity(0.35 * depth)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, haloRadius * 0.5),
      );
      canvas.drawCircle(
        pos,
        3.0 * depth,
        Paint()..color = Colors.white.withOpacity(0.95 * depth),
      );

      // Draw simple text label if selected on the 3D globe
      if (selectedStation?.id == station.id) {
        final textSpan = TextSpan(
          text: station.nameZh,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        );
        final textPainter = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(pos.dx - (textPainter.width / 2), pos.dy - 30),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant EarthMistPainter oldDelegate) => true;
}
