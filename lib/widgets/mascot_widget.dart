// lib/widgets/mascot_widget.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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

  bool _isFeeding = false; // for the locking the feeding button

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
    _breathingController.dispose();
    super.dispose();
  }

  /// Generates a layered color palette based on daily energy count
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

  /// Helper widget to build the reward rule items cleanly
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

          // --- The Lazy Reset Logic ---
          final lastFeedDate = data['lastFeedDate'] ?? '';
          if (lastFeedDate == _mascotService.todayString) {
            dailyFeedCount = data['dailyFeeds'] ?? 0;
            List<dynamic> fedUsers = data['fedUsers'] ?? [];
            hasFedToday = fedUsers.contains(currentUserId);
          } else {
            dailyFeedCount = 0;
            hasFedToday = false;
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
                      // Layer 2: The Multi-Color Base (Provides the rich colorful look)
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
                      // Layer 3: 3D Spherical Shading Overlay (Creates the gorgeous volumetric 3D gloss)
                      Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: const Alignment(
                              -0.35,
                              -0.35,
                            ), // Top-left shiny reflection spot
                            radius: 0.75,
                            colors: [
                              Colors.white.withOpacity(
                                0.9,
                              ), // Pure white reflection core
                              Colors.white.withOpacity(
                                0.1,
                              ), // Translucent mid-tone
                              Colors.black.withOpacity(
                                0.4,
                              ), // Bottom-right sphere shadow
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
              // Check both hasFedToday and _isFeeding to disable the button
              onPressed: (hasFedToday || _isFeeding)
                  ? null
                  : () async {
                      // 1. Lock the button immediately
                      setState(() {
                        _isFeeding = true;
                      });

                      try {
                        // 2. Energize the mascot in Firestore
                        await _mascotService.feedMascot(currentUserId);

                        // 3. Reward the user with 1 station coin
                        final newBalance = await AuthService.incrementUserCoin(
                          amount: 1,
                        );

                        // 4. Show a floating SnackBar banner with the current balance
                        if (context.mounted) {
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
                        // 5. Unlock the button regardless of success or failure
                        if (mounted) {
                          setState(() {
                            _isFeeding = false;
                          });
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                // Keep the button grey if it's already fed today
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
              // Show a loading spinner if _isFeeding is true
              child: _isFeeding
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors
                            .grey, // Grey spinner matches disabled background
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
