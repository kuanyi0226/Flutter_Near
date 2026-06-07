// lib/screens/home_drawer_page.dart
import 'package:flutter/material.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/screens/drawer/my_achievements_page.dart';

import '../materials/app_colors.dart';
import '../widgets/my_text.dart';
import '../services/auth_service.dart';
import 'auth_page.dart';
import './drawer/profile_page.dart';
import './drawer/my_houses_page.dart';

class HomeDrawerPage extends StatelessWidget {
  const HomeDrawerPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: MediaQuery.of(context).size.width * 0.75,
      backgroundColor: AppColors.backgroundIvory,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  const Icon(Icons.home, color: AppColors.primaryBlue),
                  const SizedBox(width: 8),
                  MyText.sectionTitle('Near選單'),
                ],
              ),
              const SizedBox(height: 24),

              // 用戶中心 Card
              _DrawerCard(
                icon: Icons.person_rounded,
                title: '用戶中心',
                subtitle: '查看個人資料與設定',
                onTap: () {
                  Navigator.of(context).pop(); // 關掉抽屜就好
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ProfilePage()),
                  );
                },
              ),
              const SizedBox(height: 12),

              _DrawerCard(
                icon: Icons.castle_rounded,
                title: '我的${AppData.house_name}',
                subtitle: '進行次元連結與房產管理',
                onTap: () {
                  Navigator.of(context).pop(); // 先關掉抽屜
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MyHousesPage()),
                  );
                },
              ),
              const SizedBox(height: 12),

              _DrawerCard(
                icon: Icons.castle_rounded,
                title: '榮譽與成就',
                subtitle: '目前的成就達成進度',
                onTap: () {
                  Navigator.of(context).pop(); // 先關掉抽屜
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MyAchievementsPage(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // 更多資訊 Card
              _DrawerCard(
                icon: Icons.info_rounded,
                title: '更多資訊',
                subtitle: '關於Near與使用說明',
                onTap: () {
                  Navigator.of(context).pop();
                },
              ),

              const Spacer(),

              // 登出按鈕
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('登出'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                  ),
                  onPressed: () async {
                    // 先關掉抽屜
                    Navigator.of(context).pop();

                    await AuthService.signOut();

                    if (!context.mounted) return;

                    // 回到 AuthPage（會自動切去登入/註冊頁）
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const AuthPage()),
                      (route) => false,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _DrawerCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: AppColors.primaryBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.titleText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.bodyText,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.bodyText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
