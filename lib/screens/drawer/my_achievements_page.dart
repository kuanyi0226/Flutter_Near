// lib/pages/my_achievements_page.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:near/materials/achievement_list.dart';
import '../../materials/app_colors.dart';
import '../../services/achievement_service.dart';

class MyAchievementsPage extends StatelessWidget {
  const MyAchievementsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景
      appBar: AppBar(
        title: const Text(
          '榮譽與成就',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.titleText,
          ),
        ),
        backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景
        iconTheme: const IconThemeData(
          color: AppColors.titleText,
        ), // 💡 採用珍珠白返回鍵
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: AchievementService.streamUserAchievements(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Failed to load achievements.\n(${snapshot.error})',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.accentPink,
                ), // 💡 錯誤改用溫馨紅粉色調
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.primaryBlue,
                ), // 💡 統一採用科技藍
              ),
            );
          }

          final Map<String, Map<String, dynamic>> userProgressMap = {};
          if (snapshot.hasData && snapshot.data != null) {
            for (var doc in snapshot.data!.docs) {
              userProgressMap[doc.id] = doc.data() as Map<String, dynamic>;
            }
          }

          final configs = AchievementList.list.values.toList();

          return ListView.builder(
            padding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 16,
            ), // 💡 符合設計規範的 screen padding
            itemCount: configs.length,
            itemBuilder: (context, index) {
              final config = configs[index];
              final userProgress = userProgressMap[config.id] ?? {};

              final int progress = userProgress['currentProgress'] ?? 0;
              final int tierIndex = userProgress['currentTierIndex'] ?? 0;
              final bool isUnlocked = userProgress['isUnlocked'] ?? false;
              final bool hasClaimedReward =
                  userProgress['hasClaimedReward'] ?? false;

              return _AchievementCard(
                config: config,
                currentProgress: progress,
                currentTierIndex: tierIndex,
                isUnlocked: isUnlocked,
                hasClaimedReward: hasClaimedReward,
              );
            },
          );
        },
      ),
    );
  }
}

class _AchievementCard extends StatefulWidget {
  final AchievementConfig config;
  final int currentProgress;
  final int currentTierIndex;
  final bool isUnlocked;
  final bool hasClaimedReward;

  const _AchievementCard({
    required this.config,
    required this.currentProgress,
    required this.currentTierIndex,
    required this.isUnlocked,
    required this.hasClaimedReward,
  });

  @override
  State<_AchievementCard> createState() => _AchievementCardState();
}

class _AchievementCardState extends State<_AchievementCard> {
  bool _isClaiming = false;

  Future<void> _handleClaim(AchievementTier currentTier) async {
    setState(() => _isClaiming = true);
    try {
      await AchievementService.claimReward(widget.config.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '成功獲得 ${currentTier.rewardCoin} 站緣幣和稱號：[${currentTier.rewardTitle}]',
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: AppColors.primaryBlue, // 💡 成功回饋改用科技藍深色提示
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString().replaceAll('Exception: ', ''),
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: AppColors.accentPink, // 💡 錯誤改用代表警示的暖橘粉色
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isClaiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Prevent out-of-bounds if configuration is modified remotely
    int safeTierIndex = widget.currentTierIndex >= widget.config.tiers.length
        ? widget.config.tiers.length - 1
        : widget.currentTierIndex;

    final currentTier = widget.config.tiers[safeTierIndex];

    double percent = widget.currentProgress / currentTier.targetProgress;
    if (percent > 1.0) percent = 1.0;

    // Build dynamic description based on the active tier target
    String dynamicDescription =
        '${widget.config.descriptionPrefix}${currentTier.targetProgress}${widget.config.descriptionSuffix}';

    final bool showHighlight = widget.isUnlocked && !widget.hasClaimedReward;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground, // 💡 改用深色卡片表面材質
        borderRadius: BorderRadius.circular(20.0), // 💡 採用大卡片統一 20.0 圓角
        boxShadow: [
          BoxShadow(
            color: showHighlight
                ? AppColors
                      .glowShadow // 💡 可領取狀態：加上科技發光微光
                : AppColors.softShadow,
            blurRadius: showHighlight ? 16 : 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: showHighlight
              ? AppColors.accentPink.withOpacity(0.4) // 💡 溫馨感強調色邊框提示領取
              : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18.0), // 💡 採舒適的內邊距
        child: Row(
          children: [
            // Left Side: Medal Icon
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: widget.isUnlocked
                    ? AppColors.primaryBlue.withOpacity(0.12) // 💡 採用半透明科技藍底色
                    : AppColors.backgroundDark, // 💡 未解鎖採用深底色
                shape: BoxShape.circle,
              ),
              child: Icon(
                widget.isUnlocked
                    ? Icons.emoji_events_rounded
                    : Icons.lock_rounded,
                color: widget.isUnlocked
                    ? AppColors
                          .primaryBlue // 💡 已解鎖採用科技藍圖示
                    : AppColors.bodyText.withOpacity(0.5), // 💡 未解鎖暗化圖示
                size: 24,
              ),
            ),
            const SizedBox(width: 16),

            // Middle: Title, Description, and Progress Bar
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.config.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: widget.isUnlocked
                          ? AppColors
                                .titleText // 💡 採用標題珍珠白
                          : AppColors.bodyText.withOpacity(0.6), // 💡 未解鎖暗色化標題
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dynamicDescription,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.bodyText,
                    ), // 💡 採用內文灰
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10.0),
                    child: LinearProgressIndicator(
                      value: percent,
                      backgroundColor: Colors.white10, // 💡 適用深邃對比背景色
                      valueColor: AlwaysStoppedAnimation<Color>(
                        widget.isUnlocked
                            ? AppColors
                                  .primaryBlue // 💡 解鎖後採用主要科技藍
                            : AppColors.bodyText.withOpacity(
                                0.4,
                              ), // 💡 進行中採用暗灰藍
                      ),
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.currentProgress} / ${currentTier.targetProgress}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.bodyText, // 💡 採用內文灰
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Right Side: Action Button or Status
            _buildRightAction(currentTier),
          ],
        ),
      ),
    );
  }

  Widget _buildRightAction(AchievementTier currentTier) {
    if (!widget.isUnlocked) {
      return const Text(
        '進行中',
        style: TextStyle(
          color: AppColors.bodyText, // 💡 採用內文灰
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      );
    } else if (widget.hasClaimedReward) {
      return const Icon(
        Icons.check_circle_rounded,
        color: AppColors.primaryBlue, // 💡 改用科技藍表示完工狀態
        size: 28,
      );
    } else {
      return SizedBox(
        height: 36,
        child: ElevatedButton(
          onPressed: _isClaiming ? null : () => _handleClaim(currentTier),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentPink, // 💡 採用溫馨與人情味粉橘按鈕
            foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.0), // 💡 統一 16.0 圓角
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: _isClaiming
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppColors.backgroundDark,
                    ), // 💡 採用反白色
                  ),
                )
              : const Text(
                  '領取',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
        ),
      );
    }
  }
}
