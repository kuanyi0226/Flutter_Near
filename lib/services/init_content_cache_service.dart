import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// Remote Config 只保存各初始化資料的版本；實際內容沿用既有來源。
class InitContentVersions {
  static const String remoteConfigKey = 'init_content_versions';
  static const String defaultRemoteConfigJson =
      '{"schemaVersion":1,"datasets":{}}';

  final int schemaVersion;
  final String? stations;
  final String? limitedTimeEvents;
  final String? interestQuestions;
  final String? badgeInfo;
  final String? officialMarket;

  const InitContentVersions({
    this.schemaVersion = 1,
    this.stations,
    this.limitedTimeEvents,
    this.interestQuestions,
    this.badgeInfo,
    this.officialMarket,
  });

  factory InitContentVersions.fromRemoteConfig(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const InitContentVersions();

    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('init_content_versions 必須是 JSON object');
    }

    final root = Map<String, dynamic>.from(decoded);
    final rawDatasets = root['datasets'];
    final datasets = rawDatasets is Map
        ? Map<String, dynamic>.from(rawDatasets)
        : <String, dynamic>{};

    return InitContentVersions(
      schemaVersion: (root['schemaVersion'] as num?)?.toInt() ?? 1,
      stations: _readVersion(datasets['stations'] ?? root['stations']),
      limitedTimeEvents: _readVersion(
        datasets['limited_time_events'] ??
            datasets['limitedTimeEvents'] ??
            root['limited_time_events'] ??
            root['limitedTimeEvents'],
      ),
      interestQuestions: _readVersion(
        datasets['interest_questions'] ??
            datasets['interestQuestions'] ??
            root['interest_questions'] ??
            root['interestQuestions'],
      ),
      badgeInfo: _readVersion(
        datasets['badge_info'] ??
            datasets['badgeInfo'] ??
            root['badge_info'] ??
            root['badgeInfo'],
      ),
      officialMarket: _readVersion(
        datasets['official_market'] ??
            datasets['officialMarket'] ??
            root['official_market'] ??
            root['officialMarket'],
      ),
    );
  }

  static String? _readVersion(dynamic value) {
    final dynamic rawVersion = value is Map ? value['version'] : value;
    final version = rawVersion?.toString().trim() ?? '';
    if (version.isEmpty || version.length > 128) return null;
    return version;
  }
}

/// 保存初始化資料最後一次成功解析的原始 JSON。
///
/// 每個版本使用獨立檔案，metadata 最後才更新，因此下載或寫入中斷時，
/// 前一份成功快取仍然可用。
class InitContentCacheService {
  InitContentCacheService._();

  static const String stationsDataset = 'stations';
  static const String limitedTimeEventsDataset = 'limited_time_events';
  static const String interestQuestionsDataset = 'interest_questions';
  static const String badgeInfoDataset = 'badge_info';
  static const String officialMarketDataset = 'official_market';
  static const int _cacheSchemaVersion = 1;
  static const Set<String> _supportedDatasets = <String>{
    stationsDataset,
    limitedTimeEventsDataset,
    interestQuestionsDataset,
    badgeInfoDataset,
    officialMarketDataset,
  };

  static Future<String?> readExact({
    required String dataset,
    required String version,
  }) async {
    _validateDataset(dataset);
    final normalizedVersion = version.trim();
    if (normalizedVersion.isEmpty) return null;

    final directory = await _cacheDirectory(create: false);
    if (directory == null) return null;

    final file = File(
      path.join(directory.path, _payloadFileName(dataset, normalizedVersion)),
    );
    return _readPayload(file);
  }

  static Future<String?> readLatest(String dataset) async {
    _validateDataset(dataset);
    final directory = await _cacheDirectory(create: false);
    if (directory == null) return null;

    final metadataFile = File(
      path.join(directory.path, '$dataset.latest.json'),
    );
    if (!await metadataFile.exists()) return null;

    try {
      final decoded = jsonDecode(await metadataFile.readAsString());
      if (decoded is! Map) return null;

      final metadata = Map<String, dynamic>.from(decoded);
      if ((metadata['cacheSchemaVersion'] as num?)?.toInt() !=
          _cacheSchemaVersion) {
        return null;
      }

      final fileName = metadata['fileName']?.toString().trim() ?? '';
      if (!fileName.startsWith('$dataset.') || !fileName.endsWith('.json')) {
        return null;
      }

      return _readPayload(File(path.join(directory.path, fileName)));
    } catch (_) {
      return null;
    }
  }

  static Future<void> write({
    required String dataset,
    required String? version,
    required String payload,
  }) async {
    _validateDataset(dataset);
    final normalizedPayload = payload.trim();
    if (normalizedPayload.isEmpty) return;

    // 先確認內容至少是合法 JSON，避免把明顯損壞的回應設為最新快取。
    jsonDecode(normalizedPayload);

    final normalizedVersion = version?.trim().isNotEmpty == true
        ? version!.trim()
        : 'unversioned';
    final directory = (await _cacheDirectory(create: true))!;
    final payloadName = _payloadFileName(dataset, normalizedVersion);
    final payloadFile = File(path.join(directory.path, payloadName));

    await _writeAtomically(payloadFile, normalizedPayload);

    final metadata = jsonEncode(<String, dynamic>{
      'cacheSchemaVersion': _cacheSchemaVersion,
      'dataVersion': normalizedVersion,
      'fileName': payloadName,
      'savedAtUtc': DateTime.now().toUtc().toIso8601String(),
    });
    await _writeAtomically(
      File(path.join(directory.path, '$dataset.latest.json')),
      metadata,
    );

    await _removeOldPayloads(
      directory: directory,
      dataset: dataset,
      keepFileName: payloadName,
    );
  }

  static Future<Directory?> _cacheDirectory({required bool create}) async {
    final supportDirectory = await getApplicationSupportDirectory();
    final directory = Directory(
      path.join(supportDirectory.path, 'init_content_cache'),
    );

    if (create) {
      await directory.create(recursive: true);
      return directory;
    }

    return await directory.exists() ? directory : null;
  }

  static Future<String?> _readPayload(File file) async {
    try {
      if (!await file.exists()) return null;
      final payload = await file.readAsString();
      if (payload.trim().isEmpty) return null;
      jsonDecode(payload);
      return payload;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeAtomically(File target, String contents) async {
    final temporary = File('${target.path}.part');
    await temporary.writeAsString(contents, flush: true);

    try {
      await temporary.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) await target.delete();
      await temporary.rename(target.path);
    }
  }

  static Future<void> _removeOldPayloads({
    required Directory directory,
    required String dataset,
    required String keepFileName,
  }) async {
    try {
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final fileName = path.basename(entity.path);
        if (fileName == keepFileName || fileName == '$dataset.latest.json') {
          continue;
        }
        if (fileName.startsWith('$dataset.') && fileName.endsWith('.json')) {
          await entity.delete();
        }
      }
    } catch (_) {
      // 清理舊版本失敗不影響已完成的最新快取。
    }
  }

  static String _payloadFileName(String dataset, String version) {
    final encodedVersion = base64Url.encode(utf8.encode(version));
    return '$dataset.$encodedVersion.json';
  }

  static void _validateDataset(String dataset) {
    if (!_supportedDatasets.contains(dataset)) {
      throw ArgumentError.value(dataset, 'dataset', '不支援的初始化資料類型');
    }
  }
}
