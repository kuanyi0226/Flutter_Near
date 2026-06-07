// lib/services/achievement_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:near/materials/achievement_list.dart';
import '../materials/app_data.dart';
import 'auth_service.dart';

class AchievementService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Efficiently tracks and accumulates progress (無限疊加版)
  static Future<void> trackProgress({
    required String achievementId,
    int count = 1,
  }) async {
    final userId = AppData.stationUser?.uid;
    final config = AchievementList.list[achievementId];
    if (userId == null || config == null) return;

    final docRef = _firestore
        .collection('users')
        .doc(userId)
        .collection('achievements')
        .doc(achievementId);

    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(docRef);

        int currentProgress = 0;
        int currentTierIndex = 0;
        bool isUnlocked = false;

        if (snapshot.exists) {
          final data = snapshot.data()!;
          currentProgress = data['currentProgress'] ?? 0;
          currentTierIndex = data['currentTierIndex'] ?? 0;
          isUnlocked = data['isUnlocked'] ?? false;
        }

        // 🌟 關鍵修改：移除了「滿階且解鎖就 return」的阻擋機制
        // 讓進度可以無止盡地往上疊加！

        int newProgress = currentProgress + count;
        int currentTarget = config.tiers[currentTierIndex].targetProgress;

        // 確保一旦解鎖，就算數值無限飆升，狀態也永遠保持 true
        bool shouldUnlock = isUnlocked || (newProgress >= currentTarget);

        // 判定是否為「剛剛好跨過門檻」的那一瞬間，才寫入解鎖時間
        bool newlyUnlocked = shouldUnlock && !isUnlocked;

        Map<String, dynamic> updateData = {
          'currentProgress': newProgress,
          'currentTierIndex': currentTierIndex,
          'isUnlocked': shouldUnlock,
        };

        if (newlyUnlocked) {
          updateData['unlockedAt'] = FieldValue.serverTimestamp();
        }

        transaction.set(docRef, updateData, SetOptions(merge: true));
      });
    } catch (e) {
      debugPrint('Progress tracking failed: $e');
    }
  }

  // Securely claims the reward and upgrades the achievement to the next tier
  static Future<void> claimReward(String achievementId) async {
    final user = AppData.stationUser;
    final config = AchievementList.list[achievementId];
    if (user == null || config == null) throw Exception('User not logged in');

    final userRef = _firestore.collection('users').doc(user.uid);
    final achievementRef = userRef
        .collection('achievements')
        .doc(achievementId);

    // 🌟 修正：在 Transaction 外面宣告一個變數，用來記住這次給了多少站緣幣
    int awardedCoin = 0;

    await _firestore.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final achSnap = await transaction.get(achievementRef);

      if (!achSnap.exists) throw Exception('Achievement not started');

      final achData = achSnap.data()!;
      final bool isUnlocked = achData['isUnlocked'] ?? false;
      final bool hasClaimedReward = achData['hasClaimedReward'] ?? false;
      final int currentTierIndex = achData['currentTierIndex'] ?? 0;
      final int currentProgress = achData['currentProgress'] ?? 0;

      if (!isUnlocked) throw Exception('Achievement not met');
      if (hasClaimedReward) throw Exception('Reward already claimed');

      final currentTier = config.tiers[currentTierIndex];

      // 🌟 修正：把這次應該獲得的金幣數量存起來
      awardedCoin = currentTier.rewardCoin;

      // Grant rewards
      transaction.update(userRef, {
        'coin': FieldValue.increment(currentTier.rewardCoin),
        'titles': FieldValue.arrayUnion([currentTier.rewardTitle]),
      });

      // Evolve to the next tier if available
      bool isLastTier = currentTierIndex >= config.tiers.length - 1;

      if (isLastTier) {
        transaction.update(achievementRef, {'hasClaimedReward': true});
      } else {
        int nextTierIndex = currentTierIndex + 1;
        int nextTarget = config.tiers[nextTierIndex].targetProgress;

        transaction.update(achievementRef, {
          'currentTierIndex': nextTierIndex,
          'isUnlocked':
              currentProgress >=
              nextTarget, // Immediately unlocks if overflowed
          'hasClaimedReward': false,
        });
      }
    });

    // 🌟 修正：使用剛剛記住的變數來更新本地快取，不再使用 achSnap
    await AuthService.incrementUserCoin(amount: awardedCoin);
  }

  // Listens to the user's live achievement progress
  static Stream<QuerySnapshot> streamUserAchievements() {
    final userId = AppData.stationUser?.uid;
    if (userId == null || userId.isEmpty) return const Stream.empty();

    return _firestore
        .collection('users')
        .doc(userId)
        .collection('achievements')
        .snapshots();
  }
}
