import 'package:flutter/material.dart';
import 'package:near/screens/firmament_station_page.dart';
import 'package:near/widgets/promo_carousel_widget.dart';
import '../materials/app_colors.dart'; // 顏色統一從這裡來，詳見 design.md
import './screens/station_selection_page.dart'; // 確保路徑正確
import './screens/home_drawer_page.dart';
import 'screens/workshop_page.dart'; // 引入你的 Drawer 頁面

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      drawer: const HomeDrawerPage(), // ⬅️ 保持原有邏輯：將 Drawer 綁定到左側
      body: Stack(
        children: [
          // 背景：細網格 + 暗角，營造終端機介面的氛圍
          Positioned.fill(
            child: CustomPaint(painter: _BackgroundGridPainter()),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 24.0,
                vertical: 20.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Top Bar：Menu + App Name + 訊號狀態 ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Builder(
                        builder: (context) => IconButton(
                          icon: const Icon(
                            Icons.menu_rounded,
                            color: AppColors.primaryBlue,
                            size: 30,
                          ),
                          padding: EdgeInsets.zero,
                          alignment: Alignment.centerLeft,
                          onPressed: () {
                            Scaffold.of(context).openDrawer();
                          },
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        'near.',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primaryBlue,
                          letterSpacing: -1.0,
                        ),
                      ),
                      const Spacer(),
                      // 右上角的訊號狀態燈，暗示「介面正在運作」
                      const _PulsingDot(
                        color: Color.fromARGB(255, 94, 164, 54),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'ONLINE',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          letterSpacing: 1.5,
                          color: AppColors.primaryBlue.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // ── Illustration / Hero Banner ──
                  _HudFrame(
                    color: AppColors.primaryBlue,
                    child: PromoCarouselWidget(),
                  ),
                  const SizedBox(height: 40),

                  // ── Welcome Text ──
                  const Text(
                    '與鄰近的人相遇',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: AppColors.titleText,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '分享所聞、提問題，或者，只說句Hi',
                    style: TextStyle(
                      fontSize: 16,
                      color: AppColors.bodyText,
                      height: 1.5,
                    ),
                  ),

                  const Spacer(),

                  // ── Call to Action Button - 搜尋附近站點（主要按鈕）──
                  _PrimaryGlowButton(
                    icon: Icons.radar,
                    label: '搜尋附近站點',
                    onPressed: () {
                      Navigator.push(
                        context,
                        PageRouteBuilder<void>(
                          transitionDuration: const Duration(milliseconds: 220),
                          reverseTransitionDuration: Duration.zero,
                          pageBuilder:
                              (context, animation, secondaryAnimation) =>
                                  const StationSelectionPage(),
                          transitionsBuilder:
                              (context, animation, secondaryAnimation, child) {
                                return FadeTransition(
                                  opacity: CurvedAnimation(
                                    parent: animation,
                                    curve: Curves.easeOut,
                                  ),
                                  child: child,
                                );
                              },
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // ── 個人工作坊 Button（終端機外框按鈕）──
                  _TerminalActionButton(
                    tag: 'WKS',
                    icon: Icons.construction_rounded,
                    label: '個人工作坊',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const WorkshopPage(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // ── 蒼穹空間站（終端機外框按鈕）──
                  _TerminalActionButton(
                    tag: 'FSS',
                    icon: Icons.satellite_alt_rounded,
                    label: '蒼穹空間站',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const FirmamentStationPage(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 背景：細網格線 + 四角暗角
/// 網格線刻意用 bodyText 的科技灰藍調，不額外定義新色碼。
class _BackgroundGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.backgroundDark,
    );

    final gridPaint = Paint()
      ..color = AppColors.bodyText.withOpacity(0.12)
      ..strokeWidth = 0.6;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final vignette = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.1,
        colors: [Colors.transparent, Colors.black.withOpacity(0.55)],
        stops: const [0.55, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// HUD 觀景窗外框：四角描邊 + 半透明底板，用來包裹 PromoCarouselWidget，
/// 讓輪播看起來像是監視器的即時畫面。
class _HudFrame extends StatelessWidget {
  final Widget child;
  final Color color;

  const _HudFrame({required this.child, this.color = AppColors.primaryBlue});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(0.4),
        border: Border.all(color: color.withOpacity(0.4), width: 1),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRect(child: child),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _CornerBracketsPainter(color)),
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  final Color color;
  _CornerBracketsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const len = 16.0;

    canvas.drawLine(const Offset(0, 0), const Offset(len, 0), paint);
    canvas.drawLine(const Offset(0, 0), const Offset(0, len), paint);

    canvas.drawLine(Offset(size.width, 0), Offset(size.width - len, 0), paint);
    canvas.drawLine(Offset(size.width, 0), Offset(size.width, len), paint);

    canvas.drawLine(Offset(0, size.height), Offset(len, size.height), paint);
    canvas.drawLine(
      Offset(0, size.height),
      Offset(0, size.height - len),
      paint,
    );

    canvas.drawLine(
      Offset(size.width, size.height),
      Offset(size.width - len, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width, size.height),
      Offset(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 緩慢呼吸的狀態燈，整個頁面唯一的動畫元素，代表「介面仍在運作」。
class _PulsingDot extends StatefulWidget {
  final Color color;
  const _PulsingDot({this.color = AppColors.primaryBlue});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.3,
        end: 1.0,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color,
          boxShadow: [
            BoxShadow(
              color: widget.color.withOpacity(0.8),
              blurRadius: 6,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}

/// 主要 CTA：科技藍 → 暖珊瑚漸層 + 發光
class _PrimaryGlowButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _PrimaryGlowButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4.0), // 低圓角，維持終端機的機械感
        gradient: const LinearGradient(
          colors: [AppColors.primaryBlue, AppColors.accentPink],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.glowShadow,
            blurRadius: 20.0,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(4.0),
          onTap: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: AppColors.backgroundDark, size: 22),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: AppColors.backgroundDark,
                ),
              ),
              const SizedBox(width: 10),
              const _PulsingDot(color: AppColors.backgroundDark),
            ],
          ),
        ),
      ),
    );
  }
}

/// 次要按鈕：終端機外框樣式，帶有指令標籤
class _TerminalActionButton extends StatelessWidget {
  final String tag;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _TerminalActionButton({
    required this.tag,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.cardBackground.withOpacity(0.5),
          side: BorderSide(
            color: AppColors.primaryBlue.withOpacity(0.55),
            width: 1.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4.0),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(0.5),
                ),
              ),
              child: Text(
                tag,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Icon(icon, color: AppColors.primaryBlue, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.titleText,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.primaryBlue.withOpacity(0.5),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
