// lib/services/local_database_service.dart

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../classes/artifact.dart';

class InstrumentFileSpec {
  /// 邏輯音名，例如 C5 / D5 / kick。
  final String key;

  /// Firebase Storage 與本機實際檔名。
  final String fileName;

  const InstrumentFileSpec({required this.key, required this.fileName});
}

/// Near 的本機持久化入口。
///
/// 負責：
/// 1. 樂器 sample 下載到 Application Support，下載一次後永久重用。
/// 2. CraftedArtifact SQLite cache。
/// 3. artifact 讀取策略：Local first -> Firestore fallback -> Local cache。
///
/// Artifact 被視為 immutable；因此成功 cache 後不設 TTL，能最大幅降低
/// Firestore reads。若未來有「可編輯 artifact」，再對該 craftType 加 version。
class LocalDatabaseService {
  LocalDatabaseService._();

  static final LocalDatabaseService instance = LocalDatabaseService._();

  static const String _databaseName = 'near_local_cache.db';
  static const int _databaseVersion = 2;

  static const String _artifactTable = 'artifact_cache';
  static const String _localSettingsTable = 'local_settings';
  static const String _interestCategoriesTable = 'interest_category_selections';
  static const String _interestAnswersTable = 'interest_answers';
  static const String _interestPromptsTable = 'interest_daily_prompts';

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Database? _database;

  Future<Database> get _db async {
    final existing = _database;
    if (existing != null && existing.isOpen) return existing;

    final dbDirectory = await getDatabasesPath();
    final path = p.join(dbDirectory, _databaseName);

    _database = await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_artifactTable (
            id TEXT PRIMARY KEY,
            json TEXT NOT NULL,
            cached_at INTEGER NOT NULL
          )
        ''');
        await _createInterestTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createInterestTables(db);
        }
      },
    );

    return _database!;
  }

  static Future<void> _createInterestTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_localSettingsTable (
        user_id TEXT NOT NULL,
        setting_key TEXT NOT NULL,
        value TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL,
        PRIMARY KEY (user_id, setting_key)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_local_settings_user
      ON $_localSettingsTable(user_id)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_interestCategoriesTable (
        user_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        selected INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL,
        PRIMARY KEY (user_id, category_id)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_interest_categories_selected
      ON $_interestCategoriesTable(user_id, selected)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_interestAnswersTable (
        user_id TEXT NOT NULL,
        question_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        option_id TEXT NOT NULL,
        bank_version TEXT NOT NULL,
        question_revision INTEGER NOT NULL,
        answered_at_ms INTEGER NOT NULL,
        PRIMARY KEY (user_id, question_id)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_interest_answers_category
      ON $_interestAnswersTable(user_id, category_id)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_interest_answers_time
      ON $_interestAnswersTable(user_id, answered_at_ms)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_interestPromptsTable (
        user_id TEXT NOT NULL,
        taipei_date_key TEXT NOT NULL,
        mode TEXT NOT NULL,
        question_ids TEXT NOT NULL,
        status TEXT NOT NULL,
        shown_at_ms INTEGER NOT NULL,
        completed_at_ms INTEGER,
        PRIMARY KEY (user_id, taipei_date_key)
      )
    ''');
  }

  Future<String?> getLocalSetting({
    required String userId,
    required String key,
  }) async {
    final db = await _db;
    final rows = await db.query(
      _localSettingsTable,
      columns: const <String>['value'],
      where: 'user_id = ? AND setting_key = ?',
      whereArgs: <Object?>[userId, key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value']?.toString();
  }

  Future<void> setLocalSetting({
    required String userId,
    required String key,
    required String value,
  }) async {
    final db = await _db;
    await db.insert(_localSettingsTable, <String, Object?>{
      'user_id': userId,
      'setting_key': key,
      'value': value,
      'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Set<String>> getSelectedInterestCategories(String userId) async {
    final db = await _db;
    final rows = await db.query(
      _interestCategoriesTable,
      columns: const <String>['category_id'],
      where: 'user_id = ? AND selected = 1',
      whereArgs: <Object?>[userId],
    );
    return rows
        .map((row) => row['category_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  Future<void> setSelectedInterestCategories({
    required String userId,
    required Set<String> categoryIds,
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        _interestCategoriesTable,
        where: 'user_id = ?',
        whereArgs: <Object?>[userId],
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final categoryId in categoryIds) {
        await txn.insert(_interestCategoriesTable, <String, Object?>{
          'user_id': userId,
          'category_id': categoryId,
          'selected': 1,
          'updated_at_ms': now,
        });
      }
    });
  }

  Future<void> saveInterestAnswer({
    required String userId,
    required String questionId,
    required String categoryId,
    required String optionId,
    required String bankVersion,
    required int questionRevision,
    DateTime? answeredAt,
  }) async {
    final db = await _db;
    await db.insert(_interestAnswersTable, <String, Object?>{
      'user_id': userId,
      'question_id': questionId,
      'category_id': categoryId,
      'option_id': optionId,
      'bank_version': bankVersion,
      'question_revision': questionRevision,
      'answered_at_ms': (answeredAt ?? DateTime.now()).millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveInterestAnswers({
    required String userId,
    required List<Map<String, Object?>> answers,
  }) async {
    if (answers.isEmpty) return;
    final db = await _db;
    await db.transaction((txn) async {
      for (final answer in answers) {
        await txn.insert(_interestAnswersTable, <String, Object?>{
          ...answer,
          'user_id': userId,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<Map<String, Object?>>> getInterestAnswers(String userId) async {
    final db = await _db;
    return db.query(
      _interestAnswersTable,
      where: 'user_id = ?',
      whereArgs: <Object?>[userId],
      orderBy: 'answered_at_ms ASC',
    );
  }

  Future<Map<String, Object?>?> getInterestPrompt({
    required String userId,
    required String taipeiDateKey,
  }) async {
    final db = await _db;
    final rows = await db.query(
      _interestPromptsTable,
      where: 'user_id = ? AND taipei_date_key = ?',
      whereArgs: <Object?>[userId, taipeiDateKey],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveInterestPrompt({
    required String userId,
    required String taipeiDateKey,
    required String mode,
    required String questionIds,
    required String status,
  }) async {
    final db = await _db;
    await db.insert(_interestPromptsTable, <String, Object?>{
      'user_id': userId,
      'taipei_date_key': taipeiDateKey,
      'mode': mode,
      'question_ids': questionIds,
      'status': status,
      'shown_at_ms': DateTime.now().millisecondsSinceEpoch,
      'completed_at_ms': status == 'completed'
          ? DateTime.now().millisecondsSinceEpoch
          : null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------------------------------------------------------------------------
  // Instrument resources
  // ---------------------------------------------------------------------------

  /// 確保某樂器的所有音檔都存在本機。
  ///
  /// Firebase Storage:
  ///   resources/audio/instruments/{instrumentId}/{fileName}
  ///
  /// Local:
  ///   ApplicationSupport/near_resources/audio/instruments/{instrumentId}/...
  ///
  /// 只下載缺少或 0-byte 的檔案，不呼叫 getDownloadURL，直接使用
  /// Firebase Storage writeToFile，減少額外步驟與 URL 管理。
  Future<Map<String, String>> ensureInstrumentFiles({
    required String instrumentId,
    required List<InstrumentFileSpec> files,
    void Function(int completed, int total)? onProgress,
  }) async {
    final directory = await _instrumentDirectory(instrumentId);
    final result = <String, String>{};
    final missing = <({InstrumentFileSpec spec, File target})>[];

    var completed = 0;

    // 先做純本機檢查，不對 Storage listAll / getDownloadURL。
    for (final spec in files) {
      final target = File(p.join(directory.path, spec.fileName));
      result[spec.key] = target.path;

      if (await _isValidLocalFile(target)) {
        completed += 1;
        onProgress?.call(completed, files.length);
      } else {
        missing.add((spec: spec, target: target));
      }
    }

    // 以固定批次下載，避免 88 鍵樂器同時建立過多網路與檔案連線。
    // 本機已有的檔案仍完全不碰 Storage。
    const maxConcurrentDownloads = 4;
    for (
      var start = 0;
      start < missing.length;
      start += maxConcurrentDownloads
    ) {
      final end = (start + maxConcurrentDownloads)
          .clamp(0, missing.length)
          .toInt();
      await Future.wait(
        missing.sublist(start, end).map((entry) async {
          await _downloadInstrumentFile(
            instrumentId: instrumentId,
            fileName: entry.spec.fileName,
            target: entry.target,
          );
          completed += 1;
          onProgress?.call(completed, files.length);
        }),
      );
    }

    return result;
  }

  /// 不下載，只檢查目前已有的音檔。
  Future<Map<String, String>?> getExistingInstrumentFiles({
    required String instrumentId,
    required List<InstrumentFileSpec> files,
  }) async {
    final directory = await _instrumentDirectory(instrumentId);
    final result = <String, String>{};

    for (final spec in files) {
      final file = File(p.join(directory.path, spec.fileName));
      if (!await _isValidLocalFile(file)) return null;
      result[spec.key] = file.path;
    }

    return result;
  }

  Future<void> clearInstrumentFiles(String instrumentId) async {
    final directory = await _instrumentDirectory(instrumentId);
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  Future<Directory> _instrumentDirectory(String instrumentId) async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(
      p.join(
        support.path,
        'near_resources',
        'audio',
        'instruments',
        instrumentId,
      ),
    );

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return directory;
  }

  Future<bool> _isValidLocalFile(File file) async {
    if (!await file.exists()) return false;
    try {
      return await file.length() > 32;
    } catch (_) {
      return false;
    }
  }

  Future<void> _downloadInstrumentFile({
    required String instrumentId,
    required String fileName,
    required File target,
  }) async {
    final partial = File('${target.path}.part');

    if (await partial.exists()) {
      await partial.delete();
    }

    try {
      final ref = _storage.ref(
        'resources/audio/instruments/$instrumentId/$fileName',
      );

      await ref.writeToFile(partial);

      if (!await _isValidLocalFile(partial)) {
        throw StateError('下載完成但檔案無效：$fileName');
      }

      if (await target.exists()) {
        await target.delete();
      }
      await partial.rename(target.path);
    } catch (_) {
      if (await partial.exists()) {
        await partial.delete();
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Artifact cache
  // ---------------------------------------------------------------------------

  Future<CraftedArtifact?> getCachedArtifact(String artifactId) async {
    if (artifactId.trim().isEmpty) return null;

    final db = await _db;
    final rows = await db.query(
      _artifactTable,
      columns: const <String>['json'],
      where: 'id = ?',
      whereArgs: <Object?>[artifactId],
      limit: 1,
    );

    if (rows.isEmpty) return null;

    try {
      final jsonText = rows.first['json'] as String;
      final decoded = jsonDecode(jsonText);
      if (decoded is! Map) return null;
      return CraftedArtifact.fromMap(
        Map<String, dynamic>.from(decoded),
        fallbackId: artifactId,
      );
    } catch (_) {
      // Cache 壞掉時移除，下一次自然回源 Firestore。
      await db.delete(
        _artifactTable,
        where: 'id = ?',
        whereArgs: <Object?>[artifactId],
      );
      return null;
    }
  }

  Future<void> cacheArtifact(CraftedArtifact artifact) async {
    final db = await _db;

    await db.insert(_artifactTable, <String, Object?>{
      'id': artifact.id,
      'json': jsonEncode(artifact.toCacheMap()),
      'cached_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> cacheArtifacts(Iterable<CraftedArtifact> artifacts) async {
    final list = artifacts.toList(growable: false);
    if (list.isEmpty) return;

    final db = await _db;
    final batch = db.batch();
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final artifact in list) {
      batch.insert(_artifactTable, <String, Object?>{
        'id': artifact.id,
        'json': jsonEncode(artifact.toCacheMap()),
        'cached_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }

    await batch.commit(noResult: true);
  }

  /// 單筆讀取：SQLite -> Firestore -> SQLite。
  Future<CraftedArtifact?> getArtifact(String artifactId) async {
    final cached = await getCachedArtifact(artifactId);
    if (cached != null) return cached;

    final document = await _firestore
        .collection('artifacts')
        .doc(artifactId)
        .get();
    if (!document.exists) return null;

    final artifact = CraftedArtifact.fromFirestore(document);
    await cacheArtifact(artifact);
    return artifact;
  }

  /// 多筆讀取，背包使用。
  ///
  /// 先一次從 SQLite 找出已有資料，只對 missing ids 查 Firestore。
  /// Firestore 使用 whereIn 分批查詢，減少 network round trips；
  /// Firestore billing 仍只會對實際回傳的 document 計 reads。
  Future<Map<String, CraftedArtifact>> getArtifacts(
    Iterable<String> artifactIds,
  ) async {
    final ids = artifactIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);

    if (ids.isEmpty) return <String, CraftedArtifact>{};

    final found = <String, CraftedArtifact>{};
    final db = await _db;

    // SQLite 一次最多通常可接受數百個 bind variables。
    // 背包數量預期很小，仍以 500 分批避免未來擴充踩限制。
    for (final chunk in _chunks(ids, 500)) {
      final placeholders = List<String>.filled(chunk.length, '?').join(',');
      final rows = await db.query(
        _artifactTable,
        columns: const <String>['id', 'json'],
        where: 'id IN ($placeholders)',
        whereArgs: chunk,
      );

      for (final row in rows) {
        try {
          final id = row['id'] as String;
          final decoded = jsonDecode(row['json'] as String);
          if (decoded is Map) {
            found[id] = CraftedArtifact.fromMap(
              Map<String, dynamic>.from(decoded),
              fallbackId: id,
            );
          }
        } catch (_) {
          // 個別 cache 損壞不阻塞其他資料。
        }
      }
    }

    final missing = ids.where((id) => !found.containsKey(id)).toList();
    if (missing.isEmpty) return found;

    final downloaded = <CraftedArtifact>[];

    // Firestore `in` 查詢使用保守的 30 個一批。
    for (final chunk in _chunks(missing, 30)) {
      final snapshot = await _firestore
          .collection('artifacts')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();

      for (final document in snapshot.docs) {
        final artifact = CraftedArtifact.fromFirestore(document);
        found[artifact.id] = artifact;
        downloaded.add(artifact);
      }
    }

    if (downloaded.isNotEmpty) {
      await cacheArtifacts(downloaded);
    }

    return found;
  }

  Future<void> removeCachedArtifact(String artifactId) async {
    final db = await _db;
    await db.delete(
      _artifactTable,
      where: 'id = ?',
      whereArgs: <Object?>[artifactId],
    );
  }

  Future<void> clearArtifactCache() async {
    final db = await _db;
    await db.delete(_artifactTable);
  }

  List<List<T>> _chunks<T>(List<T> source, int size) {
    final chunks = <List<T>>[];
    for (var i = 0; i < source.length; i += size) {
      final end = (i + size < source.length) ? i + size : source.length;
      chunks.add(source.sublist(i, end));
    }
    return chunks;
  }
}
