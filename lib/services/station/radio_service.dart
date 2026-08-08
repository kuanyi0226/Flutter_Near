// lib/services/station/radio_service.dart

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';
import 'package:near/classes/artifact.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/materials/inventory_dictionary.dart';
import 'package:near/services/local_database_service.dart';
import 'package:near/services/station_service.dart';

/// 單一可演奏音高的定義。
class StudioNoteDefinition {
  final String note;
  final String solfege;
  final int midi;

  const StudioNoteDefinition({
    required this.note,
    required this.solfege,
    required this.midi,
  });
}

/// 可擴充的錄音室樂器定義。
///
/// 未來新增樂器時，只需要在 RadioService.getStudioInstrument() 裡新增一個
/// definition；StudioWidget 不需要知道 Firebase Storage 路徑與 player pool。
class StudioInstrumentDefinition {
  final String id;
  final String inventoryKey;
  final int voicesPerNote;
  final List<InstrumentFileSpec> files;
  final List<StudioNoteDefinition> notes;

  const StudioInstrumentDefinition({
    required this.id,
    required this.inventoryKey,
    required this.files,
    required this.notes,
    this.voicesPerNote = 4,
  });

  /// 顯示名稱統一以 InventoryDictionary 為唯一來源，避免錄音室另外寫死名稱。
  String get nameZh => InventoryDictionary.get(inventoryKey).nameZh;
  String get nameEn => InventoryDictionary.get(inventoryKey).nameEn;
}

/// 黑膠內的一個音符事件。
class StudioNoteEvent {
  final String note;
  final int midi;
  final int atMs;
  final double velocity;

  const StudioNoteEvent({
    required this.note,
    required this.midi,
    required this.atMs,
    required this.velocity,
  });

  factory StudioNoteEvent.fromMap(Map<String, dynamic> map) {
    return StudioNoteEvent(
      note: (map['note'] ?? '').toString(),
      midi: (map['midi'] as num?)?.toInt() ?? 0,
      atMs: (map['atMs'] as num?)?.toInt() ?? 0,
      velocity: ((map['velocity'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.0, 1.0)
          .toDouble(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'note': note,
    'midi': midi,
    'atMs': atMs,
    'velocity': velocity,
  };
}

/// 黑膠的一條錄音軌。
class StudioTrack {
  final String id;
  final String instrumentId;
  final List<StudioNoteEvent> events;

  const StudioTrack({
    required this.id,
    required this.instrumentId,
    required this.events,
  });

  factory StudioTrack.fromMap(Map<String, dynamic> map) {
    final rawEvents = map['events'];
    final events = rawEvents is List
        ? rawEvents
              .whereType<Map>()
              .map(
                (event) => StudioNoteEvent.fromMap(
                  Map<String, dynamic>.from(event),
                ),
              )
              .where((event) => event.note.isNotEmpty)
              .toList(growable: false)
        : const <StudioNoteEvent>[];

    return StudioTrack(
      id: (map['id'] ?? '').toString(),
      instrumentId: (map['instrumentId'] ?? '').toString(),
      events: events,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'instrumentId': instrumentId,
    'events': events.map((event) => event.toMap()).toList(growable: false),
  };
}

class StudioInstrumentPrepareResult {
  final String instrumentId;
  final int totalFiles;
  final bool alreadyReady;

  const StudioInstrumentPrepareResult({
    required this.instrumentId,
    required this.totalFiles,
    required this.alreadyReady,
  });
}

class VinylFinalizeResult {
  final CraftedArtifact artifact;
  final Map<String, dynamic> updatedInventory;
  final String collectableKey;
  final int remainingMiniVinyl;

  const VinylFinalizeResult({
    required this.artifact,
    required this.updatedInventory,
    required this.collectableKey,
    required this.remainingMiniVinyl,
  });
}

class RadioService {
  static const String xylophoneInventoryKey = '[item]xylophone';
  static const String miniVinylInventoryKey = '[item]mini_vinyl';
  static const int vinylMaxDurationMs = 30000;

  static const StudioInstrumentDefinition xylophoneInstrument =
      StudioInstrumentDefinition(
        id: 'xylophone',
        inventoryKey: xylophoneInventoryKey,
        voicesPerNote: 4,
        files: <InstrumentFileSpec>[
          InstrumentFileSpec(key: 'C5', fileName: 'xylophone_C5.wav'),
          InstrumentFileSpec(key: 'D5', fileName: 'xylophone_D5.wav'),
          InstrumentFileSpec(key: 'E5', fileName: 'xylophone_E5.wav'),
          InstrumentFileSpec(key: 'F5', fileName: 'xylophone_F5.wav'),
          InstrumentFileSpec(key: 'G5', fileName: 'xylophone_G5.wav'),
          InstrumentFileSpec(key: 'A5', fileName: 'xylophone_A5.wav'),
          InstrumentFileSpec(key: 'B5', fileName: 'xylophone_B5.wav'),
          InstrumentFileSpec(key: 'C6', fileName: 'xylophone_C6.wav'),
        ],
        notes: <StudioNoteDefinition>[
          StudioNoteDefinition(note: 'C5', solfege: 'Do', midi: 72),
          StudioNoteDefinition(note: 'D5', solfege: 'Re', midi: 74),
          StudioNoteDefinition(note: 'E5', solfege: 'Mi', midi: 76),
          StudioNoteDefinition(note: 'F5', solfege: 'Fa', midi: 77),
          StudioNoteDefinition(note: 'G5', solfege: 'Sol', midi: 79),
          StudioNoteDefinition(note: 'A5', solfege: 'La', midi: 81),
          StudioNoteDefinition(note: 'B5', solfege: 'Si', midi: 83),
          StudioNoteDefinition(note: 'C6', solfege: 'Do', midi: 84),
        ],
      );

  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final LocalDatabaseService _localDb = LocalDatabaseService.instance;
  final Random _random = Random();

  /// Studio audio runtime cache. 只活在目前這個 RadioWidget lifecycle。
  final Map<String, Map<String, String>> _samplePathsByInstrument =
      <String, Map<String, String>>{};
  final Map<String, Map<String, List<AudioPlayer>>> _voicePoolsByInstrument =
      <String, Map<String, List<AudioPlayer>>>{};
  final Map<String, Map<String, int>> _voiceCursorByInstrument =
      <String, Map<String, int>>{};
  final Set<String> _readyInstrumentIds = <String>{};
  final Set<String> _preparingInstrumentIds = <String>{};

  /// 共用音樂播放器排程。唱片機、聊天室與錄音室都使用同一份 music data。
  final List<Timer> _musicPlaybackTimers = <Timer>[];
  Timer? _musicPlaybackCompletionTimer;
  int _musicPlaybackGeneration = 0;

  RadioService({this.stationId = ''});

  // ---------------------------------------------------------------------------
  // Radio
  // ---------------------------------------------------------------------------

  /// 檢查並更新每日轉台次數 (每個站點獨立計算)
  Future<bool> canTuneRadio(String userId) async {
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final tuneRef = _firestore
        .collection('users')
        .doc(userId)
        .collection('radio_tunes')
        .doc(stationId);

    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(tuneRef);

      String? lastTuneDate;
      int tuneCount = 0;

      if (snapshot.exists) {
        final data = snapshot.data()!;
        lastTuneDate = data['lastTuneDate'] as String?;
        tuneCount = data['tuneCount'] ?? 0;
      }

      if (lastTuneDate != todayStr) {
        transaction.set(tuneRef, {'lastTuneDate': todayStr, 'tuneCount': 1});
        return true;
      } else if (tuneCount < AppData.RadioUseLimit) {
        transaction.update(tuneRef, {'tuneCount': tuneCount + 1});
        return true;
      }
      return false;
    });
  }

  /// 記憶殘片 / 系統音 / 全世界錄音
  Future<String> getTunedAudioUrl() async {
    final roll = _random.nextInt(100);

    if (roll < 25) {
      final fragIndex = _random.nextInt(50) + 1;
      const memoryCharacters = <String>[
        'basketball_boy',
        'ballerina',
        'dame',
        'supreme_empress',
      ];
      final selectedCharacter =
          memoryCharacters[_random.nextInt(memoryCharacters.length)];
      return '[MEMORY]$selectedCharacter:$fragIndex';
    } else if (roll < 40) {
      return _getRandomAudioFromFolder('radio/official');
    } else {
      final globalUrl = await _getRandomAudioFromFolder('radio/stations');
      if (globalUrl.isEmpty) {
        return _storage.ref('radio/noise.m4a').getDownloadURL();
      }
      return globalUrl;
    }
  }

  Future<String> _getRandomAudioFromFolder(String folderPath) async {
    try {
      final result = await _storage.ref(folderPath).listAll();
      if (result.items.isEmpty) return '';
      final randomRef = result.items[_random.nextInt(result.items.length)];
      return randomRef.getDownloadURL();
    } catch (_) {
      return '';
    }
  }

  /// 上傳玩家錄音 (儲存至全世界共用的 radio/stations 資料夾)
  Future<void> uploadStationRecord(String filePath, String userId) async {
    final folderRef = _storage.ref('radio/stations');

    try {
      final result = await folderRef.listAll();
      if (result.items.length >= 1000) {
        final refToDelete = result.items[_random.nextInt(result.items.length)];
        await refToDelete.delete();
      }

      final fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${stationId}_$userId.m4a';
      final fileRef = folderRef.child(fileName);
      await fileRef.putFile(
        File(filePath),
        SettableMetadata(contentType: 'audio/mp4'),
      );
    } catch (_) {
      throw Exception('上傳全域廣播紀錄失敗');
    }
  }

  // ---------------------------------------------------------------------------
  // Shared studio / craft helpers
  // ---------------------------------------------------------------------------

  /// 只應在 RadioWidget 剛進入時呼叫一次。
  /// StudioWidget 本身不再讀 users/{uid}。
  Future<Map<String, dynamic>> loadUserInventory(String userId) async {
    final snapshot = await _firestore.collection('users').doc(userId).get();
    if (!snapshot.exists) return <String, dynamic>{};
    return Map<String, dynamic>.from(
      snapshot.data()?['inventory'] as Map? ?? const <String, dynamic>{},
    );
  }

  /// 通用 Artifact 查詢：SQLite -> Firestore -> SQLite。
  ///
  /// 唱片機、聊天室分享、背包都應透過 RadioService 使用這個入口，
  /// 不需要各自直接碰 Firestore。
  Future<CraftedArtifact?> getArtifact(String artifactId) {
    return _localDb.getArtifact(artifactId);
  }

  /// 通用 Artifact 批次查詢：先一次讀 SQLite，只對缺少的 id 回源 Firestore。
  Future<Map<String, CraftedArtifact>> getArtifacts(
    Iterable<String> artifactIds,
  ) {
    return _localDb.getArtifacts(artifactIds);
  }

  /// 唱片機專用便利函式。保留輸入順序，只回傳 vinyl artifact。
  Future<List<CraftedArtifact>> getVinylArtifacts(
    Iterable<String> artifactIds,
  ) async {
    final ids = artifactIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);

    if (ids.isEmpty) return const <CraftedArtifact>[];

    final byId = await getArtifacts(ids);
    return ids
        .map((id) => byId[id])
        .whereType<CraftedArtifact>()
        .where((artifact) => artifact.craftType == 'vinyl')
        .toList(growable: false);
  }

  /// UI 所有道具名稱都從 InventoryDictionary 取得。
  String getInventoryItemNameZh(String inventoryKey) =>
      InventoryDictionary.get(inventoryKey).nameZh;

  String getInventoryItemNameEn(String inventoryKey) =>
      InventoryDictionary.get(inventoryKey).nameEn;

  StudioInstrumentDefinition getStudioInstrument(String instrumentId) {
    switch (instrumentId) {
      case 'xylophone':
        return xylophoneInstrument;
      default:
        throw ArgumentError('Unknown studio instrument: $instrumentId');
    }
  }

  bool isStudioInstrumentReady(String instrumentId) =>
      _readyInstrumentIds.contains(instrumentId);

  bool isStudioInstrumentPreparing(String instrumentId) =>
      _preparingInstrumentIds.contains(instrumentId);

  /// Local-first：已有檔案完全不碰 Firebase Storage；缺少才下載。
  /// player pool 由 service 持有，因此在收音機/錄音室切換時不會重建。
  Future<StudioInstrumentPrepareResult> prepareStudioInstrument(
    String instrumentId, {
    void Function(int completed, int total)? onProgress,
  }) async {
    final definition = getStudioInstrument(instrumentId);

    if (_readyInstrumentIds.contains(instrumentId)) {
      onProgress?.call(definition.files.length, definition.files.length);
      return StudioInstrumentPrepareResult(
        instrumentId: instrumentId,
        totalFiles: definition.files.length,
        alreadyReady: true,
      );
    }

    // 避免快速連點造成同一樂器重複下載/重建 pool。
    if (_preparingInstrumentIds.contains(instrumentId)) {
      while (_preparingInstrumentIds.contains(instrumentId)) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      if (!_readyInstrumentIds.contains(instrumentId)) {
        throw StateError('${definition.nameZh}載入失敗');
      }
      return StudioInstrumentPrepareResult(
        instrumentId: instrumentId,
        totalFiles: definition.files.length,
        alreadyReady: true,
      );
    }

    _preparingInstrumentIds.add(instrumentId);
    try {
      final filePaths = await _localDb.ensureInstrumentFiles(
        instrumentId: definition.id,
        files: definition.files,
        onProgress: onProgress,
      );

      await disposeStudioInstrument(instrumentId);

      final paths = <String, String>{};
      final pools = <String, List<AudioPlayer>>{};
      final cursors = <String, int>{};

      for (final note in definition.notes) {
        final path = filePaths[note.note];
        if (path == null) {
          throw StateError('缺少 ${note.note} 音檔');
        }
        paths[note.note] = path;
        pools[note.note] = List<AudioPlayer>.generate(
          definition.voicesPerNote,
          (_) => AudioPlayer(),
          growable: false,
        );
        cursors[note.note] = 0;
      }

      _samplePathsByInstrument[instrumentId] = paths;
      _voicePoolsByInstrument[instrumentId] = pools;
      _voiceCursorByInstrument[instrumentId] = cursors;
      _readyInstrumentIds.add(instrumentId);

      return StudioInstrumentPrepareResult(
        instrumentId: instrumentId,
        totalFiles: definition.files.length,
        alreadyReady: false,
      );
    } finally {
      _preparingInstrumentIds.remove(instrumentId);
    }
  }

  Future<void> playStudioNote(
    String instrumentId,
    String note, {
    double volume = 1.0,
  }) async {
    final path = _samplePathsByInstrument[instrumentId]?[note];
    final pool = _voicePoolsByInstrument[instrumentId]?[note];
    final cursorMap = _voiceCursorByInstrument[instrumentId];
    if (path == null || pool == null || pool.isEmpty || cursorMap == null) {
      return;
    }

    final index = (cursorMap[note] ?? 0) % pool.length;
    cursorMap[note] = (index + 1) % pool.length;
    final player = pool[index];

    try {
      await player.stop();
      await player.play(
        DeviceFileSource(path),
        volume: volume.clamp(0.0, 1.0).toDouble(),
        mode: PlayerMode.lowLatency,
      );
    } catch (e) {
      // 播放單一 sample 失敗不應中斷整個錄音 session。
      // ignore: avoid_print
      print('[RadioService] sample playback failed ($instrumentId/$note): $e');
    }
  }

  /// 將 Artifact.craftData / buildVinylCraftData() 產生的資料解析成 tracks。
  ///
  /// 播放端不需要知道錄音室 Widget 的資料 class；唱片機與聊天室只要把
  /// artifact.craftData 原樣傳給 [playMusicData] 即可。
  List<StudioTrack> parseMusicData(Map<String, dynamic> musicData) {
    final rawTracks = musicData['tracks'];
    if (rawTracks is! List) return const <StudioTrack>[];

    return rawTracks
        .whereType<Map>()
        .map((raw) => StudioTrack.fromMap(Map<String, dynamic>.from(raw)))
        .where(
          (track) => track.instrumentId.isNotEmpty && track.events.isNotEmpty,
        )
        .toList(growable: false);
  }

  /// 共用音樂播放入口。
  ///
  /// [musicData] 直接接受黑膠 artifact 的 `craftData`：
  /// {
  ///   schemaVersion,
  ///   maxDurationMs,
  ///   recordedLengthMs,
  ///   instrumentIds,
  ///   tracks: [{ instrumentId, events: [{ note, atMs, velocity, ... }] }]
  /// }
  ///
  /// 此 function 會：
  /// 1. 解析所有 track。
  /// 2. Local-first 準備需要的樂器 sample；本機已有時不讀 Storage。
  /// 3. 依 atMs 排程播放。
  ///
  /// 同一個 RadioService 同時間只保留一個 music-data playback；再次呼叫會先
  /// 取消上一首的排程。手動敲擊單音仍可透過 [playStudioNote]。
  Future<void> playMusicData(
    Map<String, dynamic> musicData, {
    Duration startDelay = const Duration(milliseconds: 70),
    void Function()? onCompleted,
  }) async {
    await stopMusicPlayback(stopVoices: true);

    final tracks = parseMusicData(musicData);
    if (tracks.isEmpty) {
      onCompleted?.call();
      return;
    }

    final instrumentIds = tracks
        .map((track) => track.instrumentId)
        .where((id) => id.isNotEmpty)
        .toSet();

    // 先準備完整音源，確保真正開始計時後不會因下載造成各軌錯位。
    await Future.wait(
      instrumentIds.map((instrumentId) => prepareStudioInstrument(instrumentId)),
    );

    final generation = ++_musicPlaybackGeneration;
    var lastEventMs = 0;

    for (final track in tracks) {
      for (final event in track.events) {
        if (event.atMs < 0 || event.atMs > vinylMaxDurationMs) continue;
        if (event.atMs > lastEventMs) lastEventMs = event.atMs;

        final timer = Timer(
          startDelay + Duration(milliseconds: event.atMs),
          () {
            if (generation != _musicPlaybackGeneration) return;
            unawaited(
              playStudioNote(
                track.instrumentId,
                event.note,
                volume: event.velocity,
              ),
            );
          },
        );
        _musicPlaybackTimers.add(timer);
      }
    }

    final declaredLength =
        (musicData['recordedLengthMs'] as num?)?.toInt() ?? lastEventMs;
    final completionAtMs = max(lastEventMs, declaredLength)
        .clamp(0, vinylMaxDurationMs)
        .toInt();

    _musicPlaybackCompletionTimer = Timer(
      startDelay + Duration(milliseconds: completionAtMs + 350),
      () {
        if (generation != _musicPlaybackGeneration) return;
        _musicPlaybackTimers.clear();
        _musicPlaybackCompletionTimer = null;
        onCompleted?.call();
      },
    );
  }

  /// 只停止由 [playMusicData] 建立的排程。
  ///
  /// [stopVoices] 為 true 時會一併停止目前 sample 尾音，適合按下停止鍵；
  /// 為 false 時只取消尚未觸發的事件。
  Future<void> stopMusicPlayback({bool stopVoices = true}) async {
    _musicPlaybackGeneration += 1;

    for (final timer in _musicPlaybackTimers) {
      timer.cancel();
    }
    _musicPlaybackTimers.clear();

    _musicPlaybackCompletionTimer?.cancel();
    _musicPlaybackCompletionTimer = null;

    if (stopVoices) {
      await stopStudioAudio();
    }
  }

  Future<void> stopStudioAudio() async {
    for (final pools in _voicePoolsByInstrument.values) {
      for (final players in pools.values) {
        for (final player in players) {
          try {
            await player.stop();
          } catch (_) {}
        }
      }
    }
  }

  Future<void> disposeStudioInstrument(String instrumentId) async {
    final pools = _voicePoolsByInstrument.remove(instrumentId);
    _samplePathsByInstrument.remove(instrumentId);
    _voiceCursorByInstrument.remove(instrumentId);
    _readyInstrumentIds.remove(instrumentId);

    if (pools == null) return;
    for (final players in pools.values) {
      for (final player in players) {
        try {
          await player.dispose();
        } catch (_) {}
      }
    }
  }

  Future<void> disposeStudioAudio() async {
    await stopMusicPlayback(stopVoices: true);
    final ids = _voicePoolsByInstrument.keys.toList(growable: false);
    for (final id in ids) {
      await disposeStudioInstrument(id);
    }
    _preparingInstrumentIds.clear();
  }

  Map<String, dynamic> buildVinylCraftData(List<StudioTrack> tracks) {
    final eventCount = tracks.fold<int>(
      0,
      (sum, track) => sum + track.events.length,
    );

    var recordedLengthMs = 0;
    for (final track in tracks) {
      for (final event in track.events) {
        if (event.atMs > recordedLengthMs) recordedLengthMs = event.atMs;
      }
    }

    return <String, dynamic>{
      'schemaVersion': 1,
      'maxDurationMs': vinylMaxDurationMs,
      'recordedLengthMs': recordedLengthMs,
      'instrumentIds': tracks
          .map((track) => track.instrumentId)
          .toSet()
          .toList(growable: false),
      'eventCount': eventCount,
      'tracks': tracks.map((track) => track.toMap()).toList(growable: false),
    };
  }

  /// 原子化消耗一張迷你黑膠、建立 artifact、加入 collectable。
  ///
  /// 這裡仍保留 transaction 對 user document 的 1 次讀取：這不是切換頁面造成
  /// 的重複讀取，而是為了避免兩台裝置同時壓製造成 mini_vinyl 被超扣。
  Future<VinylFinalizeResult> finalizeVinyl({
    required String userId,
    required String creatorName,
    required String name,
    required List<StudioTrack> tracks,
  }) async {
    if (tracks.isEmpty) throw StateError('至少錄下一個音，才能壓製黑膠。');

    final artifactRef = _firestore.collection('artifacts').doc();
    final userRef = _firestore.collection('users').doc(userId);
    final artifactId = artifactRef.id;
    final collectableKey = CollectableRef.inventoryKeyForArtifact(
      craftType: 'vinyl',
      artifactId: artifactId,
    );

    // StationService 在 App 初始化後通常已是記憶體 cache；ensureLoaded() 在已載入
    // 狀態不會重新讀 Remote Config / Storage。這裡只保證 artifact 一定盡量寫入中文站名。
    await StationService.ensureLoaded();
    final station = StationService.getStationById(stationId);
    if (station == null) {
      throw StateError('找不到製作站點資料：$stationId');
    }
    final stationName = station.nameZh.trim().isNotEmpty
        ? station.nameZh.trim()
        : station.id;

    final artifact = CraftedArtifact(
      id: artifactId,
      craftType: 'vinyl',
      name: name.trim().isEmpty ? '未命名黑膠' : name.trim(),
      creatorId: userId,
      creatorName: creatorName,
      stationId: stationId,
      stationName: stationName,
      createdAt: DateTime.now(),
      craftData: buildVinylCraftData(tracks),
    );

    var updatedInventory = <String, dynamic>{};
    var remainingMiniVinyl = 0;

    await _firestore.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      if (!userSnapshot.exists) throw StateError('找不到使用者資料');

      final inventory = Map<String, dynamic>.from(
        userSnapshot.data()?['inventory'] as Map? ?? const <String, dynamic>{},
      );

      final miniVinylCount =
          (inventory[miniVinylInventoryKey] as num?)?.toInt() ?? 0;
      if (miniVinylCount <= 0) {
        throw StateError('${getInventoryItemNameZh(miniVinylInventoryKey)}數量不足');
      }

      remainingMiniVinyl = miniVinylCount - 1;
      if (remainingMiniVinyl == 0) {
        inventory.remove(miniVinylInventoryKey);
      } else {
        inventory[miniVinylInventoryKey] = remainingMiniVinyl;
      }
      inventory[collectableKey] = 1;
      updatedInventory = Map<String, dynamic>.from(inventory);

      transaction.set(
        artifactRef,
        artifact.toFirestoreMap(createdAtValue: FieldValue.serverTimestamp()),
      );
      transaction.set(userRef, <String, dynamic>{
        'inventory': inventory,
      }, SetOptions(merge: true));
    });

    // 新作品本機已有完整資料，直接 cache，之後背包不用再讀 artifact。
    await _localDb.cacheArtifact(artifact);

    return VinylFinalizeResult(
      artifact: artifact,
      updatedInventory: updatedInventory,
      collectableKey: collectableKey,
      remainingMiniVinyl: remainingMiniVinyl,
    );
  }
}
