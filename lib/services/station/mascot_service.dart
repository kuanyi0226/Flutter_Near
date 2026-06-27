// lib/services/mascot_service.dart

import 'dart:math' show cos, sqrt, asin;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../materials/app_data.dart';
import '../station_service.dart';
import '../../classes/station.dart';
import 'canvas_service.dart';

class MascotService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  MascotService({required this.stationId});

  String get todayString {
    final now = DateTime.now();
    return "${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  DocumentReference get _mascotDoc => _firestore
      .collection('stations')
      .doc(stationId)
      .collection('mascot')
      .doc('current');

  Stream<DocumentSnapshot> streamMascot() {
    return _mascotDoc.snapshots();
  }

  // 加入 emotions 參數 (例如 {'blue': 20, 'red': 10...})
  Future<void> feedMascot(String userId, Map<String, int> emotions) async {
    final today = todayString;
    bool shouldTriggerMigration = false;

    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(_mascotDoc);

        // 定義情緒鍵值
        final List<String> emoKeys = [
          'emo_blue',
          'emo_red',
          'emo_yellow',
          'emo_green',
          'emo_white',
          'emo_purple',
        ];

        if (!snapshot.exists) {
          Map<String, dynamic> newData = {
            'totalFeeds': 1,
            'dailyFeeds': 1,
            'lastFeedDate': today,
            'fedUsers': [userId],
            'fedHistory': {userId: 1}, // 🌟 新增：文件建立時，初始化個人的歷史紀錄為 1
          };
          // 寫入初始情緒
          for (var key in emoKeys) {
            String color = key.split('_')[1];
            newData[key] = (emotions[color] ?? 0).toDouble();
          }

          transaction.set(_mascotDoc, newData);

          if (AppData.MascotFullLimit == 1) {
            shouldTriggerMigration = true;
          }
          return;
        }

        final data = snapshot.data() as Map<String, dynamic>;
        final String lastFeedDate = data['lastFeedDate'] ?? '';
        final List<dynamic> fedUsers = data['fedUsers'] ?? [];
        final int totalFeeds = data['totalFeeds'] ?? 0;
        final int currentDailyFeeds = data['dailyFeeds'] ?? 0;

        // 計算 5% 衰減並加入新情緒
        Map<String, dynamic> updatedEmotions = {};
        for (var key in emoKeys) {
          String color = key.split('_')[1];
          double currentVal = (data[key] ?? 0.0).toDouble();
          double newVal =
              (currentVal * 0.95) + (emotions[color] ?? 0); // 衰減 5% + 注入量
          updatedEmotions[key] = newVal;
        }

        if (lastFeedDate != today) {
          updatedEmotions.addAll({
            'totalFeeds': totalFeeds + 1,
            'dailyFeeds': 1,
            'lastFeedDate': today,
            'fedUsers': [userId],
            'fedHistory.$userId': FieldValue.increment(
              1,
            ), // 跨日第一餵，直接對 Map 裡特定的 userId 進行 +1
          });
          transaction.update(_mascotDoc, updatedEmotions);

          if (AppData.MascotFullLimit == 1) {
            shouldTriggerMigration = true;
          }
        } else {
          if (!fedUsers.contains(userId)) {
            int newDailyFeeds = currentDailyFeeds + 1;

            updatedEmotions.addAll({
              'totalFeeds': totalFeeds + 1,
              'dailyFeeds': FieldValue.increment(1),
              'fedUsers': FieldValue.arrayUnion([userId]),
              'fedHistory.$userId': FieldValue.increment(
                1,
              ), // 同日新餵食，直接對 Map 裡特定的 userId 進行 +1
            });
            transaction.update(_mascotDoc, updatedEmotions);

            if (newDailyFeeds == AppData.MascotFullLimit) {
              shouldTriggerMigration = true;
            }
          }
        }
      });

      if (shouldTriggerMigration) {
        await _processLocalMigration();
      }
    } catch (e) {
      debugPrint("Error feeding mascot: $e");
      rethrow;
    }
  }

  Future<void> _processLocalMigration() async {
    WriteBatch batch = _firestore.batch();

    DateTime migrationEnd = DateTime.now().add(const Duration(minutes: 1));
    batch.update(_mascotDoc, {
      'migrationEndTime': Timestamp.fromDate(migrationEnd),
    });

    try {
      final List<Station> allStations = StationService.getAllStations();

      Station? currentStation;
      for (var s in allStations) {
        if (s.id == stationId) {
          currentStation = s;
          break;
        }
      }

      if (currentStation != null) {
        double originLat = currentStation.lat;
        double originLon = currentStation.lon;
        String originName = currentStation.nameZh;

        // 🛡️ 程式碼大幅簡化！直接呼叫 CanvasService 代為抓取與轉換圖騰
        List<int>? originTotemPixels = await CanvasService.getStationTotem(
          stationId,
        );

        List<String> nearbyStations = [];
        for (var s in allStations) {
          if (s.id == stationId) continue;

          double targetLat = s.lat;
          double targetLon = s.lon;

          if (_calculateDistance(originLat, originLon, targetLat, targetLon) <=
              5.0) {
            nearbyStations.add(s.id);
          }
        }

        if (nearbyStations.isEmpty) {
          debugPrint("⚠️ 警告：方圓 5 公里內找不到其他站點，字條無法發送！");
        }

        nearbyStations.shuffle();
        if (nearbyStations.length > 5) {
          nearbyStations = nearbyStations.sublist(0, 5);
        }

        for (String targetId in nearbyStations) {
          DocumentReference newNoteRef = _firestore
              .collection('stations')
              .doc(targetId)
              .collection('mirages')
              .doc();

          batch.set(newNoteRef, {
            'stationId': targetId,
            'senderId': 'system_mascot',
            'senderName': '光精靈',
            'content': '嗨！我是來自$originName的光精靈，我剛吃飽路過這邊，為你送來祝福，希望你一切安好。',
            'timestamp': FieldValue.serverTimestamp(),
            'showOnCover': true,
            'isMascot': true,
            'totemPixels': originTotemPixels, // ✅ 現在夾帶的是完美的圖形陣列了！
          });
        }
      }
    } catch (e) {
      debugPrint("❌ Error generating migration notes: $e");
    }

    try {
      await batch.commit();
      debugPrint("Migration committed successfully!");
    } catch (e) {
      debugPrint("Failed to commit migration batch: $e");
    }
  }

  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    var p = 0.017453292519943295; // Math.PI / 180
    var c = cos;
    var a =
        0.5 -
        c((lat2 - lat1) * p) / 2 +
        c(lat1 * p) * c(lat2 * p) * (1 - c((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(a)); // 2 * R; R = 6371 km
  }
}
