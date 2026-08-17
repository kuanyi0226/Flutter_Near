// lib/services/canvas_service.dart

import 'dart:math' as math; // 🛡️ 新增 math 來計算畫布邊界
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class CanvasService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<String, String> _pendingPixels = <String, String>{};
  final Set<String> _pendingContributors = <String>{};
  int _pendingPlacementCount = 0;
  int _pendingPaintDropCount = 0;
  String? _pendingPaintDropUserId;
  Future<Map<String, String>?>? _flushFuture;
  // Stores the last placement time for each station: { stationId: DateTime }
  static final Map<String, DateTime> _lastPlacementTimes = {};

  CanvasService({required this.stationId});

  bool get hasPendingPixels => _pendingPixels.isNotEmpty;

  Future<List<Map<String, dynamic>>> fetchHistory() async {
    final snapshot = await _firestore
        .collection('stations')
        .doc(stationId)
        .collection('canvas_history')
        .get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  // 畫布的 Document 參考
  DocumentReference<Map<String, dynamic>> get _canvasDoc => _firestore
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

  /// 將單一像素放入本地佇列；實際 Firestore 寫入由 flush() 批量執行。
  Future<void> setPixel({
    required int x,
    required int y,
    required Color color,
    required String userId,
    bool consumePaintDrop = false,
  }) async {
    // Convert Color to ARGB Hex string
    String colorHex = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .toUpperCase();
    String pixelKey = '${x}_$y';

    if (consumePaintDrop &&
        _pendingPaintDropUserId != null &&
        _pendingPaintDropUserId != userId) {
      throw StateError('同一批次不能混用不同使用者的顏料滴數');
    }
    _pendingPixels[pixelKey] = colorHex;
    _pendingContributors.add(userId);
    _pendingPlacementCount++;
    if (consumePaintDrop) {
      _pendingPaintDropUserId = userId;
      _pendingPaintDropCount++;
    }
  }

  /// 每批最多一次讀寫，避免每滴墨水都觸發 Firestore 寫入。
  /// null 代表本批寫入失敗，空 map 代表沒有待寫入內容。
  Future<Map<String, String>?> flush() {
    final existing = _flushFuture;
    if (existing != null) return existing;

    final future = _flushPendingPixels();
    _flushFuture = future;
    future.whenComplete(() {
      if (identical(_flushFuture, future)) _flushFuture = null;
    });
    return future;
  }

  Future<Map<String, String>?> _flushPendingPixels() async {
    if (_pendingPixels.isEmpty) return <String, String>{};

    final pixelsToWrite = Map<String, String>.from(_pendingPixels);
    final contributorsToWrite = Set<String>.from(_pendingContributors);
    final placementsToWrite = _pendingPlacementCount;
    final paintDropCountToWrite = _pendingPaintDropCount;
    final paintDropUserIdToWrite = _pendingPaintDropUserId;
    _pendingPixels.clear();
    _pendingContributors.clear();
    _pendingPlacementCount = 0;
    _pendingPaintDropCount = 0;
    _pendingPaintDropUserId = null;

    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(_canvasDoc);
        DocumentSnapshot<Map<String, dynamic>>? userSnapshot;
        DocumentReference<Map<String, dynamic>>? userRef;
        if (paintDropCountToWrite > 0 && paintDropUserIdToWrite != null) {
          userRef = _firestore.collection('users').doc(paintDropUserIdToWrite);
          userSnapshot = await transaction.get(userRef);
          final userData = userSnapshot.data();
          final currentPaintDrops =
              (userData?['paintDrops'] as num?)?.toInt() ?? 0;
          if (!userSnapshot.exists ||
              currentPaintDrops < paintDropCountToWrite) {
            throw StateError('顏料滴數不足，無法提交畫布批次');
          }
        }
        final data = snapshot.data() ?? <String, dynamic>{};
        final pixels = <String, dynamic>{
          ...((data['pixels'] as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{}),
          ...pixelsToWrite,
        };

        transaction.set(_canvasDoc, {
          'pixels': pixels,
          'lastUpdated': FieldValue.serverTimestamp(),
          'lastContributors': FieldValue.arrayUnion(
            contributorsToWrite.toList(),
          ),
          'modificationCount': FieldValue.increment(placementsToWrite),
        }, SetOptions(merge: true));

        if (userRef != null && userSnapshot != null) {
          final currentPaintDrops =
              (userSnapshot.data()?['paintDrops'] as num?)?.toInt() ?? 0;
          transaction.update(userRef, {
            'paintDrops': currentPaintDrops - paintDropCountToWrite,
          });
        }
      });
      return pixelsToWrite;
    } catch (e) {
      // 失敗時把本批資料放回佇列；若同一格已有更新，保留較新的顏色。
      pixelsToWrite.forEach((key, value) {
        _pendingPixels.putIfAbsent(key, () => value);
      });
      _pendingContributors.addAll(contributorsToWrite);
      _pendingPlacementCount += placementsToWrite;
      if (paintDropCountToWrite > 0 && paintDropUserIdToWrite != null) {
        _pendingPaintDropUserId ??= paintDropUserIdToWrite;
        _pendingPaintDropCount += paintDropCountToWrite;
      }
      debugPrint('Error flushing canvas pixels: $e');
      return null;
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
