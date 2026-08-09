// lib/widgets/station/studio_widget.dart

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../classes/artifact.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/achievement_service.dart';
import '../../services/station/radio_service.dart';

class _ActivePianoPress {
  final StudioNoteDefinition note;
  final int atMs;
  final bool recording;
  final Future<StudioNotePlayback?> playback;

  const _ActivePianoPress({
    required this.note,
    required this.atMs,
    required this.recording,
    required this.playback,
  });
}

class StudioWidget extends StatefulWidget {
  final String stationId;
  final RadioService radioService;

  /// 由 RadioWidget 在進入時只讀一次 users/{uid}.inventory 後傳入。
  final Map<String, dynamic> inventory;
  final bool inventoryLoading;
  final String? inventoryError;

  /// 壓製成功後把 transaction 得到的最新 inventory 回寫到 RadioWidget cache。
  final ValueChanged<Map<String, dynamic>> onInventoryChanged;

  const StudioWidget({
    super.key,
    required this.stationId,
    required this.radioService,
    required this.inventory,
    required this.inventoryLoading,
    required this.inventoryError,
    required this.onInventoryChanged,
  });

  @override
  State<StudioWidget> createState() => _StudioWidgetState();
}

class _StudioWidgetState extends State<StudioWidget> {
  static const int _maxDurationMs = RadioService.vinylMaxDurationMs;
  static const String _xylophoneInventoryKey =
      RadioService.xylophoneInventoryKey;
  static const String _grandPianoInventoryKey =
      RadioService.grandPianoInventoryKey;
  static const String _miniVinylInventoryKey =
      RadioService.miniVinylInventoryKey;

  final TextEditingController _nameController = TextEditingController(
    text: '未命名黑膠',
  );

  final List<StudioTrack> _tracks = <StudioTrack>[];
  final List<StudioNoteEvent> _currentTake = <StudioNoteEvent>[];
  final Set<String> _mutedTrackIds = <String>{};
  final Set<String> _soloTrackIds = <String>{};
  final Map<int, _ActivePianoPress> _activePianoPresses =
      <int, _ActivePianoPress>{};
  final Set<Future<void>> _pendingPianoReleases = <Future<void>>{};
  final Set<String> _pressedPianoNotes = <String>{};
  final Map<int, String> _activeXylophonePresses = <int, String>{};
  final Set<String> _pressedXylophoneNotes = <String>{};
  final Map<int, Offset> _lastPianoPointerPositions = <int, Offset>{};
  final Map<int, Offset> _lastXylophonePointerPositions = <int, Offset>{};
  final Map<String, int> _downloadedFilesByInstrument = <String, int>{};

  Timer? _uiTimer;
  Timer? _countInClearTimer;
  DateTime? _transportStartAt;
  OverlayEntry? _focusOverlayEntry;
  OverlayEntry? _focusDialogOverlayEntry;
  VoidCallback? _dismissFocusDialog;

  bool _isRecording = false;
  bool _isPlaying = false;
  bool _isFinalizing = false;
  bool _isFinishingTake = false;
  bool _isFocusMode = false;
  bool _isChangingFocusMode = false;
  bool _isScrubbing = false;
  bool _resumeAfterScrub = false;
  bool _isCountingIn = false;

  int _positionMs = 0;
  int _transportOriginMs = 0;
  int _pianoOctave = 4;
  int _countInGeneration = 0;

  String? _countInLabel;

  String _activeInstrumentId = 'xylophone';
  String? _recordingInstrumentId;
  String? _preparingInstrumentId;

  Map<String, dynamic> get _inventory => widget.inventory;
  bool get _inventoryLoading => widget.inventoryLoading;

  String get _xylophoneNameZh =>
      widget.radioService.getInventoryItemNameZh(_xylophoneInventoryKey);
  String get _miniVinylNameZh =>
      widget.radioService.getInventoryItemNameZh(_miniVinylInventoryKey);

  StudioInstrumentDefinition get _activeInstrument =>
      widget.radioService.getStudioInstrument(_activeInstrumentId);

  List<StudioNoteDefinition> get _noteDefinitions => _activeInstrument.notes;

  int get _xylophoneCount =>
      (_inventory[_xylophoneInventoryKey] as num?)?.toInt() ?? 0;

  int get _grandPianoCount =>
      (_inventory[_grandPianoInventoryKey] as num?)?.toInt() ?? 0;

  int get _miniVinylCount =>
      (_inventory[_miniVinylInventoryKey] as num?)?.toInt() ?? 0;

  bool get _instrumentReady =>
      widget.radioService.isStudioInstrumentReady(_activeInstrumentId);

  bool get _activeInstrumentOwned => _instrumentCount(_activeInstrumentId) > 0;

  bool get _hasComposition =>
      _tracks.any((track) => track.events.isNotEmpty) ||
      _currentTake.isNotEmpty;

  @override
  void dispose() {
    _uiTimer?.cancel();
    _countInClearTimer?.cancel();
    _countInGeneration += 1;
    _dismissFocusDialog?.call();
    _focusOverlayEntry?.remove();
    _focusOverlayEntry = null;
    _activePianoPresses.clear();
    _pendingPianoReleases.clear();
    _pressedPianoNotes.clear();
    _activeXylophonePresses.clear();
    _pressedXylophoneNotes.clear();
    _lastPianoPointerPositions.clear();
    _lastXylophonePointerPositions.clear();
    if (_isFocusMode) {
      unawaited(
        SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
          DeviceOrientation.portraitUp,
        ]),
      );
    }
    _nameController.dispose();
    // RadioService 由外層 RadioWidget 持有；切換 tab 時不 dispose 音源。
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Instrument preparation / playback
  // ---------------------------------------------------------------------------

  int _instrumentCount(String instrumentId) {
    switch (instrumentId) {
      case 'xylophone':
        return _xylophoneCount;
      case 'grand_piano':
        return _grandPianoCount;
      default:
        return 0;
    }
  }

  Future<void> _selectInstrument(String instrumentId) async {
    if (_isRecording ||
        _isPlaying ||
        _isCountingIn ||
        _activePianoPresses.isNotEmpty) {
      return;
    }
    if (_instrumentCount(instrumentId) <= 0) {
      _showMessage(
        '你還沒有${widget.radioService.getStudioInstrument(instrumentId).nameZh}。',
      );
      return;
    }
    if (mounted) setState(() => _activeInstrumentId = instrumentId);
    await _prepareInstrument(instrumentId);
  }

  Future<void> _prepareInstrument(String instrumentId) async {
    if (_preparingInstrumentId != null ||
        widget.radioService.isStudioInstrumentReady(instrumentId)) {
      return;
    }
    final definition = widget.radioService.getStudioInstrument(instrumentId);
    if (_instrumentCount(instrumentId) <= 0) {
      _showMessage('你還沒有${definition.nameZh}。');
      return;
    }

    setState(() {
      _preparingInstrumentId = instrumentId;
      _downloadedFilesByInstrument[instrumentId] = 0;
    });

    try {
      await widget.radioService.prepareStudioInstrument(
        instrumentId,
        onProgress: (completed, total) {
          if (!mounted) return;
          setState(() {
            _downloadedFilesByInstrument[instrumentId] = completed;
          });
          _refreshFocusOverlay();
        },
      );

      if (!mounted) return;
      setState(() => _preparingInstrumentId = null);
      _refreshFocusOverlay();
    } catch (e) {
      debugPrint('[StudioWidget] $instrumentId prepare failed: $e');
      if (!mounted) return;
      setState(() => _preparingInstrumentId = null);
      _showMessage('${definition.nameZh}音色載入失敗，請確認網路後再試。');
    }
  }

  // ---------------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------------

  Future<void> _hitNote(StudioNoteDefinition note) async {
    if (!_instrumentReady) {
      await _prepareInstrument(_activeInstrumentId);
      if (!_instrumentReady) return;
    }

    unawaited(
      widget.radioService.playStudioNote(_activeInstrumentId, note.note),
    );

    if (!_isRecording) return;

    final atMs = _currentTransportMs();
    if (atMs < 0 || atMs >= _maxDurationMs) return;

    _updateStudioUi(() {
      _currentTake.add(
        StudioNoteEvent(
          instrumentId: _activeInstrumentId,
          note: note.note,
          midi: note.midi,
          atMs: atMs,
          velocity: 1.0,
        ),
      );
    });
  }

  void _beginXylophoneNote(int pointer, StudioNoteDefinition note) {
    if (_activeXylophonePresses.containsKey(pointer) || _isFinalizing) return;
    if (_activeXylophonePresses.length >= 3 ||
        _pressedXylophoneNotes.contains(note.note)) {
      return;
    }
    if (!widget.radioService.isStudioInstrumentReady('xylophone')) {
      unawaited(_prepareInstrument('xylophone'));
      return;
    }

    _updateStudioUi(() {
      _activeXylophonePresses[pointer] = note.note;
      _pressedXylophoneNotes.add(note.note);
    });
    unawaited(_hitNote(note));
  }

  void _endXylophoneNote(int pointer) {
    final note = _activeXylophonePresses.remove(pointer);
    if (note == null) return;
    if (!_activeXylophonePresses.containsValue(note)) {
      _pressedXylophoneNotes.remove(note);
    }
    _updateStudioUi(() {});
  }

  void _beginPianoNote(int pointer, StudioNoteDefinition note) {
    if (_activePianoPresses.containsKey(pointer) ||
        _isFinalizing ||
        _grandPianoCount <= 0) {
      return;
    }
    if (_activePianoPresses.length >= 3 ||
        _pressedPianoNotes.contains(note.note)) {
      return;
    }
    if (!widget.radioService.isStudioInstrumentReady('grand_piano')) {
      unawaited(_prepareInstrument('grand_piano'));
      return;
    }

    final recording = _isRecording;
    final atMs = recording ? _currentTransportMs() : 0;
    if (recording && (atMs < 0 || atMs >= _maxDurationMs)) return;
    final press = _ActivePianoPress(
      note: note,
      atMs: atMs,
      recording: recording,
      playback: widget.radioService.startStudioNote('grand_piano', note.note),
    );
    _updateStudioUi(() {
      _activePianoPresses[pointer] = press;
      _pressedPianoNotes.add(note.note);
    });
  }

  Future<void> _endPianoNote(int pointer, {int? forcedEndMs}) async {
    final press = _activePianoPresses.remove(pointer);
    if (press == null) return;
    if (!_activePianoPresses.values.any(
      (active) => active.note.note == press.note.note,
    )) {
      _pressedPianoNotes.remove(press.note.note);
    }
    _updateStudioUi(() {});

    final playback = await press.playback;
    if (playback == null) return;
    final endMs = forcedEndMs ?? _currentTransportMs();
    final measuredDurationMs = endMs - press.atMs;
    final minimumTriggerDurationMs = widget.radioService
        .getStudioInstrument(playback.instrumentId)
        .minimumTriggerDurationMs;
    final durationMs =
        max(measuredDurationMs, press.recording ? minimumTriggerDurationMs : 0)
            .clamp(
              0,
              min(playback.maximumDurationMs, _maxDurationMs - press.atMs),
            )
            .toInt();

    if (press.recording &&
        _isRecording &&
        _recordingInstrumentId == 'grand_piano' &&
        durationMs > 0 &&
        mounted) {
      setState(() {
        _currentTake.add(
          StudioNoteEvent(
            instrumentId: 'grand_piano',
            note: press.note.note,
            midi: press.note.midi,
            atMs: press.atMs,
            durationMs: durationMs,
            velocity: 1.0,
          ),
        );
      });
    }
    // 必須等 fade 完成，否則結束錄音緊接著 stopMusicPlayback() 時，最後
    // 一個仍在啟動或淡出的鋼琴音會被全域 stop 提前截斷。
    await widget.radioService.releaseStudioNote(playback);
  }

  Future<void> _releaseAllPianoNotes({required int atMs}) async {
    final pointers = _activePianoPresses.keys.toList(growable: false);
    await Future.wait(
      pointers.map((pointer) => _endPianoNote(pointer, forcedEndMs: atMs)),
    );
    if (_pendingPianoReleases.isNotEmpty) {
      await Future.wait(List<Future<void>>.from(_pendingPianoReleases));
    }
  }

  void _schedulePianoRelease(int pointer, {int? forcedEndMs}) {
    late final Future<void> release;
    release = _endPianoNote(pointer, forcedEndMs: forcedEndMs).whenComplete(() {
      _pendingPianoReleases.remove(release);
    });
    _pendingPianoReleases.add(release);
  }

  Future<void> _toggleRecord() async {
    if (_isCountingIn) {
      _cancelCountIn();
      return;
    }
    if (_isRecording) {
      await _finishRecordingTake();
      return;
    }

    if (_inventoryLoading) return;
    if (widget.inventoryError != null) {
      _showMessage(widget.inventoryError!);
      return;
    }
    if (!_activeInstrumentOwned) {
      _showMessage('錄音需要擁有「${_activeInstrument.nameZh}」。');
      return;
    }
    if (_miniVinylCount <= 0) {
      _showMessage('錄音需要至少一張「$_miniVinylNameZh」。');
      return;
    }

    if (!_instrumentReady) {
      await _prepareInstrument(_activeInstrumentId);
      if (!_instrumentReady) return;
    }

    await _stopTransport(resetPosition: false);
    final startPosition = _positionMs.clamp(0, _maxDurationMs).toInt();
    if (!await _runCountIn()) return;
    _currentTake.clear();
    _recordingInstrumentId = _activeInstrumentId;

    const startDelay = Duration(milliseconds: 70);
    if (_tracks.isNotEmpty) {
      await widget.radioService.playMusicData(
        widget.radioService.buildVinylCraftData(_tracks),
        startDelay: startDelay,
        startPositionMs: startPosition,
        mutedTrackIds: _mutedTrackIds,
        soloTrackIds: _soloTrackIds,
      );
    }
    _transportStartAt = DateTime.now().add(startDelay);
    _transportOriginMs = startPosition;

    if (!mounted) return;
    setState(() {
      _positionMs = startPosition;
      _isRecording = true;
      _isPlaying = true;
    });
    _refreshFocusOverlay();
    _startUiTimer();
  }

  Future<bool> _runCountIn() async {
    final generation = ++_countInGeneration;
    _countInClearTimer?.cancel();
    _updateStudioUi(() {
      _isCountingIn = true;
      _countInLabel = '3';
    });

    for (final beat in const <int>[3, 2, 1]) {
      if (!mounted || generation != _countInGeneration) return false;
      _updateStudioUi(() => _countInLabel = '$beat');
      await Future<void>.delayed(const Duration(seconds: 1));
    }

    if (!mounted || generation != _countInGeneration) return false;
    _updateStudioUi(() {
      _isCountingIn = false;
      _countInLabel = 'REC';
    });
    _countInClearTimer = Timer(const Duration(milliseconds: 550), () {
      if (!mounted || generation != _countInGeneration) return;
      _updateStudioUi(() => _countInLabel = null);
    });
    return true;
  }

  void _cancelCountIn() {
    _countInGeneration += 1;
    _countInClearTimer?.cancel();
    _countInClearTimer = null;
    _updateStudioUi(() {
      _isCountingIn = false;
      _countInLabel = null;
    });
  }

  Future<void> _togglePlay() async {
    if (_isCountingIn) return;
    if (_isRecording) {
      await _finishRecordingTake();
      return;
    }
    if (_isPlaying) {
      await _stopTransport(resetPosition: false);
      return;
    }
    if (_tracks.isEmpty) {
      _showMessage('還沒有錄製任何片段。');
      return;
    }
    await _stopTransport(resetPosition: false);
    final startPosition = _positionMs.clamp(0, _maxDurationMs).toInt();
    const startDelay = Duration(milliseconds: 70);
    await widget.radioService.playMusicData(
      widget.radioService.buildVinylCraftData(_tracks),
      startDelay: startDelay,
      startPositionMs: startPosition,
      mutedTrackIds: _mutedTrackIds,
      soloTrackIds: _soloTrackIds,
    );
    _transportStartAt = DateTime.now().add(startDelay);
    _transportOriginMs = startPosition;

    if (!mounted) return;
    setState(() {
      _positionMs = startPosition;
      _isPlaying = true;
    });
    _refreshFocusOverlay();
    _startUiTimer();
  }

  void _startUiTimer() {
    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || _isScrubbing || (!_isPlaying && !_isRecording)) return;
      final next = _currentTransportMs().clamp(0, _maxDurationMs).toInt();
      if (next >= _maxDurationMs) {
        if (_isRecording) {
          unawaited(_finishRecordingTake());
        } else {
          unawaited(_stopTransport(resetPosition: true));
        }
        return;
      }
      _updateStudioUi(() => _positionMs = next);
    });
  }

  int _currentTransportMs() {
    final start = _transportStartAt;
    if (start == null) return _positionMs;
    return _transportOriginMs +
        max(0, DateTime.now().difference(start).inMilliseconds);
  }

  Future<void> _finishRecordingTake() async {
    if (!_isRecording || _isFinishingTake) return;
    _isFinishingTake = true;
    try {
      final finalPosition = _currentTransportMs()
          .clamp(0, _maxDurationMs)
          .toInt();
      _uiTimer?.cancel();
      await _releaseAllPianoNotes(atMs: finalPosition);
      await _stopScheduledHandles();

      final take = List<StudioNoteEvent>.from(_currentTake)
        ..sort((a, b) => a.atMs.compareTo(b.atMs));

      if (!mounted) return;
      setState(() {
        if (take.isNotEmpty) {
          _tracks.add(
            StudioTrack(
              id: 'take_${DateTime.now().microsecondsSinceEpoch}',
              instrumentId: _recordingInstrumentId ?? _activeInstrumentId,
              events: take,
            ),
          );
        }
        _currentTake.clear();
        _recordingInstrumentId = null;
        _isRecording = false;
        _isPlaying = false;
        _positionMs = finalPosition;
        _transportOriginMs = finalPosition;
        _transportStartAt = null;
      });
      _refreshFocusOverlay();
    } finally {
      if (mounted) {
        setState(() => _isFinishingTake = false);
      }
    }
  }

  Future<void> _stopTransport({required bool resetPosition}) async {
    final stoppedPosition = (_isPlaying || _isRecording)
        ? _currentTransportMs().clamp(0, _maxDurationMs).toInt()
        : _positionMs;
    _uiTimer?.cancel();
    _transportStartAt = null;
    await _stopScheduledHandles();

    if (!mounted) return;
    setState(() {
      _isPlaying = false;
      if (!_isRecording) {
        _positionMs = resetPosition ? 0 : stoppedPosition;
        _transportOriginMs = _positionMs;
      }
    });
    _refreshFocusOverlay();
  }

  Future<void> _stopScheduledHandles() async {
    await widget.radioService.stopMusicPlayback(stopVoices: true);
  }

  Future<void> _restartPlaybackFromCurrentPosition({
    Duration startDelay = const Duration(milliseconds: 35),
  }) async {
    if (_tracks.isEmpty || _isRecording) return;
    final startPosition = _positionMs.clamp(0, _maxDurationMs).toInt();
    await widget.radioService.playMusicData(
      widget.radioService.buildVinylCraftData(_tracks),
      startDelay: startDelay,
      startPositionMs: startPosition,
      mutedTrackIds: _mutedTrackIds,
      soloTrackIds: _soloTrackIds,
    );
    if (!mounted) return;
    _transportOriginMs = startPosition;
    _transportStartAt = DateTime.now().add(startDelay);
    setState(() {
      _positionMs = startPosition;
      _isPlaying = true;
    });
    _refreshFocusOverlay();
    _startUiTimer();
  }

  void _beginScrub(double localDx, double width) {
    if (_isRecording || width <= 0) return;
    if (!_isScrubbing) {
      _resumeAfterScrub = _isPlaying;
      _isScrubbing = true;
      _uiTimer?.cancel();
      _transportStartAt = null;
      if (_isPlaying) {
        _isPlaying = false;
        unawaited(_stopScheduledHandles());
      }
    }
    _updateScrub(localDx, width);
  }

  void _updateScrub(double localDx, double width) {
    if (!_isScrubbing || width <= 0) return;
    final nextPosition = (localDx.clamp(0.0, width) / width * _maxDurationMs)
        .round();
    _updateStudioUi(() {
      _positionMs = nextPosition;
      _transportOriginMs = nextPosition;
    });
  }

  Future<void> _endScrub() async {
    if (!_isScrubbing) return;
    final shouldResume = _resumeAfterScrub;
    setState(() {
      _isScrubbing = false;
      _resumeAfterScrub = false;
    });
    _refreshFocusOverlay();
    if (shouldResume && _tracks.isNotEmpty) {
      await _restartPlaybackFromCurrentPosition();
    }
  }

  void _toggleTrackSolo(String trackId) {
    setState(() {
      if (!_soloTrackIds.add(trackId)) {
        _soloTrackIds.remove(trackId);
      }
    });
    _refreshFocusOverlay();
    if (_isPlaying && !_isRecording) {
      unawaited(_restartPlaybackFromCurrentPosition());
    }
  }

  void _toggleTrackMute(String trackId) {
    setState(() {
      if (!_mutedTrackIds.add(trackId)) {
        _mutedTrackIds.remove(trackId);
      }
    });
    _refreshFocusOverlay();
    if (_isPlaying && !_isRecording) {
      unawaited(_restartPlaybackFromCurrentPosition());
    }
  }

  Future<void> _confirmReRecord() async {
    if (_isRecording || _isPlaying || _isCountingIn || !_hasComposition) {
      return;
    }

    if (_tracks.isEmpty) return;
    final indexedTracks = _tracks.asMap().entries.toList(growable: false);

    final selectedTrack = await _showStudioDialog<StudioTrack>((
      _,
      closeDialog,
    ) {
      return AlertDialog(
        scrollable: true,
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '選擇要刪除的音軌',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '每次只會刪除一條音軌；同一樂器的其他 TAKE 會保留。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.bodyText, height: 1.5),
                ),
                const SizedBox(height: 12),
                for (final entry in indexedTracks)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: Icon(
                      entry.value.instrumentId == 'grand_piano'
                          ? Icons.piano_rounded
                          : Icons.music_note_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    title: Text(
                      'TAKE ${entry.key + 1} · ${_instrumentNameZh(entry.value.instrumentId)}',
                      style: const TextStyle(color: AppColors.titleText),
                    ),
                    subtitle: Text(
                      '${entry.value.events.length} 個音符',
                      style: const TextStyle(color: AppColors.bodyText),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white38,
                    ),
                    onTap: () => closeDialog(entry.value),
                  ),
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: closeDialog, child: const Text('取消'))],
      );
    });

    if (selectedTrack == null || !mounted) return;
    final selectedIndex = _tracks.indexOf(selectedTrack);
    if (selectedIndex < 0) return;

    final confirmed = await _showStudioDialog<bool>((_, closeDialog) {
      return AlertDialog(
        scrollable: true,
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(
          Icons.delete_outline_rounded,
          color: Colors.redAccent,
          size: 40,
        ),
        title: Text(
          '刪除 TAKE ${selectedIndex + 1}？',
          style: const TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          '確定要刪除這條「${_instrumentNameZh(selectedTrack.instrumentId)}」音軌嗎？其他音軌不會受到影響。',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => closeDialog(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => closeDialog(true),
            child: const Text('刪除音軌'),
          ),
        ],
      );
    });
    if (confirmed != true || !mounted) return;

    // 保險：停止所有可能仍在播放的聲音。
    await _stopTransport(resetPosition: true);

    if (!mounted) return;

    setState(() {
      _tracks.remove(selectedTrack);
      _currentTake.clear();
      _mutedTrackIds.remove(selectedTrack.id);
      _soloTrackIds.remove(selectedTrack.id);
      if (_instrumentCount(selectedTrack.instrumentId) > 0) {
        _activeInstrumentId = selectedTrack.instrumentId;
      }
      _recordingInstrumentId = null;
      _positionMs = 0;
      _transportOriginMs = 0;
      _transportStartAt = null;
      _isRecording = false;
      _isPlaying = false;
    });
    _refreshFocusOverlay();
  }

  // ---------------------------------------------------------------------------
  // Finalize vinyl
  // ---------------------------------------------------------------------------

  Future<String?> _showFinalizeConfirmDialog() async {
    final previewData = widget.radioService.buildVinylCraftData(
      List<StudioTrack>.unmodifiable(_tracks),
    );

    final nameController = TextEditingController(
      text: _nameController.text.trim().isEmpty
          ? '未命名黑膠'
          : _nameController.text.trim(),
    );

    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: AppColors.cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            icon: const Icon(
              Icons.album_rounded,
              color: AppColors.primaryBlue,
              size: 42,
            ),
            title: const Text(
              '確認壓製',
              style: TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '唱片名稱',
                  style: TextStyle(color: AppColors.bodyText, fontSize: 12),
                ),
                const SizedBox(height: 8),

                TextField(
                  controller: nameController,
                  maxLength: 24,
                  autofocus: false,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '輸入唱片名稱',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: AppColors.backgroundDark,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.white12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      // 避免前一次試聽還沒結束就再次疊加。
                      await widget.radioService.stopMusicPlayback(
                        stopVoices: true,
                      );

                      await widget.radioService.playMusicData(
                        previewData,
                        startDelay: const Duration(milliseconds: 100),
                        mutedTrackIds: _mutedTrackIds,
                        soloTrackIds: _soloTrackIds,
                      );
                    } catch (e) {
                      debugPrint('[StudioWidget] vinyl preview failed: $e');

                      if (mounted) {
                        _showMessage('試聽失敗，請稍後再試。');
                      }
                    }
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text('再次試聽'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryBlue,
                    side: const BorderSide(color: AppColors.primaryBlue),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  '確認後將消耗 1 張「$_miniVinylNameZh」，'
                  '並製作為不可重新錄製的收藏唱片。',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                },
                child: const Text('取消'),
              ),
              FilledButton.icon(
                onPressed: () {
                  final name = nameController.text.trim();

                  Navigator.of(
                    dialogContext,
                  ).pop(name.isEmpty ? '未命名黑膠' : name);
                },
                icon: const Icon(Icons.album_rounded, size: 18),
                label: const Text('確認壓製'),
              ),
            ],
          );
        },
      );
    } finally {
      // 不論取消、確認、點外面關閉，都必須停止試聽。
      await widget.radioService.stopMusicPlayback(stopVoices: true);

      nameController.dispose();
    }
  }

  Future<void> _finalizeVinyl() async {
    if (_isFinalizing) return;

    // 如果玩家正在錄音，先把目前這一軌完成。
    if (_isRecording) {
      await _finishRecordingTake();
    } else if (_isPlaying) {
      await _stopTransport(resetPosition: true);
    }
    if (_activePianoPresses.isNotEmpty) {
      await _releaseAllPianoNotes(atMs: _currentTransportMs());
    }

    if (_tracks.isEmpty) {
      _showMessage('至少錄下一個音，才能壓製黑膠。');
      return;
    }

    final user = AppData.stationUser;

    if (user == null) {
      _showMessage('使用者尚未登入。');
      return;
    }

    if (_miniVinylCount <= 0) {
      _showMessage('$_miniVinylNameZh數量不足');
      return;
    }

    // ------------------------------------------------------------
    // 新增：正式寫入 Firebase 前先跳出確認視窗
    // ------------------------------------------------------------

    final confirmedName = await _showFinalizeConfirmDialog();

    // 玩家按取消 / 點外面關閉。
    if (confirmedName == null) {
      return;
    }

    if (!mounted) return;

    // 將確認框最後輸入的名稱同步回主畫面。
    _nameController.text = confirmedName;

    setState(() {
      _isFinalizing = true;
    });

    try {
      final result = await widget.radioService.finalizeVinyl(
        userId: user.uid,
        creatorName: user.userName,
        name: confirmedName,
        tracks: List<StudioTrack>.unmodifiable(_tracks),
      );

      // 不重新讀 Firestore。
      // 直接使用 transaction 回傳結果更新 RadioWidget 的 inventory cache。
      widget.onInventoryChanged(result.updatedInventory);
      AchievementService.trackProgress(
        achievementId: 'vinyl_craft_count',
        count: 1,
      );

      if (!mounted) return;

      setState(() {
        _tracks.clear();
        _currentTake.clear();
        _mutedTrackIds.clear();
        _soloTrackIds.clear();
        _positionMs = 0;
        _isFinalizing = false;
      });

      await _showFinishedDialog(result.artifact);
    } catch (e) {
      debugPrint('[StudioWidget] finalize vinyl failed: $e');

      if (!mounted) return;

      setState(() {
        _isFinalizing = false;
      });

      _showMessage(
        e
            .toString()
            .replaceFirst('Bad state: ', '')
            .replaceFirst('StateError: ', ''),
      );
    }
  }

  Future<void> _showFinishedDialog(CraftedArtifact artifact) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: const Icon(
            Icons.album_rounded,
            color: AppColors.primaryBlue,
            size: 42,
          ),
          title: const Text(
            '黑膠壓製完成',
            style: TextStyle(color: AppColors.titleText),
          ),
          content: Text(
            '${artifact.name}\n'
            '${artifact.stationName.isEmpty ? '' : '\n製作站點：${artifact.stationName}'}'
            '\n\n已加入「背包 → 收藏」',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.bodyText, height: 1.5),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('完成'),
            ),
          ],
        );
      },
    );
  }

  String _instrumentNameZh(String instrumentId) {
    try {
      return widget.radioService.getStudioInstrument(instrumentId).nameZh;
    } catch (_) {
      return instrumentId;
    }
  }

  Future<T?> _showStudioDialog<T>(
    Widget Function(BuildContext, void Function([T?])) builder,
  ) {
    if (!_isFocusMode || _focusOverlayEntry == null) {
      return showDialog<T>(
        context: context,
        builder: (dialogContext) {
          return builder(
            dialogContext,
            ([T? value]) => Navigator.of(dialogContext).pop(value),
          );
        },
      );
    }

    _dismissFocusDialog?.call();
    final completer = Completer<T?>();
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry dialogEntry;
    var closed = false;

    void closeDialog([T? value]) {
      if (closed) return;
      closed = true;
      if (dialogEntry.mounted) dialogEntry.remove();
      if (identical(_focusDialogOverlayEntry, dialogEntry)) {
        _focusDialogOverlayEntry = null;
        _dismissFocusDialog = null;
      }
      if (!completer.isCompleted) completer.complete(value);
    }

    dialogEntry = OverlayEntry(
      builder: (dialogContext) {
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ModalBarrier(
                dismissible: true,
                color: Colors.black.withValues(alpha: 0.62),
                onDismiss: closeDialog,
              ),
              SafeArea(
                child: Center(child: builder(dialogContext, closeDialog)),
              ),
            ],
          ),
        );
      },
    );
    _focusDialogOverlayEntry = dialogEntry;
    _dismissFocusDialog = closeDialog;
    overlay.insert(dialogEntry);
    return completer.future;
  }

  Future<void> _setStudioOrientation(
    List<DeviceOrientation> targetOrientations,
  ) async {
    // iOS 要先讓目前方向與目標方向同時合法，再鎖定目標方向；否則在
    // UIScene 尚未更新 supported orientations 時會回報 Code 101。
    await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await SystemChrome.setPreferredOrientations(targetOrientations);
  }

  Future<void> _waitForStudioViewport({required bool landscape}) async {
    final view = View.of(context);
    final deadline = DateTime.now().add(const Duration(milliseconds: 900));
    while (mounted) {
      final size = view.physicalSize / view.devicePixelRatio;
      final reachedTarget = landscape
          ? size.width >= size.height
          : size.height >= size.width;
      if (reachedTarget || DateTime.now().isAfter(deadline)) return;
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  Future<void> _enterFocusMode() async {
    if (_isFocusMode ||
        _isChangingFocusMode ||
        _activePianoPresses.isNotEmpty ||
        _activeXylophonePresses.isNotEmpty) {
      return;
    }
    setState(() => _isChangingFocusMode = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    try {
      final overlay = Overlay.of(context, rootOverlay: true);
      _focusOverlayEntry = OverlayEntry(
        builder: (_) => Material(
          color: AppColors.backgroundDark,
          child: _isChangingFocusMode
              ? _buildOrientationTransition()
              : _buildCountInOverlay(_buildFocusStudio()),
        ),
      );
      overlay.insert(_focusOverlayEntry!);

      await _setStudioOrientation(const <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await _waitForStudioViewport(landscape: true);
      if (!mounted) return;
      setState(() => _isFocusMode = true);
    } catch (error) {
      debugPrint('[StudioWidget] enter focus mode failed: $error');
      _focusOverlayEntry?.remove();
      _focusOverlayEntry = null;
      if (mounted) setState(() => _isFocusMode = false);
      try {
        await _setStudioOrientation(const <DeviceOrientation>[
          DeviceOrientation.portraitUp,
        ]);
        await _waitForStudioViewport(landscape: false);
      } catch (restoreError) {
        debugPrint(
          '[StudioWidget] restore portrait orientation failed: $restoreError',
        );
      }
      _showMessage('無法切換為橫向專注模式。');
    } finally {
      if (mounted) {
        setState(() => _isChangingFocusMode = false);
        _refreshFocusOverlay();
      }
    }
  }

  Future<void> _exitFocusMode() async {
    if (!_isFocusMode || _isChangingFocusMode) return;
    setState(() => _isChangingFocusMode = true);
    _refreshFocusOverlay();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _dismissFocusDialog?.call();
    final atMs = _currentTransportMs().clamp(0, _maxDurationMs).toInt();
    await _releaseAllPianoNotes(atMs: atMs);
    _activeXylophonePresses.clear();
    _pressedXylophoneNotes.clear();
    try {
      await _setStudioOrientation(const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
      ]);
      await _waitForStudioViewport(landscape: false);
    } catch (error) {
      debugPrint('[StudioWidget] exit focus mode failed: $error');
    }
    if (!mounted) return;
    _focusOverlayEntry?.remove();
    _focusOverlayEntry = null;
    setState(() {
      _isFocusMode = false;
      _isChangingFocusMode = false;
    });
  }

  void _refreshFocusOverlay() {
    _focusOverlayEntry?.markNeedsBuild();
  }

  void _updateStudioUi(VoidCallback update) {
    if (!mounted) return;
    if (_isFocusMode && _focusOverlayEntry != null) {
      update();
      _focusOverlayEntry!.markNeedsBuild();
      return;
    }
    setState(update);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final studio = _isChangingFocusMode
        ? _buildOrientationTransition()
        : _isFocusMode
        ? _buildFocusStudio()
        : _buildNormalStudio();
    return PopScope(
      canPop: !_isFocusMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFocusMode) {
          unawaited(_exitFocusMode());
        }
      },
      child: _buildCountInOverlay(studio),
    );
  }

  Widget _buildOrientationTransition() {
    return const ColoredBox(
      color: AppColors.backgroundDark,
      child: SafeArea(
        child: Center(
          child: SizedBox.square(
            dimension: 36,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Icon(
                Icons.screen_rotation_rounded,
                color: AppColors.primaryBlue,
                size: 32,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCountInOverlay(Widget child) {
    final label = _countInLabel;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (label != null)
          IgnorePointer(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.2),
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 130),
                  child: Container(
                    key: ValueKey<String>(label),
                    width: 104,
                    height: 104,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.backgroundDark.withValues(alpha: 0.9),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: label == 'REC'
                            ? Colors.redAccent
                            : AppColors.primaryBlue,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: label == 'REC'
                            ? Colors.redAccent
                            : AppColors.titleText,
                        fontSize: label == 'REC' ? 26 : 44,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNormalStudio() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 650;
        final timelineHeight = compact ? 126.0 : 154.0;
        final transportHeight = compact ? 56.0 : 64.0;
        final instrumentHeight = compact ? 50.0 : 58.0;

        return ColoredBox(
          color: AppColors.backgroundDark,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, compact ? 8 : 12, 12, 10),
            child: Column(
              children: [
                _buildProjectHeader(compact),
                SizedBox(height: compact ? 6 : 10),
                SizedBox(height: timelineHeight, child: _buildTimeline()),
                SizedBox(height: compact ? 6 : 8),
                SizedBox(
                  height: transportHeight,
                  child: _buildTransportControls(compact),
                ),
                SizedBox(height: compact ? 6 : 8),
                SizedBox(
                  height: instrumentHeight,
                  child: _buildInstrumentSelector(compact),
                ),
                SizedBox(height: compact ? 6 : 8),
                Expanded(child: _buildInstrumentPanel(compact)),
                SizedBox(height: compact ? 6 : 8),
                _buildFinalizeButton(compact),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFocusStudio() {
    return ColoredBox(
      color: AppColors.backgroundDark,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final timelineHeight = min(132.0, constraints.maxHeight * 0.3);
            return Column(
              children: [
                SizedBox(
                  height: timelineHeight,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildTimeline()),
                      const SizedBox(width: 6),
                      Semantics(
                        button: true,
                        label: '退出專注模式並回到錄音室',
                        child: IconButton.filledTonal(
                          tooltip: '回到錄音室',
                          onPressed: _isChangingFocusMode
                              ? null
                              : _exitFocusMode,
                          icon: const Icon(Icons.close_fullscreen_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(height: 58, child: _buildTransportControls(true)),
                const SizedBox(height: 6),
                Expanded(child: _buildInstrumentPanel(true, focusMode: true)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildProjectHeader(bool compact) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: compact ? 42 : 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: _panelDecoration(radius: 14),
            child: Row(
              children: [
                const Icon(
                  Icons.album_rounded,
                  color: AppColors.primaryBlue,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    maxLength: 24,
                    decoration: const InputDecoration(
                      counterText: '',
                      border: InputBorder.none,
                      hintText: '唱片名稱',
                      hintStyle: TextStyle(color: Colors.white38),
                    ),
                    style: TextStyle(
                      color: AppColors.titleText,
                      fontSize: compact ? 14 : 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          height: compact ? 42 : 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: _panelDecoration(radius: 14),
          child: const Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                color: AppColors.primaryBlue,
                size: 18,
              ),
              SizedBox(width: 6),
              Text(
                '00:30',
                style: TextStyle(
                  color: AppColors.titleText,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTimeline() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const labelWidth = 116.0;
        final laneWidth = (constraints.maxWidth - labelWidth)
            .clamp(1.0, double.infinity)
            .toDouble();
        final progress = (_positionMs / _maxDurationMs)
            .clamp(0.0, 1.0)
            .toDouble();

        final displayTracks = <StudioTrack>[
          ..._tracks,
          if (_isRecording && _currentTake.isNotEmpty)
            StudioTrack(
              id: 'recording',
              instrumentId: _recordingInstrumentId ?? _activeInstrumentId,
              events: List<StudioNoteEvent>.from(_currentTake),
            ),
        ];

        return Container(
          decoration: _panelDecoration(
            radius: 16,
            borderColor: AppColors.primaryBlue.withOpacity(0.45),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Column(
                children: [
                  SizedBox(
                    height: 26,
                    child: Row(
                      children: [
                        const SizedBox(width: labelWidth),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              Text('0:00', style: _timelineLabelStyle),
                              Text('0:10', style: _timelineLabelStyle),
                              Text('0:20', style: _timelineLabelStyle),
                              Text('0:30', style: _timelineLabelStyle),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                  Expanded(
                    child: displayTracks.isEmpty
                        ? Center(
                            child: Text(
                              '按下錄製，再使用樂器演奏',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 12,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: EdgeInsets.zero,
                            physics: const BouncingScrollPhysics(),
                            itemCount: displayTracks.length,
                            itemBuilder: (context, index) {
                              final track = displayTracks[index];
                              final isRecordingTrack =
                                  track.id == 'recording' && _isRecording;
                              return SizedBox(
                                height: 50,
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: labelWidth,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    isRecordingTrack
                                                        ? 'REC'
                                                        : 'TAKE ${index + 1}',
                                                    style: TextStyle(
                                                      color: isRecordingTrack
                                                          ? Colors.redAccent
                                                          : AppColors
                                                                .primaryBlue,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontFamily: 'monospace',
                                                    ),
                                                  ),
                                                ),
                                                if (!isRecordingTrack) ...[
                                                  _trackToggleButton(
                                                    label: 'S',
                                                    active: _soloTrackIds
                                                        .contains(track.id),
                                                    onTap: () =>
                                                        _toggleTrackSolo(
                                                          track.id,
                                                        ),
                                                  ),
                                                  const SizedBox(width: 3),
                                                  _trackToggleButton(
                                                    label: 'M',
                                                    active: _mutedTrackIds
                                                        .contains(track.id),
                                                    onTap: () =>
                                                        _toggleTrackMute(
                                                          track.id,
                                                        ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            Text(
                                              _instrumentNameZh(
                                                track.instrumentId,
                                              ),
                                              style: const TextStyle(
                                                color: AppColors.bodyText,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Expanded(child: _buildTrackLane(track)),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),

              Positioned(
                top: 0,
                bottom: 0,
                left: labelWidth,
                right: 0,
                child: IgnorePointer(
                  ignoring: _isRecording || _isCountingIn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: (details) {
                      _beginScrub(details.localPosition.dx, laneWidth);
                      unawaited(_endScrub());
                    },
                    onHorizontalDragStart: (details) =>
                        _beginScrub(details.localPosition.dx, laneWidth),
                    onHorizontalDragUpdate: (details) =>
                        _updateScrub(details.localPosition.dx, laneWidth),
                    onHorizontalDragEnd: (_) => unawaited(_endScrub()),
                    onHorizontalDragCancel: () => unawaited(_endScrub()),
                  ),
                ),
              ),

              // 播放頭只覆蓋實際 lane 區域。
              Positioned(
                top: 22,
                bottom: 0,
                left: labelWidth + laneWidth * progress,
                child: IgnorePointer(
                  child: Container(
                    width: 1.5,
                    color: _isRecording
                        ? Colors.redAccent
                        : AppColors.primaryBlue,
                  ),
                ),
              ),
              Positioned(
                top: 17,
                left: (labelWidth + laneWidth * progress - 5)
                    .clamp(labelWidth - 1, constraints.maxWidth - 10)
                    .toDouble(),
                child: IgnorePointer(
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: _isRecording
                          ? Colors.redAccent
                          : AppColors.primaryBlue,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.backgroundDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTrackLane(StudioTrack track) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final laneByEvent = _assignTimelineLanes(track.events);
        final laneHeight = constraints.maxHeight / 3;
        return Container(
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: Colors.white10),
              top: BorderSide(color: Colors.white10),
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final event in track.events)
                Positioned(
                  left: (event.atMs / _maxDurationMs) * constraints.maxWidth,
                  top:
                      laneHeight * (laneByEvent[event] ?? 0) +
                      (laneHeight - 7) / 2,
                  child: Container(
                    width: max(
                      5.0,
                      (event.durationMs / _maxDurationMs) *
                          constraints.maxWidth,
                    ).toDouble(),
                    height: 8,
                    decoration: BoxDecoration(
                      color: <Color>[
                        AppColors.primaryBlue,
                        const Color(0xFF67A7FF),
                        const Color(0xFF8DC1FF),
                      ][laneByEvent[event] ?? 0],
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: const [
                        BoxShadow(color: AppColors.glowShadow, blurRadius: 4),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Map<StudioNoteEvent, int> _assignTimelineLanes(List<StudioNoteEvent> events) {
    final sorted = List<StudioNoteEvent>.from(events)
      ..sort((a, b) {
        final timeOrder = a.atMs.compareTo(b.atMs);
        return timeOrder != 0 ? timeOrder : a.midi.compareTo(b.midi);
      });
    final laneEndMs = <int>[-1, -1, -1];
    final result = <StudioNoteEvent, int>{};

    for (final event in sorted) {
      final visualEndMs = event.atMs + max(event.durationMs, 180).toInt();
      var lane = laneEndMs.indexWhere((endMs) => endMs <= event.atMs);
      if (lane < 0) {
        lane = laneEndMs.indexOf(laneEndMs.reduce(min));
      }
      result[event] = lane;
      laneEndMs[lane] = visualEndMs;
    }
    return result;
  }

  Widget _trackToggleButton({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: active,
      label: label == 'S' ? 'Solo' : 'Mute',
      child: InkWell(
        onTap: _isRecording ? null : onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? AppColors.primaryBlue.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active ? AppColors.primaryBlue : Colors.white12,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? AppColors.primaryBlue : Colors.white38,
              fontSize: 9,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTransportControls(bool compact) {
    final recordEnabled =
        !_inventoryLoading && _activeInstrumentOwned && _miniVinylCount > 0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 6),
      decoration: _panelDecoration(radius: 16),
      child: Row(
        children: [
          IconButton(
            tooltip: '回到開頭',
            onPressed: (_isRecording || _isPlaying || _isCountingIn)
                ? null
                : () => _updateStudioUi(() {
                    _positionMs = 0;
                    _transportOriginMs = 0;
                  }),
            icon: const Icon(Icons.skip_previous_rounded),
            color: AppColors.titleText,
            disabledColor: Colors.white24,
          ),
          const Spacer(),
          _roundTransportButton(
            icon: _isPlaying && !_isRecording
                ? Icons.stop_rounded
                : Icons.play_arrow_rounded,
            color: AppColors.primaryBlue,
            onPressed: _isCountingIn ? null : _togglePlay,
            size: compact ? 42 : 48,
          ),
          SizedBox(width: compact ? 14 : 20),
          _roundTransportButton(
            icon: _isRecording
                ? Icons.stop_rounded
                : _isCountingIn
                ? Icons.close_rounded
                : Icons.fiber_manual_record,
            color: Colors.redAccent,
            onPressed: recordEnabled ? _toggleRecord : null,
            size: compact ? 48 : 54,
            glow: _isRecording,
          ),
          SizedBox(width: compact ? 14 : 20),
          IconButton(
            tooltip: '重新錄製',
            onPressed:
                (!_isRecording &&
                    !_isPlaying &&
                    !_isCountingIn &&
                    _hasComposition)
                ? _confirmReRecord
                : null,
            icon: const Icon(Icons.replay_rounded),
            color: AppColors.titleText,
            disabledColor: Colors.white24,
          ),
          const Spacer(),
          SizedBox(
            width: 52,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _formatTime(_positionMs),
                style: TextStyle(
                  color: _isRecording ? Colors.redAccent : AppColors.bodyText,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundTransportButton({
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
    required double size,
    bool glow = false,
  }) {
    final enabled = onPressed != null;

    return InkResponse(
      onTap: onPressed,
      radius: size / 2 + 6,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled
              ? color.withOpacity(0.16)
              : Colors.white.withOpacity(0.03),
          border: Border.all(
            color: enabled ? color : Colors.white12,
            width: 1.5,
          ),
          boxShadow: glow
              ? [
                  BoxShadow(
                    color: color.withOpacity(0.45),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ]
              : null,
        ),
        child: Icon(
          icon,
          color: enabled ? color : Colors.white24,
          size: size * 0.47,
        ),
      ),
    );
  }

  Widget _buildInstrumentSelector(bool compact) {
    final canEnterFocus =
        !_isChangingFocusMode &&
        !_isCountingIn &&
        _activePianoPresses.isEmpty &&
        _activeXylophonePresses.isEmpty;
    return Row(
      children: [
        Expanded(
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            children: [
              _buildInstrumentTile('xylophone', compact),
              const SizedBox(width: 8),
              _buildInstrumentTile('grand_piano', compact),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: '專注模式',
          child: Container(
            height: double.infinity,
            decoration: _panelDecoration(
              radius: 14,
              borderColor: AppColors.primaryBlue.withValues(alpha: 0.45),
            ),
            child: IconButton(
              tooltip: '專注模式',
              onPressed: canEnterFocus ? _enterFocusMode : null,
              icon: const Icon(Icons.open_in_full_rounded),
              color: AppColors.primaryBlue,
              disabledColor: Colors.white24,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInstrumentTile(String instrumentId, bool compact) {
    final definition = widget.radioService.getStudioInstrument(instrumentId);
    final owned = _instrumentCount(instrumentId) > 0;
    final selected = _activeInstrumentId == instrumentId;
    final ready = widget.radioService.isStudioInstrumentReady(instrumentId);
    final preparing = _preparingInstrumentId == instrumentId;

    return InkWell(
      onTap: owned && !_isRecording && !_isPlaying
          ? () => _selectInstrument(instrumentId)
          : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: compact ? 172 : 190,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: _panelDecoration(
          radius: 14,
          borderColor: selected ? AppColors.primaryBlue : Colors.white12,
        ),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: owned ? 1 : 0.32,
                  child: Image.asset(
                    widget.radioService.getInventoryItemImagePath(
                      definition.inventoryKey,
                    ),
                    width: 28,
                    height: 28,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      instrumentId == 'grand_piano'
                          ? Icons.piano_rounded
                          : Icons.music_note_rounded,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ),
                if (!owned)
                  const Icon(
                    Icons.lock_rounded,
                    size: 15,
                    color: Colors.white70,
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    definition.nameZh,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _instrumentStatusText(instrumentId, owned),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ready ? AppColors.primaryBlue : AppColors.bodyText,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            if (preparing)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: AppColors.primaryBlue,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _instrumentStatusText(String instrumentId, bool owned) {
    if (!owned) return '尚未取得';
    final definition = widget.radioService.getStudioInstrument(instrumentId);
    if (_preparingInstrumentId == instrumentId) {
      final downloaded = _downloadedFilesByInstrument[instrumentId] ?? 0;
      return '正在準備音色 $downloaded/${definition.notes.length}';
    }
    if (widget.radioService.isStudioInstrumentReady(instrumentId)) return '已載入';
    return '點擊載入音色';
  }

  Widget _buildInstrumentPanel(bool compact, {bool focusMode = false}) {
    if (_activeInstrumentId == 'grand_piano') {
      return _buildPianoKeyboard(compact, focusMode: focusMode);
    }
    return _buildXylophonePad(compact);
  }

  List<StudioNoteDefinition> _visiblePianoNotes({required bool focusMode}) {
    final startMidi = _pianoOctave == 0 ? 21 : (_pianoOctave + 1) * 12;
    final endMidi = _pianoOctave == 0 ? 24 : startMidi + 12;
    final allNotes = RadioService.grandPianoInstrument.notes;
    final octaveNotes = allNotes
        .where((note) => note.midi >= startMidi && note.midi <= endMidi)
        .toList(growable: false);
    if (!focusMode || octaveNotes.isEmpty) return octaveNotes;

    final lowerWhiteNotes = allNotes
        .where((note) => note.midi < startMidi && _isWhitePianoKey(note))
        .toList(growable: false);
    final firstMidi = lowerWhiteNotes.isEmpty
        ? octaveNotes.first.midi
        : lowerWhiteNotes[max(0, lowerWhiteNotes.length - 4)].midi;
    return allNotes
        .where((note) => note.midi >= firstMidi && note.midi <= endMidi)
        .toList(growable: false);
  }

  bool _isWhitePianoKey(StudioNoteDefinition note) {
    const whitePitchClasses = <int>{0, 2, 4, 5, 7, 9, 11};
    return whitePitchClasses.contains(note.midi % 12);
  }

  void _changePianoOctave(int delta) {
    _updateStudioUi(() {
      _pianoOctave = (_pianoOctave + delta).clamp(0, 7).toInt();
    });
  }

  Widget _buildPianoKeyboard(bool compact, {required bool focusMode}) {
    final notes = _visiblePianoNotes(focusMode: focusMode);
    final whiteNotes = notes.where(_isWhitePianoKey).toList(growable: false);
    final ready = widget.radioService.isStudioInstrumentReady('grand_piano');
    final enabled =
        _grandPianoCount > 0 &&
        ready &&
        !_isFinalizing &&
        !_isCountingIn &&
        (!_isPlaying || _isRecording);
    final rangeLabel = '${notes.first.note} — ${notes.last.note}';

    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 6 : 8,
        compact ? 5 : 7,
        compact ? 6 : 8,
        6,
      ),
      decoration: _panelDecoration(
        radius: 18,
        borderColor: const Color(0xFF9A815B).withValues(alpha: 0.45),
      ),
      child: Column(
        children: [
          SizedBox(
            height: compact ? 32 : 36,
            child: Row(
              children: [
                IconButton(
                  tooltip: '上一個八度',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  onPressed: _pianoOctave > 0 && _activePianoPresses.isEmpty
                      ? () => _changePianoOctave(-1)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  color: AppColors.titleText,
                  disabledColor: Colors.white24,
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        rangeLabel,
                        style: const TextStyle(
                          color: AppColors.titleText,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                      if (!ready && _grandPianoCount > 0)
                        const Text(
                          '請先點擊上方鋼琴載入音色',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white38, fontSize: 8),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '下一個八度',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  onPressed: _pianoOctave < 7 && _activePianoPresses.isEmpty
                      ? () => _changePianoOctave(1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                  color: AppColors.titleText,
                  disabledColor: Colors.white24,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final whiteWidth = constraints.maxWidth / whiteNotes.length;
                final blackWidth = whiteWidth * 0.62;
                final blackHeight = constraints.maxHeight * 0.66;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: enabled
                        ? (event) => _movePianoPointer(
                            event.pointer,
                            event.localPosition,
                            constraints.biggest,
                            notes,
                            whiteNotes,
                            interpolate: false,
                          )
                        : null,
                    onPointerMove: enabled
                        ? (event) => _movePianoPointer(
                            event.pointer,
                            event.localPosition,
                            constraints.biggest,
                            notes,
                            whiteNotes,
                            interpolate: true,
                          )
                        : null,
                    onPointerUp: (event) => _finishPianoPointer(event.pointer),
                    onPointerCancel: (event) =>
                        _finishPianoPointer(event.pointer),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var index = 0;
                              index < whiteNotes.length;
                              index++
                            )
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: index == whiteNotes.length - 1
                                        ? 0
                                        : 1,
                                  ),
                                  child: _buildPianoKey(
                                    whiteNotes[index],
                                    isBlack: false,
                                    enabled: enabled,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        for (var index = 0; index < notes.length; index++)
                          if (!_isWhitePianoKey(notes[index]))
                            Positioned(
                              left:
                                  notes
                                          .take(index)
                                          .where(_isWhitePianoKey)
                                          .length *
                                      whiteWidth -
                                  blackWidth / 2,
                              top: 0,
                              width: blackWidth,
                              height: blackHeight,
                              child: _buildPianoKey(
                                notes[index],
                                isBlack: true,
                                enabled: enabled,
                              ),
                            ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _movePianoPointer(
    int pointer,
    Offset position,
    Size size,
    List<StudioNoteDefinition> notes,
    List<StudioNoteDefinition> whiteNotes, {
    required bool interpolate,
  }) {
    final previousPosition = _lastPianoPointerPositions[pointer];
    _lastPianoPointerPositions[pointer] = position;
    if (!interpolate || previousPosition == null || whiteNotes.isEmpty) {
      _transitionPianoPointer(
        pointer,
        _pianoNoteAt(position, size, notes, whiteNotes),
      );
      return;
    }

    final whiteWidth = size.width / whiteNotes.length;
    final distance = (position - previousPosition).distance;
    final steps = (distance / max(4.0, whiteWidth * 0.28)).ceil().clamp(1, 32);
    for (var step = 1; step <= steps; step++) {
      final sample = Offset.lerp(previousPosition, position, step / steps)!;
      _transitionPianoPointer(
        pointer,
        _pianoNoteAt(sample, size, notes, whiteNotes),
      );
    }
  }

  void _transitionPianoPointer(int pointer, StudioNoteDefinition? nextNote) {
    final currentNote = _activePianoPresses[pointer]?.note;
    if (currentNote?.note == nextNote?.note) return;
    if (currentNote != null) {
      _schedulePianoRelease(pointer);
    }
    if (nextNote != null) {
      _beginPianoNote(pointer, nextNote);
    }
  }

  void _finishPianoPointer(int pointer) {
    _lastPianoPointerPositions.remove(pointer);
    _schedulePianoRelease(pointer);
  }

  StudioNoteDefinition? _pianoNoteAt(
    Offset position,
    Size size,
    List<StudioNoteDefinition> notes,
    List<StudioNoteDefinition> whiteNotes,
  ) {
    if (position.dx < 0 ||
        position.dy < 0 ||
        position.dx >= size.width ||
        position.dy >= size.height ||
        whiteNotes.isEmpty) {
      return null;
    }

    final whiteWidth = size.width / whiteNotes.length;
    final blackWidth = whiteWidth * 0.62;
    final blackHeight = size.height * 0.66;
    if (position.dy < blackHeight) {
      for (var index = 0; index < notes.length; index++) {
        final note = notes[index];
        if (_isWhitePianoKey(note)) continue;
        final whiteBefore = notes.take(index).where(_isWhitePianoKey).length;
        final left = whiteBefore * whiteWidth - blackWidth / 2;
        if (position.dx >= left && position.dx < left + blackWidth) {
          return note;
        }
      }
    }

    final whiteIndex = (position.dx / whiteWidth).floor();
    if (whiteIndex < 0 || whiteIndex >= whiteNotes.length) return null;
    return whiteNotes[whiteIndex];
  }

  Widget _buildPianoKey(
    StudioNoteDefinition note, {
    required bool isBlack,
    required bool enabled,
  }) {
    final pressed = _pressedPianoNotes.contains(note.note);
    final baseColor = isBlack
        ? const Color(0xFF17191C)
        : const Color(0xFFD8D2C4);
    final pressedColor = isBlack
        ? const Color(0xFF344553)
        : const Color(0xFFADC3CC);

    return Semantics(
      button: true,
      enabled: enabled,
      label: '鋼琴 ${note.note}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 55),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, pressed ? 3 : 0, 0),
        transformAlignment: Alignment.bottomCenter,
        decoration: BoxDecoration(
          color: enabled
              ? (pressed ? pressedColor : baseColor)
              : baseColor.withValues(alpha: 0.28),
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(isBlack ? 6 : 8),
          ),
          border: Border.all(
            color: isBlack ? Colors.black87 : const Color(0xFF8E887B),
            width: isBlack ? 1.2 : 0.8,
          ),
          boxShadow: isBlack
              ? const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.bottomCenter,
        padding: EdgeInsets.only(bottom: isBlack ? 7 : 9),
        child: Text(
          note.note,
          style: TextStyle(
            color: isBlack ? Colors.white70 : const Color(0xFF393732),
            fontSize: isBlack ? 8 : 9,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
          ),
        ),
      ),
    );
  }

  Widget _buildXylophonePad(bool compact) {
    final enabled = _xylophoneCount > 0 && !_isFinalizing && !_isCountingIn;

    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 6 : 8,
        compact ? 8 : 10,
        compact ? 6 : 8,
        6,
      ),
      decoration: _panelDecoration(
        radius: 18,
        borderColor: AppColors.primaryBlue.withOpacity(0.24),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Text(
                '',
                style: TextStyle(
                  color: AppColors.bodyText,
                  fontSize: 10,
                  fontFamily: 'monospace',
                ),
              ),
              const Spacer(),
              if (!_instrumentReady && enabled)
                Text(
                  '第一次敲擊前請先載入$_xylophoneNameZh',
                  style: TextStyle(
                    color: AppColors.bodyText.withOpacity(0.55),
                    fontSize: 9,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: enabled
                      ? (event) => _moveXylophonePointer(
                          event.pointer,
                          event.localPosition,
                          constraints.biggest,
                          interpolate: false,
                        )
                      : null,
                  onPointerMove: enabled
                      ? (event) => _moveXylophonePointer(
                          event.pointer,
                          event.localPosition,
                          constraints.biggest,
                          interpolate: true,
                        )
                      : null,
                  onPointerUp: (event) =>
                      _finishXylophonePointer(event.pointer),
                  onPointerCancel: (event) =>
                      _finishXylophonePointer(event.pointer),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < _noteDefinitions.length; i++) ...[
                        Expanded(
                          child: _buildXylophoneKey(
                            definition: _noteDefinitions[i],
                            index: i,
                            enabled: enabled,
                            maxHeight: constraints.maxHeight,
                          ),
                        ),
                        if (i != _noteDefinitions.length - 1)
                          SizedBox(width: compact ? 2 : 3),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _moveXylophonePointer(
    int pointer,
    Offset position,
    Size size, {
    required bool interpolate,
  }) {
    final previousPosition = _lastXylophonePointerPositions[pointer];
    _lastXylophonePointerPositions[pointer] = position;
    final nextIndex = _xylophoneIndexAt(position, size);
    final previousIndex = previousPosition == null
        ? null
        : _xylophoneIndexAt(previousPosition, size);

    if (!interpolate || previousIndex == null || nextIndex == null) {
      if (nextIndex == null) {
        _endXylophoneNote(pointer);
      } else {
        _transitionXylophonePointer(pointer, nextIndex);
      }
      return;
    }

    if (previousIndex == nextIndex) {
      _transitionXylophonePointer(pointer, nextIndex);
      return;
    }

    final direction = nextIndex >= previousIndex ? 1 : -1;
    for (
      var index = previousIndex + direction;
      direction > 0 ? index <= nextIndex : index >= nextIndex;
      index += direction
    ) {
      _transitionXylophonePointer(pointer, index);
    }
  }

  int? _xylophoneIndexAt(Offset position, Size size) {
    if (position.dx < 0 ||
        position.dy < 0 ||
        position.dx >= size.width ||
        position.dy >= size.height ||
        _noteDefinitions.isEmpty) {
      return null;
    }
    return (position.dx / size.width * _noteDefinitions.length)
        .floor()
        .clamp(0, _noteDefinitions.length - 1)
        .toInt();
  }

  void _transitionXylophonePointer(int pointer, int noteIndex) {
    final nextNote = _noteDefinitions[noteIndex];
    if (_activeXylophonePresses[pointer] == nextNote.note) return;
    _endXylophoneNote(pointer);
    _beginXylophoneNote(pointer, nextNote);
  }

  void _finishXylophonePointer(int pointer) {
    _lastXylophonePointerPositions.remove(pointer);
    if (_activeXylophonePresses.containsKey(pointer)) {
      _endXylophoneNote(pointer);
    }
  }

  Widget _buildXylophoneKey({
    required StudioNoteDefinition definition,
    required int index,
    required bool enabled,
    required double maxHeight,
  }) {
    const tones = <Color>[
      Color(0xFF315B96),
      Color(0xFF396AA4),
      Color(0xFF3C75A8),
      Color(0xFF3A7EA5),
      Color(0xFF3D7C98),
      Color(0xFF47758F),
      Color(0xFF536C84),
      Color(0xFF5B6578),
    ];

    final visualHeightFactor = 1.0 - index * 0.035;
    final pressed = _pressedXylophoneNotes.contains(definition.note);
    final barColor = enabled
        ? (pressed
              ? Color.lerp(tones[index], Colors.white, 0.18)!
              : tones[index])
        : Colors.white12;

    return Semantics(
      button: true,
      label: '${definition.note} ${definition.solfege}',
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          heightFactor: visualHeightFactor.clamp(0.72, 1.0).toDouble(),
          widthFactor: 1.0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            transform: Matrix4.translationValues(0, pressed ? 3 : 0, 0),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: enabled
                    ? Colors.white.withOpacity(0.14)
                    : Colors.white10,
              ),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: barColor.withOpacity(0.16),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      definition.solfege,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      definition.note,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 9,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFinalizeButton(bool compact) {
    final enabled =
        _hasComposition &&
        _miniVinylCount > 0 &&
        !_isFinalizing &&
        !_isCountingIn;

    return SizedBox(
      width: double.infinity,
      height: compact ? 42 : 48,
      child: FilledButton.icon(
        onPressed: enabled ? _finalizeVinyl : null,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primaryBlue,
          foregroundColor: AppColors.backgroundDark,
          disabledBackgroundColor: Colors.white10,
          disabledForegroundColor: Colors.white30,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: _isFinalizing
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.backgroundDark,
                ),
              )
            : const Icon(Icons.album_rounded, size: 20),
        label: Text(
          _isFinalizing
              ? '壓製中...'
              : '壓製$_miniVinylNameZh  ·  剩餘 $_miniVinylCount 張',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  BoxDecoration _panelDecoration({required double radius, Color? borderColor}) {
    return BoxDecoration(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? Colors.white10, width: 1),
    );
  }

  String _formatTime(int milliseconds) {
    final seconds = (milliseconds ~/ 1000).clamp(0, 30);
    final hundredths = ((milliseconds % 1000) ~/ 10).clamp(0, 99);
    return '00:${seconds.toString().padLeft(2, '0')}.${hundredths.toString().padLeft(2, '0')}';
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  static const TextStyle _timelineLabelStyle = TextStyle(
    color: Colors.white38,
    fontSize: 9,
    fontFamily: 'monospace',
  );
}
