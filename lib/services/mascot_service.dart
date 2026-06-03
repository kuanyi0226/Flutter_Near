// lib/services/mascot_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class MascotService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  MascotService({required this.stationId});

  /// Expose the current date string (YYYY-MM-DD) for UI comparison
  String get todayString {
    final now = DateTime.now();
    return "${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  /// Single document reference for ALL mascot data (Daily + History)
  DocumentReference get _mascotDoc => _firestore
      .collection('stations')
      .doc(stationId)
      .collection('mascot')
      .doc('current');

  /// Streams the unified mascot data
  Stream<DocumentSnapshot> streamMascot() {
    return _mascotDoc.snapshots();
  }

  /// Feeds the mascot using a Transaction for atomic daily resets and history updates
  Future<void> feedMascot(String userId) async {
    final today = todayString;

    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(_mascotDoc);

        if (!snapshot.exists) {
          // First time ever feeding this station
          transaction.set(_mascotDoc, {
            'totalFeeds': 1,
            'dailyFeeds': 1,
            'lastFeedDate': today,
            'fedUsers': [userId],
          });
          return;
        }

        final data = snapshot.data() as Map<String, dynamic>;
        final String lastFeedDate = data['lastFeedDate'] ?? '';
        final List<dynamic> fedUsers = data['fedUsers'] ?? [];
        final int totalFeeds = data['totalFeeds'] ?? 0;

        if (lastFeedDate != today) {
          // New day detected! Reset daily count, but keep total history growing
          transaction.update(_mascotDoc, {
            'totalFeeds': totalFeeds + 1,
            'dailyFeeds': 1,
            'lastFeedDate': today,
            'fedUsers': [userId], // Reset the user list for the new day
          });
        } else {
          // Same day, ensure user hasn't fed yet to prevent spam
          if (!fedUsers.contains(userId)) {
            transaction.update(_mascotDoc, {
              'totalFeeds': totalFeeds + 1,
              'dailyFeeds': FieldValue.increment(1),
              'fedUsers': FieldValue.arrayUnion([userId]),
            });
          }
        }
      });
    } catch (e) {
      debugPrint("Error feeding mascot: $e");
      rethrow;
    }
  }
}
