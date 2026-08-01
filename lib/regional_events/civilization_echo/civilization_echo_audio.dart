import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../../materials/app_data.dart';
import 'civilization_echo_config.dart';
import 'civilization_echo_controller.dart';
import 'civilization_echo_models.dart';

/// 文明回響音效管理器。
///
/// 設計原則：
/// - 每一次音效觸發都使用獨立的 [AudioPlayer]。
/// - 音效彼此不共用播放器，也不會互相呼叫 stop()。
/// - 即使同一時間觸發物件淨化與關卡完成，兩個音效也都會完整播放。
/// - 櫻祓只在按下當下播放一次，放開技能不會停止音效。
/// - 所有聲音統一由 `AppData.stationUser?.settings['bgmMuted']` 控制。
class CivilizationEchoAudio {
  final CivilizationCharacterDefinition character;
  final Set<_ActivePlayback> _activePlaybacks = <_ActivePlayback>{};

  Timer? _muteWatcher;
  bool _disposed = false;
  bool _lastMuted = false;

  CivilizationEchoAudio({required this.character}) {
    _lastMuted = _muted;
    _muteWatcher = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _syncMuteSetting(),
    );
  }

  bool get _muted => AppData.stationUser?.settings['bgmMuted'] == true;

  /// 保留與既有 GamePage 的呼叫方式相容。
  ///
  /// 此版本每次播放都建立獨立播放器，因此不需要預先建立音效頻道。
  Future<void> initialize() async {}

  Future<void> playCue(CivilizationEchoCue cue) async {
    if (_disposed || _muted) return;

    switch (cue) {
      case CivilizationEchoCue.ordinary:
        await _playOneShot(
          cue: cue,
          assetPath: _skillAudio(CivilizationSkillType.ordinary),
          volume: .56,
        );
        return;

      case CivilizationEchoCue.ordinaryStop:
        // 櫻祓改成按下當下播放一次。
        // 放開按鈕只結束持續淨化，不中斷已經開始的音效。
        return;

      case CivilizationEchoCue.special:
        await _playOneShot(
          cue: cue,
          assetPath: _skillAudio(CivilizationSkillType.special),
          volume: .60,
        );
        return;

      case CivilizationEchoCue.ritual:
        await _playOneShot(
          cue: cue,
          assetPath: _skillAudio(CivilizationSkillType.grandRitual),
          volume: .70,
        );
        return;

      case CivilizationEchoCue.hazardWarning:
        await _playOneShot(
          cue: cue,
          assetPath: CivilizationEchoAssets.hazardWarning,
          volume: .52,
        );
        return;

      case CivilizationEchoCue.objectRestored:
        await _playOneShot(
          cue: cue,
          assetPath: CivilizationEchoAssets.objectRestored,
          volume: .58,
        );
        return;

      case CivilizationEchoCue.stageComplete:
        await _playOneShot(
          cue: cue,
          assetPath: CivilizationEchoAssets.stageComplete,
          volume: .66,
        );
        return;

      case CivilizationEchoCue.interrupted:
        // 目前沒有另外指定 interrupted 專屬音檔。
        // 為避免把 hazard_warning 重複播放兩次，這裡不另外播放。
        return;
    }
  }

  String _skillAudio(CivilizationSkillType type) {
    final audioId = character.skill(type).audioId;
    return character.audioAsset(audioId) ??
        (throw StateError('角色 ${character.id} 缺少技能音效：$audioId'));
  }

  Future<void> _playOneShot({
    required CivilizationEchoCue cue,
    required String assetPath,
    required double volume,
  }) async {
    if (_disposed || _muted) return;

    final player = AudioPlayer();
    final playback = _ActivePlayback(
      player: player,
      cue: cue,
      assetPath: assetPath,
    );

    _activePlaybacks.add(playback);

    Future<void> finish() async {
      if (!playback.beginFinishing()) return;

      _activePlaybacks.remove(playback);
      await playback.completeSubscription?.cancel();

      try {
        await player.dispose();
      } catch (_) {
        // 單一播放器釋放失敗不影響其他音效。
      }
    }

    try {
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(volume);

      playback.completeSubscription = player.onPlayerComplete.listen((_) {
        unawaited(finish());
      });

      if (kDebugMode) {
        debugPrint(
          '[CivilizationEchoAudio] play '
          'cue=$cue asset=$assetPath volume=$volume',
        );
      }

      await player.play(AssetSource(assetPath), volume: volume);
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          '[CivilizationEchoAudio] 播放失敗：'
          'cue=$cue asset=$assetPath error=$error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
      await finish();
    }
  }

  /// App 進入背景時暫停所有尚未播完的音效。
  ///
  /// 回到前景後會從原本位置繼續，不會從頭重播。
  Future<void> pause() async {
    if (_disposed) return;

    final snapshot = _activePlaybacks.toList(growable: false);
    for (final playback in snapshot) {
      if (playback.finishing || playback.pausedByLifecycle) continue;

      try {
        await playback.player.pause();
        playback.pausedByLifecycle = true;
      } catch (_) {
        // 單一音效暫停失敗不影響其他音效。
      }
    }
  }

  Future<void> resume() async {
    if (_disposed || _muted) return;

    final snapshot = _activePlaybacks.toList(growable: false);
    for (final playback in snapshot) {
      if (playback.finishing || !playback.pausedByLifecycle) continue;

      try {
        await playback.player.resume();
        playback.pausedByLifecycle = false;
      } catch (error, stackTrace) {
        if (kDebugMode) {
          debugPrint(
            '[CivilizationEchoAudio] 恢復失敗：'
            'cue=${playback.cue} asset=${playback.assetPath} error=$error',
          );
          debugPrintStack(stackTrace: stackTrace);
        }
      }
    }
  }

  void _syncMuteSetting() {
    if (_disposed) return;

    final muted = _muted;
    if (muted == _lastMuted) return;
    _lastMuted = muted;

    if (muted) {
      unawaited(_stopAll());
    }
  }

  /// 僅在使用者主動靜音或頁面釋放時停止音效。
  Future<void> _stopAll() async {
    final snapshot = _activePlaybacks.toList(growable: false);
    _activePlaybacks.clear();

    for (final playback in snapshot) {
      if (!playback.beginFinishing()) continue;

      await playback.completeSubscription?.cancel();

      try {
        await playback.player.stop();
      } catch (_) {
        // 單一播放器停止失敗不影響其他播放器。
      }

      try {
        await playback.player.dispose();
      } catch (_) {
        // 單一播放器釋放失敗不影響其他播放器。
      }
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _muteWatcher?.cancel();
    await _stopAll();
  }
}

class _ActivePlayback {
  final AudioPlayer player;
  final CivilizationEchoCue cue;
  final String assetPath;

  StreamSubscription<void>? completeSubscription;
  bool pausedByLifecycle = false;
  bool finishing = false;

  _ActivePlayback({
    required this.player,
    required this.cue,
    required this.assetPath,
  });

  bool beginFinishing() {
    if (finishing) return false;
    finishing = true;
    return true;
  }
}
