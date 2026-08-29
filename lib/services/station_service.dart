import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../classes/station.dart';
import '../materials/app_data.dart';
import 'init_content_cache_service.dart';
import 'crash_reporting_service.dart';

typedef StationLoadProgress = void Function(double progress, String status);

class StationVisitRecord {
  final int? id;
  final String userId;
  final String stationId;
  final DateTime visitedAtUtc;
  final String taipeiDateKey;
  final Set<String> triggerKeys;

  const StationVisitRecord({
    this.id,
    required this.userId,
    required this.stationId,
    required this.visitedAtUtc,
    required this.taipeiDateKey,
    this.triggerKeys = const <String>{},
  });

  factory StationVisitRecord.fromSqlite(Map<String, Object?> row) {
    final rawTriggerKeys = row['trigger_keys_json']?.toString() ?? '[]';
    final triggerKeys = <String>{};
    try {
      final decoded = jsonDecode(rawTriggerKeys);
      if (decoded is List) {
        triggerKeys.addAll(
          decoded
              .map((value) => value.toString())
              .where((value) => value.isNotEmpty),
        );
      }
    } catch (_) {
      // 舊資料或損壞資料視為沒有活動 trigger，不影響走訪歷史本身。
    }

    final visitedAtMs = (row['visited_at_utc_ms'] as num?)?.toInt() ?? 0;
    return StationVisitRecord(
      id: (row['id'] as num?)?.toInt(),
      userId: row['user_id']?.toString() ?? '',
      stationId: row['station_id']?.toString() ?? '',
      visitedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        visitedAtMs,
        isUtc: true,
      ),
      taipeiDateKey: row['taipei_date_key']?.toString() ?? '',
      triggerKeys: Set<String>.unmodifiable(triggerKeys),
    );
  }
}

class StationFacilityUsageRecord {
  final int? id;
  final String userId;
  final String stationId;
  final String facilityId;
  final DateTime usedAtUtc;
  final String taipeiDateKey;
  final Map<String, int> rewardCounts;

  const StationFacilityUsageRecord({
    this.id,
    required this.userId,
    required this.stationId,
    required this.facilityId,
    required this.usedAtUtc,
    required this.taipeiDateKey,
    this.rewardCounts = const <String, int>{},
  });

  factory StationFacilityUsageRecord.fromSqlite(Map<String, Object?> row) {
    final rewards = <String, int>{};
    final rawRewards = row['reward_counts_json']?.toString() ?? '{}';

    try {
      final decoded = jsonDecode(rawRewards);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          final key = entry.key.toString();
          final amount = entry.value is num ? (entry.value as num).toInt() : 0;
          if (key.isNotEmpty && amount > 0) {
            rewards[key] = amount;
          }
        }
      }
    } catch (_) {
      // 舊資料或損壞資料視為本次沒有活動素材，不影響設施使用紀錄。
    }

    final usedAtMs = (row['used_at_utc_ms'] as num?)?.toInt() ?? 0;
    return StationFacilityUsageRecord(
      id: (row['id'] as num?)?.toInt(),
      userId: row['user_id']?.toString() ?? '',
      stationId: row['station_id']?.toString() ?? '',
      facilityId: row['facility_id']?.toString() ?? '',
      usedAtUtc: DateTime.fromMillisecondsSinceEpoch(usedAtMs, isUtc: true),
      taipeiDateKey: row['taipei_date_key']?.toString() ?? '',
      rewardCounts: Map<String, int>.unmodifiable(rewards),
    );
  }
}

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

  static const String _visitDatabaseName = 'near_station_visits.db';
  static const String _visitTable = 'station_visit_history';
  static const String _facilityUsageTable = 'station_facility_usage_history';
  static Future<Database>? _visitDatabaseFuture;

  /// 初始化全部站點。
  ///
  /// 既有程式仍可維持：
  /// `await StationService.ensureLoaded();`
  static Future<void> ensureLoaded({
    StationLoadProgress? onProgress,
    bool forceReload = false,
    FirebaseRemoteConfig? activatedRemoteConfig,
    String? contentVersion,
    bool remoteDataAvailable = true,
  }) {
    if (_initialized && !forceReload) {
      onProgress?.call(1.0, '站點資料已就緒');
      return Future<void>.value();
    }

    if (_loadFuture != null && !forceReload) {
      return _loadFuture!;
    }

    final future = _loadStations(
      onProgress: onProgress,
      activatedRemoteConfig: activatedRemoteConfig,
      contentVersion: contentVersion,
      remoteDataAvailable: remoteDataAvailable,
    );
    _loadFuture = future;

    return future.whenComplete(() {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    });
  }

  static Future<void> _loadStations({
    StationLoadProgress? onProgress,
    FirebaseRemoteConfig? activatedRemoteConfig,
    String? contentVersion,
    required bool remoteDataAvailable,
  }) async {
    onProgress?.call(0.04, '正在連接站點索引');

    try {
      if (remoteDataAvailable && contentVersion != null) {
        final loadedFromMatchingCache = await _loadCachedStations(
          version: contentVersion,
          onProgress: onProgress,
        );
        if (loadedFromMatchingCache) return;
      } else if (!remoteDataAvailable) {
        final loadedFromLastSuccess = await _loadCachedStations(
          onProgress: onProgress,
        );
        if (loadedFromLastSuccess) return;
      }

      final remoteConfig =
          activatedRemoteConfig ?? FirebaseRemoteConfig.instance;

      // 保留 AppUpdateService 已經設定好的 fetchSettings，這裡只補預設值。
      await remoteConfig.setDefaults(<String, Object>{_remoteConfigKey: '[]'});

      onProgress?.call(0.10, '正在同步區域清單');
      // InitPage can pass the already activated Remote Config instance so the
      // whole initialization flow performs only one fetchAndActivate(). Keep
      // the old fallback for callers outside InitPage.
      if (activatedRemoteConfig == null) {
        await remoteConfig.fetchAndActivate();
      }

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
      try {
        await InitContentCacheService.write(
          dataset: InitContentCacheService.stationsDataset,
          version: contentVersion,
          payload: _encodeStations(loadedStations),
        );
      } catch (error, stackTrace) {
        debugPrint('Station cache write skipped: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      onProgress?.call(1.0, '站點資料載入完成');
    } catch (error, stackTrace) {
      debugPrint('StationService initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      final loadedFromLastSuccess = await _loadCachedStations(
        onProgress: onProgress,
      );
      if (loadedFromLastSuccess) return;

      _initialized = false;

      if (error is StationInitializationException) {
        await CrashReportingService.recordCaughtError(
          error,
          stackTrace,
          feature: 'station_data',
          operation: 'initialize_without_cache',
        );
        rethrow;
      }

      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'station_data',
        operation: 'initialize_without_cache',
      );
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

  static Future<bool> _loadCachedStations({
    String? version,
    StationLoadProgress? onProgress,
  }) async {
    try {
      final raw = version == null
          ? await InitContentCacheService.readLatest(
              InitContentCacheService.stationsDataset,
            )
          : await InitContentCacheService.readExact(
              dataset: InitContentCacheService.stationsDataset,
              version: version,
            );
      if (raw == null) return false;

      onProgress?.call(0.20, '正在讀取本機站點資料');
      final stations = _decodeStations(
        Uint8List.fromList(utf8.encode(raw)),
        sourceName: '本機快取',
      );
      if (stations.isEmpty) return false;

      _allStations
        ..clear()
        ..addAll(stations);
      _initialized = true;
      onProgress?.call(1.0, '已載入本機站點資料');
      return true;
    } catch (error, stackTrace) {
      debugPrint('Station cache read skipped: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  static String _encodeStations(List<Station> stations) {
    return jsonEncode(<Map<String, dynamic>>[
      for (final station in stations)
        <String, dynamic>{
          'parentId': station.parentId,
          'id': station.id,
          'nameZh': station.nameZh,
          'nameEn': station.nameEn,
          'lat': station.lat,
          'lon': station.lon,
          'radius': station.radius,
          'tags': station.tags,
        },
    ]);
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

  /// 將任意時間轉成台北時間的 yyyyMMdd。
  ///
  /// 使用固定 UTC+8，而不是手機 local timezone，避免使用者人在其他時區時
  /// 「每日午夜刷新」的判斷漂移。
  static String taipeiDateKey(DateTime time) {
    final taipei = time.toUtc().add(const Duration(hours: 8));
    return '${taipei.year.toString().padLeft(4, '0')}'
        '${taipei.month.toString().padLeft(2, '0')}'
        '${taipei.day.toString().padLeft(2, '0')}';
  }

  /// 讀取某玩家在「台北時間同一天」進入某站點的所有本地走訪紀錄。
  ///
  /// 只讀 SQLite，不會產生 Firebase usage。
  static Future<List<StationVisitRecord>> getLocalStationVisitsForTaipeiDay({
    required String userId,
    required String stationId,
    DateTime? dayContaining,
  }) async {
    final normalizedUserId = userId.trim();
    final normalizedStationId = stationId.trim();
    if (normalizedUserId.isEmpty || normalizedStationId.isEmpty) {
      return const <StationVisitRecord>[];
    }

    final dateKey = taipeiDateKey(dayContaining ?? DateTime.now());
    final database = await _stationVisitDatabase();
    final rows = await database.query(
      _visitTable,
      where: 'user_id = ? AND station_id = ? AND taipei_date_key = ?',
      whereArgs: <Object?>[normalizedUserId, normalizedStationId, dateKey],
      orderBy: 'visited_at_utc_ms ASC',
    );

    return rows.map(StationVisitRecord.fromSqlite).toList(growable: false);
  }

  /// 紀錄一次實際進站。
  ///
  /// [triggerKeys] 是這次進站已經「嘗試過」的限時活動掉落規則。
  /// 不論掉落是否命中都會記錄，所以同站點、同一天、同一 triggerKey
  /// 不會再次骰機率；不同 triggerKey 仍彼此獨立。
  static Future<void> recordLocalStationVisit({
    required String userId,
    required String stationId,
    DateTime? visitedAt,
    Set<String> triggerKeys = const <String>{},
  }) async {
    final normalizedUserId = userId.trim();
    final normalizedStationId = stationId.trim();
    if (normalizedUserId.isEmpty || normalizedStationId.isEmpty) return;

    final visitedAtUtc = (visitedAt ?? DateTime.now()).toUtc();
    final database = await _stationVisitDatabase();
    final normalizedTriggerKeys =
        triggerKeys
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList(growable: false)
          ..sort();

    await database.insert(_visitTable, <String, Object?>{
      'user_id': normalizedUserId,
      'station_id': normalizedStationId,
      'visited_at_utc_ms': visitedAtUtc.millisecondsSinceEpoch,
      'taipei_date_key': taipeiDateKey(visitedAtUtc),
      'trigger_keys_json': jsonEncode(normalizedTriggerKeys),
    });
  }

  /// 讀取某玩家在「台北時間同一天」的所有站點設施使用紀錄。
  ///
  /// 這是 Limited Time Event 每日上限判斷的本地資料來源，
  /// 只讀 SQLite，不會產生 Firebase usage。
  static Future<List<StationFacilityUsageRecord>>
  getLocalStationFacilityUsesForTaipeiDay({
    required String userId,
    DateTime? dayContaining,
  }) async {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      return const <StationFacilityUsageRecord>[];
    }

    final dateKey = taipeiDateKey(dayContaining ?? DateTime.now());
    final database = await _stationVisitDatabase();
    final rows = await database.query(
      _facilityUsageTable,
      where: 'user_id = ? AND taipei_date_key = ?',
      whereArgs: <Object?>[normalizedUserId, dateKey],
      orderBy: 'used_at_utc_ms ASC',
    );

    return rows
        .map(StationFacilityUsageRecord.fromSqlite)
        .toList(growable: false);
  }

  /// 紀錄一次「成功使用站點設施」。
  ///
  /// [rewardCounts] 只記錄這次實際取得的 Limited Time Event 素材。
  /// 即使沒有命中任何掉落，也仍會留下設施使用紀錄。
  static Future<void> recordLocalStationFacilityUse({
    required String userId,
    required String stationId,
    required String facilityId,
    DateTime? usedAt,
    Map<String, int> rewardCounts = const <String, int>{},
  }) async {
    final normalizedUserId = userId.trim();
    final normalizedStationId = stationId.trim();
    final normalizedFacilityId = facilityId.trim();
    if (normalizedUserId.isEmpty ||
        normalizedStationId.isEmpty ||
        normalizedFacilityId.isEmpty) {
      return;
    }

    final usedAtUtc = (usedAt ?? DateTime.now()).toUtc();
    final normalizedRewards = <String, int>{};
    for (final entry in rewardCounts.entries) {
      final key = entry.key.trim();
      if (key.isNotEmpty && entry.value > 0) {
        normalizedRewards[key] = entry.value;
      }
    }

    final database = await _stationVisitDatabase();
    await database.insert(_facilityUsageTable, <String, Object?>{
      'user_id': normalizedUserId,
      'station_id': normalizedStationId,
      'facility_id': normalizedFacilityId,
      'used_at_utc_ms': usedAtUtc.millisecondsSinceEpoch,
      'taipei_date_key': taipeiDateKey(usedAtUtc),
      'reward_counts_json': jsonEncode(normalizedRewards),
    });
  }

  /// 從 station selection 進入實體站點時，記錄一次每日走訪。
  ///
  /// 先讀 SQLite，避免同一台裝置在同一個台北日因進出站重複使用
  /// Firestore。Firestore 的 counter 更新仍放在 transaction 內，避免
  /// 多裝置同時進站時互相覆蓋。
  ///
  /// 星火小屋／次元連結不會呼叫這個方法，因此不會被計入。
  static Future<void> trackStationVisit(String stationId) async {
    try {
      final uid = AppData.stationUser?.uid;
      final normalizedStationId = stationId.trim();
      if (uid == null || uid.trim().isEmpty || normalizedStationId.isEmpty) {
        return;
      }

      final todayVisits = await getLocalStationVisitsForTaipeiDay(
        userId: uid,
        stationId: normalizedStationId,
      );
      if (todayVisits.isNotEmpty) return;

      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('history')
          .doc('station_history');

      final visitedAt = Timestamp.now();
      final todayDateKey = taipeiDateKey(visitedAt.toDate());
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(docRef);
        final data = snapshot.data() ?? <String, dynamic>{};
        final stationEntries = _readStationHistoryEntries(data);
        final normalizedEntriesById = <String, Map<String, dynamic>>{};
        for (final entry in stationEntries) {
          final id = entry['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;

          final normalizedEntry = <String, dynamic>{'id': id};
          final rawCounter = entry['counter'];
          if (rawCounter is num) {
            normalizedEntry['counter'] = rawCounter.toInt();
          }
          final timestamp = entry['timestamp'];
          if (timestamp is Timestamp) {
            normalizedEntry['timestamp'] = timestamp;
          }

          final existing = normalizedEntriesById[id];
          if (existing == null) {
            normalizedEntriesById[id] = normalizedEntry;
            continue;
          }

          final existingCounter = existing['counter'];
          final incomingCounter = normalizedEntry['counter'];
          if (incomingCounter is num &&
              (existingCounter is! num ||
                  incomingCounter.toInt() > existingCounter.toInt())) {
            existing['counter'] = incomingCounter.toInt();
          }

          final existingTimestamp = existing['timestamp'];
          if (existingTimestamp is! Timestamp && timestamp is Timestamp) {
            existing['timestamp'] = timestamp;
          } else if (existingTimestamp is Timestamp &&
              timestamp is Timestamp &&
              timestamp.compareTo(existingTimestamp) > 0) {
            existing['timestamp'] = timestamp;
          }
        }

        final stationEntry = normalizedEntriesById[normalizedStationId];
        if (stationEntry == null) {
          normalizedEntriesById[normalizedStationId] = <String, dynamic>{
            'id': normalizedStationId,
            'counter': 1,
            'timestamp': visitedAt,
          };
        } else {
          final lastTimestamp = stationEntry['timestamp'];
          final visitedToday =
              lastTimestamp is Timestamp &&
              taipeiDateKey(lastTimestamp.toDate()) == todayDateKey;
          if (!visitedToday) {
            final currentCounter =
                (stationEntry['counter'] as num?)?.toInt() ?? 0;
            stationEntry['counter'] = currentCounter + 1;
            stationEntry['timestamp'] = visitedAt;
          }
        }

        final update = <String, dynamic>{
          'station_list': normalizedEntriesById.values.toList(growable: false),
        };
        if (data.containsKey('station list of map')) {
          update['station list of map'] = FieldValue.delete();
        }

        transaction.set(docRef, update, SetOptions(merge: true));
      });

      // Firestore 成功後才標記本地，失敗時下次仍可重試，不會遺失一次計數。
      await recordLocalStationVisit(
        userId: uid,
        stationId: normalizedStationId,
      );
    } catch (error) {
      debugPrint('Error tracking station visit: $error');
    }
  }

  /// 讀取新舊兩種 station history 欄位，並保留所有曾經到過的站點。
  static List<Map<String, dynamic>> _readStationHistoryEntries(
    Map<String, dynamic> data,
  ) {
    final entries = <Map<String, dynamic>>[];
    for (final key in <String>['station_list', 'station list of map']) {
      final rawList = data[key];
      if (rawList is! List) continue;

      for (final item in rawList) {
        if (item is Map) {
          entries.add(Map<String, dynamic>.from(item));
        }
      }
    }
    return entries;
  }

  static Future<Database> _stationVisitDatabase() {
    return _visitDatabaseFuture ??= _openStationVisitDatabase();
  }

  static Future<Database> _openStationVisitDatabase() async {
    final databaseDirectory = await getDatabasesPath();
    final databasePath = path.join(databaseDirectory, _visitDatabaseName);

    return openDatabase(
      databasePath,
      version: 2,
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE $_visitTable (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            station_id TEXT NOT NULL,
            visited_at_utc_ms INTEGER NOT NULL,
            taipei_date_key TEXT NOT NULL,
            trigger_keys_json TEXT NOT NULL DEFAULT '[]'
          )
        ''');

        await database.execute('''
          CREATE INDEX idx_station_visit_daily
          ON $_visitTable(user_id, station_id, taipei_date_key)
        ''');

        await database.execute('''
          CREATE TABLE $_facilityUsageTable (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            station_id TEXT NOT NULL,
            facility_id TEXT NOT NULL,
            used_at_utc_ms INTEGER NOT NULL,
            taipei_date_key TEXT NOT NULL,
            reward_counts_json TEXT NOT NULL DEFAULT '{}'
          )
        ''');

        await database.execute('''
          CREATE INDEX idx_station_facility_usage_daily
          ON $_facilityUsageTable(user_id, taipei_date_key)
        ''');
      },
      onUpgrade: (database, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await database.execute('''
            CREATE TABLE IF NOT EXISTS $_facilityUsageTable (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id TEXT NOT NULL,
              station_id TEXT NOT NULL,
              facility_id TEXT NOT NULL,
              used_at_utc_ms INTEGER NOT NULL,
              taipei_date_key TEXT NOT NULL,
              reward_counts_json TEXT NOT NULL DEFAULT '{}'
            )
          ''');

          await database.execute('''
            CREATE INDEX IF NOT EXISTS idx_station_facility_usage_daily
            ON $_facilityUsageTable(user_id, taipei_date_key)
          ''');
        }
      },
    );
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
