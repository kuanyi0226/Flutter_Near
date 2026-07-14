// lib/widgets/pixel_canvas_widget.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:near/services/achievement_service.dart';
import '../../services/station/canvas_service.dart';
import '../../services/auth_service.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';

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
  StreamSubscription<DocumentSnapshot>? _userSub;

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

  int _currentPaintDrops = 0;
  bool _isBuying = false;

  int get _activeCooldown => widget.hasMascotBuff ? 90 : 180;

  @override
  void initState() {
    super.initState();
    _canvasService = CanvasService(stationId: widget.stationId);
    _resumeCooldown();
    _listenToUserDrops();
  }

  void _listenToUserDrops() {
    final user = AppData.stationUser;
    if (user != null) {
      _userSub = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen((snapshot) {
            if (snapshot.exists && mounted) {
              setState(() {
                _currentPaintDrops = snapshot.data()?['paintDrops'] ?? 0;
              });
            }
          });
    }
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

  /// Show history playback dialog
  void _showHistoryDialog() {
    showDialog(
      context: context,
      builder: (context) => _HistoryPlaybackDialog(
        stationId: widget.stationId,
        gridSize: widget.gridSize,
      ),
    );
  }

  void _onCanvasTap(TapUpDetails details, BoxConstraints constraints) {
    final double cellSize = constraints.maxWidth / widget.gridSize;
    final int x = (details.localPosition.dx / cellSize).floor();
    final int y = (details.localPosition.dy / cellSize).floor();

    if (x >= 0 && x < widget.gridSize && y >= 0 && y < widget.gridSize) {
      if (_currentPaintDrops > 0) {
        setState(() => _currentPaintDrops--);
        _canvasService.setPixel(
          x: x,
          y: y,
          color: _selectedColor,
          userId: AppData.stationUser?.uid ?? 'unknown',
        );
        AuthService.consumePaintDrop();
        AchievementService.trackProgress(
          achievementId: 'pixel_count',
          count: 1,
        );
      } else {
        if (_isCooldown) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '顏料充能中... 剩餘 $_cooldownSeconds 秒',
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
        _canvasService.setPixel(
          x: x,
          y: y,
          color: _selectedColor,
          userId: AppData.stationUser?.uid ?? 'unknown',
        );
        AchievementService.trackProgress(
          achievementId: 'pixel_count',
          count: 1,
        );
      }
    }
  }

  Future<void> _showPurchaseDialog() async {
    final currentCoins = AppData.stationUser?.coin ?? 0;
    if (currentCoins < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            '站緣幣不足，無法進行充能！',
            style: TextStyle(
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

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.0),
        ),
        title: const Text(
          '顏料充能',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.titleText,
          ),
        ),
        content: const Text(
          '花費 1 枚站緣幣購買 10 滴無冷卻顏料？',
          style: TextStyle(color: AppColors.bodyText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              '取消',
              style: TextStyle(
                color: AppColors.bodyText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: AppColors.backgroundDark,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.0),
              ),
            ),
            child: const Text(
              '確認',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) _handleBuyDrops();
  }

  Future<void> _handleBuyDrops() async {
    setState(() => _isBuying = true);
    try {
      // Catch the remaining coins returned by AuthService
      final remainingCoins = await AuthService.buyPaintDrops();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '充能成功！獲得 10 滴無冷卻顏料 (剩餘站緣幣: $remainingCoins)',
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
    _userSub?.cancel();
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
                          : AppColors.primaryBlue.withOpacity(0.12),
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
                      disabledBackgroundColor: AppColors.primaryBlue
                          .withOpacity(0.3),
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
                        : const Text('🪙', style: TextStyle(fontSize: 12)),
                    label: const Text(
                      '買 10 滴',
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
          child: StreamBuilder<Map<String, Color>>(
            stream: _canvasService.streamCanvas(),
            builder: (context, snapshot) {
              final pixelMap = snapshot.data ?? {};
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
                                color: AppColors.primaryBlue.withOpacity(0.4),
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
      ],
    );
  }
}

// ============================================================================
// 🕒 History Playback Dialog Widget
// ============================================================================
class _HistoryPlaybackDialog extends StatefulWidget {
  final String stationId;
  final int gridSize;

  const _HistoryPlaybackDialog({
    required this.stationId,
    required this.gridSize,
  });

  @override
  State<_HistoryPlaybackDialog> createState() => _HistoryPlaybackDialogState();
}

class _HistoryPlaybackDialogState extends State<_HistoryPlaybackDialog> {
  List<Map<String, Color>> _frames = [];
  int _currentFrameIndex = 0;
  bool _isLoading = true;
  bool _isPlaying = false;
  Timer? _playbackTimer;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  /// Fetch compressed data from Firestore and restore to pixel frames
  Future<void> _fetchHistory() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('stations')
          .doc(widget.stationId)
          .collection('canvas_history')
          .orderBy('snapshotIndex', descending: false)
          .get();

      List<Map<String, Color>> decodedFrames = [];

      for (var doc in snapshot.docs) {
        String compressed = doc.data()['compressedData'] ?? "";
        decodedFrames.add(_decompressRLE(compressed));
      }

      if (mounted) {
        setState(() {
          _frames = decodedFrames;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Restore history failed: $e");
    }
  }

  /// RLE Decompression algorithm: Restore "Hex:Length" string to drawing Map
  Map<String, Color> _decompressRLE(String rleData) {
    Map<String, Color> pixelMap = {};
    if (rleData.isEmpty) return pixelMap;

    List<String> runs = rleData.split(',');
    int totalIndex = 0;

    for (var run in runs) {
      List<String> parts = run.split(':');
      if (parts.length != 2) continue;

      String hexColor = parts[0];
      int length = int.tryParse(parts[1]) ?? 0;

      // 00000000 represents transparent, no need to store in Map
      if (hexColor != "00000000") {
        Color color = Color(int.parse(hexColor, radix: 16));
        for (int i = 0; i < length; i++) {
          int x = (totalIndex + i) % widget.gridSize;
          int y = (totalIndex + i) ~/ widget.gridSize;
          pixelMap['${x}_$y'] = color;
        }
      }
      totalIndex += length;
    }
    return pixelMap;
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
                            color: AppColors.primaryBlue.withOpacity(0.4),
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
      ..color = AppColors.primaryBlue.withOpacity(0.15)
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
