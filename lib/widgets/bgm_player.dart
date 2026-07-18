import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../materials/app_data.dart';

/// 可重複使用的頁面背景音樂元件。
///
/// 這個元件本身不顯示任何 UI，只負責管理一個 [AudioPlayer]：
///
/// ```dart
/// Stack(
///   children: [
///     BgmPlayer(
///       assetPath: 'bgm/market_bgm.mp3',
///       replayDelay: const Duration(seconds: 30),
///       volume: 0.55,
///     ),
///     const YourPageContent(),
///   ],
/// )
/// ```
///
/// 使用方式：
/// 1. [assetPath] 請填寫相對於 Flutter `assets/` 的路徑，
///    例如實際檔案為 `assets/bgm/market_bgm.mp3`，這裡填
///    `bgm/market_bgm.mp3`，不要再加一次 `assets/`。
/// 2. 是否播放會直接讀取：
///    `AppData.stationUser?.settings['bgmMuted']`。
///    - `true`：不播放 BGM。
///    - `false` 或欄位不存在：播放 BGM。
/// 3. [replayDelay] 是歌曲播完後，等待多久再重新播放。
/// 4. 離開包含此元件的頁面時，播放器會自動停止並釋放。
/// 5. 當設定頁修改 `AppData.stationUser.settings['bgmMuted']` 後，
///    只要上層畫面觸發一次 rebuild，這個元件就會自動停止或重新播放。
///
/// `pubspec.yaml` 仍需宣告音訊資源：
///
/// ```yaml
/// flutter:
///   assets:
///     - assets/bgm/market_bgm.mp3
/// ```
class BgmPlayer extends StatefulWidget {
  /// 相對於 Flutter `assets/` 的音訊路徑。
  final String assetPath;

  /// 音量範圍為 0.0～1.0。
  final double volume;

  /// 每次音樂完整播放後，再次播放前的等待時間。
  final Duration replayDelay;

  /// 是否輸出播放器除錯訊息。
  final bool debugLog;

  const BgmPlayer({
    super.key,
    required this.assetPath,
    this.volume = 1.0,
    this.replayDelay = Duration.zero,
    this.debugLog = true,
  }) : assert(volume >= 0 && volume <= 1);

  /// 直接從目前登入使用者設定判斷是否允許播放。
  ///
  /// `bgmMuted == true` 時禁音；其他情況皆視為允許播放。
  bool get shouldPlay => AppData.stationUser?.settings['bgmMuted'] != true;

  @override
  State<BgmPlayer> createState() => _BgmPlayerState();
}

class _BgmPlayerState extends State<BgmPlayer> {
  late final AudioPlayer _player;
  StreamSubscription<void>? _completeSubscription;
  Timer? _replayTimer;
  bool _isDisposed = false;
  bool _isStarting = false;

  @override
  void initState() {
    super.initState();

    _player = AudioPlayer();
    _completeSubscription = _player.onPlayerComplete.listen((_) {
      _scheduleReplay();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.shouldPlay) {
        unawaited(_startPlayback());
      }
    });
  }

  @override
  void didUpdateWidget(covariant BgmPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldShouldPlay = oldWidget.shouldPlay;
    final newShouldPlay = widget.shouldPlay;

    if (oldShouldPlay != newShouldPlay) {
      if (newShouldPlay) {
        unawaited(_startPlayback());
      } else {
        unawaited(_stopPlayback());
      }
      return;
    }

    if (!newShouldPlay) return;

    if (oldWidget.assetPath != widget.assetPath) {
      unawaited(_startPlayback());
    } else if (oldWidget.volume != widget.volume) {
      unawaited(_player.setVolume(widget.volume));
    }
  }

  void _scheduleReplay() {
    _replayTimer?.cancel();

    if (_isDisposed || !widget.shouldPlay) return;

    _log(
      'playback completed; replaying in '
      '${widget.replayDelay.inSeconds} seconds.',
    );

    _replayTimer = Timer(widget.replayDelay, () {
      if (!_isDisposed && mounted && widget.shouldPlay) {
        unawaited(_startPlayback());
      }
    });
  }

  Future<void> _startPlayback() async {
    if (_isDisposed || !widget.shouldPlay || _isStarting) return;

    _isStarting = true;
    _replayTimer?.cancel();

    try {
      _log('loading asset: assets/${widget.assetPath}');

      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(widget.volume);
      await _player.play(AssetSource(widget.assetPath));

      _log('playback started successfully.');
    } catch (error, stackTrace) {
      _log('playback failed: $error');
      if (widget.debugLog) {
        debugPrintStack(
          label: '[BgmPlayer] stack trace',
          stackTrace: stackTrace,
        );
      }
    } finally {
      _isStarting = false;
    }
  }

  Future<void> _stopPlayback() async {
    _replayTimer?.cancel();

    try {
      await _player.stop();
      _log('playback stopped.');
    } catch (error, stackTrace) {
      _log('stop failed: $error');
      if (widget.debugLog) {
        debugPrintStack(
          label: '[BgmPlayer] stop stack trace',
          stackTrace: stackTrace,
        );
      }
    }
  }

  void _log(String message) {
    if (widget.debugLog) {
      debugPrint('[BgmPlayer] $message');
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _replayTimer?.cancel();
    _completeSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
