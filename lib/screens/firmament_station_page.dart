import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'dart:ui';

import 'firmament/observatory_page.dart';
import 'firmament/valhalla_page.dart';
import 'firmament/market_place_page.dart';

/// Data model for the revolving cards
class StationModule {
  final String id;
  final String title;
  final IconData icon;

  StationModule({required this.id, required this.title, required this.icon});
}

class FirmamentStationPage extends StatefulWidget {
  const FirmamentStationPage({super.key});

  @override
  State<FirmamentStationPage> createState() => _FirmamentStationPageState();
}

class _FirmamentStationPageState extends State<FirmamentStationPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  double _manualPanAngle = 0.0; // 🌟 記錄使用者滑動產生的旋轉角度

  // Scalable list of modules. You can add more easily.
  final List<StationModule> _modules = [
    // StationModule(
    //   id: 'chat',
    //   title: 'World Chat',
    //   icon: Icons.public_rounded, // 🌟 Example Icon
    // ),
    StationModule(
      id: 'valhalla',
      title: '英靈殿',
      icon: Icons.folder_open_rounded,
    ),
    StationModule(id: 'observatory', title: '地表觀測站', icon: Icons.radar_rounded),
    StationModule(id: 'market', title: '萬國交易所', icon: Icons.store_rounded),
  ];

  @override
  void initState() {
    super.initState();
    // Controls the revolution speed. 40 seconds for one full orbit (slower for massive feel).
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 40),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleCardTap(StationModule module) {
    if (module.id == 'observatory') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const ObservatoryPage()),
      );
    } else if (module.id == 'valhalla') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const ValhallaPage()),
      );
    } else if (module.id == 'market') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const MarketplacePage()),
      );
    } else {
      // 其他尚未實作的圖卡保留原本的提示
      debugPrint("Module tapped: ${module.title}");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Accessing ${module.title}...'),
          backgroundColor: Colors.cyan.shade900,
          duration: const Duration(milliseconds: 1500),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return Scaffold(
      // Dark space background
      backgroundColor: const Color(0xFF050814),
      body: Stack(
        children: [
          // 1. Starry Space Background Painter
          Positioned.fill(
            child: CustomPaint(painter: StarryBackgroundPainter()),
          ),

          // 2. Revolving 3D System with Swipe Gesture
          GestureDetector(
            // 🌟 透過滑動更新手動旋轉角度
            onPanUpdate: (details) {
              setState(() {
                // 調整滑動靈敏度
                _manualPanAngle -= details.delta.dx * 0.008;
              });
            },
            child: Container(
              color: Colors.transparent, // 必須要有顏色才能捕捉全螢幕滑動
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  // Orbit parameters (widened for larger station)
                  final double radiusX = screenSize.width * 0.6;
                  final double radiusY = 90.0;

                  // We use a helper class to sort children by their Z-index
                  List<_RenderItem> renderItems = [];

                  // --- A. Center Space Station (Z-index = 0) ---
                  renderItems.add(
                    _RenderItem(
                      zIndex: 0.0,
                      widget: Align(
                        alignment: Alignment.center,
                        child: Container(
                          // 🌟 放大空間站尺寸，營造巨型壓迫感
                          height: screenSize.width * 1.6,
                          width: screenSize.width * 1.6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.cyanAccent.withOpacity(0.08),
                                blurRadius: 150,
                                spreadRadius: 30,
                              ),
                            ],
                          ),
                          child: Image.asset(
                            'assets/img/firmament_station/firmament_station.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                  );

                  // --- B. Floating Cards (Z-index ranges from -1 to 1) ---
                  for (int i = 0; i < _modules.length; i++) {
                    // 🌟 將自動旋轉與手動滑動角度無縫結合
                    final double baseAngle =
                        (_controller.value * 2 * math.pi) + _manualPanAngle;
                    final double offsetAngle =
                        (2 * math.pi / _modules.length) * i;
                    final double currentAngle = baseAngle + offsetAngle;

                    // 3D coordinates projection
                    final double x = math.cos(currentAngle) * radiusX;
                    final double y = math.sin(currentAngle) * radiusY;
                    final double z = math.sin(currentAngle);

                    // Dynamic scale and opacity based on Z depth
                    final double scale = 0.8 + ((z + 1) / 2) * 0.4;
                    final double opacity = 0.4 + ((z + 1) / 2) * 0.6;

                    renderItems.add(
                      _RenderItem(
                        zIndex: z,
                        widget: Align(
                          alignment: Alignment.center,
                          child: Transform.translate(
                            offset: Offset(x, y),
                            child: Transform.scale(
                              scale: scale,
                              child: Opacity(
                                opacity: opacity,
                                child: _buildHighTechCard(_modules[i]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  // --- C. Sort and Render ---
                  renderItems.sort((a, b) => a.zIndex.compareTo(b.zIndex));

                  return Stack(
                    children: renderItems.map((item) => item.widget).toList(),
                  );
                },
              ),
            ),
          ),

          // 3. UI Overlay (Back button, Header)
          Positioned(
            top: 50,
            left: 16,
            child: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white70),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the individual high-tech sci-fi card UI
  Widget _buildHighTechCard(StationModule module) {
    return GestureDetector(
      onTap: () => _handleCardTap(module),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            width: 100,
            height: 150,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.cyanAccent.withOpacity(0.5),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.cyanAccent.withOpacity(0.2),
                  blurRadius: 15,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 🌟 Center Icon with a subtle cyber glow effect
                Center(
                  child: Icon(
                    module.icon,
                    color: Colors.cyanAccent.withOpacity(0.85),
                    size: 42,
                    shadows: [
                      Shadow(
                        color: Colors.cyanAccent.withOpacity(0.6),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),

                // Futuristic corner accents
                Positioned(top: 4, left: 4, child: _buildCornerPoint()),
                Positioned(bottom: 4, right: 4, child: _buildCornerPoint()),

                // Content Text
                Positioned(
                  bottom: 16,
                  left: 0,
                  right: 0,
                  child: Text(
                    module.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCornerPoint() {
    return Container(
      width: 4,
      height: 4,
      decoration: const BoxDecoration(
        color: Colors.cyanAccent,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Helper class for Z-axis sorting
class _RenderItem {
  final double zIndex;
  final Widget widget;

  _RenderItem({required this.zIndex, required this.widget});
}

/// Custom painter to draw a dynamic starry background
class StarryBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final random = math.Random(42); // Fixed seed for consistent star positions

    for (int i = 0; i < 150; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final radius = random.nextDouble() * 1.5;
      final alpha = random.nextInt(150) + 50;

      paint.color = Colors.white.withAlpha(alpha);
      canvas.drawCircle(Offset(x, y), radius, paint);
    }

    // Add subtle nebula glow
    final Rect rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: size.width,
      height: size.height,
    );
    final Gradient gradient = RadialGradient(
      colors: [const Color(0xFF0F2027).withOpacity(0.4), Colors.transparent],
    );
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
