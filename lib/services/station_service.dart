import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../classes/station.dart';
import '../materials/app_data.dart';

typedef StationLoadProgress = void Function(double progress, String status);

/// Station data provider.
///
/// 站點資料來源改為：
/// Remote Config `all_stations`
///   -> 每個區域的 `jsonPath`
///   -> Firebase Storage 站點 JSON
///
/// 除了 `_allStations` 的初始化來源，其餘站點邏輯維持不變。
class StationService {
  static const String _remoteConfigKey = 'all_stations';
  static const int _maxJsonFileSize = 20 * 1024 * 1024;

  static bool _initialized = false;
  static Future<void>? _loadFuture;
  static final List<Station> _allStations = <Station>[];

  /// 初始化全部站點。
  ///
  /// 既有程式仍可維持：
  /// `await StationService.ensureLoaded();`
  static Future<void> ensureLoaded({
    StationLoadProgress? onProgress,
    bool forceReload = false,
  }) {
    if (_initialized && !forceReload) {
      onProgress?.call(1.0, '站點資料已就緒');
      return Future<void>.value();
    }

    if (_loadFuture != null && !forceReload) {
      return _loadFuture!;
    }

    final future = _loadStations(onProgress: onProgress);
    _loadFuture = future;

    return future.whenComplete(() {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    });
  }

  static Future<void> _loadStations({StationLoadProgress? onProgress}) async {
    onProgress?.call(0.04, '正在連接站點索引');

    try {
      final remoteConfig = FirebaseRemoteConfig.instance;

      // 保留 AppUpdateService 已經設定好的 fetchSettings，這裡只補預設值。
      await remoteConfig.setDefaults(<String, Object>{_remoteConfigKey: '[]'});

      onProgress?.call(0.10, '正在同步區域清單');
      await remoteConfig.fetchAndActivate();

      final rawConfig = remoteConfig.getString(_remoteConfigKey).trim();
      if (rawConfig.isEmpty) {
        throw const StationInitializationException(
          'Remote Config 的 all_stations 是空的。',
        );
      }

      onProgress?.call(0.16, '正在解析區域清單');
      final regions = _parseRegions(rawConfig);

      if (regions.isEmpty) {
        throw const StationInitializationException(
          'Remote Config 的 all_stations 沒有任何可用區域。',
        );
      }

      final loadedStations = <Station>[];

      for (var index = 0; index < regions.length; index++) {
        final region = regions[index];
        final start = 0.20 + (index / regions.length) * 0.66;
        final end = 0.20 + ((index + 1) / regions.length) * 0.66;
        final displayName = region.nameZh.isNotEmpty
            ? region.nameZh
            : region.id;

        onProgress?.call(start, '正在從地表觀測站讀取 $displayName 座標');

        final bytes = await _downloadJson(region.jsonPath);
        final stations = _decodeStations(bytes, sourceName: region.jsonPath);

        loadedStations.addAll(stations);

        onProgress?.call(end, '已載入 ${index + 1} / ${regions.length} 個區域');
      }

      if (loadedStations.isEmpty) {
        throw const StationInitializationException('所有區域 JSON 皆未包含站點資料。');
      }

      // 全部成功後才一次替換，避免其他頁面讀到半套資料。
      onProgress?.call(0.92, '正在建立站點索引');
      _allStations
        ..clear()
        ..addAll(loadedStations);

      _initialized = true;
      onProgress?.call(1.0, '站點資料載入完成');
    } catch (error, stackTrace) {
      _initialized = false;
      debugPrint('StationService initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (error is StationInitializationException) {
        rethrow;
      }

      throw StationInitializationException('無法載入站點資料：$error');
    }
  }

  static List<_StationRegion> _parseRegions(String rawConfig) {
    final dynamic decoded;

    try {
      decoded = jsonDecode(rawConfig);
    } on FormatException catch (error) {
      throw StationInitializationException(
        'Remote Config 的 all_stations 不是合法 JSON：${error.message}',
      );
    }

    final rawItems = <dynamic>[];

    if (decoded is List) {
      rawItems.addAll(decoded);
    } else if (decoded is Map<String, dynamic>) {
      final nested = decoded['regions'] ?? decoded['items'];

      if (nested is List) {
        rawItems.addAll(nested);
      } else {
        // 同時支援以 id 當 key 的 JSON 物件格式。
        for (final entry in decoded.entries) {
          if (entry.value is! Map) continue;

          final value = Map<String, dynamic>.from(entry.value as Map);
          value.putIfAbsent('id', () => entry.key);
          rawItems.add(value);
        }
      }
    } else {
      throw const StationInitializationException(
        'all_stations 必須是 JSON 陣列或 JSON 物件。',
      );
    }

    final result = <_StationRegion>[];

    for (var index = 0; index < rawItems.length; index++) {
      final item = rawItems[index];
      if (item is! Map) {
        throw StationInitializationException(
          'all_stations 第 ${index + 1} 筆不是 JSON 物件。',
        );
      }

      final region = _StationRegion.fromJson(Map<String, dynamic>.from(item));

      if (region.id.isEmpty) {
        throw StationInitializationException(
          'all_stations 第 ${index + 1} 筆缺少 id。',
        );
      }

      if (region.jsonPath.isEmpty) {
        throw StationInitializationException('區域 ${region.id} 缺少 jsonPath。');
      }

      result.add(region);
    }

    return result;
  }

  static Future<Uint8List> _downloadJson(String jsonPath) async {
    final normalizedPath = jsonPath.trim();
    if (normalizedPath.isEmpty) {
      throw const StationInitializationException('Storage JSON 路徑不可為空。');
    }

    final storage = FirebaseStorage.instance;
    final Reference reference;

    if (normalizedPath.startsWith('gs://') ||
        normalizedPath.startsWith('https://') ||
        normalizedPath.startsWith('http://')) {
      reference = storage.refFromURL(normalizedPath);
    } else {
      reference = storage.ref(normalizedPath.replaceFirst(RegExp(r'^/+'), ''));
    }

    final data = await reference.getData(_maxJsonFileSize);
    if (data == null || data.isEmpty) {
      throw StationInitializationException('Storage 檔案為空：$jsonPath');
    }

    return data;
  }

  static List<Station> _decodeStations(
    Uint8List bytes, {
    required String sourceName,
  }) {
    try {
      final raw = utf8.decode(bytes);
      final dynamic decoded = jsonDecode(raw);
      final List<dynamic> jsonList;

      if (decoded is List) {
        jsonList = decoded;
      } else if (decoded is Map<String, dynamic>) {
        jsonList = <dynamic>[decoded];
      } else {
        throw const FormatException('根節點必須是陣列或物件');
      }

      return jsonList
          .map((dynamic item) {
            if (item is! Map) {
              throw const FormatException('站點項目必須是 JSON 物件');
            }

            return Station.fromJson(Map<String, dynamic>.from(item));
          })
          .toList(growable: false);
    } catch (error) {
      throw StationInitializationException('站點 JSON 解析失敗（$sourceName）：$error');
    }
  }

  /// Returns the cached list of all stations.
  static List<Station> getAllStations() {
    if (!_initialized) {
      throw StateError('Call await StationService.ensureLoaded() first.');
    }
    return List<Station>.unmodifiable(_allStations);
  }

  static List<Station> getStationsInRange(
    Position currentPos,
    List<Station> stations,
  ) {
    return stations.where((station) {
      final distanceInMeters = _haversineMeters(
        currentPos.latitude,
        currentPos.longitude,
        station.lat,
        station.lon,
      );

      return distanceInMeters <= station.radius;
    }).toList();
  }

  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371000.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);

    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static double _deg2rad(double deg) => deg * math.pi / 180.0;

  static Station? getStationById(String id) {
    try {
      final allStations = getAllStations();

      for (final station in allStations) {
        if (station.id == id) {
          return station;
        }
      }
      return null;
    } catch (error) {
      debugPrint('Error finding station by ID: $error');
      return null;
    }
  }

  static Future<void> trackStationVisit(String stationId) async {
    try {
      final uid = AppData.stationUser?.uid;
      if (uid == null) return;

      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('history')
          .doc('station_history');

      await docRef.set(<String, dynamic>{
        'station list of map': FieldValue.arrayUnion(<Map<String, String>>[
          <String, String>{'id': stationId},
        ]),
      }, SetOptions(merge: true));
    } catch (error) {
      debugPrint('Error tracking station visit: $error');
    }
  }
}

class _StationRegion {
  final String id;
  final String nameZh;
  final String nameEn;
  final String jsonPath;

  const _StationRegion({
    required this.id,
    required this.nameZh,
    required this.nameEn,
    required this.jsonPath,
  });

  factory _StationRegion.fromJson(Map<String, dynamic> json) {
    return _StationRegion(
      id: (json['id'] ?? '').toString().trim(),
      nameZh: (json['nameZh'] ?? '').toString().trim(),
      nameEn: (json['nameEn'] ?? '').toString().trim(),
      jsonPath: (json['jsonPath'] ?? '').toString().trim(),
    );
  }
}

class StationInitializationException implements Exception {
  final String message;

  const StationInitializationException(this.message);

  @override
  String toString() => message;
}
