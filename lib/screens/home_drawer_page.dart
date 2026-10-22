import 'dart:async';
// lib/screens/home_drawer_page.dart
import 'package:flutter/material.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/screens/drawer/guardian_page.dart';
import 'package:near/screens/drawer/information_page.dart';
import 'package:near/screens/drawer/mailbox_page.dart';
import 'package:near/screens/drawer/my_achievements_page.dart';
import 'package:intl/intl.dart';

import '../materials/app_colors.dart';
import '../limited_time_events/core/limited_time_event_manager.dart';
import '../limited_time_events/core/limited_time_event_gate.dart';
import '../limited_time_events/core/limited_time_event_page.dart';
import '../services/achievement_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import 'init/auth_page.dart';
import './drawer/profile_page.dart';
import './drawer/my_houses_page.dart';
import 'drawer/inventory_page.dart';
import 'diary_page.dart';
import 'rv_page.dart';

class HomeDrawerPage extends StatefulWidget {
  const HomeDrawerPage({super.key});

  @override
  State<HomeDrawerPage> createState() => _HomeDrawerPageState();
}

class _HomeDrawerPageState extends State<HomeDrawerPage> {
  bool _isSigningOut = false;

  @override
  Widget build(BuildContext context) {
    final limitedTimeEventManager = LimitedTimeEventManager.instance;
    final runningLimitedTimeEventCount =
        limitedTimeEventManager.activeLimitedTimeEvents.length +
        limitedTimeEventManager.graceLimitedTimeEvents.length;

    return Drawer(
      width: MediaQuery.of(context).size.width * 0.75,
      backgroundColor: AppColors.backgroundDark,
      child: Stack(
        children: [
          // 與主頁一致的細網格背景，維持整個 App 同一套介面語言
          Positioned.fill(child: CustomPaint(painter: _DrawerGridPainter())),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      const Icon(
                        Icons.home_rounded,
                        color: AppColors.primaryBlue,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Near選單',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.titleText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Daily check in button
                  const DailyCheckInButton(),
                  const SizedBox(height: 12),

                  // App Version（終端機讀數風格）
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Text(
                      '[ NEAR ${AppData.app_version} ]',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        letterSpacing: 1.0,
                        color: AppColors.bodyText.withOpacity(0.8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 💡 使用 Expanded 包裹 ListView，將選單卡片變成彈性可滾動區域
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: [
                        LimitedTimeEventCatalogGate(
                          child: Column(
                            children: [
                              _DrawerCard(
                                icon: Icons.radar_rounded,
                                title: '活動訊號',
                                subtitle: runningLimitedTimeEventCount > 0
                                    ? '有 $runningLimitedTimeEventCount 個限時活動正在進行'
                                    : '查看即將開始的限時活動',
                                onTap: () {
                                  Navigator.of(context).pop();
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const LimitedTimeEventPage(),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),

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
                        const SizedBox(height: 10),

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
                        const SizedBox(height: 10),

                        ValueListenableBuilder<bool>(
                          valueListenable: NotificationService.hasUnreadMail,
                          builder: (context, hasUnread, _) {
                            final uid = AppData.stationUser?.uid ?? '';

                            // 這個呼叫具有單例快取與 10 分鐘 TTL。
                            // 反覆開關 Drawer 不會累積 Firestore 讀取。
                            unawaited(
                              NotificationService.ensureUnreadMailStatus(
                                uid: uid,
                              ),
                            );

                            return _DrawerCard(
                              icon: Icons.mail_rounded,
                              title: '信箱',
                              subtitle: '官方公告與私人郵件',
                              titleBadge: hasUnread
                                  ? const _UnreadMailBadge()
                                  : null,
                              onTap: () {
                                Navigator.of(context).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const MailboxPage(),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        const SizedBox(height: 10),

                        _DrawerCard(
                          icon: Icons.airport_shuttle_outlined,
                          title: '我的房車',
                          subtitle: '打造自己的小天地',
                          onTap: () {
                            final user = AppData.stationUser;
                            if (user == null) return;
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => RVPage(
                                  uid: user.uid,
                                  ownerName: user.userName,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),

                        _DrawerCard(
                          icon: Icons.auto_stories_outlined,
                          title: '旅行日記',
                          subtitle: '翻閱在站點留下的片刻',
                          onTap: () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const DiaryPage(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),

                        _DrawerCard(
                          icon: Icons.backpack_rounded,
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
                        const SizedBox(height: 10),

                        _DrawerCard(
                          icon: Icons.star_rounded,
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
                        const SizedBox(height: 10),

                        _DrawerCard(
                          icon: Icons.temple_buddhist_rounded,
                          title: '守護神',
                          subtitle: '檢視自己的守護神',
                          onTap: () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const GuardianPage(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),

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

                  const SizedBox(height: 16),
                  // 登出按鈕：維持系統紅色（危險動作與品牌色分開，不套用琥珀/珊瑚）
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      label: Text(_isSigningOut ? '登出中…' : '登出'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: BorderSide(
                          color: Colors.redAccent.withOpacity(0.3),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4.0), // 統一低圓角
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14.0),
                      ),
                      icon: _isSigningOut
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.redAccent,
                                ),
                              ),
                            )
                          : const Icon(Icons.logout_rounded),
                      onPressed: _isSigningOut
                          ? null
                          : () async {
                              setState(() {
                                _isSigningOut = true;
                              });

                              try {
                                await AuthService.signOut();

                                if (!context.mounted) return;

                                Navigator.of(context).pop();
                                Navigator.of(context).pushAndRemoveUntil(
                                  MaterialPageRoute(
                                    builder: (_) => const AuthPage(),
                                  ),
                                  (route) => false,
                                );
                              } catch (error, stackTrace) {
                                debugPrint('登出失敗：$error');
                                debugPrintStack(stackTrace: stackTrace);

                                if (!mounted) return;
                                setState(() {
                                  _isSigningOut = false;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('登出失敗，請稍後再試。')),
                                );
                              }
                            },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 與主頁一致的細網格背景（不含暗角，抽屜面板較小，暗角容易顯得雜亂）
class _DrawerGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.backgroundDark,
    );

    final gridPaint = Paint()
      ..color = AppColors.bodyText.withOpacity(0.1)
      ..strokeWidth = 0.6;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 選單卡片：終端機面板風格 — 描邊 + 低圓角，取代原本的填色圓角 Card。
class _DrawerCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? titleBadge;

  const _DrawerCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.titleBadge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(0.6),
        borderRadius: BorderRadius.circular(4.0),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.25)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(4.0),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14.0,
              vertical: 12.0,
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4.0),
                    border: Border.all(
                      color: AppColors.primaryBlue.withOpacity(0.4),
                    ),
                  ),
                  child: Icon(icon, size: 20, color: AppColors.primaryBlue),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.titleText,
                              ),
                            ),
                          ),
                          if (titleBadge != null) ...[
                            const SizedBox(width: 8),
                            titleBadge!,
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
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
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.primaryBlue.withOpacity(0.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnreadMailBadge extends StatelessWidget {
  const _UnreadMailBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.accentPink.withOpacity(0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: AppColors.accentPink.withOpacity(0.7),
          width: 1,
        ),
      ),
      child: const Text(
        '有未讀信件',
        maxLines: 1,
        style: TextStyle(
          color: AppColors.accentPink,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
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
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4.0)),
        title: Row(
          children: [
            Icon(
              isSuccess
                  ? Icons.auto_awesome_rounded
                  : Icons.info_outline_rounded,
              color: isSuccess ? AppColors.accentPink : AppColors.primaryBlue,
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          content,
          style: const TextStyle(
            color: AppColors.bodyText,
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
          final limitedRewards = await LimitedTimeEventManager.instance
              .grantDailyCheckInRewards(AppData.stationUser?.uid ?? '');
          if (!mounted) return;
          _showResultDialog(
            title: '簽到成功',
            content:
                '獲得${AppData.CheckInCoin}枚站緣幣'
                '${limitedRewards.isEmpty ? '' : '\n活動素材：${limitedRewards.displayText}'}',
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

    // 與主頁的主要 CTA 同一套樣式：科技藍 → 暖珊瑚漸層 + 發光，低圓角
    return Container(
      width: double.infinity,
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4.0),
        gradient: const LinearGradient(
          colors: [AppColors.primaryBlue, AppColors.accentPink],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: _isLoading
            ? null
            : const [
                BoxShadow(
                  color: AppColors.glowShadow,
                  blurRadius: 12.0,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(4.0),
          onTap: _isLoading ? null : _handleCheckIn,
          child: Center(
            child: _isLoading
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
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.auto_awesome,
                        size: 16,
                        color: AppColors.backgroundDark,
                      ),
                      SizedBox(width: 8),
                      Text(
                        '每日簽到',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.backgroundDark,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
