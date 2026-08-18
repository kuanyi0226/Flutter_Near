import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../materials/app_data.dart';

/// 可重複使用的單播放器 BGM 元件。
///
/// Android 版刻意只保留一個原生播放器，歌曲切換採「淡出 → 切換 → 淡入」，
/// 避免雙 MediaPlayer 與大量 stop/prepare 操作造成卡音、延遲或閃退。
class BgmPlayer extends StatefulWidget {
  static final Set<_BgmPlayerState> _activePlayers = <_BgmPlayerState>{};
  static Future<void> _foregroundAudioOperation = Future<void>.value();
  static int _foregroundAudioUsers = 0;

  /// 淡出並暫停目前的 BGM，保留原本的播放位置給前景音訊使用。
  static Future<void> pauseForForegroundAudio() {
    _foregroundAudioUsers += 1;
    if (_foregroundAudioUsers != 1) return _foregroundAudioOperation;

    final players = List<_BgmPlayerState>.of(_activePlayers);
    _foregroundAudioOperation = _foregroundAudioOperation.then((_) async {
      await Future.wait(
        players.map((player) => player._pauseForForegroundAudio()),
      );
    });
    return _foregroundAudioOperation;
  }

  /// 恢復前景音訊開始前被暫停的 BGM，並以淡入回到原音量。
  static Future<void> resumeAfterForegroundAudio() {
    if (_foregroundAudioUsers == 0) return _foregroundAudioOperation;
    _foregroundAudioUsers -= 1;
    if (_foregroundAudioUsers != 0) return _foregroundAudioOperation;

    final players = List<_BgmPlayerState>.of(_activePlayers);
    _foregroundAudioOperation = _foregroundAudioOperation.then((_) async {
      await Future.wait(
        players.map((player) => player._resumeAfterForegroundAudio()),
      );
    });
    return _foregroundAudioOperation;
  }

  static bool get _foregroundAudioActive => _foregroundAudioUsers > 0;

  /// 相對於 Flutter assets/ 的路徑，不要加 `assets/`。
  final String assetPath;

  final double volume;
  final Duration replayDelay;

  /// 保留既有呼叫端 API；本版本使用單播放器淡出淡入。
  final Duration crossFadeDuration;

  final bool debugLog;

  const BgmPlayer({
    super.key,
    required this.assetPath,
    this.volume = 1.0,
    this.replayDelay = Duration.zero,
    this.crossFadeDuration = const Duration(milliseconds: 700),
    this.debugLog = false,
  }) : assert(volume >= 0 && volume <= 1);

  @override
  State<BgmPlayer> createState() => _BgmPlayerState();
}

class _BgmPlayerState extends State<BgmPlayer> with WidgetsBindingObserver {
  late AudioPlayer _player;
  StreamSubscription<void>? _completeSubscription;
  Timer? _replayTimer;
  Timer? _settingsWatcher;
  Future<void> _serial = Future<void>.value();

  String? _activeAsset;
  bool _configured = false;
  bool _started = false;
  bool _pausedByLifecycle = false;
  bool _pausedForForegroundAudio = false;
  bool _disposed = false;
  bool _lastShouldPlay = true;

  bool get _shouldPlay => AppData.stationUser?.settings['bgmMuted'] != true;

  AudioContext get _audioContext => AudioContextConfig(
    focus: AudioContextConfigFocus.mixWithOthers,
    respectSilence: false,
    stayAwake: false,
  ).build();

  @override
  void initState() {
    super.initState();
    BgmPlayer._activePlayers.add(this);
    WidgetsBinding.instance.addObserver(this);

    _player = AudioPlayer();
    _attachCompletionListener();
    _lastShouldPlay = _shouldPlay;

    _settingsWatcher = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _checkMuteSetting(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shouldPlay) {
        unawaited(_enqueue(() => _playAsset(widget.assetPath)));
      }
    });
  }

  @override
  void didUpdateWidget(covariant BgmPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.assetPath != widget.assetPath) {
      if (_shouldPlay) {
        unawaited(_enqueue(() => _switchAsset(widget.assetPath)));
      } else {
        unawaited(_enqueue(_stopPlayback));
      }
      return;
    }

    if (oldWidget.volume != widget.volume && _shouldPlay) {
      unawaited(
        _enqueue(() async {
          if (_started) await _player.setVolume(widget.volume);
        }),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;

    if (state == AppLifecycleState.resumed) {
      if (!_shouldPlay || BgmPlayer._foregroundAudioActive) return;
      unawaited(
        _enqueue(() async {
          if (_pausedByLifecycle && _started) {
            try {
              await _player.resume();
              _pausedByLifecycle = false;
            } catch (_) {
              await _replacePlayer();
              await _playAsset(widget.assetPath);
            }
          } else if (!_started) {
            await _playAsset(widget.assetPath);
          }
        }),
      );
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      unawaited(
        _enqueue(() async {
          if (!_started || _pausedByLifecycle) return;
          try {
            await _player.pause();
            _pausedByLifecycle = true;
          } catch (_) {
            await _replacePlayer();
          }
        }),
      );
    }
  }

  void _attachCompletionListener() {
    _completeSubscription = _player.onPlayerComplete.listen(
      (_) {
        if (_disposed) return;
        _started = false;
        _pausedByLifecycle = false;
        _scheduleReplay();
      },
      onError: (Object error, StackTrace stackTrace) {
        _started = false;
        _pausedByLifecycle = false;
        _log('completion stream error: $error', stackTrace);
      },
    );
  }

  Future<void> _ensureConfigured() async {
    if (_configured || _disposed) return;
    await _player.setAudioContext(_audioContext);
    await _player.setReleaseMode(ReleaseMode.release);
    await _player.setVolume(widget.volume);
    _configured = true;
  }

  Future<void> _playAsset(String assetPath, {double? startVolume}) async {
    if (_disposed || !_shouldPlay || BgmPlayer._foregroundAudioActive) return;

    _replayTimer?.cancel();
    await _ensureConfigured();

    final initialVolume = startVolume ?? widget.volume;
    try {
      await _player.play(AssetSource(assetPath), volume: initialVolume);
      _activeAsset = assetPath;
      _started = true;
      _pausedByLifecycle = false;
      _log('playing: $assetPath');
    } catch (error, stackTrace) {
      _started = false;
      _pausedByLifecycle = false;
      _log('playback failed: $error', stackTrace);
      await _replacePlayer();
    }
  }

  Future<void> _switchAsset(String nextAsset) async {
    if (_disposed || !_shouldPlay || _activeAsset == nextAsset) return;

    _replayTimer?.cancel();
    if (!_started) {
      await _playAsset(nextAsset);
      return;
    }

    final totalMs = widget.crossFadeDuration.inMilliseconds.clamp(0, 3000);
    final halfMs = totalMs ~/ 2;

    if (halfMs > 0) {
      await _fade(from: widget.volume, to: 0, durationMs: halfMs);
    }

    await _stopPlayback();
    if (_disposed || !_shouldPlay) return;

    await _playAsset(nextAsset, startVolume: halfMs > 0 ? 0 : widget.volume);
    if (halfMs > 0 && _started) {
      await _fade(from: 0, to: widget.volume, durationMs: halfMs);
    }
  }

  Future<void> _fade({
    required double from,
    required double to,
    required int durationMs,
    bool checkShouldPlay = true,
  }) async {
    if (durationMs <= 0 || !_started || _disposed) return;

    // 最多 10 次原生 volume 呼叫，避免淡化本身造成 MethodChannel 壓力。
    final steps = (durationMs / 70).ceil().clamp(1, 10);
    final stepDelay = Duration(milliseconds: (durationMs / steps).round());

    for (var step = 1; step <= steps; step++) {
      if (_disposed || !_started || (checkShouldPlay && !_shouldPlay)) return;
      final progress = step / steps;
      final volume = from + (to - from) * progress;
      await _player.setVolume(volume.clamp(0.0, 1.0).toDouble());
      if (step < steps) await Future<void>.delayed(stepDelay);
    }
  }

  Future<void> _pauseForForegroundAudio() async {
    await _enqueue(() async {
      if (_disposed || !_started || _pausedByLifecycle) return;

      _pausedForForegroundAudio = true;
      await _fade(
        from: widget.volume,
        to: 0,
        durationMs: 260,
        checkShouldPlay: false,
      );
      if (_disposed || !_started) return;
      await _player.pause();
    });
  }

  Future<void> _resumeAfterForegroundAudio() async {
    await _enqueue(() async {
      if (_disposed || !_pausedForForegroundAudio) return;
      _pausedForForegroundAudio = false;
      if (!_shouldPlay) {
        await _stopPlayback();
        return;
      }

      try {
        await _player.setVolume(0);
        await _player.resume();
        await _fade(from: 0, to: widget.volume, durationMs: 320);
      } catch (error, stackTrace) {
        _log('foreground resume failed: $error', stackTrace);
        await _replacePlayer();
        await _playAsset(widget.assetPath, startVolume: 0);
        if (_started) {
          await _fade(from: 0, to: widget.volume, durationMs: 320);
        }
      }
    });
  }

  Future<void> _stopPlayback() async {
    _replayTimer?.cancel();
    if (!_started && !_pausedByLifecycle) {
      _activeAsset = null;
      return;
    }

    try {
      await _player.stop();
    } catch (error, stackTrace) {
      _log('stop failed: $error', stackTrace);
      await _replacePlayer();
    } finally {
      _activeAsset = null;
      _started = false;
      _pausedByLifecycle = false;
    }
  }

  Future<void> _replacePlayer() async {
    final oldSubscription = _completeSubscription;
    _completeSubscription = null;
    if (oldSubscription != null) {
      try {
        await oldSubscription.cancel();
      } catch (_) {}
    }

    final oldPlayer = _player;
    try {
      await oldPlayer.dispose();
    } catch (_) {}

    if (_disposed) return;
    _player = AudioPlayer();
    _configured = false;
    _started = false;
    _pausedByLifecycle = false;
    _activeAsset = null;
    _attachCompletionListener();
    await _ensureConfigured();
  }

  void _scheduleReplay() {
    _replayTimer?.cancel();
    if (_disposed || !_shouldPlay) return;

    _replayTimer = Timer(widget.replayDelay, () {
      if (!_disposed && mounted && _shouldPlay) {
        if (BgmPlayer._foregroundAudioActive) {
          _scheduleReplay();
          return;
        }
        unawaited(_enqueue(() => _playAsset(widget.assetPath)));
      }
    });
  }

  void _checkMuteSetting() {
    if (_disposed) return;

    final shouldPlay = _shouldPlay;
    if (shouldPlay == _lastShouldPlay) return;
    _lastShouldPlay = shouldPlay;

    if (shouldPlay) {
      if (_pausedForForegroundAudio) return;
      unawaited(_enqueue(() => _playAsset(widget.assetPath)));
    } else {
      unawaited(_enqueue(_stopPlayback));
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    _serial = _serial.then((_) async {
      if (_disposed) return;
      try {
        await operation();
      } catch (error, stackTrace) {
        _log('native operation failed: $error', stackTrace);
      }
    });
    return _serial;
  }

  void _log(String message, [StackTrace? stackTrace]) {
    if (!widget.debugLog || !kDebugMode) return;
    debugPrint('[BgmPlayer] $message');
    if (stackTrace != null) debugPrintStack(stackTrace: stackTrace);
  }

  @override
  void dispose() {
    if (_disposed) {
      super.dispose();
      return;
    }

    _disposed = true;
    BgmPlayer._activePlayers.remove(this);
    WidgetsBinding.instance.removeObserver(this);
    _settingsWatcher?.cancel();
    _replayTimer?.cancel();

    final pending = _serial;
    final subscription = _completeSubscription;
    final player = _player;
    _completeSubscription = null;

    unawaited(
      pending.whenComplete(() async {
        if (subscription != null) {
          try {
            await subscription.cancel();
          } catch (_) {}
        }
        try {
          await player.dispose();
        } catch (_) {}
      }),
    );

    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
