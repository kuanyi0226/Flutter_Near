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
      backgroundColor: AppColors.backgroundDark, // 💡 改用符合規範的深色高質感背景[cite: 35]
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            20,
            20,
            20,
            24,
          ), // 💡 微調符合設計規範邊距[cite: 35]
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  const Icon(
                    Icons.home,
                    color: AppColors.primaryBlue,
                  ), // 💡 採用科技藍[cite: 35]
                  const SizedBox(width: 8),
                  const Text(
                    'Near選單',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.titleText, // 💡 採用標題文字顏色[cite: 35]
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Daily check in button
              const DailyCheckInButton(),
              const SizedBox(height: 12),

              // App Version
              Padding(
                padding: const EdgeInsets.only(left: 15),
                child: Text(
                  'Near ${AppData.app_version}',
                  style: const TextStyle(
                    color: AppColors.bodyText,
                  ), // 💡 採用內文灰色[cite: 35]
                ),
              ),
              const SizedBox(height: 12),

              // 💡 關鍵修正：使用 Expanded 包裹 ListView，將選單卡片變成彈性可滾動區域
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true, // 💡 允許在剩餘空間內自適應高度
                  children: [
                    // 用戶中心 Card[cite: 35]
                    _DrawerCard(
                      icon: Icons.person_rounded,
                      title: '用戶中心',
                      subtitle: '查看個人資料與設定',
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ProfilePage(),
                          ),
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
                          MaterialPageRoute(
                            builder: (_) => const MyHousesPage(),
                          ),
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

                    // 信箱 Card[cite: 35]
                    _DrawerCard(
                      icon: Icons.mail,
                      title: '信箱',
                      subtitle: '官方公告與私人郵件',
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MailboxPage(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // 背包[cite: 35]
                    _DrawerCard(
                      icon: Icons.backpack_rounded, // 背包圖示[cite: 35]
                      title: '背包',
                      subtitle: '檢視持有的遺物與物資',
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const InventoryPage(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // 更多資訊 Card[cite: 35]
                    _DrawerCard(
                      icon: Icons.info_rounded,
                      title: '更多資訊',
                      subtitle: '關於Near與使用說明',
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const InformationPage(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16), // 💡 給可滾動區域與底部按鈕留點呼吸空間
              // 登出按鈕[cite: 35]
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('登出'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: BorderSide(
                      color: Colors.redAccent.withOpacity(0.3),
                    ), // 💡 在深色背景中不過於刺眼[cite: 35]
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        16.0,
                      ), // 💡 採用溫馨 16.0 圓角[cite: 35]
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14.0),
                  ),
                  onPressed: () async {
                    // 先關掉抽屜[cite: 35]
                    Navigator.of(context).pop();

                    await AuthService.signOut();

                    if (!context.mounted) return;

                    // 回到 AuthPage（會自動切去登入/註冊頁）[cite: 35]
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

// ============================================================================
// 以下的 _DrawerCard 與 DailyCheckInButton 實作維持原樣（不作任何改動）
// ============================================================================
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
      color: AppColors.cardBackground, // 💡 改用規範中的 cardBackground[cite: 35]
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          20.0,
        ), // 💡 依據設計規範大卡片統一使用 20.0 圓角[cite: 35]
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20.0), // 💡 保持圓角觸控回饋[cite: 35]
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(
                    0.12,
                  ), // 💡 採用半透明科技藍背景[cite: 35]
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Icon(icon, size: 20, color: AppColors.primaryBlue),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.titleText, // 💡 採用標題文字顏色[cite: 35]
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.bodyText, // 💡 採用內文灰色[cite: 35]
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

  void _showResultDialog({
    required String title,
    required String content,
    required bool isSuccess,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground, // 💡 改用與卡片同色系的深色背景[cite: 35]
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.0),
        ), // 💡 統一使用 20.0 圓角[cite: 35]
        title: Row(
          children: [
            Icon(
              isSuccess
                  ? Icons.auto_awesome_rounded
                  : Icons.info_outline_rounded,
              color: isSuccess
                  ? AppColors.accentPink
                  : AppColors.primaryBlue, // 💡 成功改用溫馨粉色[cite: 35]
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.titleText, // 💡 採用標題白[cite: 35]
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          content,
          style: const TextStyle(
            color: AppColors.bodyText, // 💡 採用內文灰[cite: 35]
            fontSize: 15,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(foregroundColor: AppColors.primaryBlue),
            child: const Text(
              '確定',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCheckIn() async {
    setState(() => _isLoading = true);

    try {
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

    // 💡 設計規範：簽到按鈕改為具備科技發光感 (Glow) 與溫馨圓角[cite: 35]
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.0), // 💡 採用 16.0 圓角[cite: 35]
        boxShadow: _isLoading
            ? null
            : const [
                BoxShadow(
                  color: AppColors.glowShadow, // 💡 科技藍微光[cite: 35]
                  blurRadius: 12.0,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: ElevatedButton.icon(
        onPressed: _isLoading ? null : _handleCheckIn,
        label: _isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.backgroundDark,
                  ),
                ),
              )
            : const Text(
                '每日簽到',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14, // 💡 微調字型大小（原 15 改為 14）避開水平擠壓
                ),
              ),
        icon: _isLoading
            ? const SizedBox.shrink()
            : const Icon(Icons.auto_awesome, size: 16), // 💡 微調圖示大小（原 18 改為 16）
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryBlue, // 💡 採用主要科技藍[cite: 35]
          foregroundColor: AppColors.backgroundDark, // 💡 高對比反白文字[cite: 35]
          elevation: 0,
          // 💡 改由內部 padding 決定高度，確保文字跟圖示上下有足夠空間，絕不切字
          padding: const EdgeInsets.symmetric(vertical: 12.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.0),
          ),
        ),
      ),
    );
  }
}
