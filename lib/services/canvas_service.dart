import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class CanvasService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // Stores the last placement time for each station: { stationId: DateTime }
  static final Map<String, DateTime> _lastPlacementTimes = {};

  CanvasService({required this.stationId});

  // 畫布的 Document 參考
  DocumentReference get _canvasDoc => 
      _firestore.collection('stations').doc(stationId).collection('canvas').doc('current');

  /// 監聽畫布即時變化 (因為只有一個 Document，使用 snapshots 成本在可接受範圍)
  Stream<Map<String, Color>> streamCanvas() {
    return _canvasDoc.snapshots().map((snapshot) {
      if (!snapshot.exists || snapshot.data() == null) return {};
      
      final data = snapshot.data() as Map<String, dynamic>;
      final pixels = data['pixels'] as Map<String, dynamic>? ?? {};
      
      Map<String, Color> colorMap = {};
      pixels.forEach((key, value) {
        // 將 Hex String 轉回 Color 物件
        colorMap[key] = Color(int.parse(value.toString(), radix: 16));
      });
      return colorMap;
    });
  }

  /// 放置單一像素
  Future<void> setPixel({
    required int x, 
    required int y, 
    required Color color,
    required String userId,
  }) async {
    // 將 Color 轉為 ARGB Hex 字串 (例如: FFFF0000 代表紅色)
    String colorHex = color.value.toRadixString(16).padLeft(8, '0').toUpperCase();
    String pixelKey = '${x}_$y';

    try {
      // 這裡使用 merge: true，確保只更新該座標的顏色，不會覆蓋整張畫布
      await _canvasDoc.set({
        'pixels': {
          pixelKey: colorHex
        },
        'lastUpdated': FieldValue.serverTimestamp(),
        // 可選：記錄最後是誰畫的，方便做稽核或彩蛋
        'lastContributors': FieldValue.arrayUnion([userId]) 
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint("Error setting pixel: $e");
      rethrow;
    }
  }

  // Cooling-down system
  /// Records the timestamp when a user successfully places a pixel.
  static void recordPlacement(String stationId) {
    _lastPlacementTimes[stationId] = DateTime.now();
  }

  /// Calculates the remaining cooldown seconds for a specific station.
  static int getRemainingCooldown(String stationId, int cooldownDurationSeconds) {
    final lastTime = _lastPlacementTimes[stationId];
    if (lastTime == null) return 0;

    final int elapsedSeconds = DateTime.now().difference(lastTime).inSeconds;
    final int remaining = cooldownDurationSeconds - elapsedSeconds;

    return remaining > 0 ? remaining : 0;
  }
}