// lib/widgets/station/studio_widget.dart

import 'dart:async';

import 'package:flutter/material.dart';

import '../../classes/artifact.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/station/radio_service.dart';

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
  static const String _miniVinylInventoryKey =
      RadioService.miniVinylInventoryKey;

  final TextEditingController _nameController = TextEditingController(
    text: '未命名黑膠',
  );

  final List<StudioTrack> _tracks = <StudioTrack>[];
  final List<StudioNoteEvent> _currentTake = <StudioNoteEvent>[];

  Timer? _uiTimer;
  DateTime? _transportStartAt;

  bool _instrumentPreparing = false;
  bool _isRecording = false;
  bool _isPlaying = false;
  bool _isFinalizing = false;

  int _downloadedFiles = 0;
  int _positionMs = 0;

  String _activeInstrumentId = 'xylophone';
  String? _recordingInstrumentId;

  Map<String, dynamic> get _inventory => widget.inventory;
  bool get _inventoryLoading => widget.inventoryLoading;

  String get _xylophoneNameZh =>
      widget.radioService.getInventoryItemNameZh(_xylophoneInventoryKey);
  String get _miniVinylNameZh =>
      widget.radioService.getInventoryItemNameZh(_miniVinylInventoryKey);

  List<StudioNoteDefinition> get _noteDefinitions =>
      widget.radioService.getStudioInstrument('xylophone').notes;

  int get _xylophoneCount =>
      (_inventory[_xylophoneInventoryKey] as num?)?.toInt() ?? 0;

  int get _miniVinylCount =>
      (_inventory[_miniVinylInventoryKey] as num?)?.toInt() ?? 0;

  bool get _instrumentReady =>
      widget.radioService.isStudioInstrumentReady(_activeInstrumentId);

  bool get _hasComposition =>
      _tracks.any((track) => track.events.isNotEmpty) ||
      _currentTake.isNotEmpty;

  @override
  void dispose() {
    _uiTimer?.cancel();
    _nameController.dispose();
    // RadioService 由外層 RadioWidget 持有；切換 tab 時不 dispose 音源。
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Instrument preparation / playback
  // ---------------------------------------------------------------------------

  Future<void> _prepareXylophone() async {
    _activeInstrumentId = 'xylophone';
    if (_instrumentPreparing || _instrumentReady) return;

    if (_xylophoneCount <= 0) {
      _showMessage('你還沒有$_xylophoneNameZh。');
      return;
    }

    setState(() {
      _instrumentPreparing = true;
      _downloadedFiles = 0;
    });

    try {
      await widget.radioService.prepareStudioInstrument(
        'xylophone',
        onProgress: (completed, total) {
          if (!mounted) return;
          setState(() => _downloadedFiles = completed);
        },
      );

      if (!mounted) return;
      setState(() => _instrumentPreparing = false);
    } catch (e) {
      debugPrint('[StudioWidget] xylophone prepare failed: $e');
      if (!mounted) return;
      setState(() => _instrumentPreparing = false);
      _showMessage('$_xylophoneNameZh音色載入失敗，請確認網路後再試。');
    }
  }

  // ---------------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------------

  Future<void> _hitNote(StudioNoteDefinition note) async {
    if (!_instrumentReady) {
      await _prepareXylophone();
      if (!_instrumentReady) return;
    }

    unawaited(
      widget.radioService.playStudioNote(_activeInstrumentId, note.note),
    );

    if (!_isRecording) return;

    final atMs = _currentTransportMs();
    if (atMs < 0 || atMs >= _maxDurationMs) return;

    setState(() {
      _currentTake.add(
        StudioNoteEvent(
          note: note.note,
          midi: note.midi,
          atMs: atMs,
          velocity: 1.0,
        ),
      );
    });
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      await _finishRecordingTake();
      return;
    }

    if (_inventoryLoading) return;
    if (widget.inventoryError != null) {
      _showMessage(widget.inventoryError!);
      return;
    }
    if (_xylophoneCount <= 0) {
      _showMessage('錄音需要擁有「$_xylophoneNameZh」。');
      return;
    }
    if (_miniVinylCount <= 0) {
      _showMessage('錄音需要至少一張「$_miniVinylNameZh」。');
      return;
    }

    if (!_instrumentReady) {
      await _prepareXylophone();
      if (!_instrumentReady) return;
    }

    await _stopTransport(resetPosition: true);
    _currentTake.clear();
    _recordingInstrumentId = _activeInstrumentId;

    const startDelay = Duration(milliseconds: 70);
    if (_tracks.isNotEmpty) {
      await widget.radioService.playMusicData(
        widget.radioService.buildVinylCraftData(_tracks),
        startDelay: startDelay,
      );
    }
    _transportStartAt = DateTime.now().add(startDelay);

    if (!mounted) return;
    setState(() {
      _positionMs = 0;
      _isRecording = true;
      _isPlaying = true;
    });
    _startUiTimer();
  }

  Future<void> _togglePlay() async {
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
    if (!_instrumentReady) {
      await _prepareXylophone();
      if (!_instrumentReady) return;
    }

    await _stopTransport(resetPosition: true);
    const startDelay = Duration(milliseconds: 70);
    await widget.radioService.playMusicData(
      widget.radioService.buildVinylCraftData(_tracks),
      startDelay: startDelay,
    );
    _transportStartAt = DateTime.now().add(startDelay);

    if (!mounted) return;
    setState(() {
      _positionMs = 0;
      _isPlaying = true;
    });
    _startUiTimer();
  }

  void _startUiTimer() {
    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || (!_isPlaying && !_isRecording)) return;
      final next = _currentTransportMs().clamp(0, _maxDurationMs).toInt();
      if (next >= _maxDurationMs) {
        if (_isRecording) {
          unawaited(_finishRecordingTake());
        } else {
          unawaited(_stopTransport(resetPosition: true));
        }
        return;
      }
      setState(() => _positionMs = next);
    });
  }

  int _currentTransportMs() {
    final start = _transportStartAt;
    if (start == null) return _positionMs;
    return DateTime.now().difference(start).inMilliseconds;
  }

  Future<void> _finishRecordingTake() async {
    if (!_isRecording) return;

    final finalPosition = _currentTransportMs()
        .clamp(0, _maxDurationMs)
        .toInt();
    _uiTimer?.cancel();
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
      _transportStartAt = null;
    });
  }

  Future<void> _stopTransport({required bool resetPosition}) async {
    _uiTimer?.cancel();
    _transportStartAt = null;
    await _stopScheduledHandles();

    if (!mounted) return;
    setState(() {
      _isPlaying = false;
      if (!_isRecording) {
        _positionMs = resetPosition ? 0 : _positionMs;
      }
    });
  }

  Future<void> _stopScheduledHandles() async {
    await widget.radioService.stopMusicPlayback(stopVoices: true);
  }

  Future<void> _confirmReRecord() async {
    if (_isRecording || _isPlaying || !_hasComposition) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: const Icon(
            Icons.replay_rounded,
            color: Colors.redAccent,
            size: 40,
          ),
          title: const Text(
            '是否重新錄製',
            style: TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            '目前已錄製的內容將會全部清除，確定要重新錄製嗎？',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.bodyText, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('重新錄製'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    // 保險：停止所有可能仍在播放的聲音。
    await _stopTransport(resetPosition: true);

    if (!mounted) return;

    setState(() {
      _tracks.clear();
      _currentTake.clear();
      _recordingInstrumentId = null;
      _positionMs = 0;
      _transportStartAt = null;
      _isRecording = false;
      _isPlaying = false;
    });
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

      if (!mounted) return;

      setState(() {
        _tracks.clear();
        _currentTake.clear();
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

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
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
                Expanded(child: _buildXylophonePad(compact)),
                SizedBox(height: compact ? 6 : 8),
                _buildFinalizeButton(compact),
              ],
            ),
          ),
        );
      },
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
        const labelWidth = 66.0;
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
                              return SizedBox(
                                height: 46,
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: labelWidth,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              index ==
                                                          displayTracks.length -
                                                              1 &&
                                                      _isRecording
                                                  ? 'REC'
                                                  : 'TAKE ${index + 1}',
                                              style: TextStyle(
                                                color:
                                                    index ==
                                                            displayTracks
                                                                    .length -
                                                                1 &&
                                                        _isRecording
                                                    ? Colors.redAccent
                                                    : AppColors.primaryBlue,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                fontFamily: 'monospace',
                                              ),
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
            ],
          ),
        );
      },
    );
  }

  Widget _buildTrackLane(StudioTrack track) {
    return LayoutBuilder(
      builder: (context, constraints) {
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
                  top: _noteVerticalPosition(event.midi, constraints.maxHeight),
                  child: Container(
                    width: 5,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue,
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

  double _noteVerticalPosition(int midi, double height) {
    const minMidi = 72;
    const maxMidi = 84;
    final normalized = ((midi - minMidi) / (maxMidi - minMidi))
        .clamp(0.0, 1.0)
        .toDouble();
    return (1.0 - normalized) * (height - 10);
  }

  Widget _buildTransportControls(bool compact) {
    final recordEnabled =
        !_inventoryLoading && _xylophoneCount > 0 && _miniVinylCount > 0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 6),
      decoration: _panelDecoration(radius: 16),
      child: Row(
        children: [
          IconButton(
            tooltip: '回到開頭',
            onPressed: (_isRecording || _isPlaying)
                ? null
                : () => setState(() => _positionMs = 0),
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
            onPressed: _togglePlay,
            size: compact ? 42 : 48,
          ),
          SizedBox(width: compact ? 14 : 20),
          _roundTransportButton(
            icon: _isRecording ? Icons.stop_rounded : Icons.fiber_manual_record,
            color: Colors.redAccent,
            onPressed: recordEnabled ? _toggleRecord : null,
            size: compact ? 48 : 54,
            glow: _isRecording,
          ),
          SizedBox(width: compact ? 14 : 20),
          IconButton(
            tooltip: '重新錄製',
            onPressed: (!_isRecording && !_isPlaying && _hasComposition)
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
    final owned = _xylophoneCount > 0;

    return ListView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      children: [
        InkWell(
          onTap: owned ? _prepareXylophone : null,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: compact ? 172 : 190,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: _panelDecoration(
              radius: 14,
              borderColor: _instrumentReady
                  ? AppColors.primaryBlue
                  : Colors.white12,
            ),
            child: Row(
              children: [
                Icon(
                  owned ? Icons.music_note_rounded : Icons.lock_outline_rounded,
                  color: owned ? AppColors.primaryBlue : Colors.white30,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_xylophoneNameZh',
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
                        _instrumentStatusText(owned),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _instrumentReady
                              ? AppColors.primaryBlue
                              : AppColors.bodyText,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_instrumentPreparing)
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
        ),
        const SizedBox(width: 8),
        Container(
          width: 108,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.cardBackground.withOpacity(0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12, style: BorderStyle.solid),
          ),
          child: const Text(
            '更多樂器\nCOMING SOON',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white24,
              fontSize: 9,
              height: 1.3,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ],
    );
  }

  String _instrumentStatusText(bool owned) {
    if (!owned) return '尚未取得';
    if (_instrumentPreparing) {
      return '正在準備音色 $_downloadedFiles/${_noteDefinitions.length}';
    }
    if (_instrumentReady) return '已載入';
    return '點擊載入音色';
  }

  Widget _buildXylophonePad(bool compact) {
    final enabled = _xylophoneCount > 0 && !_isFinalizing;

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
                return Row(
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
                );
              },
            ),
          ),
        ],
      ),
    );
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
    final barColor = enabled ? tones[index] : Colors.white12;

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: enabled
          ? (_) {
              unawaited(_hitNote(definition));
            }
          : null,
      child: Semantics(
        button: true,
        label: '${definition.note} ${definition.solfege}',
        child: Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: visualHeightFactor.clamp(0.72, 1.0).toDouble(),
            widthFactor: 1.0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 6,
                  ),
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
      ),
    );
  }

  Widget _buildFinalizeButton(bool compact) {
    final enabled = _hasComposition && _miniVinylCount > 0 && !_isFinalizing;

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
