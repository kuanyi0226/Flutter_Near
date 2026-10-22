import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../../classes/artifact.dart';
import '../crash_reporting_service.dart';
import '../station/radio_service.dart';

/// 一個房車一個播放器；輪播間隔只使用本機 Timer，不寫入 Firestore。
class RVPlaylistController extends ChangeNotifier {
  static const _playbackStartDelay = Duration(milliseconds: 70);

  final RadioService radio;
  final StudioInstrumentDownloadConfirmation confirmDownload;
  final DateTime Function() _now;
  List<CraftedArtifact> _tracks = [];
  List<String> _recordIds = const [];
  Timer? _timer;
  int _generation = 0;
  int _loadGeneration = 0;
  bool _disposed = false;
  bool _active = false;
  bool _userPaused = false;
  bool _systemMuted = false;
  int? _currentTrackIndex;
  int _currentPositionMs = 0;
  DateTime? _trackStartsAt;
  int? _waitingNextIndex;
  DateTime? _waitEndsAt;
  Duration? _pausedWaitRemaining;
  Future<void> _queue = Future.value();
  String label = '尚未放入黑膠';
  bool get muted => _userPaused || _systemMuted;
  bool get systemMuted => _systemMuted;

  RVPlaylistController({
    required this.radio,
    required this.confirmDownload,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  Future<void> setRecords(List<String> ids) async {
    if (listEquals(_recordIds, ids)) return;
    _recordIds = List.unmodifiable(ids);
    final loadGeneration = ++_loadGeneration;
    ++_generation;
    _tracks = [];
    _timer?.cancel();
    _resetPlaybackCursor();
    await _enqueueStop();
    if (_disposed || loadGeneration != _loadGeneration) return;
    try {
      final found = await radio.getVinylArtifacts(ids);
      if (_disposed || loadGeneration != _loadGeneration) return;
      final byId = {for (final artifact in found) artifact.id: artifact};
      _tracks = ids.map((id) => byId[id]).whereType<CraftedArtifact>().toList();
      label = _tracks.isEmpty ? '尚未放入可播放的黑膠' : '黑膠已就緒';
      notifyListeners();
      if (_active && !muted && _tracks.isNotEmpty) {
        _schedulePlay(0, _generation);
      }
    } catch (error, stack) {
      if (loadGeneration == _loadGeneration) _recordIds = const [];
      await _error(error, stack);
    }
  }

  void setActive(bool active) {
    if (_disposed || _active == active) return;
    _active = active;
    if (!muted) _resetPlaybackCursor();
    _restart();
  }

  void toggleMute() {
    if (_disposed || _systemMuted) return;
    _userPaused = !_userPaused;
    if (_userPaused) {
      _pause();
    } else {
      _resume();
    }
    notifyListeners();
  }

  /// App 的「關閉 BGM」與房車內手動暫停分開保存；解除全域靜音後，
  /// 只有原本沒有手動暫停的歌單會從相同進度繼續。
  void setSystemMuted(bool value) {
    if (_disposed || _systemMuted == value) return;
    _systemMuted = value;
    if (value) {
      _pause();
    } else if (!_userPaused) {
      _resume();
    }
    notifyListeners();
  }

  void _pause() {
    ++_generation;
    _timer?.cancel();
    _timer = null;

    final now = _now();
    final trackStartsAt = _trackStartsAt;
    if (_currentTrackIndex != null && trackStartsAt != null) {
      final elapsedMs = now.difference(trackStartsAt).inMilliseconds;
      if (elapsedMs > 0) {
        _currentPositionMs += elapsedMs;
      }
      final durationMs = _trackDurationMs(_tracks[_currentTrackIndex!]);
      _currentPositionMs = _currentPositionMs
          .clamp(0, math.max(0, durationMs - 1))
          .toInt();
    }
    _trackStartsAt = null;

    final waitEndsAt = _waitEndsAt;
    if (_waitingNextIndex != null && waitEndsAt != null) {
      final remaining = waitEndsAt.difference(now);
      _pausedWaitRemaining = remaining > Duration.zero
          ? remaining
          : Duration.zero;
    }
    _waitEndsAt = null;
    label = _currentTrackIndex == null
        ? '播放已暫停 · 等待換片'
        : '播放已暫停 · ${_tracks[_currentTrackIndex!].name}';
    unawaited(_enqueueStop());
  }

  void _resume() {
    if (!_active || _tracks.isEmpty) return;
    final generation = ++_generation;
    final waitingNextIndex = _waitingNextIndex;
    if (waitingNextIndex != null) {
      _scheduleWait(
        waitingNextIndex,
        _pausedWaitRemaining ?? Duration.zero,
        generation,
      );
      return;
    }
    _schedulePlay(
      _currentTrackIndex ?? 0,
      generation,
      startPositionMs: _currentPositionMs,
    );
  }

  void _restart() {
    final generation = ++_generation;
    _timer?.cancel();
    unawaited(
      _enqueueStop().then((_) {
        if (_disposed || generation != _generation) return;
        if (_active && !muted && _tracks.isNotEmpty) {
          _schedulePlay(0, generation);
        }
      }),
    );
  }

  void _resetPlaybackCursor() {
    _currentTrackIndex = null;
    _currentPositionMs = 0;
    _trackStartsAt = null;
    _waitingNextIndex = null;
    _waitEndsAt = null;
    _pausedWaitRemaining = null;
  }

  int _trackDurationMs(CraftedArtifact track) {
    final declared = (track.craftData['recordedLengthMs'] as num?)?.toInt();
    return (declared ?? RadioService.vinylMaxDurationMs)
        .clamp(1, RadioService.vinylMaxDurationMs)
        .toInt();
  }

  bool _valid(int generation) =>
      !_disposed && _active && !muted && generation == _generation;

  Future<void> _enqueueStop() {
    _queue = _queue
        .then((_) => radio.stopMusicPlayback())
        .catchError((Object e, StackTrace s) => _error(e, s));
    return _queue;
  }

  void _schedulePlay(int index, int generation, {int startPositionMs = 0}) {
    _queue = _queue
        .then<void>((_) async {
          if (!_valid(generation)) return;
          final track = _tracks[index];
          _currentTrackIndex = index;
          _currentPositionMs = startPositionMs;
          _trackStartsAt = null;
          _waitingNextIndex = null;
          _waitEndsAt = null;
          _pausedWaitRemaining = null;
          label = '正在播放 · ${track.name}';
          notifyListeners();
          var completed = false;
          void next() {
            if (completed || !_valid(generation)) return;
            completed = true;
            final last = index == _tracks.length - 1;
            _currentTrackIndex = null;
            _currentPositionMs = 0;
            _trackStartsAt = null;
            label = last ? '唱片機休息中 · 30 秒後繼續' : '換片中';
            notifyListeners();
            _scheduleWait(
              last ? 0 : index + 1,
              Duration(seconds: last ? 30 : 3),
              generation,
            );
          }

          final started = await radio.playMusicData(
            track.craftData,
            startDelay: _playbackStartDelay,
            startPositionMs: startPositionMs,
            confirmInstrumentDownload: (instruments) async {
              if (!_valid(generation)) return false;
              label = '等待確認下載樂器音檔';
              notifyListeners();
              final confirmed = await confirmDownload(instruments);
              if (!confirmed || !_valid(generation)) return false;
              label = '正在下載並準備樂器音檔…';
              notifyListeners();
              return true;
            },
            isPlaybackAllowed: () => _valid(generation),
            onCompleted: next,
          );
          if (!_valid(generation)) {
            await radio.stopMusicPlayback();
          } else if (started) {
            _trackStartsAt = _now().add(_playbackStartDelay);
          } else if (!started && !completed) {
            label = '播放已暫停 · 點音量按鈕重新啟動';
            _userPaused = true;
            notifyListeners();
          }
        })
        .catchError((Object e, StackTrace s) => _error(e, s));
  }

  void _scheduleWait(int nextIndex, Duration duration, int generation) {
    if (!_valid(generation)) return;
    _timer?.cancel();
    _waitingNextIndex = nextIndex;
    _pausedWaitRemaining = null;
    _waitEndsAt = _now().add(duration);
    _timer = Timer(duration, () {
      if (!_valid(generation)) return;
      _waitingNextIndex = null;
      _waitEndsAt = null;
      _schedulePlay(nextIndex, generation);
    });
  }

  Future<void> _error(Object error, StackTrace stack) async {
    await CrashReportingService.recordCaughtError(
      error,
      stack,
      feature: 'rv',
      operation: 'playback',
    );
    if (!_disposed) {
      label = '黑膠暫時無法播放';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    unawaited(_enqueueStop().then((_) => radio.disposeStudioAudio()));
    super.dispose();
  }
}
