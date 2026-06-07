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
      appBar: AppBar(
        title: const Text(
          '榮譽與成就',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textTitle,
        elevation: 1,
      ),
      backgroundColor: const Color(0xFFF9F9FB),
      body: StreamBuilder<QuerySnapshot>(
        stream: AchievementService.streamUserAchievements(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Failed to load achievements.\n(${snapshot.error})',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final Map<String, Map<String, dynamic>> userProgressMap = {};
          if (snapshot.hasData && snapshot.data != null) {
            for (var doc in snapshot.data!.docs) {
              userProgressMap[doc.id] = doc.data() as Map<String, dynamic>;
            }
          }

          final configs = AchievementList.list.values.toList();

          return ListView.builder(
            padding: const EdgeInsets.all(16),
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
              '🎉 Successfully claimed ${currentTier.rewardCoin} coins and title [${currentTier.rewardTitle}]!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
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

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: widget.isUnlocked && !widget.hasClaimedReward
                ? Colors.purpleAccent.withOpacity(0.15)
                : Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: widget.isUnlocked && !widget.hasClaimedReward
              ? Colors.purpleAccent.withOpacity(0.4)
              : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Row(
          children: [
            // Left Side: Medal Icon
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: widget.isUnlocked
                    ? Colors.purpleAccent.withOpacity(0.12)
                    : Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(
                widget.isUnlocked
                    ? Icons.emoji_events_rounded
                    : Icons.lock_rounded,
                color: widget.isUnlocked ? Colors.purple : Colors.grey,
                size: 28,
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
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: widget.isUnlocked
                          ? AppColors.textTitle
                          : Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dynamicDescription,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: percent,
                      backgroundColor: Colors.grey.shade200,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        widget.isUnlocked
                            ? Colors.purpleAccent
                            : Colors.blueAccent,
                      ),
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.currentProgress} / ${currentTier.targetProgress}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade600,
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
      return Text(
        '進行中',
        style: TextStyle(
          color: Colors.grey.shade400,
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      );
    } else if (widget.hasClaimedReward) {
      return const Icon(
        Icons.check_circle_rounded,
        color: Colors.green,
        size: 28,
      );
    } else {
      return SizedBox(
        height: 36,
        child: ElevatedButton(
          onPressed: _isClaiming ? null : () => _handleClaim(currentTier),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.purpleAccent,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: _isClaiming
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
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
