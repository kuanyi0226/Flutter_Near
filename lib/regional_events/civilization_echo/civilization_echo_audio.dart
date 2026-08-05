import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../../materials/app_data.dart';
import 'civilization_echo_config.dart';
import 'civilization_echo_controller.dart';
import 'civilization_echo_models.dart';

/// 文明回響音效管理器。
///
/// Android 穩定性原則：
/// - 每一種 cue 固定使用一個播放器，不再每次觸發都建立 MediaPlayer。
/// - 同一 cue 尚未播完時忽略重複觸發，避免按鍵連點堆積播放器。
/// - 不在 onPlayerComplete 內 stop/dispose，避免 Android MediaPlayer 狀態競爭。
/// - 使用 ReleaseMode.release，播放完成後釋放原生資源。
/// - 音效使用 mixWithOthers，不與 BGM 互相搶奪 Android audio focus。
class CivilizationEchoAudio {
  final CivilizationCharacterDefinition character;

  final Map<CivilizationEchoCue, _CueChannel> _channels =
      <CivilizationEchoCue, _CueChannel>{};

  Timer? _muteWatcher;
  Future<void>? _initializeFuture;
  bool _disposed = false;
  bool _lastMuted = false;

  CivilizationEchoAudio({required this.character}) {
    _lastMuted = _muted;
    _muteWatcher = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _syncMuteSetting(),
    );
  }

  bool get _muted => AppData.stationUser?.settings['bgmMuted'] == true;

  Future<void> initialize() {
    return _initializeFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    if (_disposed) return;

    final audioContext = AudioContextConfig(
      focus: AudioContextConfigFocus.mixWithOthers,
      respectSilence: false,
      stayAwake: false,
    ).build();

    final definitions = <CivilizationEchoCue, _CueDefinition>{
      CivilizationEchoCue.ordinary: _CueDefinition(
        assetPath: _skillAudio(CivilizationSkillType.ordinary),
        volume: .56,
        minimumGap: const Duration(milliseconds: 260),
      ),
      CivilizationEchoCue.special: _CueDefinition(
        assetPath: _skillAudio(CivilizationSkillType.special),
        volume: .60,
        minimumGap: const Duration(milliseconds: 420),
      ),
      CivilizationEchoCue.ritual: _CueDefinition(
        assetPath: _skillAudio(CivilizationSkillType.grandRitual),
        volume: .70,
        minimumGap: const Duration(milliseconds: 900),
      ),
      CivilizationEchoCue.hazardWarning: const _CueDefinition(
        assetPath: CivilizationEchoAssets.hazardWarning,
        volume: .52,
        minimumGap: Duration(milliseconds: 900),
      ),
      CivilizationEchoCue.objectRestored: const _CueDefinition(
        assetPath: CivilizationEchoAssets.objectRestored,
        volume: .58,
        minimumGap: Duration(milliseconds: 220),
      ),
      CivilizationEchoCue.stageComplete: const _CueDefinition(
        assetPath: CivilizationEchoAssets.stageComplete,
        volume: .66,
        minimumGap: Duration(milliseconds: 900),
      ),
    };

    // 逐一初始化，避免 Android 同一時間註冊大量原生播放器。
    for (final entry in definitions.entries) {
      if (_disposed) return;

      final channel = _CueChannel(
        cue: entry.key,
        definition: entry.value,
        audioContext: audioContext,
      );
      _channels[entry.key] = channel;
      await channel.initialize();
    }
  }

  Future<void> playCue(CivilizationEchoCue cue) async {
    if (_disposed || _muted) return;

    // ordinaryStop 只結束遊戲中的持續施法，不中斷已開始播放的音檔。
    // interrupted 目前沒有獨立音檔，避免重複播放 hazard warning。
    if (cue == CivilizationEchoCue.ordinaryStop ||
        cue == CivilizationEchoCue.interrupted) {
      return;
    }

    try {
      await initialize();
      if (_disposed || _muted) return;
      await _channels[cue]?.play();
    } catch (error, stackTrace) {
      // onCue 的呼叫端使用 unawaited，因此這裡必須吞掉並記錄錯誤，
      // 不能讓音效失敗變成未處理例外而終止 App。
      _log('播放 cue=$cue 失敗：$error', stackTrace);
    }
  }

  String _skillAudio(CivilizationSkillType type) {
    final audioId = character.skill(type).audioId;
    return character.audioAsset(audioId) ??
        (throw StateError('角色 ${character.id} 缺少技能音效：$audioId'));
  }

  Future<void> pause() async {
    if (_disposed) return;

    try {
      await initialize();
      for (final channel in _channels.values) {
        await channel.pause();
      }
    } catch (error, stackTrace) {
      _log('暫停音效失敗：$error', stackTrace);
    }
  }

  Future<void> resume() async {
    if (_disposed || _muted) return;

    try {
      await initialize();
      for (final channel in _channels.values) {
        await channel.resume();
      }
    } catch (error, stackTrace) {
      _log('恢復音效失敗：$error', stackTrace);
    }
  }

  /// 結算前立即停止所有音效，但保留固定頻道供失敗後重試使用。
  Future<void> silence() async {
    if (_disposed) return;

    try {
      await initialize();
      for (final channel in _channels.values) {
        await channel.stop();
      }
    } catch (error, stackTrace) {
      _log('停止音效失敗：$error', stackTrace);
    }
  }

  void _syncMuteSetting() {
    if (_disposed) return;

    final muted = _muted;
    if (muted == _lastMuted) return;
    _lastMuted = muted;

    if (muted) {
      unawaited(silence());
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _muteWatcher?.cancel();

    final channels = _channels.values.toList(growable: false);
    _channels.clear();
    for (final channel in channels) {
      await channel.dispose();
    }
  }

  static void _log(String message, [StackTrace? stackTrace]) {
    if (!kDebugMode) return;
    debugPrint('[CivilizationEchoAudio] $message');
    if (stackTrace != null) {
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

class _CueDefinition {
  final String assetPath;
  final double volume;
  final Duration minimumGap;

  const _CueDefinition({
    required this.assetPath,
    required this.volume,
    required this.minimumGap,
  });
}

class _CueChannel {
  final CivilizationEchoCue cue;
  final _CueDefinition definition;
  final AudioContext audioContext;

  AudioPlayer? _player;
  StreamSubscription<void>? _completeSubscription;
  Future<void> _serial = Future<void>.value();

  DateTime? _lastStartedAt;
  bool _initialized = false;
  bool _playing = false;
  bool _pausedByLifecycle = false;
  bool _disposed = false;

  _CueChannel({
    required this.cue,
    required this.definition,
    required this.audioContext,
  });

  Future<void> initialize() => _enqueue(_ensureInitialized);

  Future<void> play() => _enqueue(() async {
    if (_disposed || _playing || _pausedByLifecycle) return;

    final now = DateTime.now();
    final lastStartedAt = _lastStartedAt;
    if (lastStartedAt != null &&
        now.difference(lastStartedAt) < definition.minimumGap) {
      return;
    }

    await _ensureInitialized();
    final player = _player;
    if (player == null || _disposed) return;

    _playing = true;
    _pausedByLifecycle = false;
    _lastStartedAt = now;

    try {
      await player.play(
        AssetSource(definition.assetPath),
        volume: definition.volume,
      );
      CivilizationEchoAudio._log('play cue=$cue asset=${definition.assetPath}');
    } catch (error, stackTrace) {
      _playing = false;
      _pausedByLifecycle = false;
      CivilizationEchoAudio._log(
        'cue=$cue asset=${definition.assetPath} 播放失敗：$error',
        stackTrace,
      );
      await _recreatePlayer();
    }
  });

  Future<void> pause() => _enqueue(() async {
    if (_disposed || !_playing || _pausedByLifecycle) return;
    final player = _player;
    if (player == null) return;

    try {
      await player.pause();
      _pausedByLifecycle = true;
    } catch (error, stackTrace) {
      CivilizationEchoAudio._log('cue=$cue 暫停失敗：$error', stackTrace);
      await _recreatePlayer();
    }
  });

  Future<void> resume() => _enqueue(() async {
    if (_disposed || !_playing || !_pausedByLifecycle) return;
    final player = _player;
    if (player == null) return;

    try {
      await player.resume();
      _pausedByLifecycle = false;
    } catch (error, stackTrace) {
      CivilizationEchoAudio._log('cue=$cue 恢復失敗：$error', stackTrace);
      await _recreatePlayer();
    }
  });

  Future<void> stop() => _enqueue(() async {
    if (_disposed) return;
    final player = _player;
    if (player == null) return;

    if (!_playing && !_pausedByLifecycle) return;

    try {
      await player.stop();
    } catch (error, stackTrace) {
      CivilizationEchoAudio._log('cue=$cue 停止失敗：$error', stackTrace);
      await _recreatePlayer();
    } finally {
      _playing = false;
      _pausedByLifecycle = false;
    }
  });

  Future<void> _ensureInitialized() async {
    if (_disposed || _initialized) return;

    final player = AudioPlayer();
    _player = player;

    _completeSubscription = player.onPlayerComplete.listen(
      (_) {
        // 完成事件只更新 Dart 狀態，絕對不在 callback 裡 stop/dispose。
        _playing = false;
        _pausedByLifecycle = false;
      },
      onError: (Object error, StackTrace stackTrace) {
        _playing = false;
        _pausedByLifecycle = false;
        CivilizationEchoAudio._log('cue=$cue 完成事件錯誤：$error', stackTrace);
      },
    );

    try {
      await player.setAudioContext(audioContext);
      await player.setReleaseMode(ReleaseMode.release);
      await player.setVolume(definition.volume);
      _initialized = true;
    } catch (error, stackTrace) {
      CivilizationEchoAudio._log('cue=$cue 初始化失敗：$error', stackTrace);
      await _disposePlayerOnly();
    }
  }

  Future<void> _recreatePlayer() async {
    await _disposePlayerOnly();
    if (!_disposed) {
      await _ensureInitialized();
    }
  }

  Future<void> _disposePlayerOnly() async {
    _initialized = false;
    _playing = false;
    _pausedByLifecycle = false;

    final subscription = _completeSubscription;
    _completeSubscription = null;
    if (subscription != null) {
      try {
        await subscription.cancel();
      } catch (_) {
        // Stream 清理失敗不阻擋原生播放器釋放。
      }
    }

    final player = _player;
    _player = null;
    if (player != null) {
      try {
        await player.dispose();
      } catch (_) {
        // dispose 本身不可再讓遊戲崩潰。
      }
    }
  }

  Future<void> _enqueue(Future<void> Function() action) {
    _serial = _serial.then((_) async {
      if (_disposed) return;
      try {
        await action();
      } catch (error, stackTrace) {
        CivilizationEchoAudio._log('cue=$cue 原生操作失敗：$error', stackTrace);
      }
    });
    return _serial;
  }

  Future<void> dispose() async {
    if (_disposed) return;

    // 先讓已排入的原生操作結束，再取消事件與釋放播放器。
    await _serial;
    _disposed = true;
    await _disposePlayerOnly();
  }
}
