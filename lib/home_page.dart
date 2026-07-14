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
      backgroundColor: AppColors.backgroundDark, // 💡 套用符合規範的深色高質感背景
      drawer: const HomeDrawerPage(), // ⬅️ 保持原有邏輯：將 Drawer 綁定到左側
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 24.0,
            vertical: 20.0,
          ), // 💡 採用 design.md 預設 screen padding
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
                        color: AppColors.titleText, // 💡 採用深色模式標題文字顏色
                        size: 30,
                      ),
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                      onPressed: () {
                        Scaffold.of(context).openDrawer(); // 保持打開左側選單邏輯
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'near.',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryBlue, // 💡 採用更新後的科技藍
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
                  color: AppColors.titleText, // 💡 採用深色模式標題文字顏色
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '分享所聞、提問題，或者，只說句Hi',
                style: TextStyle(
                  fontSize: 16,
                  color: AppColors.bodyText, // 💡 採用深色模式內文灰色
                  height: 1.5,
                ),
              ),

              const Spacer(),

              // Call to Action Button - 搜尋附近站點 (主要科技發光按鈕)
              Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    16.0,
                  ), // 💡 依據設計規範，按鈕使用 16.0 圓角
                  boxShadow: const [
                    BoxShadow(
                      color: AppColors.glowShadow, // 💡 加入科技感微光陰影
                      blurRadius: 16.0,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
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
                    backgroundColor: AppColors.primaryBlue, // 💡 採用主要科技藍
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16.0),
                    ),
                    elevation: 0, // 💡 捨棄預設 Material 陰影，使用上面 Container 的自訂發光
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.radar,
                        color: AppColors.backgroundDark,
                      ), // 💡 高對比反白，使用背景深色作為 icon 顏色
                      SizedBox(width: 10),
                      Text(
                        '搜尋附近站點',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.backgroundDark, // 💡 高對比反白文字
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16), // 💡 採用設計規範中的組件間距 (16.0)
              // 個人工作坊 Button (暖色調溫馨外框按鈕)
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
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        16.0,
                      ), // 💡 統一 16.0 圓角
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
                          color: AppColors.primaryBlue, // 💡 採用溫馨粉橘色
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16), // 💡 採用設計規範中的組件間距 (16.0)
              // Firmament Space Station (科技感外框按鈕)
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
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        16.0,
                      ), // 💡 統一 16.0 圓角
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.language,
                        color: AppColors.primaryBlue,
                      ), // 💡 科技藍
                      SizedBox(width: 10),
                      Text(
                        '蒼穹空間站',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBlue, // 💡 科技藍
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
      borderRadius: BorderRadius.circular(20.0), // 💡 依據設計規範，大卡片統一使用 20.0 圓角
      child: Container(
        height: 200,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.primaryBlue,
              Color(0xFF2D3142), // 💡 漸層終點改用深灰藍，降低亮度以契合深色主題
            ],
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
                child: Container(
                  color: Colors.white.withOpacity(0.05),
                ), // 💡 降低白光強度
              ),
            ),
            // Decorative Icons
            const Positioned(
              top: 30,
              left: 30,
              child: Icon(
                Icons.chat_bubble_rounded,
                color: Colors.white60,
                size: 40,
              ),
            ),
            const Positioned(
              bottom: 40,
              right: 40,
              child: Icon(
                Icons.people_alt_rounded,
                color: Colors.white70,
                size: 60,
              ),
            ),
            const Positioned(
              top: 50,
              right: 80,
              child: Icon(
                Icons.favorite_rounded,
                color: AppColors.heartbeatPink, // 💡 採用溫馨暖色調點綴
                size: 30,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
