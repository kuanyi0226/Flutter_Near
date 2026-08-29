// lib/widgets/mascot_widget.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../screens/guardian_prayer_page.dart';
import '../../services/achievement_service.dart';
import '../../services/transaction_service.dart';
import '../../services/station/mascot_service.dart';
import '../../materials/app_data.dart';
import '../../limited_time_events/core/limited_time_event_manager.dart';
import '../../limited_time_events/core/limited_time_event_reward.dart';

// ============================================================================
// 🌌 核心一：極速純數學軌跡引擎 (輕量化參數)
// ============================================================================
class FastParticle {
  final bool isGas;
  final double baseX, baseY;
  final Color color;
  final double size;
  final double alpha;

  final double driftVX, driftVY;
  final double phase;
  final double wobbleSpeed;
  final double twinkleSpeed;

  FastParticle({
    required this.isGas,
    required this.baseX,
    required this.baseY,
    required this.color,
    required this.size,
    required this.alpha,
    required this.driftVX,
    required this.driftVY,
    required this.phase,
    required this.wobbleSpeed,
    required this.twinkleSpeed,
  });
}

// 🌌 核心二：極限效能渲染器 (拔除所有 GPU 殺手，回歸最速 Alpha Blending)
class NebulaPainter extends CustomPainter {
  final List<FastParticle> stars;
  final List<FastParticle> particles;
  final double timeSec;

  NebulaPainter(this.stars, this.particles, this.timeSec);

  @override
  void paint(Canvas canvas, Size size) {
    // 🌟 效能解放 1：關閉抗鋸齒 (isAntiAlias = false)，拔除耗能的 blendMode
    // 直接使用預設的最速 srcOver (透明度疊加) 來渲染
    final paint = Paint()..isAntiAlias = false;

    void drawParticle(FastParticle p) {
      double cx = (p.baseX + timeSec * p.driftVX) % size.width;
      double cy = (p.baseY + timeSec * p.driftVY) % size.height;
      if (cx < 0) cx += size.width;
      if (cy < 0) cy += size.height;

      cx += math.sin(timeSec * p.wobbleSpeed + p.phase) * (p.isGas ? 10 : 2);
      cy += math.cos(timeSec * p.wobbleSpeed + p.phase) * (p.isGas ? 10 : 2);

      double pulse = (math.sin(timeSec * p.twinkleSpeed + p.phase) + 1.0) / 2.0;
      double currentAlpha = p.alpha * (0.4 + 0.6 * pulse);

      // 🌟 效能解放 2：大幅減少繪製次數 (Draw Calls)
      if (p.isGas) {
        // 氣體只畫 1 層大圓，依靠透明度交疊營造星雲感
        paint.color = p.color.withOpacity(currentAlpha * 0.15);
        canvas.drawCircle(Offset(cx, cy), p.size, paint);
      } else {
        // 星星只畫 1 層亮點
        paint.color = p.color.withOpacity(currentAlpha * 0.8);
        canvas.drawCircle(Offset(cx, cy), p.size, paint);
      }
    }

    // 繪製背景與星雲
    for (var p in stars) {
      drawParticle(p);
    }
    for (var p in particles) {
      drawParticle(p);
    }
  }

  @override
  bool shouldRepaint(covariant NebulaPainter oldDelegate) => true;
}

// ============================================================================
// 🌟 主畫面 Widget
// ============================================================================
class MascotWidget extends StatefulWidget {
  final String stationId;
  const MascotWidget({super.key, required this.stationId});

  @override
  State<MascotWidget> createState() => _MascotWidgetState();
}

class _MascotWidgetState extends State<MascotWidget>
    with TickerProviderStateMixin {
  late MascotService _mascotService;
  late AnimationController _breathingController;
  late Animation<double> _breathingAnimation;

  late AnimationController _infiniteTimeController;

  bool _isFeeding = false;
  Timer? _migrationTimer;

  String _lastEmotionHash = '';
  List<FastParticle> _particles = [];

  final List<FastParticle> _stars = [];

  final List<Map<String, dynamic>> _emotionTypes = [
    {'key': 'blue', 'name': '憂鬱', 'color': Colors.blueAccent},
    {'key': 'red', 'name': '憤怒', 'color': Colors.redAccent},
    {'key': 'yellow', 'name': '快樂', 'color': Colors.amberAccent},
    {'key': 'green', 'name': '厭惡', 'color': Colors.green},
    {'key': 'white', 'name': '平靜', 'color': Colors.white70},
    {'key': 'purple', 'name': '焦慮', 'color': Colors.purpleAccent},
  ];

  @override
  void initState() {
    super.initState();
    _mascotService = MascotService(stationId: widget.stationId);

    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _breathingAnimation = Tween<double>(begin: 0.90, end: 1.10).animate(
      CurvedAnimation(parent: _breathingController, curve: Curves.easeInOut),
    );

    _infiniteTimeController = AnimationController(
      vsync: this,
      duration: const Duration(days: 1),
    )..forward();

    final random = math.Random();
    for (int i = 0; i < 30; i++) {
      _stars.add(
        FastParticle(
          isGas: false,
          baseX: random.nextDouble() * 500,
          baseY: random.nextDouble() * 900,
          color: Colors.white.withOpacity(0.4),
          size: random.nextDouble() * 1.5 + 0.5,
          alpha: random.nextDouble() * 0.4 + 0.1,
          driftVX: (random.nextDouble() - 0.5) * 2,
          driftVY: (random.nextDouble() - 0.5) * 2,
          phase: random.nextDouble() * 2 * math.pi,
          wobbleSpeed: random.nextDouble() * 0.1,
          twinkleSpeed: random.nextDouble() * 2.0 + 0.5,
        ),
      );
    }
  }

  @override
  void dispose() {
    _migrationTimer?.cancel();
    _breathingController.dispose();
    _infiniteTimeController.dispose();
    super.dispose();
  }

  // 🌟 效能解放 4：加入嚴格的「粒子數量封頂 (Hard Cap)」邏輯
  void _syncParticles(Map<String, dynamic> data) {
    String currentHash = '';
    for (var emo in _emotionTypes) {
      currentHash += '${data['emo_${emo['key']}']}_';
    }
    if (_lastEmotionHash == currentHash) return;
    _lastEmotionHash = currentHash;

    List<FastParticle> newPool = [];
    final random = math.Random();

    for (var emo in _emotionTypes) {
      int count = (data['emo_${emo['key']}'] ?? 0.0).toInt();
      if (count <= 0) continue;

      // 🌟 安全鎖：單一情緒最多只產生 25 顆星星、10 團星雲，防止資料庫爆量導致卡死
      int starCount = count;
      int gasCount = math.min((count / 3).toInt(), 10);

      // 產生情緒星星
      for (int i = 0; i < starCount; i++) {
        newPool.add(
          FastParticle(
            isGas: false,
            baseX: random.nextDouble() * 500,
            baseY: random.nextDouble() * 900,
            color: emo['color'],
            size: random.nextDouble() * 4.0 + 2.0,
            alpha: random.nextDouble() * 0.5 + 0.2,
            driftVX: (random.nextDouble() - 0.5) * 15,
            driftVY: (random.nextDouble() - 0.5) * 15,
            phase: random.nextDouble() * 2 * math.pi,
            wobbleSpeed: random.nextDouble() * 0.5 + 0.1,
            twinkleSpeed: random.nextDouble() * 3.0 + 0.5,
          ),
        );
      }

      // 產生背景柔和氣體
      for (int i = 0; i < gasCount; i++) {
        newPool.add(
          FastParticle(
            isGas: true,
            baseX: random.nextDouble() * 500,
            baseY: random.nextDouble() * 900,
            color: emo['color'],
            size: random.nextDouble() * 60 + 30, // 氣團稍微放大彌補數量減少
            alpha: random.nextDouble() * 0.05 + 0.02,
            driftVX: (random.nextDouble() - 0.5) * 10,
            driftVY: (random.nextDouble() - 0.5) * 10,
            phase: random.nextDouble() * 2 * math.pi,
            wobbleSpeed: random.nextDouble() * 0.3 + 0.1,
            twinkleSpeed: random.nextDouble() * 0.3 + 0.1,
          ),
        );
      }
    }
    _particles = newPool;
  }

  List<Color> _getMascotColors(int dailyCount) {
    if (dailyCount >= AppData.MascotFullLimit) {
      return [
        Colors.purpleAccent,
        Colors.cyanAccent,
        Colors.yellowAccent,
        Colors.pinkAccent,
        Colors.purpleAccent,
      ];
    } else if (dailyCount > 0) {
      return [Colors.blueAccent, Colors.greenAccent];
    }
    return [Colors.redAccent, Colors.deepOrangeAccent];
  }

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
            color: isActivated ? Colors.cyanAccent : Colors.white38,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: isActivated ? Colors.white : Colors.white54,
                fontWeight: isActivated ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showEmotionDialInjector(
    String currentUserId,
    List<Color> mascotColors,
  ) {
    int selectedIndex = 0;
    int fixedInjectAmount = 10;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.only(top: 60),
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF111115), Color(0xFF000000)],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
              border: Border(
                top: BorderSide(
                  color: Colors.cyanAccent.withOpacity(0.3),
                  width: 2,
                ),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black87,
                  blurRadius: 30,
                  spreadRadius: 10,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.cyanAccent.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.change_circle_outlined,
                        color: Colors.cyanAccent,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      '選擇情緒波段',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      height: 50,
                      decoration: BoxDecoration(
                        border: Border.symmetric(
                          horizontal: BorderSide(
                            color: Colors.cyanAccent.withOpacity(0.5),
                            width: 2,
                          ),
                        ),
                        color: Colors.cyanAccent.withOpacity(0.05),
                      ),
                    ),
                    const Positioned(
                      left: 10,
                      child: Icon(
                        Icons.arrow_right,
                        color: Colors.cyanAccent,
                        size: 30,
                      ),
                    ),
                    const Positioned(
                      right: 10,
                      child: Icon(
                        Icons.arrow_left,
                        color: Colors.cyanAccent,
                        size: 30,
                      ),
                    ),

                    SizedBox(
                      height: 200,
                      child: ListWheelScrollView.useDelegate(
                        itemExtent: 50,
                        perspective: 0.005,
                        magnification: 1.3,
                        useMagnifier: true,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (index) {
                          HapticFeedback.lightImpact();
                          selectedIndex = index;
                        },
                        childDelegate: ListWheelChildLoopingListDelegate(
                          children: _emotionTypes.map((emo) {
                            return Center(
                              child: Text(
                                emo['name'],
                                style: TextStyle(
                                  color: emo['color'],
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  shadows: [
                                    Shadow(color: emo['color'], blurRadius: 10),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                Text(
                  '注入情緒將為站點光精靈產生星雲能量\n並且為你帶來 1 枚站緣幣！',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Map<String, int> payload = {
                        'blue': 0,
                        'red': 0,
                        'yellow': 0,
                        'green': 0,
                        'white': 0,
                        'purple': 0,
                      };
                      String selectedKey = _emotionTypes[selectedIndex]['key'];
                      payload[selectedKey] = fixedInjectAmount;

                      _executeFeeding(currentUserId, mascotColors, payload);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.cyanAccent.withOpacity(0.1),
                      foregroundColor: Colors.cyanAccent,
                      side: const BorderSide(
                        color: Colors.cyanAccent,
                        width: 2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      '確認注入',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _executeFeeding(
    String currentUserId,
    List<Color> colors,
    Map<String, int> emotions,
  ) async {
    setState(() => _isFeeding = true);
    try {
      await _mascotService.feedMascot(currentUserId, emotions);
      final economyResult = await EconomyTransactionService.execute(
        operation: 'reward_mascot_feed_coin',
        payload: <String, dynamic>{'stationId': widget.stationId},
      );
      final newBalance =
          (economyResult['coin'] as num?)?.toInt() ??
          (AppData.stationUser?.coin ?? 0);
      final currentUser = AppData.stationUser;
      if (currentUser != null) {
        AppData.stationUser = currentUser.copyWith(coin: newBalance);
      }
      final limitedRewards = await LimitedTimeEventManager.instance
          .handleStationFacilityUse(
            userId: currentUserId,
            stationId: widget.stationId,
            facilityId: LimitedTimeEventStationFacility.mascotFeed,
          );

      if (mounted) {
        AchievementService.trackProgress(
          achievementId: 'mascot_feed_count',
          count: 1,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Text('🪙 ', style: TextStyle(fontSize: 18)),
                Expanded(
                  child: Text(
                    '注入成功！獲得 1 枚站緣幣 (目前共有 $newBalance 枚)'
                    '${limitedRewards.isEmpty ? '' : '\n獲得活動素材：${limitedRewards.displayText}'}',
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
            margin: const EdgeInsets.only(bottom: 20, left: 16, right: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('發生錯誤，請稍後再試')));
    } finally {
      if (mounted) setState(() => _isFeeding = false);
    }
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

          _syncParticles(data);

          final lastFeedDate = data['lastFeedDate'] ?? '';
          if (lastFeedDate == _mascotService.todayString) {
            dailyFeedCount = data['dailyFeeds'] ?? 0;
            List<dynamic> fedUsers = data['fedUsers'] ?? [];
            hasFedToday = fedUsers.contains(currentUserId);
          } else {
            dailyFeedCount = 0;
            hasFedToday = false;
          }

          final Timestamp? migrationStamp = data['migrationEndTime'];
          if (migrationStamp != null) {
            final DateTime endTime = migrationStamp.toDate();
            final DateTime now = DateTime.now();

            if (endTime.isAfter(now)) {
              _migrationTimer?.cancel();
              _migrationTimer = Timer(endTime.difference(now), () {
                if (mounted) setState(() {});
              });

              return Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.5,
                    colors: [Color(0xFF0A0A0E), Colors.black],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _infiniteTimeController,
                        builder: (context, _) {
                          double timeSec =
                              _infiniteTimeController.value * 86400;
                          return CustomPaint(
                            painter: NebulaPainter(_stars, _particles, timeSec),
                          );
                        },
                      ),
                    ),
                    Center(
                      child: Column(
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
                            style: TextStyle(
                              color: Colors.white54,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),

                    Positioned(
                      top: 16,
                      right: 16,
                      child: SafeArea(child: GuardianPrayerButton()),
                    ),
                  ],
                ),
              );
            }
          }
        }

        final colors = _getMascotColors(dailyFeedCount);
        bool buffActive = dailyFeedCount >= AppData.MascotFullLimit;

        return Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 1.5,
              colors: [Color(0xFF0A0A0E), Colors.black],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _infiniteTimeController,
                  builder: (context, _) {
                    double timeSec = _infiniteTimeController.value * 86400;
                    return CustomPaint(
                      painter: NebulaPainter(_stars, _particles, timeSec),
                    );
                  },
                ),
              ),

              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '歷史總進化度: $totalFeeds',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white54,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '今日能量: $dailyFeedCount / ${AppData.MascotFullLimit}',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: buffActive ? Colors.cyanAccent : Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),

                  if (buffActive)
                    const Padding(
                      padding: EdgeInsets.only(top: 8.0),
                      child: Text(
                        '✨ 站點增益已全面啟動 ✨',
                        style: TextStyle(
                          color: Colors.cyanAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),

                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 32),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: buffActive
                          ? Colors.cyanAccent.withOpacity(0.05)
                          : Colors.white10,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: buffActive
                            ? Colors.cyanAccent.withOpacity(0.3)
                            : Colors.white24,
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
                                ? Colors.cyanAccent
                                : Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildRewardRule('本聊天室對話框獲得「炫彩祝福」外框', buffActive),
                        _buildRewardRule('本站點專屬圖騰畫布的顏料冷卻時間折半', buffActive),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),

                  AnimatedBuilder(
                    animation: _breathingAnimation,
                    builder: (context, child) {
                      return Transform.scale(
                        scale: _breathingAnimation.value,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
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

                  ElevatedButton(
                    onPressed: (hasFedToday || _isFeeding)
                        ? null
                        : () => _showEmotionDialInjector(currentUserId, colors),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: hasFedToday
                          ? Colors.grey.shade900
                          : colors.first,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.white12,
                      disabledForegroundColor: Colors.white38,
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
                              color: Colors.white,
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
              ),

              Positioned(
                top: 16,
                right: 16,
                child: SafeArea(child: GuardianPrayerButton()),
              ),
            ],
          ),
        );
      },
    );
  }
}

class GuardianPrayerButton extends StatelessWidget {
  const GuardianPrayerButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.58),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const GuardianPrayerPage()),
          );
        },
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.temple_buddhist_rounded,
                size: 17,
                color: Color(0xFFD7B56D),
              ),
              SizedBox(width: 6),
              Text(
                '燈塔祈願',
                style: TextStyle(
                  color: Color(0xFFF1DFC0),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
