import 'package:flutter/material.dart';
import 'package:near/screens/firmament_station_page.dart';
import 'package:near/widgets/promo_carousel_widget.dart';
import 'dart:ui';
import '../materials/app_colors.dart'; // 確保路徑正確
import './screens/station_selection_page.dart'; // 確保路徑正確
import './screens/home_drawer_page.dart';
import 'screens/workshop_page.dart'; // 引入你的 Drawer 頁面

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundIvory, // 套用新的背景色
      drawer: const HomeDrawerPage(), // ⬅️ 新增這行：將 Drawer 綁定到左側
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ⬅️ 更新的 Top Bar：加入 Menu 按鈕與 App Name
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 使用 Builder 才能拿到正確的 Scaffold context 來打開 Drawer
                  Builder(
                    builder: (context) => IconButton(
                      icon: const Icon(
                        Icons.menu_rounded,
                        color: AppColors.titleText,
                        size: 30,
                      ),
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                      onPressed: () {
                        Scaffold.of(context).openDrawer(); // 打開左側選單
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'near.',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryBlue, // 使用更新後的 fateBlue
                      letterSpacing: -1.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 30),

              // Illustration/Hero Banner
              PromoCarouselWidget(),
              const SizedBox(height: 40),

              // Welcome Text
              const Text(
                '與鄰近的人相遇',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: AppColors.titleText, // 更新為 titleText
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '分享所聞、提問題，或者，只說句Hi',
                style: TextStyle(
                  fontSize: 16,
                  color: AppColors.bodyText, // 更新為 bodyText
                  height: 1.5,
                ),
              ),

              const Spacer(),

              // Call to Action Button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: () {
                    // Navigate to Station Selection Page
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const StationSelectionPage(),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue, // 更新為 fateBlue
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.radar, color: Colors.white),
                      SizedBox(width: 10),
                      Text(
                        '搜尋附近站點',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 個人工作坊 Button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const WorkshopPage(),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(
                      color: AppColors.primaryBlue,
                      width: 2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.build_circle_outlined,
                        color: AppColors.primaryBlue,
                      ),
                      SizedBox(width: 10),
                      Text(
                        '個人工作坊',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Firmament Space Station
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const FirmamentStationPage(),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(
                      color: AppColors.primaryBlue,
                      width: 2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.language, color: AppColors.primaryBlue),
                      SizedBox(width: 10),
                      Text(
                        '蒼穹空間站',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20), // 保持底部的間距
            ],
          ),
        ),
      ),
    );
  }

  /// Builds a beautiful gradient hero banner
  Widget _buildHeroBanner() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        height: 200,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primaryBlue, Color(0xFF8EB5FF)], // 更新為 fateBlue
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            // Soft blur overlay
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(color: Colors.white.withValues(alpha: 0.1)),
              ),
            ),
            // Decorative Icons
            const Positioned(
              top: 30,
              left: 30,
              child: Icon(
                Icons.chat_bubble_rounded,
                color: Colors.white70,
                size: 40,
              ),
            ),
            const Positioned(
              bottom: 40,
              right: 40,
              child: Icon(
                Icons.people_alt_rounded,
                color: Colors.white,
                size: 60,
              ),
            ),
            const Positioned(
              top: 50,
              right: 80,
              child: Icon(
                Icons.favorite_rounded,
                color: AppColors.heartbeatPink,
                size: 30,
              ), // 更新為 heartbeatPink
            ),
          ],
        ),
      ),
    );
  }
}
