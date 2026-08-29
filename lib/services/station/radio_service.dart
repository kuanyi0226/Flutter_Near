// lib/services/station/radio_service.dart

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:near/classes/artifact.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/materials/inventory_dictionary.dart';
import 'package:near/services/crash_reporting_service.dart';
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

  /// 保留既有 public API；新共用 pool 以 [maxPolyphony] 控制總 player 數。
  final int voicesPerNote;
  final int maxPolyphony;
  final bool supportsHold;
  final int minimumTriggerDurationMs;
  final int releaseFadeDurationMs;
  final List<InstrumentFileSpec> files;
  final List<StudioNoteDefinition> notes;

  const StudioInstrumentDefinition({
    required this.id,
    required this.inventoryKey,
    required this.files,
    required this.notes,
    this.voicesPerNote = 4,
    this.maxPolyphony = 16,
    this.supportsHold = false,
    this.minimumTriggerDurationMs = 0,
    this.releaseFadeDurationMs = 90,
  });

  /// 顯示名稱統一以 InventoryDictionary 為唯一來源，避免錄音室另外寫死名稱。
  String get nameZh => InventoryDictionary.get(inventoryKey).nameZh;
  String get nameEn => InventoryDictionary.get(inventoryKey).nameEn;
}

/// 黑膠內的一個音符事件。
class StudioNoteEvent {
  /// schema v2 會把 instrumentId 同時保留在 event，舊資料則由 track 補入。
  final String instrumentId;
  final String note;
  final int midi;
  final int atMs;
  final int durationMs;
  final double velocity;

  const StudioNoteEvent({
    this.instrumentId = '',
    required this.note,
    required this.midi,
    required this.atMs,
    this.durationMs = 0,
    required this.velocity,
  });

  factory StudioNoteEvent.fromMap(
    Map<String, dynamic> map, {
    String fallbackInstrumentId = '',
  }) {
    return StudioNoteEvent(
      instrumentId: (map['instrumentId'] ?? fallbackInstrumentId).toString(),
      note: (map['note'] ?? '').toString(),
      midi: (map['midi'] as num?)?.toInt() ?? 0,
      atMs: (map['atMs'] as num?)?.toInt() ?? 0,
      durationMs: ((map['durationMs'] as num?)?.toInt() ?? 0)
          .clamp(0, RadioService.vinylMaxDurationMs)
          .toInt(),
      velocity: ((map['velocity'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.0, 1.0)
          .toDouble(),
    );
  }

  Map<String, dynamic> toMap({
    String fallbackInstrumentId = '',
  }) => <String, dynamic>{
    'instrumentId': instrumentId.isEmpty ? fallbackInstrumentId : instrumentId,
    'note': note,
    'midi': midi,
    'atMs': atMs,
    'durationMs': durationMs,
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
    final instrumentId = (map['instrumentId'] ?? '').toString();
    final rawEvents = map['events'];
    final events = rawEvents is List
        ? rawEvents
              .whereType<Map>()
              .map(
                (event) => StudioNoteEvent.fromMap(
                  Map<String, dynamic>.from(event),
                  fallbackInstrumentId: instrumentId,
                ),
              )
              .where((event) => event.note.isNotEmpty)
              .toList(growable: false)
        : const <StudioNoteEvent>[];

    return StudioTrack(
      id: (map['id'] ?? '').toString(),
      instrumentId: instrumentId,
      events: events,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'instrumentId': instrumentId,
    'events': events
        .map((event) => event.toMap(fallbackInstrumentId: instrumentId))
        .toList(growable: false),
  };
}

/// 一次可被放開的樂器發聲；UI 只持有 token，不直接操作底層音訊 handle。
class StudioNotePlayback {
  final int voiceId;
  final String instrumentId;
  final String note;
  final int maximumDurationMs;
  final DateTime startedAt;

  const StudioNotePlayback({
    required this.voiceId,
    required this.instrumentId,
    required this.note,
    required this.maximumDurationMs,
    required this.startedAt,
  });
}

class _LoadedStudioSample {
  final AudioSource source;
  final int durationMs;

  const _LoadedStudioSample({required this.source, required this.durationMs});
}

class _StudioVoiceState {
  final int voiceId;
  final String instrumentId;
  final String note;
  final SoundHandle handle;
  final DateTime startedAt;
  final int maximumDurationMs;
  final double volume;
  Timer? cleanupTimer;

  _StudioVoiceState({
    required this.voiceId,
    required this.instrumentId,
    required this.note,
    required this.handle,
    required this.startedAt,
    required this.maximumDurationMs,
    required this.volume,
  });
}

class _ScheduledStudioVoice {
  final String instrumentId;
  final SoundHandle handle;

  const _ScheduledStudioVoice({
    required this.instrumentId,
    required this.handle,
  });
}

class _MusicScheduleEntry {
  final String instrumentId;
  final StudioNoteEvent event;
  final int scheduledAtMs;
  final int eventEndMs;
  final bool startsBeforePlayback;

  const _MusicScheduleEntry({
    required this.instrumentId,
    required this.event,
    required this.scheduledAtMs,
    required this.eventEndMs,
    required this.startsBeforePlayback,
  });
}

class _MusicPlaybackPlan {
  final int generation;
  final int playbackStartMs;
  final Duration engineStart;
  final List<_MusicScheduleEntry> entries;
  int nextEntryIndex = 0;

  _MusicPlaybackPlan({
    required this.generation,
    required this.playbackStartMs,
    required this.engineStart,
    required this.entries,
  });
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

typedef StudioInstrumentDownloadConfirmation =
    Future<bool> Function(List<StudioInstrumentDefinition> instruments);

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
  static const String grandPianoInventoryKey = '[item]grand_piano';
  static const String miniVinylInventoryKey = '[item]mini_vinyl';
  static const int vinylMaxDurationMs = 30000;

  static const List<String> _chromaticNoteNames = <String>[
    'C',
    'Cs',
    'D',
    'Ds',
    'E',
    'F',
    'Fs',
    'G',
    'Gs',
    'A',
    'As',
    'B',
  ];

  static String noteNameForMidi(int midi) {
    final octave = midi ~/ 12 - 1;
    return '${_chromaticNoteNames[midi % 12]}$octave';
  }

  static List<StudioNoteDefinition> _buildGrandPianoNotes() {
    return List<StudioNoteDefinition>.generate(88, (index) {
      final midi = index + 21;
      final note = noteNameForMidi(midi);
      return StudioNoteDefinition(note: note, solfege: note, midi: midi);
    }, growable: false);
  }

  static List<InstrumentFileSpec> _buildGrandPianoFiles() {
    return List<InstrumentFileSpec>.generate(88, (index) {
      final note = noteNameForMidi(index + 21);
      return InstrumentFileSpec(key: note, fileName: 'piano_${note}_hq.wav');
    }, growable: false);
  }

  static const StudioInstrumentDefinition xylophoneInstrument =
      StudioInstrumentDefinition(
        id: 'xylophone',
        inventoryKey: xylophoneInventoryKey,
        voicesPerNote: 4,
        maxPolyphony: 32,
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

  static final StudioInstrumentDefinition grandPianoInstrument =
      StudioInstrumentDefinition(
        id: 'grand_piano',
        inventoryKey: grandPianoInventoryKey,
        voicesPerNote: 1,
        maxPolyphony: 24,
        supportsHold: true,
        minimumTriggerDurationMs: 180,
        releaseFadeDurationMs: 90,
        files: _buildGrandPianoFiles(),
        notes: _buildGrandPianoNotes(),
      );

  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final LocalDatabaseService _localDb = LocalDatabaseService.instance;
  final Random _random = Random();

  /// flutter_soloud 是整個 App 共用的 native 音訊引擎。
  ///
  /// 不能讓不同 RadioService instance 各自呼叫 init()，因為 flutter_soloud
  /// 在已初始化時再次 init 會先 deinit，會把其他頁面正在使用的音源一起卸載。
  static final SoLoud _studioEngine = SoLoud.instance;
  static Future<void>? _studioEngineInitFuture;
  static const MethodChannel _audioSessionChannel = MethodChannel(
    'tw.near.social/audio_session',
  );

  /// 樂器音檔只需要解碼一次。Storage 仍然只負責第一次下載，本地檔案完成後
  /// 會以 LoadMode.memory 載入 SoLoud；後續錄音室、唱片機、交易所試聽可直接
  /// 共用已解碼音源，不在演奏途中碰磁碟、Storage 或重新建立 player。
  static final Map<String, _LoadedStudioSample> _sharedSamplesByPath =
      <String, _LoadedStudioSample>{};
  static final Map<String, Future<_LoadedStudioSample>>
  _sharedSampleLoadsByPath = <String, Future<_LoadedStudioSample>>{};

  /// 每個 RadioService 只保存「這個樂器的 note -> 共用 AudioSource」映射。
  final Map<String, Map<String, AudioSource>> _sampleSourcesByInstrument =
      <String, Map<String, AudioSource>>{};
  final Map<String, Map<String, int>> _sampleDurationMsByInstrument =
      <String, Map<String, int>>{};

  final Set<String> _readyInstrumentIds = <String>{};
  final Set<String> _preparingInstrumentIds = <String>{};

  /// 即時演奏 voice。真正的混音由單一 SoLoud engine 完成，不再建立多個
  /// AudioPlayer / MediaPlayer / ExoPlayer。
  final Map<int, _StudioVoiceState> _liveStudioVoices =
      <int, _StudioVoiceState>{};
  int _nextVoiceId = 1;

  /// playMusicData() 以滑動視窗把近期樂譜送進 native scheduler。
  /// 音符仍由 native audio clock 觸發；Dart Timer 只負責提前補入下一批事件。
  final List<_ScheduledStudioVoice> _scheduledMusicVoices =
      <_ScheduledStudioVoice>[];
  _MusicPlaybackPlan? _musicPlaybackPlan;
  Timer? _musicSchedulingTimer;
  Timer? _musicPlaybackCompletionTimer;
  int _musicPlaybackGeneration = 0;

  RadioService({this.stationId = ''});

  static const int _studioEngineSampleRate = 44100;

  /// 1024 frames 在 44.1 kHz 約 23 ms。
  /// 仍保有可演奏延遲，同時避免 iOS 模擬器與較忙碌裝置在 512 frames 下
  /// 發生 underrun；underrun 會聽起來像連續細碎的電流聲。
  static const int _studioEngineBufferSize = 1024;

  /// 只預排近期事件，避免數百個尚未開始的 voice 一次塞滿 SoLoud，導致
  /// 開頭排程逾時、voice stealing 或 UI 已顯示播放但前幾個音尚未排入。
  static const int _musicScheduleHorizonMs = 1800;
  static const Duration _musicScheduleRefillInterval = Duration(
    milliseconds: 400,
  );

  /// UI 同時按鍵數遠低於這個值；提高上限是為了腳本黑膠在快速樂段中
  /// 產生大量重疊尾音時仍不需要 voice stealing。
  /// 保留給既有測試與呼叫端的公開容量契約。滑動排程不會一次建立整首曲目的
  /// voice，但快速琶音、延音與複音仍可在同一個近期視窗內大量重疊。
  static const int scheduledScoreVoiceCapacity = 512;
  static const int _studioMaxActiveVoices = scheduledScoreVoiceCapacity;

  Future<void> _ensureStudioEngineReady() async {
    if (_studioEngine.isInitialized) {
      _studioEngine.setMaxActiveVoiceCount(_studioMaxActiveVoices);
      return;
    }

    final pending = _studioEngineInitFuture;
    if (pending != null) {
      await pending;
      if (_studioEngine.isInitialized) {
        _studioEngine.setMaxActiveVoiceCount(_studioMaxActiveVoices);
      }
      return;
    }

    final initialization = _initializeStudioEngine();
    _studioEngineInitFuture = initialization;
    try {
      await initialization;
    } finally {
      if (identical(_studioEngineInitFuture, initialization)) {
        _studioEngineInitFuture = null;
      }
    }
  }

  Future<void> _initializeStudioEngine() async {
    if (_studioEngine.isInitialized) return;

    await prepareStudioAudioOutput();

    await _studioEngine.init(
      sampleRate: _studioEngineSampleRate,
      bufferSize: _studioEngineBufferSize,
      channels: Channels.stereo,
      lowLatency: true,
      automaticCleanup: false,
    );

    _studioEngine.setMaxActiveVoiceCount(_studioMaxActiveVoices);
  }

  /// iOS 的錄音套件會把共用 AVAudioSession 切到 playAndRecord；若沒有切回
  /// playback，藍牙與部分輸出路由可能降到通話品質。SoLoud 刻意不管理
  /// AVAudioSession，因此由 App 在樂器播放前明確恢復音樂輸出設定。
  Future<void> prepareStudioAudioOutput() async {
    if (!Platform.isIOS) return;
    try {
      await _audioSessionChannel.invokeMethod<void>('prepareMusicPlayback', {
        'sampleRate': _studioEngineSampleRate,
        'bufferSize': _studioEngineBufferSize,
      });
    } on MissingPluginException {
      // 非 iOS 測試環境不會註冊 native channel。
    } on PlatformException catch (error) {
      // 音訊 session 設定失敗時保留 SoLoud 原本行為，但留下可追查訊息。
      // ignore: avoid_print
      print('[RadioService] audio session setup failed: $error');
    }
  }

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
    } catch (error, stackTrace) {
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'station_radio',
        operation: 'upload_recording',
      );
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

  /// Firestore artifact 已由交易／宴會 transaction 處理後，清除本地副本。
  Future<void> removeArtifactCache(String artifactId) {
    return _localDb.removeCachedArtifact(artifactId);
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

  String getInventoryItemImagePath(String inventoryKey) =>
      InventoryDictionary.get(inventoryKey).imagePath;

  StudioInstrumentDefinition getStudioInstrument(String instrumentId) {
    switch (instrumentId) {
      case 'xylophone':
        return xylophoneInstrument;
      case 'grand_piano':
        return grandPianoInstrument;
      default:
        throw ArgumentError('Unknown studio instrument: $instrumentId');
    }
  }

  bool isStudioInstrumentReady(String instrumentId) =>
      _readyInstrumentIds.contains(instrumentId);

  bool isStudioInstrumentPreparing(String instrumentId) =>
      _preparingInstrumentIds.contains(instrumentId);

  /// Local-first：
  /// 1. SQLite / Application Support 已有音檔時不碰 Firebase Storage。
  /// 2. 缺少時才下載。
  /// 3. 檔案準備完成後，用 flutter_soloud LoadMode.memory 一次解碼進 RAM。
  ///
  /// UI、錄音資料與 craftData 格式完全不需要知道底層播放器已改成 SoLoud。
  Future<StudioInstrumentPrepareResult> prepareStudioInstrument(
    String instrumentId, {
    void Function(int completed, int total)? onProgress,
  }) async {
    await prepareStudioAudioOutput();
    final definition = getStudioInstrument(instrumentId);

    if (_readyInstrumentIds.contains(instrumentId)) {
      onProgress?.call(definition.files.length, definition.files.length);
      return StudioInstrumentPrepareResult(
        instrumentId: instrumentId,
        totalFiles: definition.files.length,
        alreadyReady: true,
      );
    }

    // 避免快速連點造成同一個 RadioService 重複準備相同樂器。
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
      await _ensureStudioEngineReady();

      final filePaths = await _localDb.ensureInstrumentFiles(
        instrumentId: definition.id,
        files: definition.files,
        onProgress: onProgress,
      );

      // 只清除此 RadioService 的 note -> source mapping。
      // 共用 SoLoud source 仍保留在 RAM，避免換頁後重新解碼 88 鍵鋼琴。
      await disposeStudioInstrument(instrumentId);

      final sources = <String, AudioSource>{};
      final durations = <String, int>{};

      /*
       * 逐音高載入而不是 Future.wait 88 個解碼：
       * - 真正播放前一定全部載入完成，所以播放期間沒有 I/O / decode。
       * - 避免第一次載入鋼琴時瞬間產生大量 native decoder / RAM 峰值。
       * - 同一路徑若另一個 RadioService 正在載入，_loadStudioSample() 會共用 Future。
       */
      for (final note in definition.notes) {
        final path = filePaths[note.note];
        if (path == null) {
          throw StateError('缺少 ${note.note} 音檔');
        }

        final sample = await _loadStudioSample(path);
        sources[note.note] = sample.source;
        durations[note.note] = sample.durationMs;
      }

      _sampleSourcesByInstrument[instrumentId] = sources;
      _sampleDurationMsByInstrument[instrumentId] = durations;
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

  Future<_LoadedStudioSample> _loadStudioSample(String path) async {
    final cached = _sharedSamplesByPath[path];
    if (cached != null) return cached;

    final pending = _sharedSampleLoadsByPath[path];
    if (pending != null) return pending;

    final loading = _loadStudioSampleInternal(path);
    _sharedSampleLoadsByPath[path] = loading;

    try {
      final loaded = await loading;
      _sharedSamplesByPath[path] = loaded;
      return loaded;
    } finally {
      if (identical(_sharedSampleLoadsByPath[path], loading)) {
        _sharedSampleLoadsByPath.remove(path);
      }
    }
  }

  Future<_LoadedStudioSample> _loadStudioSampleInternal(String path) async {
    await _ensureStudioEngineReady();

    // 保留原本 WAV parser：錄音 duration clamp 與舊版本完全相同。
    final durationMs = await _readWavDurationMs(path);

    final source = await _studioEngine.loadFile(
      path,
      mode: LoadMode.memory,
      autoDispose: false,
    );

    return _LoadedStudioSample(source: source, durationMs: durationMs);
  }

  int getStudioNoteDurationMs(String instrumentId, String note) {
    return _sampleDurationMsByInstrument[instrumentId]?[note] ?? 0;
  }

  Future<int> _readWavDurationMs(String path) async {
    final file = File(path);
    final handle = await file.open();
    try {
      final fileLength = await handle.length();
      final header = await handle.read(12);
      if (header.length != 12 ||
          String.fromCharCodes(header.take(4)) != 'RIFF' ||
          String.fromCharCodes(header.skip(8).take(4)) != 'WAVE') {
        throw StateError('不是有效的 WAV：$path');
      }

      var byteRate = 0;
      var dataBytes = 0;
      var offset = 12;
      while (offset + 8 <= fileLength && (byteRate == 0 || dataBytes == 0)) {
        await handle.setPosition(offset);
        final chunkHeader = await handle.read(8);
        if (chunkHeader.length != 8) break;
        final chunkId = String.fromCharCodes(chunkHeader.take(4));
        final chunkSize = ByteData.sublistView(
          Uint8List.fromList(chunkHeader),
          4,
          8,
        ).getUint32(0, Endian.little);
        final chunkDataOffset = offset + 8;

        if (chunkId == 'fmt ' && chunkSize >= 12) {
          await handle.setPosition(chunkDataOffset);
          final formatData = await handle.read(min(chunkSize, 16));
          if (formatData.length >= 12) {
            byteRate = ByteData.sublistView(
              Uint8List.fromList(formatData),
              8,
              12,
            ).getUint32(0, Endian.little);
          }
        } else if (chunkId == 'data') {
          dataBytes = chunkSize;
        }

        offset = chunkDataOffset + chunkSize + (chunkSize.isOdd ? 1 : 0);
      }

      if (byteRate <= 0 || dataBytes <= 0) {
        throw StateError('WAV 缺少 fmt/data chunk：$path');
      }
      return max(1, (dataBytes * 1000 / byteRate).round());
    } finally {
      await handle.close();
    }
  }

  Future<StudioNotePlayback?> startStudioNote(
    String instrumentId,
    String note, {
    double volume = 1.0,
  }) async {
    final source = _sampleSourcesByInstrument[instrumentId]?[note];
    final maximumDurationMs = getStudioNoteDurationMs(instrumentId, note);
    if (source == null || maximumDurationMs <= 0) return null;

    try {
      await _ensureStudioEngineReady();

      final normalizedVolume = volume.clamp(0.0, 1.0).toDouble();
      final handle = _studioEngine.play(source, volume: normalizedVolume);

      /*
       * 即時按鍵比背景 score 更重要。
       * 使用 protect 避免極端複雜的伴奏正在播放時，新按下的琴鍵因 active voice
       * 上限而被 engine 優先回收。
       */
      _studioEngine.setProtectVoice(handle, true);

      final voiceId = _nextVoiceId++;
      final startedAt = DateTime.now();
      final state = _StudioVoiceState(
        voiceId: voiceId,
        instrumentId: instrumentId,
        note: note,
        handle: handle,
        startedAt: startedAt,
        maximumDurationMs: maximumDurationMs,
        volume: normalizedVolume,
      );

      state.cleanupTimer = Timer(
        Duration(milliseconds: maximumDurationMs + 180),
        () {
          final current = _liveStudioVoices[voiceId];
          if (!identical(current, state)) return;
          _liveStudioVoices.remove(voiceId);
        },
      );

      _liveStudioVoices[voiceId] = state;

      return StudioNotePlayback(
        voiceId: voiceId,
        instrumentId: instrumentId,
        note: note,
        maximumDurationMs: maximumDurationMs,
        startedAt: startedAt,
      );
    } catch (e) {
      // 播放單一 sample 失敗不應中斷整個錄音 session。
      // ignore: avoid_print
      print('[RadioService] sample playback failed ($instrumentId/$note): $e');
      return null;
    }
  }

  Future<int> releaseStudioNote(
    StudioNotePlayback playback, {
    Duration? fadeDuration,
  }) async {
    var heldMs = DateTime.now()
        .difference(playback.startedAt)
        .inMilliseconds
        .clamp(0, playback.maximumDurationMs)
        .toInt();

    final state = _liveStudioVoices[playback.voiceId];
    if (state == null) return heldMs;

    final definition = getStudioInstrument(playback.instrumentId);
    final minimumTriggerMs = min(
      definition.minimumTriggerDurationMs,
      playback.maximumDurationMs,
    );

    final remainingTriggerMs = minimumTriggerMs - heldMs;
    if (remainingTriggerMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: remainingTriggerMs));

      if (!identical(_liveStudioVoices[playback.voiceId], state)) {
        return heldMs;
      }

      heldMs = DateTime.now()
          .difference(playback.startedAt)
          .inMilliseconds
          .clamp(0, playback.maximumDurationMs)
          .toInt();
    }

    state.cleanupTimer?.cancel();
    state.cleanupTimer = null;

    final fade =
        fadeDuration ??
        Duration(milliseconds: definition.releaseFadeDurationMs);

    try {
      if (!_studioEngine.getIsValidVoiceHandle(state.handle)) {
        return heldMs;
      }

      if (fade <= Duration.zero) {
        await _studioEngine.stop(state.handle);
      } else {
        /*
         * 淡出完全交由 native audio clock 執行。
         * 不再用 Dart 6 段 Timer 去改音量，因此 key-up 不會出現階梯式音量、
         * frame jank 也不會影響聲音淡出的時間。
         */
        final fadeStart =
            _studioEngine.getEngineTime() + const Duration(milliseconds: 1);
        _studioEngine.fadeScheduled(
          state.handle,
          fadeStart,
          0.0,
          fade,
          thenStop: true,
        );

        // 保留既有 API 語意：releaseStudioNote Future 在淡出結束後才完成。
        await Future<void>.delayed(fade + const Duration(milliseconds: 4));
      }
    } catch (_) {
      // 放開單音失敗不應影響其他聲部或錄音資料。
    } finally {
      if (identical(_liveStudioVoices[playback.voiceId], state)) {
        _liveStudioVoices.remove(playback.voiceId);
      }
    }

    return heldMs;
  }

  Future<void> playStudioNote(
    String instrumentId,
    String note, {
    double volume = 1.0,
  }) async {
    await startStudioNote(instrumentId, note, volume: volume);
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
  /// [musicData] 格式完全沿用既有黑膠 craftData，不做任何 schema 變更：
  /// {
  ///   schemaVersion,
  ///   maxDurationMs,
  ///   recordedLengthMs,
  ///   instrumentIds,
  ///   tracks: [{
  ///     instrumentId,
  ///     events: [{ instrumentId, note, atMs, durationMs, velocity }]
  ///   }]
  /// }
  ///
  /// 音訊架構變更：
  /// - 舊：每個 note 用 Dart Timer 到點後才呼叫 native AudioPlayer。
  /// - 新：以滑動視窗提前把近期 note 用 playScheduled() 排入 native scheduler。
  ///
  /// 每個視窗有 1.8 秒提前量，所以 UI rebuild、短暫 GC、動畫或 Firebase
  /// callback 不會影響音符間距，也不會把整曲待播 voice 一次塞進引擎。
  Future<bool> playMusicData(
    Map<String, dynamic> musicData, {
    Duration startDelay = const Duration(milliseconds: 70),
    int startPositionMs = 0,
    Set<String> mutedTrackIds = const <String>{},
    Set<String> soloTrackIds = const <String>{},
    StudioInstrumentDownloadConfirmation? confirmInstrumentDownload,
    void Function()? onCompleted,
  }) async {
    await stopMusicPlayback(stopVoices: true);
    await prepareStudioAudioOutput();

    final hasSoloTracks = soloTrackIds.isNotEmpty;
    final tracks = parseMusicData(musicData)
        .where(
          (track) =>
              !mutedTrackIds.contains(track.id) &&
              (!hasSoloTracks || soloTrackIds.contains(track.id)),
        )
        .toList(growable: false);
    if (tracks.isEmpty) {
      onCompleted?.call();
      return false;
    }

    final instrumentIds = tracks
        .map((track) => track.instrumentId)
        .where((id) => id.isNotEmpty)
        .toSet();

    final missingInstruments = <StudioInstrumentDefinition>[];
    for (final instrumentId in instrumentIds) {
      if (_readyInstrumentIds.contains(instrumentId)) continue;
      final definition = getStudioInstrument(instrumentId);
      final existing = await _localDb.getExistingInstrumentFiles(
        instrumentId: instrumentId,
        files: definition.files,
      );
      if (existing == null) missingInstruments.add(definition);
    }

    if (missingInstruments.isNotEmpty) {
      final confirmed = confirmInstrumentDownload == null
          ? false
          : await confirmInstrumentDownload(
              List<StudioInstrumentDefinition>.unmodifiable(missingInstruments),
            );
      if (!confirmed) return false;
    }

    // 真正開始 clock 之前，先把所有需要的 WAV 完整下載、解析並解碼進 RAM。
    await Future.wait(
      instrumentIds.map(
        (instrumentId) => prepareStudioInstrument(instrumentId),
      ),
    );
    await _ensureStudioEngineReady();

    final generation = ++_musicPlaybackGeneration;
    final playbackStartMs = startPositionMs
        .clamp(0, vinylMaxDurationMs)
        .toInt();

    var lastEventMs = playbackStartMs;
    final entries = <_MusicScheduleEntry>[];
    for (final track in tracks) {
      for (final event in track.events) {
        if (event.atMs < 0 || event.atMs > vinylMaxDurationMs) continue;

        final eventEndMs = min(
          vinylMaxDurationMs,
          event.atMs + max(0, event.durationMs),
        ).toInt();
        if (eventEndMs > lastEventMs) lastEventMs = eventEndMs;

        final startsBeforePlayback = event.atMs < playbackStartMs;
        final continuesPastPlayback =
            event.durationMs > 0 && eventEndMs > playbackStartMs;
        if (startsBeforePlayback && !continuesPastPlayback) continue;

        final instrumentId = event.instrumentId.isEmpty
            ? track.instrumentId
            : event.instrumentId;
        final source = _sampleSourcesByInstrument[instrumentId]?[event.note];
        final sampleDurationMs =
            _sampleDurationMsByInstrument[instrumentId]?[event.note] ?? 0;
        if (source == null || sampleDurationMs <= 0) continue;
        entries.add(
          _MusicScheduleEntry(
            instrumentId: instrumentId,
            event: event,
            scheduledAtMs: startsBeforePlayback ? playbackStartMs : event.atMs,
            eventEndMs: eventEndMs,
            startsBeforePlayback: startsBeforePlayback,
          ),
        );
      }
    }

    entries.sort((a, b) => a.scheduledAtMs.compareTo(b.scheduledAtMs));

    if (generation != _musicPlaybackGeneration) {
      await stopMusicPlayback(stopVoices: true);
      return false;
    }

    if (entries.isEmpty) {
      onCompleted?.call();
      return false;
    }

    final requestedStartDelay = startDelay < Duration.zero
        ? Duration.zero
        : startDelay;

    /*
     * 啟播只需要排入第一個滑動視窗，不再讓整首數百個 FFI 呼叫阻塞啟播。
     * 額外 260 ms 用於穩定喚醒 audio device 與完成第一批 native 排程；方法
     * 仍會等到距離 engineStart 剩 startDelay 才回傳，因此既有 UI clock 不變。
     */
    final schedulingLead = Duration(
      milliseconds: max(requestedStartDelay.inMilliseconds + 260, 360),
    );
    final engineStart = _studioEngine.getEngineTime() + schedulingLead;
    final plan = _MusicPlaybackPlan(
      generation: generation,
      playbackStartMs: playbackStartMs,
      engineStart: engineStart,
      entries: entries,
    );
    _musicPlaybackPlan = plan;

    _scheduleMusicThrough(plan, playbackStartMs + _musicScheduleHorizonMs);

    _musicSchedulingTimer = Timer.periodic(_musicScheduleRefillInterval, (
      timer,
    ) {
      if (generation != _musicPlaybackGeneration ||
          !identical(_musicPlaybackPlan, plan)) {
        timer.cancel();
        return;
      }

      final elapsed = _studioEngine.getEngineTime() - engineStart;
      final elapsedMs = max(0, elapsed.inMilliseconds);
      _scheduleMusicThrough(
        plan,
        playbackStartMs + elapsedMs + _musicScheduleHorizonMs,
      );

      if (plan.nextEntryIndex >= plan.entries.length) {
        timer.cancel();
        if (identical(_musicSchedulingTimer, timer)) {
          _musicSchedulingTimer = null;
        }
      }
    });

    /*
     * 保持既有 public API 的 startDelay 語意：
     * playMusicData() 回傳後，再過 startDelay 才真正開始出聲。
     *
     * schedulingLead 比 startDelay 多出的時間只用來提前把複雜樂譜送入
     * native scheduler，不會讓 StudioWidget 的 transport 與聲音錯位。
     */
    final returnAt = engineStart - requestedStartDelay;
    final waitUntilReturn = returnAt - _studioEngine.getEngineTime();
    if (waitUntilReturn > Duration.zero) {
      await Future<void>.delayed(waitUntilReturn);
    }

    if (generation != _musicPlaybackGeneration) {
      await stopMusicPlayback(stopVoices: true);
      return false;
    }

    final declaredLength =
        (musicData['recordedLengthMs'] as num?)?.toInt() ?? lastEventMs;
    final completionAtMs = max(
      lastEventMs,
      declaredLength,
    ).clamp(playbackStartMs, vinylMaxDurationMs).toInt();

    /*
     * 唯一留下的 Dart Timer 只更新 UI completion callback。
     * 它不控制任何 note 的開始、結束或 fade，因此就算 Timer 晚幾十 ms，
     * 聲音本身仍完全照 native scheduler 播放。
     */
    _musicPlaybackCompletionTimer = Timer(
      requestedStartDelay +
          Duration(milliseconds: completionAtMs - playbackStartMs + 350),
      () {
        if (generation != _musicPlaybackGeneration) return;
        _musicSchedulingTimer?.cancel();
        _musicSchedulingTimer = null;
        if (identical(_musicPlaybackPlan, plan)) {
          _musicPlaybackPlan = null;
        }
        _musicPlaybackCompletionTimer = null;
        onCompleted?.call();
      },
    );

    return true;
  }

  void _scheduleMusicThrough(_MusicPlaybackPlan plan, int throughScoreMs) {
    if (plan.generation != _musicPlaybackGeneration ||
        !identical(_musicPlaybackPlan, plan)) {
      return;
    }
    while (plan.nextEntryIndex < plan.entries.length) {
      final entry = plan.entries[plan.nextEntryIndex];
      if (entry.scheduledAtMs > throughScoreMs) break;
      plan.nextEntryIndex += 1;
      _scheduleMusicEntry(plan, entry);
    }
  }

  void _scheduleMusicEntry(_MusicPlaybackPlan plan, _MusicScheduleEntry entry) {
    final event = entry.event;
    final source = _sampleSourcesByInstrument[entry.instrumentId]?[event.note];
    final sampleDurationMs =
        _sampleDurationMsByInstrument[entry.instrumentId]?[event.note] ?? 0;
    if (source == null || sampleDurationMs <= 0) return;

    final eventDelayMs = entry.scheduledAtMs - plan.playbackStartMs;
    final scheduledStart =
        plan.engineStart + Duration(milliseconds: eventDelayMs);

    try {
      final handle = _studioEngine.playScheduled(
        source,
        scheduledStart,
        volume: event.velocity.clamp(0.0, 1.0).toDouble(),
      );
      _scheduledMusicVoices.add(
        _ScheduledStudioVoice(instrumentId: entry.instrumentId, handle: handle),
      );

      if (event.durationMs <= 0) return;

      final remainingDurationMs = min(
        min(
          entry.startsBeforePlayback
              ? entry.eventEndMs - plan.playbackStartMs
              : event.durationMs,
          sampleDurationMs,
        ),
        vinylMaxDurationMs - max(event.atMs, plan.playbackStartMs),
      ).toInt();
      if (remainingDurationMs <= 0) return;

      final definition = getStudioInstrument(entry.instrumentId);
      final releaseFade = Duration(
        milliseconds: definition.releaseFadeDurationMs,
      );
      final releaseAt =
          scheduledStart + Duration(milliseconds: remainingDurationMs);

      if (releaseFade <= Duration.zero) {
        _studioEngine.stopScheduled(handle, releaseAt);
      } else {
        _studioEngine.fadeScheduled(
          handle,
          releaseAt,
          0.0,
          releaseFade,
          thenStop: true,
        );
      }
    } catch (error) {
      // 單一 event 錯誤不應讓剩下的黑膠播放排程中斷。
      // ignore: avoid_print
      print(
        '[RadioService] scheduled sample failed '
        '(${entry.instrumentId}/${event.note} @ ${event.atMs}ms): $error',
      );
    }
  }

  /// 停止目前這個 RadioService 排入 SoLoud 的 score。
  Future<void> stopMusicPlayback({bool stopVoices = true}) async {
    _musicPlaybackGeneration += 1;

    _musicSchedulingTimer?.cancel();
    _musicSchedulingTimer = null;
    _musicPlaybackPlan = null;

    _musicPlaybackCompletionTimer?.cancel();
    _musicPlaybackCompletionTimer = null;

    final scheduled = List<_ScheduledStudioVoice>.from(_scheduledMusicVoices);
    _scheduledMusicVoices.clear();

    if (scheduled.isNotEmpty && _studioEngine.isInitialized) {
      await Future.wait(
        scheduled.map((voice) async {
          try {
            if (_studioEngine.getIsValidVoiceHandle(voice.handle)) {
              await _studioEngine.stop(voice.handle);
            }
          } catch (_) {
            // 已自然結束 / 已失效的 handle 不需要再處理。
          }
        }),
      );
    }

    if (stopVoices) {
      await stopStudioAudio();
    }
  }

  Future<void> stopStudioAudio() async {
    final voices = List<_StudioVoiceState>.from(_liveStudioVoices.values);
    _liveStudioVoices.clear();

    for (final voice in voices) {
      voice.cleanupTimer?.cancel();
      voice.cleanupTimer = null;
    }

    if (voices.isEmpty || !_studioEngine.isInitialized) return;

    await Future.wait(
      voices.map((voice) async {
        try {
          if (_studioEngine.getIsValidVoiceHandle(voice.handle)) {
            await _studioEngine.stop(voice.handle);
          }
        } catch (_) {}
      }),
    );
  }

  Future<void> disposeStudioInstrument(String instrumentId) async {
    /*
     * 不 dispose _sharedSamplesByPath 裡的 AudioSource。
     * SoLoud 是 App 級 singleton，錄音室 / 唱片機 / 交易所可能分別持有
     * RadioService。卸載其中一頁不應把另一頁正要使用的同一支 piano_C4.wav
     * 從 native engine 中移除。
     *
     * 音檔總量有限，保留解碼後 sample 也能讓跨頁試聽立即開始。
     */
    _sampleSourcesByInstrument.remove(instrumentId);
    _sampleDurationMsByInstrument.remove(instrumentId);
    _readyInstrumentIds.remove(instrumentId);

    final liveVoiceIds = _liveStudioVoices.entries
        .where((entry) => entry.value.instrumentId == instrumentId)
        .map((entry) => entry.key)
        .toList(growable: false);

    for (final voiceId in liveVoiceIds) {
      final state = _liveStudioVoices.remove(voiceId);
      if (state == null) continue;
      state.cleanupTimer?.cancel();
      try {
        if (_studioEngine.isInitialized &&
            _studioEngine.getIsValidVoiceHandle(state.handle)) {
          await _studioEngine.stop(state.handle);
        }
      } catch (_) {}
    }
  }

  Future<void> disposeStudioAudio() async {
    await stopMusicPlayback(stopVoices: true);

    _sampleSourcesByInstrument.clear();
    _sampleDurationMsByInstrument.clear();
    _readyInstrumentIds.clear();
    _preparingInstrumentIds.clear();

    /*
     * 刻意不呼叫 SoLoud.deinit()/disposeAllSources()。
     * Engine 與已解碼樂器 sample 是 App 級快取；這可避免從錄音室切到唱片機
     * 或交易所時反覆重啟 audio device / 重新 decode，降低卡頓與 Android
     * Audio HAL 啟停問題。
     */
  }

  Map<String, dynamic> buildVinylCraftData(List<StudioTrack> tracks) {
    final eventCount = tracks.fold<int>(
      0,
      (total, track) => total + track.events.length,
    );

    var recordedLengthMs = 0;
    for (final track in tracks) {
      for (final event in track.events) {
        final eventEndMs = min(
          vinylMaxDurationMs,
          event.atMs + max(0, event.durationMs),
        ).toInt();
        if (eventEndMs > recordedLengthMs) recordedLengthMs = eventEndMs;
      }
    }

    return <String, dynamic>{
      'schemaVersion': 2,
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
        throw StateError(
          '${getInventoryItemNameZh(miniVinylInventoryKey)}數量不足',
        );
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
