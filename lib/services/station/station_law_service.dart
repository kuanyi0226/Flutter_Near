// lib/services/station_law_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart'; // 給 debugPrint 用

class StationLawService {
  final String stationId;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  StationLawService({required this.stationId});

  DocumentReference get _registryDoc => _db
      .collection('stations')
      .doc(stationId)
      .collection('laws')
      .doc('registry');

  // Stream all laws from the single document
  Stream<DocumentSnapshot> streamLaws() {
    return _registryDoc.snapshots();
  }

  // Check if user has fed mascot >= 10 times to become a Citizen
  Future<bool> checkCitizenship(String userId) async {
    try {
      final doc = await _db
          .collection('stations')
          .doc(stationId)
          .collection('mascot')
          .doc('current')
          .get();
      if (!doc.exists) return false;

      final data = doc.data()!;
      final fedHistory = data['fedHistory'] as Map<dynamic, dynamic>? ?? {};
      int feeds = (fedHistory[userId] ?? 0).toInt();
      return feeds >= 10;
    } catch (e) {
      return false;
    }
  }

  // Propose a new law or a repeal law (Requires [item]resonance_proposal)
  Future<void> proposeLaw({
    required String userId,
    required String userName,
    required String title,
    required String content,
    bool isRepeal = false,
    String? targetLawId,
  }) async {
    debugPrint("DEBUG: [StationLawService] 開始提案流程");
    final now = DateTime.now();
    final lawId = 'law_${now.millisecondsSinceEpoch}';

    // Timeline: 7 days notice, then 3 days voting
    final noticeEndTime = now.add(const Duration(days: 7));
    final votingEndTime = noticeEndTime.add(const Duration(days: 3));

    final newLaw = {
      'id': lawId,
      'title': title,
      'content': content,
      'proposerId': userId,
      'proposerName': userName,
      'isRepeal': isRepeal,
      'targetLawId': targetLawId ?? '', // 確保非 null
      'status': 'pending',
      'proposeTime': Timestamp.fromDate(now),
      'noticeEndTime': Timestamp.fromDate(noticeEndTime),
      'votingEndTime': Timestamp.fromDate(votingEndTime),
      'supportVotes': 0,
      'opposeVotes': 0,
      'votedUsers': [],
    };

    final userRef = _db.collection('users').doc(userId);
    String? errorMessage;

    try {
      debugPrint("DEBUG: [StationLawService] 準備進入 Transaction");
      await _db.runTransaction((transaction) async {
        debugPrint("DEBUG: [StationLawService] 讀取使用者資料");
        final userDoc = await transaction.get(userRef);
        if (!userDoc.exists) {
          errorMessage = '找不到使用者資料';
          return;
        }

        final data = userDoc.data()!;
        final inv = data['inventory'] as Map<String, dynamic>? ?? {};
        final proposalCount = (inv['[item]resonance_proposal'] ?? 0) as num;
        debugPrint("DEBUG: [StationLawService] 目前擁有提案道具數量: $proposalCount");

        if (proposalCount < 1) {
          errorMessage = '缺乏道具 [共鳴議案]，無法進行提案。';
          return;
        }

        // 🌟 解法核心：放棄字串更新，改用巢狀 Map 搭配 merge: true 完美繞過 Native 閃退地雷
        debugPrint("DEBUG: [StationLawService] 扣除提案道具");
        transaction.set(userRef, {
          'inventory': {'[item]resonance_proposal': FieldValue.increment(-1)},
        }, SetOptions(merge: true));

        debugPrint("DEBUG: [StationLawService] 寫入新法案");
        transaction.set(_registryDoc, {
          'laws': {lawId: newLaw},
        }, SetOptions(merge: true));
      });
      debugPrint("DEBUG: [StationLawService] Transaction 完成！");
    } catch (e) {
      debugPrint("DEBUG: [StationLawService] Transaction 發生不可預期的崩潰: $e");
      throw Exception("提案處理失敗: $e");
    }

    if (errorMessage != null) {
      debugPrint("DEBUG: [StationLawService] 條件不符: $errorMessage");
      throw Exception(errorMessage);
    }
  }

  // Vote on a law
  Future<void> voteLaw({
    required String lawId,
    required String userId,
    required bool support,
  }) async {
    debugPrint("DEBUG: [StationLawService] 開始投票");
    final voteField = support ? 'supportVotes' : 'opposeVotes';

    try {
      // 🌟 同樣全面採用 set + merge，最安全
      await _registryDoc.set({
        'laws': {
          lawId: {
            voteField: FieldValue.increment(1),
            'votedUsers': FieldValue.arrayUnion([userId]),
          },
        },
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint("DEBUG: [StationLawService] 投票失敗: $e");
      rethrow;
    }
  }

  // Auto-settle laws if their voting time has expired
  Future<void> settleLawIfExpired(
    String lawId,
    Map<String, dynamic> lawData,
  ) async {
    final int support = lawData['supportVotes'] ?? 0;
    final int oppose = lawData['opposeVotes'] ?? 0;
    final bool isRepeal = lawData['isRepeal'] ?? false;
    final String targetLawId = lawData['targetLawId'] ?? '';

    final bool passed = support > oppose;
    final String newStatus = passed
        ? (isRepeal ? 'repealed_success' : 'active')
        : 'rejected';

    Map<String, dynamic> updates = {
      lawId: {'status': newStatus},
    };

    if (isRepeal && passed && targetLawId.isNotEmpty) {
      updates[targetLawId] = {'status': 'repealed'};
    }

    try {
      await _registryDoc.set({'laws': updates}, SetOptions(merge: true));
    } catch (e) {
      debugPrint("DEBUG: [StationLawService] 自動結算失敗: $e");
    }
  }
}
