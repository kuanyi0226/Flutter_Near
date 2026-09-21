// lib/widgets/pixel_canvas_widget.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:near/services/achievement_service.dart';
import '../../services/station/canvas_service.dart';
import '../../services/auth_service.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';

class PixelCanvasWidget extends StatefulWidget {
  final String stationId;
  final int gridSize;
  final bool hasMascotBuff;

  const PixelCanvasWidget({
    super.key,
    required this.stationId,
    this.gridSize = 100,
    this.hasMascotBuff = false,
  });

  @override
  State<PixelCanvasWidget> createState() => _PixelCanvasWidgetState();
}

class _PixelCanvasWidgetState extends State<PixelCanvasWidget> {
  late CanvasService _canvasService;
  late Stream<Map<String, Color>> _canvasStream;

  final List<Color> _palette = [
    Colors.black,
    Colors.white,
    Colors.red,
    Colors.blue,
    Colors.green,
    Colors.yellow,
    Colors.orange,
    Colors.purple,
  ];
  Color _selectedColor = Colors.black;

  bool _isCooldown = false;
  int _cooldownSeconds = 0;
  Timer? _timer;
  Timer? _canvasFlushTimer;
  bool _isFlushingCanvas = false;
  int _pendingPixelAchievementCount = 0;
  final Map<String, Color> _optimisticPixels = <String, Color>{};

  List<Map<String, Color>>? _historyFrames;
  bool _isLoadingHistory = false;

  int _currentPaintDrops = 0;
  bool _isBuying = false;

  int get _activeCooldown => widget.hasMascotBuff ? 90 : 180;

  @override
  void initState() {
    super.initState();
    _canvasService = CanvasService(stationId: widget.stationId);
    _canvasStream = _canvasService.streamCanvas();
    _canvasFlushTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => unawaited(_flushCanvasAndAchievements()),
    );
    _resumeCooldown();
    unawaited(_loadPaintDrops());
  }

  Future<void> _loadPaintDrops() async {
    final paintDrops = await AuthService.loadPaintDrops();
    if (!mounted) return;
    setState(() => _currentPaintDrops = paintDrops);
  }

  void _resumeCooldown() {
    final remaining = CanvasService.getRemainingCooldown(
      widget.stationId,
      _activeCooldown,
    );
    if (remaining > 0) _startTimer(remaining);
  }

  void _startTimer(int seconds) {
    setState(() {
      _isCooldown = true;
      _cooldownSeconds = seconds;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldownSeconds--;
        if (_cooldownSeconds <= 0) {
          _isCooldown = false;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _showHistoryDialog() async {
    if (_historyFrames == null && !_isLoadingHistory) {
      setState(() => _isLoadingHistory = true);
      try {
        final frames = await _fetchHistory();
        if (!mounted) return;
        setState(() {
          _historyFrames = frames;
          _isLoadingHistory = false;
        });
      } catch (e) {
        debugPrint('Restore history failed: $e');
        if (!mounted) return;
        setState(() => _isLoadingHistory = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('讀取圖騰時光縮時失敗')));
        return;
      }
    }

    if (!mounted || _historyFrames == null) return;
    showDialog(
      context: context,
      builder: (context) => _HistoryPlaybackDialog(
        gridSize: widget.gridSize,
        frames: _historyFrames!,
      ),
    );
  }

  Future<List<Map<String, Color>>> _fetchHistory() async {
    final snapshot = await _canvasService.fetchHistory();
    final entries = <Map<String, dynamic>>[];

    for (final doc in snapshot) {
      final data = doc;
      final legacyCompressed = data['compressedData'];
      if (legacyCompressed is String) {
        entries.add({
          'snapshotIndex': (data['snapshotIndex'] as num?)?.toInt() ?? 0,
          'compressedData': legacyCompressed,
        });
      }

      final rawSnapshots = data['snapshots'];
      if (rawSnapshots is List) {
        for (final rawSnapshot in rawSnapshots) {
          if (rawSnapshot is! Map) continue;
          final compressed = rawSnapshot['compressedData'];
          if (compressed is! String) continue;
          entries.add({
            'snapshotIndex':
                (rawSnapshot['snapshotIndex'] as num?)?.toInt() ?? 0,
            'compressedData': compressed,
          });
        }
      }
    }

    entries.sort(
      (a, b) =>
          (a['snapshotIndex'] as int).compareTo(b['snapshotIndex'] as int),
    );
    return entries
        .map(
          (entry) => _decompressRLE(
            entry['compressedData'] as String,
            widget.gridSize,
          ),
        )
        .toList();
  }

  Future<void> _flushCanvasAndAchievements() async {
    if (_isFlushingCanvas) return;
    _isFlushingCanvas = true;
    final achievementCount = _pendingPixelAchievementCount;
    if (achievementCount > 0) {
      _pendingPixelAchievementCount -= achievementCount;
    }

    try {
      final canvasResult = await _canvasService.flush();
      if (canvasResult == null) {
        _pendingPixelAchievementCount += achievementCount;
        return;
      }
      if (achievementCount > 0) {
        await AchievementService.trackProgress(
          achievementId: 'pixel_count',
          count: achievementCount,
        );
      }

      if (!mounted || canvasResult.isEmpty) return;
      setState(() {
        canvasResult.forEach((key, hex) {
          final color = Color(int.parse(hex, radix: 16));
          if (_optimisticPixels[key] == color) {
            _optimisticPixels.remove(key);
          }
        });
      });
    } finally {
      _isFlushingCanvas = false;
    }
  }

  void _queuePixel({
    required int x,
    required int y,
    bool consumePaintDrop = false,
  }) {
    final key = '${x}_$y';
    _canvasService.setPixel(
      x: x,
      y: y,
      color: _selectedColor,
      userId: AppData.stationUser?.uid ?? 'unknown',
      consumePaintDrop: consumePaintDrop,
    );
    setState(() {
      _optimisticPixels[key] = _selectedColor;
      _pendingPixelAchievementCount++;
    });
  }

  void _onCanvasTap(TapUpDetails details, BoxConstraints constraints) {
    final double cellSize = constraints.maxWidth / widget.gridSize;
    final int x = (details.localPosition.dx / cellSize).floor();
    final int y = (details.localPosition.dy / cellSize).floor();

    if (x >= 0 && x < widget.gridSize && y >= 0 && y < widget.gridSize) {
      if (_currentPaintDrops > 0) {
        setState(() => _currentPaintDrops--);
        _queuePixel(x: x, y: y, consumePaintDrop: true);
      } else {
        if (_isCooldown) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '顏料準備中... 剩餘 $_cooldownSeconds 秒',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.titleText,
                ),
              ),
              backgroundColor: AppColors.accentPink,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.0),
              ),
            ),
          );
          return;
        }
        CanvasService.recordPlacement(widget.stationId);
        _startTimer(_activeCooldown);
        _queuePixel(x: x, y: y);
      }
    }
  }

  Future<void> _showPurchaseDialog() async {
    final paintBottle = InventoryDictionary.get('[item]paint_bottle');
    final bottleCount = await AuthService.loadPaintBottleCount();
    if (!mounted) return;
    if (bottleCount <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${paintBottle.nameZh}不足')));
      return;
    }

    final quantity = await showDialog<int>(
      context: context,
      builder: (context) => _PaintBottleExchangeDialog(
        bottleName: paintBottle.nameZh,
        maxQuantity: bottleCount,
      ),
    );

    if (quantity != null) await _handleBuyDrops(quantity);
  }

  Future<void> _handleBuyDrops(int quantity) async {
    setState(() => _isBuying = true);
    try {
      final paintBottle = InventoryDictionary.get('[item]paint_bottle');
      final result = await AuthService.exchangePaintBottleForDrops(
        quantity: quantity,
      );

      if (mounted) {
        setState(() => _currentPaintDrops = result.paintDrops);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '充能成功，消耗 $quantity 個${paintBottle.nameZh}，獲得 ${quantity * 10} 滴顏料（剩餘：${result.remainingBottles}）',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.titleText,
              ),
            ),
            backgroundColor: AppColors.primaryBlue,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString().replaceAll('Exception: ', ''),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.titleText,
              ),
            ),
            backgroundColor: AppColors.accentPink,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBuying = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _canvasFlushTimer?.cancel();
    unawaited(_flushCanvasAndAchievements());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppColors.cardBackground,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: _showHistoryDialog,
                icon: const Icon(
                  Icons.history_toggle_off_rounded,
                  color: AppColors.accentPink,
                ),
                label: const Text(
                  '時光縮時',
                  style: TextStyle(
                    color: AppColors.accentPink,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _isCooldown
                          ? Colors.white10
                          : AppColors.primaryBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16.0),
                    ),
                    child: Text(
                      _isCooldown ? '⏳ $_cooldownSeconds s' : '免費顏料就緒',
                      style: TextStyle(
                        color: _isCooldown
                            ? AppColors.bodyText
                            : AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    '💧 x ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppColors.bodyText,
                    ),
                  ),
                  Text(
                    '$_currentPaintDrops',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 14),
                  ElevatedButton.icon(
                    onPressed: _isBuying ? null : _showPurchaseDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: AppColors.backgroundDark,
                      disabledBackgroundColor: AppColors.primaryBlue.withValues(
                        alpha: 0.3,
                      ),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16.0),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: _isBuying
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              color: AppColors.backgroundDark,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.inventory_2_outlined, size: 14),
                    label: const Text(
                      '兌換墨水',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        // Palette
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: AppColors.cardBackground, // Apply color inside BoxDecoration
            border: Border(
              bottom: BorderSide(color: Colors.white10, width: 0.5),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _palette
                  .map(
                    (color) => GestureDetector(
                      onTap: () => setState(() => _selectedColor = color),
                      child: Container(
                        margin: const EdgeInsets.only(right: 14),
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedColor == color
                                ? AppColors.primaryBlue
                                : Colors.transparent,
                            width: 2.0,
                          ),
                          boxShadow: _selectedColor == color
                              ? const [
                                  BoxShadow(
                                    color: AppColors.glowShadow,
                                    blurRadius: 8,
                                    spreadRadius: 2,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        // Canvas
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: StreamBuilder<Map<String, Color>>(
                  stream: _canvasStream,
                  builder: (context, snapshot) {
                    final pixelMap = <String, Color>{
                      ...(snapshot.data ?? const <String, Color>{}),
                      ..._optimisticPixels,
                    };
                    return Container(
                      color: AppColors.backgroundDark,
                      child: Center(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final canvasSize =
                                constraints.maxWidth < constraints.maxHeight
                                ? constraints.maxWidth
                                : constraints.maxHeight;
                            return InteractiveViewer(
                              minScale: 0.1,
                              maxScale: 50,
                              child: GestureDetector(
                                onTapUp: (details) => _onCanvasTap(
                                  details,
                                  BoxConstraints.tightFor(
                                    width: canvasSize,
                                    height: canvasSize,
                                  ),
                                ),
                                child: Container(
                                  width: canvasSize,
                                  height: canvasSize,
                                  decoration: BoxDecoration(
                                    color: AppColors.backgroundDark,
                                    border: Border.all(
                                      color: AppColors.primaryBlue.withValues(
                                        alpha: 0.4,
                                      ),
                                      width: 1.5,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: AppColors.glowShadow,
                                        blurRadius: 20,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: CustomPaint(
                                    painter: CanvasPainter(
                                      gridSize: widget.gridSize,
                                      pixelMap: pixelMap,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  '可用兩指縮放畫布',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PaintBottleExchangeDialog extends StatefulWidget {
  final String bottleName;
  final int maxQuantity;

  const _PaintBottleExchangeDialog({
    required this.bottleName,
    required this.maxQuantity,
  });

  @override
  State<_PaintBottleExchangeDialog> createState() =>
      _PaintBottleExchangeDialogState();
}

class _PaintBottleExchangeDialogState
    extends State<_PaintBottleExchangeDialog> {
  late int _quantity = 1;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.0)),
      title: const Text(
        '批量兌換顏料',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: AppColors.titleText,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '每個${widget.bottleName}可兌換 10 滴顏料',
            style: const TextStyle(color: AppColors.bodyText),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: _quantity > 1
                    ? () => setState(() => _quantity--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
                color: AppColors.primaryBlue,
              ),
              SizedBox(
                width: 64,
                child: Text(
                  '$_quantity',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.titleText,
                  ),
                ),
              ),
              IconButton(
                onPressed: _quantity < widget.maxQuantity
                    ? () => setState(() => _quantity++)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
                color: AppColors.primaryBlue,
              ),
            ],
          ),
          Text(
            '最多可兌換 ${widget.maxQuantity} 個',
            style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            '取消',
            style: TextStyle(
              color: AppColors.bodyText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _quantity),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: AppColors.backgroundDark,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.0),
            ),
          ),
          child: const Text('確認'),
        ),
      ],
    );
  }
}

Map<String, Color> _decompressRLE(String rleData, int gridSize) {
  final pixelMap = <String, Color>{};
  if (rleData.isEmpty) return pixelMap;

  var totalIndex = 0;
  for (final run in rleData.split(',')) {
    final parts = run.split(':');
    if (parts.length != 2) continue;

    final hexColor = parts[0];
    final length = int.tryParse(parts[1]) ?? 0;
    if (length <= 0) continue;

    if (hexColor != '00000000') {
      final colorValue = int.tryParse(hexColor, radix: 16);
      if (colorValue == null) {
        totalIndex += length;
        continue;
      }
      final color = Color(colorValue);
      for (var i = 0; i < length; i++) {
        final index = totalIndex + i;
        final x = index % gridSize;
        final y = index ~/ gridSize;
        if (x >= 0 && x < gridSize && y >= 0 && y < gridSize) {
          pixelMap['${x}_$y'] = color;
        }
      }
    }
    totalIndex += length;
  }
  return pixelMap;
}

// ============================================================================
// 🕒 History Playback Dialog Widget
// ============================================================================
class _HistoryPlaybackDialog extends StatefulWidget {
  final int gridSize;
  final List<Map<String, Color>> frames;

  const _HistoryPlaybackDialog({required this.gridSize, required this.frames});

  @override
  State<_HistoryPlaybackDialog> createState() => _HistoryPlaybackDialogState();
}

class _HistoryPlaybackDialogState extends State<_HistoryPlaybackDialog> {
  late final List<Map<String, Color>> _frames = widget.frames;
  int _currentFrameIndex = 0;
  bool _isLoading = true;
  bool _isPlaying = false;
  Timer? _playbackTimer;

  @override
  void initState() {
    super.initState();
    _isLoading = false;
  }

  void _togglePlayback() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _currentFrameIndex = 0;
        _playbackTimer = Timer.periodic(const Duration(milliseconds: 300), (
          timer,
        ) {
          setState(() {
            if (_currentFrameIndex < _frames.length - 1) {
              _currentFrameIndex++;
            } else {
              _isPlaying = false;
              timer.cancel();
            }
          });
        });
      } else {
        _playbackTimer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _playbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.0)),
      title: const Row(
        children: [
          Icon(Icons.history_rounded, color: AppColors.accentPink),
          SizedBox(width: 10),
          Text(
            '圖騰時光縮時',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.titleText,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 300,
        child: _isLoading
            ? const SizedBox(
                height: 300,
                child: Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppColors.primaryBlue,
                    ),
                  ),
                ),
              )
            : _frames.isEmpty
            ? const SizedBox(
                height: 300,
                child: Center(
                  child: Text(
                    '此圖騰尚無時光快照',
                    style: TextStyle(color: AppColors.bodyText),
                  ),
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.backgroundDark,
                          border: Border.all(
                            color: AppColors.primaryBlue.withValues(alpha: 0.4),
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.glowShadow,
                              blurRadius: 15,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: CustomPaint(
                          painter: CanvasPainter(
                            gridSize: widget.gridSize,
                            pixelMap: _frames[_currentFrameIndex],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      '快照進度: ${_currentFrameIndex + 1} / ${_frames.length}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.bodyText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Slider(
                      value: _currentFrameIndex.toDouble(),
                      min: 0,
                      max: (_frames.length - 1).toDouble(),
                      onChanged: (val) =>
                          setState(() => _currentFrameIndex = val.toInt()),
                      activeColor: AppColors.primaryBlue,
                      inactiveColor: Colors.white10,
                    ),
                    IconButton(
                      onPressed: _togglePlayback,
                      icon: Icon(
                        _isPlaying
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                        size: 56,
                        color: AppColors.accentPink,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// Drawing engine (shared with main Widget)
class CanvasPainter extends CustomPainter {
  final int gridSize;
  final Map<String, Color> pixelMap;

  CanvasPainter({required this.gridSize, required this.pixelMap});

  @override
  void paint(Canvas canvas, Size size) {
    final double cellSize = size.width / gridSize;

    // Enhance canvas tech feel: change grid lines to translucent tech blue beams
    final Paint gridPaint = Paint()
      ..color = AppColors.primaryBlue.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    for (int i = 0; i <= gridSize; i++) {
      double pos = i * cellSize;
      canvas.drawLine(Offset(pos, 0), Offset(pos, size.height), gridPaint);
      canvas.drawLine(Offset(0, pos), Offset(size.width, pos), gridPaint);
    }

    final Paint paint = Paint()..style = PaintingStyle.fill;

    pixelMap.forEach((key, color) {
      final parts = key.split('_');
      if (parts.length == 2) {
        final int x = int.parse(parts[0]);
        final int y = int.parse(parts[1]);
        paint.color = color;
        canvas.drawRect(
          Rect.fromLTWH(x * cellSize, y * cellSize, cellSize, cellSize),
          paint,
        );
      }
    });
  }

  @override
  bool shouldRepaint(covariant CanvasPainter oldDelegate) =>
      oldDelegate.pixelMap != pixelMap;
}
