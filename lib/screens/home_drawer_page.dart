// lib/screens/home_drawer_page.dart
import 'package:flutter/material.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/screens/drawer/information_page.dart';
import 'package:near/screens/drawer/mailbox_page.dart';
import 'package:near/screens/drawer/my_achievements_page.dart';
import 'package:intl/intl.dart';

import '../materials/app_colors.dart';
import '../services/achievement_service.dart';
import '../widgets/my_text.dart';
import '../services/auth_service.dart';
import 'auth_page.dart';
import './drawer/profile_page.dart';
import './drawer/my_houses_page.dart';
import 'drawer/inventory_page.dart';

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

              // Daily check in button
              DailyCheckInButton(),
              const SizedBox(height: 12),

              // App Version
              Padding(
                padding: const EdgeInsets.only(left: 15),
                child: Text(
                  'Near ${AppData.app_version}',
                  style: TextStyle(color: AppColors.textBody),
                ),
              ),
              const SizedBox(height: 12),

              // 用戶中心 Card
              _DrawerCard(
                icon: Icons.person_rounded,
                title: '用戶中心',
                subtitle: '查看個人資料與設定',
                onTap: () {
                  Navigator.of(context).pop();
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
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MyHousesPage()),
                  );
                },
              ),
              const SizedBox(height: 12),

              _DrawerCard(
                icon: Icons.star,
                title: '榮譽與成就',
                subtitle: '目前的成就達成進度',
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MyAchievementsPage(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // 信箱 Card
              _DrawerCard(
                icon: Icons.mail,
                title: '信箱',
                subtitle: '官方公告與私人郵件',
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MailboxPage()),
                  );
                },
              ),

              const SizedBox(height: 12),

              // 背包
              _DrawerCard(
                icon: Icons.backpack_rounded, // 背包圖示
                title: '背包',
                subtitle: '檢視持有的遺物與物資',
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const InventoryPage()),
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
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const InformationPage()),
                  );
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
                  color: AppColors.primaryBlue.withValues(alpha: 0.12),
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

class DailyCheckInButton extends StatefulWidget {
  const DailyCheckInButton({super.key});

  @override
  State<DailyCheckInButton> createState() => _DailyCheckInButtonState();
}

class _DailyCheckInButtonState extends State<DailyCheckInButton> {
  bool _checked = false;
  bool _isLoading = false;

  // Show a custom dialog for check-in results
  void _showResultDialog({
    required String title,
    required String content,
    required bool isSuccess,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey.shade900,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              isSuccess
                  ? Icons.auto_awesome_rounded
                  : Icons.info_outline_rounded,
              color: AppColors.primaryBlue,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          content,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 15,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              '確定',
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCheckIn() async {
    setState(() => _isLoading = true);

    try {
      // Execute check-in logic
      bool isNewlyCheckedIn = await AuthService.performDailyCheckIn();

      if (mounted) {
        if (isNewlyCheckedIn) {
          AchievementService.trackProgress(
            achievementId: 'daily_check_in',
            count: 1,
          );
          _showResultDialog(
            title: '簽到成功',
            content: '獲得${AppData.CheckInCoin}枚站緣幣',
            isSuccess: true,
          );
        } else {
          _showResultDialog(
            title: '溫馨提示',
            content: '今日已經簽到過了，明天再來吧！',
            isSuccess: false,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        _showResultDialog(
          title: '發生錯誤',
          content: '無法連線至伺服器，請稍後再試。',
          isSuccess: false,
        );
      }
    } finally {
      if (mounted) {
        // Ensure local state hides the button immediately after action
        setState(() {
          _isLoading = false;
          _checked = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String today = DateFormat('yyyyMMdd').format(DateTime.now());

    // Completely hide the button if already checked in today
    if (today == AppData.checkinDate || _checked) {
      return const SizedBox.shrink();
    }

    return ElevatedButton.icon(
      onPressed: _isLoading ? null : _handleCheckIn,
      label: _isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            )
          : const Text(
              '每日簽到',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        elevation: 2,
      ),
    );
  }
}
