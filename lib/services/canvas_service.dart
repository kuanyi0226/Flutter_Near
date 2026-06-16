// lib/services/canvas_service.dart

import 'dart:math' as math; // 🛡️ 新增 math 來計算畫布邊界
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class CanvasService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // Stores the last placement time for each station: { stationId: DateTime }
  static final Map<String, DateTime> _lastPlacementTimes = {};

  CanvasService({required this.stationId});

  // 畫布的 Document 參考
  DocumentReference get _canvasDoc => _firestore
      .collection('stations')
      .doc(stationId)
      .collection('canvas')
      .doc('current');

  /// 監聽畫布即時變化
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
    // Convert Color to ARGB Hex string
    String colorHex = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .toUpperCase();
    String pixelKey = '${x}_$y';

    try {
      await _canvasDoc.set({
        'pixels': {pixelKey: colorHex},
        'lastUpdated': FieldValue.serverTimestamp(),
        'lastContributors': FieldValue.arrayUnion([userId]),
        // IMPORTANT: Increment the counter for every pixel placed
        'modificationCount': FieldValue.increment(1),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint("Error setting pixel: $e");
      rethrow;
    }
  }

  // Cooling-down system
  static void recordPlacement(String stationId) {
    _lastPlacementTimes[stationId] = DateTime.now();
  }

  static int getRemainingCooldown(
    String stationId,
    int cooldownDurationSeconds,
  ) {
    final lastTime = _lastPlacementTimes[stationId];
    if (lastTime == null) return 0;

    final int elapsedSeconds = DateTime.now().difference(lastTime).inSeconds;
    final int remaining = cooldownDurationSeconds - elapsedSeconds;

    return remaining > 0 ? remaining : 0;
  }

  // =====================================================================
  // 🛡️ 新增：提供給 MascotService 打包圖騰用的靜態函式
  // 將 Sparse Map ("x_y" : "Hex") 轉換成 Dense List (一維陣列)
  // =====================================================================
  static Future<List<int>?> getStationTotem(String stationId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('stations')
          .doc(stationId)
          .collection('canvas')
          .doc('current')
          .get();

      if (!doc.exists || doc.data() == null) return null;
      final data = doc.data()!;
      if (!data.containsKey('pixels')) return null;

      final pixelsMap = data['pixels'] as Map<String, dynamic>;
      if (pixelsMap.isEmpty) return null;

      int maxX = 0;
      int maxY = 0;
      Map<String, int> parsedColors = {};

      // 1. 找出畫布的邊界 (最遠的 X 與 Y 座標)，並將 Hex 字串轉為正確的數字
      pixelsMap.forEach((key, value) {
        final parts = key.split('_'); // key 是 "x_y"
        if (parts.length == 2) {
          final x = int.tryParse(parts[0]) ?? 0;
          final y = int.tryParse(parts[1]) ?? 0;
          if (x > maxX) maxX = x;
          if (y > maxY) maxY = y;

          // 🌟 關鍵修正：使用 radix: 16 來正確解析 "FFFF0000" 這種色碼字串
          int colorVal = int.tryParse(value.toString(), radix: 16) ?? 0;
          parsedColors['${x}_$y'] = colorVal;
        }
      });

      // 2. 建立完美的正方形網格 (為了讓 MirageNoteWidget 可以無腦開根號)
      int gridSize = math.max(maxX, maxY) + 1;
      if (gridSize < 16) gridSize = 16; // 預設最小畫布尺寸至少為 16x16

      // 3. 建立一維陣列 (預設 0x00000000 透明色)，並將座標映射進去
      List<int> densePixels = List.filled(gridSize * gridSize, 0x00000000);

      parsedColors.forEach((key, colorVal) {
        final parts = key.split('_');
        final x = int.parse(parts[0]);
        final y = int.parse(parts[1]);
        int index = y * gridSize + x; // 二維轉一維的公式
        if (index < densePixels.length) {
          densePixels[index] = colorVal;
        }
      });

      return densePixels;
    } catch (e) {
      debugPrint("Error fetching station totem: $e");
      return null;
    }
  }
}
