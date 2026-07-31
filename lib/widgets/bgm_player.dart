import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../materials/app_data.dart';

/// 可重複使用的雙播放器 BGM 元件。
///
/// 當 [assetPath] 改變時，舊曲淡出、新曲淡入，不會硬切。
/// `bgmMuted == true` 時停止所有播放器。
class BgmPlayer extends StatefulWidget {
  /// 相對於 Flutter `assets/` 的音訊路徑，不要加 `assets/`。
  final String assetPath;

  /// 目標音量，範圍 0.0～1.0。
  final double volume;

  /// 歌曲完整播放後，再次播放前的等待時間。
  final Duration replayDelay;

  /// 切換歌曲時的交叉淡化時間。
  final Duration crossFadeDuration;

  /// 是否輸出除錯訊息。
  final bool debugLog;

  const BgmPlayer({
    super.key,
    required this.assetPath,
    this.volume = 1.0,
    this.replayDelay = Duration.zero,
    this.crossFadeDuration = const Duration(milliseconds: 1400),
    this.debugLog = false,
  }) : assert(volume >= 0 && volume <= 1);

  @override
  State<BgmPlayer> createState() => _BgmPlayerState();
}

class _BgmPlayerState extends State<BgmPlayer>
    with WidgetsBindingObserver {
  late final List<AudioPlayer> _players;
  final List<StreamSubscription<void>?> _completeSubscriptions = [null, null];

  Timer? _replayTimer;
  Timer? _settingsWatcher;

  int _activeIndex = 0;
  int _transitionToken = 0;
  String? _activeAsset;
  bool _activeStarted = false;
  bool _pausedByLifecycle = false;
  bool _isDisposed = false;
  bool _lastShouldPlay = true;

  bool get _shouldPlay =>
      AppData.stationUser?.settings['bgmMuted'] != true;

  AudioPlayer get _activePlayer => _players[_activeIndex];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _players = [AudioPlayer(), AudioPlayer()];
    _lastShouldPlay = _shouldPlay;

    for (var index = 0; index < _players.length; index++) {
      final capturedIndex = index;
      _completeSubscriptions[index] =
          _players[index].onPlayerComplete.listen((_) {
        _handlePlayerComplete(capturedIndex);
      });
    }

    _settingsWatcher = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _checkMuteSetting(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shouldPlay) {
        unawaited(_playInitial(widget.assetPath));
      }
    });
  }

  @override
  void didUpdateWidget(covariant BgmPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.assetPath != widget.assetPath) {
      if (_shouldPlay) {
        unawaited(_crossFadeTo(widget.assetPath));
      } else {
        unawaited(_stopAll());
      }
      return;
    }

    if (oldWidget.volume != widget.volume && _shouldPlay) {
      unawaited(_activePlayer.setVolume(widget.volume));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isDisposed) return;

    if (state == AppLifecycleState.resumed) {
      if (!_shouldPlay) return;

      if (_pausedByLifecycle && _activeStarted) {
        unawaited(_resumeActive());
      } else if (!_activeStarted) {
        unawaited(_playInitial(widget.assetPath));
      }
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      unawaited(_pauseActive());
    }
  }

  void _checkMuteSetting() {
    if (_isDisposed) return;

    final shouldPlay = _shouldPlay;
    if (shouldPlay == _lastShouldPlay) return;
    _lastShouldPlay = shouldPlay;

    if (shouldPlay) {
      unawaited(_playInitial(widget.assetPath));
    } else {
      unawaited(_stopAll());
    }
  }

  void _handlePlayerComplete(int playerIndex) {
    if (_isDisposed || playerIndex != _activeIndex) return;

    _activeStarted = false;
    _pausedByLifecycle = false;
    _scheduleReplay();
  }

  void _scheduleReplay() {
    _replayTimer?.cancel();
    if (_isDisposed || !_shouldPlay) return;

    _replayTimer = Timer(widget.replayDelay, () {
      if (!_isDisposed && mounted && _shouldPlay) {
        unawaited(_playInitial(widget.assetPath));
      }
    });
  }

  Future<void> _playInitial(String assetPath) async {
    if (_isDisposed || !_shouldPlay) return;

    _transitionToken += 1;
    _replayTimer?.cancel();

    final player = _activePlayer;

    try {
      await player.stop();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(widget.volume);
      await player.play(
        AssetSource(assetPath),
        volume: widget.volume,
      );

      _activeAsset = assetPath;
      _activeStarted = true;
      _pausedByLifecycle = false;
      _log('playing: $assetPath');
    } catch (error, stackTrace) {
      _activeStarted = false;
      _log('playback failed: $error');
      if (widget.debugLog) {
        debugPrintStack(
          label: '[BgmPlayer] stack trace',
          stackTrace: stackTrace,
        );
      }
    }
  }

  Future<void> _crossFadeTo(String nextAsset) async {
    if (_isDisposed || !_shouldPlay || _activeAsset == nextAsset) return;

    _replayTimer?.cancel();
    final token = ++_transitionToken;

    final oldIndex = _activeIndex;
    final nextIndex = 1 - oldIndex;
    final oldPlayer = _players[oldIndex];
    final nextPlayer = _players[nextIndex];

    try {
      await nextPlayer.stop();
      await nextPlayer.setReleaseMode(ReleaseMode.stop);
      await nextPlayer.setVolume(0);
      await nextPlayer.play(
        AssetSource(nextAsset),
        volume: 0,
      );

      final totalMilliseconds =
          widget.crossFadeDuration.inMilliseconds.clamp(0, 10000);
      if (totalMilliseconds == 0) {
        await oldPlayer.stop();
        await nextPlayer.setVolume(widget.volume);
      } else {
        const frameMilliseconds = 40;
        final steps =
            (totalMilliseconds / frameMilliseconds).ceil().clamp(1, 250);

        for (var step = 1; step <= steps; step++) {
          if (_isDisposed || token != _transitionToken || !_shouldPlay) {
            return;
          }

          final progress = step / steps;
          final eased = _smoothStep(progress);

          await Future.wait([
            oldPlayer.setVolume(widget.volume * (1 - eased)),
            nextPlayer.setVolume(widget.volume * eased),
          ]);

          await Future<void>.delayed(
            const Duration(milliseconds: frameMilliseconds),
          );
        }

        await oldPlayer.stop();
        await nextPlayer.setVolume(widget.volume);
      }

      if (_isDisposed || token != _transitionToken) return;

      _activeIndex = nextIndex;
      _activeAsset = nextAsset;
      _activeStarted = true;
      _pausedByLifecycle = false;
      _log('cross-faded to: $nextAsset');
    } catch (error, stackTrace) {
      try {
        await nextPlayer.stop();
        await oldPlayer.setVolume(widget.volume);
      } catch (_) {
        // 還原失敗時交由下一次 rebuild / resume 重試。
      }

      _log('cross-fade failed: $error');
      if (widget.debugLog) {
        debugPrintStack(
          label: '[BgmPlayer] cross-fade stack trace',
          stackTrace: stackTrace,
        );
      }
    }
  }

  Future<void> _pauseActive() async {
    if (_isDisposed || !_activeStarted || _pausedByLifecycle) return;

    try {
      await _activePlayer.pause();
      _pausedByLifecycle = true;
    } catch (_) {
      // App 生命週期切換不影響頁面。
    }
  }

  Future<void> _resumeActive() async {
    if (_isDisposed ||
        !_shouldPlay ||
        !_activeStarted ||
        !_pausedByLifecycle) {
      return;
    }

    try {
      await _activePlayer.resume();
      _pausedByLifecycle = false;
    } catch (_) {
      _activeStarted = false;
      _pausedByLifecycle = false;
      await _playInitial(widget.assetPath);
    }
  }

  Future<void> _stopAll() async {
    _transitionToken += 1;
    _replayTimer?.cancel();

    for (final player in _players) {
      try {
        await player.stop();
      } catch (_) {
        // 單一播放器停止失敗不影響其他播放器。
      }
    }

    _activeAsset = null;
    _activeStarted = false;
    _pausedByLifecycle = false;
  }

  static double _smoothStep(double value) {
    final t = value.clamp(0.0, 1.0).toDouble();
    return t * t * (3 - 2 * t);
  }

  void _log(String message) {
    if (widget.debugLog) {
      debugPrint('[BgmPlayer] $message');
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _transitionToken += 1;
    WidgetsBinding.instance.removeObserver(this);
    _settingsWatcher?.cancel();
    _replayTimer?.cancel();

    for (final subscription in _completeSubscriptions) {
      subscription?.cancel();
    }
    for (final player in _players) {
      player.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
