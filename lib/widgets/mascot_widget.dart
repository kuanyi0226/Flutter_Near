// lib/widgets/mascot_widget.dart

import 'dart:async'; // 🛡️ 新增：為了使用 Timer
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/achievement_service.dart';
import '../services/auth_service.dart';
import '../services/mascot_service.dart';
import '../materials/app_data.dart';
import '../materials/app_colors.dart';

class MascotWidget extends StatefulWidget {
  final String stationId;

  const MascotWidget({super.key, required this.stationId});

  @override
  State<MascotWidget> createState() => _MascotWidgetState();
}

class _MascotWidgetState extends State<MascotWidget>
    with SingleTickerProviderStateMixin {
  late MascotService _mascotService;
  late AnimationController _breathingController;
  late Animation<double> _breathingAnimation;

  bool _isFeeding = false; // Lock the feeding button
  Timer? _migrationTimer; // 🛡️ 新增：用來倒數冷卻時間的計時器

  @override
  void initState() {
    super.initState();
    _mascotService = MascotService(stationId: widget.stationId);

    // Continuous breathing loop for the ethereal light spirit
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _breathingAnimation = Tween<double>(begin: 0.90, end: 1.10).animate(
      CurvedAnimation(parent: _breathingController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _migrationTimer?.cancel(); // 🛡️ 新增：離開頁面時務必取消計時器，避免內存洩漏
    _breathingController.dispose();
    super.dispose();
  }

  // Generates a layered color palette based on daily energy count
  List<Color> _getMascotColors(int dailyCount) {
    if (dailyCount >= AppData.MascotFullLimit) {
      // Fully energized rainbow state
      return [
        Colors.purpleAccent,
        Colors.cyanAccent,
        Colors.yellowAccent,
        Colors.pinkAccent,
        Colors.purpleAccent,
      ];
    } else if (dailyCount > 0) {
      // Growing state
      return [Colors.blueAccent, Colors.greenAccent];
    }
    // Starving / Empty state
    return [Colors.redAccent, Colors.deepOrangeAccent];
  }

  // Helper widget to build the reward rule items cleanly
  Widget _buildRewardRule(String text, bool isActivated) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isActivated
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: isActivated ? Colors.cyan : Colors.grey.shade400,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: isActivated ? Colors.black87 : Colors.grey.shade600,
                fontWeight: isActivated ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = AppData.stationUser?.uid ?? 'unknown';

    return StreamBuilder<DocumentSnapshot>(
      stream: _mascotService.streamMascot(),
      builder: (context, snapshot) {
        int dailyFeedCount = 0;
        int totalFeeds = 0;
        bool hasFedToday = false;

        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          totalFeeds = data['totalFeeds'] ?? 0;

          // The Lazy Reset Logic
          final lastFeedDate = data['lastFeedDate'] ?? '';
          if (lastFeedDate == _mascotService.todayString) {
            dailyFeedCount = data['dailyFeeds'] ?? 0;
            List<dynamic> fedUsers = data['fedUsers'] ?? [];
            hasFedToday = fedUsers.contains(currentUserId);
          } else {
            dailyFeedCount = 0;
            hasFedToday = false;
          }

          // Check migration end time (Cooldown state)
          final Timestamp? migrationStamp = data['migrationEndTime'];
          if (migrationStamp != null) {
            final DateTime endTime = migrationStamp.toDate();
            final DateTime now = DateTime.now();

            if (endTime.isAfter(now)) {
              // 🛡️ 新增邏輯：計算剩餘時間，並設定 Timer 強制畫面在時間到時更新
              _migrationTimer?.cancel(); // 先取消舊的計時器
              final durationRemaining = endTime.difference(now);

              _migrationTimer = Timer(durationRemaining, () {
                if (mounted) {
                  setState(() {}); // 時間一到，主動觸發畫面重繪
                }
              });

              // If still migrating, return the wandering UI directly
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.auto_awesome,
                    size: 60,
                    color: Colors.purpleAccent,
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    '✨ 光精靈旅行中 ✨',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.purpleAccent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '牠帶著這裡的祝福前往附近的站點了\n大約一分鐘後歸來...',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, height: 1.5),
                  ),
                ],
              );
            }
          }
        }

        final colors = _getMascotColors(dailyFeedCount);
        bool buffActive = dailyFeedCount >= AppData.MascotFullLimit;

        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Historical tracking header
            Text(
              '歷史總進化度: $totalFeeds',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 8),

            // Daily goal tracking status
            Text(
              '今日能量: $dailyFeedCount / ${AppData.MascotFullLimit}',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: buffActive ? Colors.purpleAccent : Colors.black87,
                letterSpacing: 0.5,
              ),
            ),

            // Activation banner
            if (buffActive)
              const Padding(
                padding: EdgeInsets.only(top: 8.0),
                child: Text(
                  '✨ 站點增益已全面啟動 ✨',
                  style: TextStyle(
                    color: Colors.cyan,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            const SizedBox(height: 24),

            // Reward Explanation Panel
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: buffActive
                    ? Colors.cyan.withOpacity(0.05)
                    : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: buffActive
                      ? Colors.cyan.withOpacity(0.3)
                      : Colors.grey.shade200,
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '當日充能達 ${AppData.MascotFullLimit} 次解鎖群體祝福：',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: buffActive
                          ? Colors.cyan.shade700
                          : Colors.grey.shade800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildRewardRule('本聊天室對話框獲得「炫彩祝福」外框', buffActive),
                  _buildRewardRule('本站點專屬圖騰畫布的顏料冷卻時間折半', buffActive),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // 3D Volumetric Glowing Light Spirit Body
            AnimatedBuilder(
              animation: _breathingAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _breathingAnimation.value,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Layer 1: Ethereal Outer Glow Aura
                      Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: colors.first.withOpacity(0.6),
                              blurRadius: 35,
                              spreadRadius: 8,
                            ),
                            BoxShadow(
                              color: colors.last.withOpacity(0.4),
                              blurRadius: 55,
                              spreadRadius: 18,
                            ),
                          ],
                        ),
                      ),
                      // Layer 2: The Multi-Color Base
                      Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: colors.length >= 4
                              ? SweepGradient(colors: colors)
                              : LinearGradient(
                                  colors: colors,
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                        ),
                      ),
                      // Layer 3: 3D Spherical Shading Overlay
                      Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: const Alignment(-0.35, -0.35),
                            radius: 0.75,
                            colors: [
                              Colors.white.withOpacity(0.9),
                              Colors.white.withOpacity(0.1),
                              Colors.black.withOpacity(0.4),
                            ],
                            stops: const [0.0, 0.4, 1.0],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 50),

            // Interaction Trigger Button
            ElevatedButton(
              // Restored to production lock: Locked if fed today or currently feeding
              onPressed: (hasFedToday || _isFeeding)
                  ? null
                  : () async {
                      setState(() {
                        _isFeeding = true;
                      });

                      try {
                        // Energize the mascot in Firestore
                        await _mascotService.feedMascot(currentUserId);

                        // Reward the user with 1 station coin
                        final newBalance = await AuthService.incrementUserCoin(
                          amount: 1,
                        );

                        // Show a floating SnackBar banner
                        if (context.mounted) {
                          AchievementService.trackProgress(
                            achievementId: 'mascot_feed_count',
                            count: 1,
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Text(
                                    '🪙 ',
                                    style: TextStyle(fontSize: 18),
                                  ),
                                  Expanded(
                                    child: Text(
                                      '注入成功！獲得 1 枚站緣幣 (目前共有 $newBalance 枚)',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              backgroundColor: colors.first.withOpacity(0.9),
                              behavior: SnackBarBehavior.floating,
                              margin: const EdgeInsets.only(
                                bottom: 20,
                                left: 16,
                                right: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('發生錯誤，請稍後再試')),
                          );
                        }
                      } finally {
                        if (mounted) {
                          setState(() {
                            _isFeeding = false;
                          });
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: hasFedToday
                    ? Colors.grey.shade400
                    : colors.first,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                disabledForegroundColor: Colors.grey.shade600,
                padding: const EdgeInsets.symmetric(
                  horizontal: 44,
                  vertical: 18,
                ),
                elevation: hasFedToday ? 0 : 6,
                shadowColor: colors.first.withOpacity(0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: _isFeeding
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.grey,
                        strokeWidth: 3,
                      ),
                    )
                  : Text(
                      hasFedToday ? '今日已注入能量' : '注入能量，獲得站緣幣',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
