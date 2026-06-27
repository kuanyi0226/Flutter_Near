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

  /// 彈出歷史回溯播放視窗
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
            SnackBar(content: Text('免費顏料準備中...剩餘 $_cooldownSeconds 秒')),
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
          content: const Text('站緣幣不足！'),
          backgroundColor: AppColors.accentPink,
        ),
      );
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '購買顏料',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text('花費 1 枚站緣幣購買 10 滴無冷卻顏料？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('確認'),
          ),
        ],
      ),
    );

    if (confirm == true) _handleBuyDrops();
  }

  Future<void> _handleBuyDrops() async {
    setState(() => _isBuying = true);
    try {
      // 這裡要接住 AuthService 回傳的剩餘站緣幣數量
      final remainingCoins = await AuthService.buyPaintDrops();

      if (mounted) {
        // 補回購買成功的底部 Banner
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('購買成功！獲得 10 滴無冷卻顏料 (剩餘站緣幣: $remainingCoins)'),
            backgroundColor: Colors.green, // 成功時顯示綠色
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.accentPink, // 失敗時顯示紅色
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
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 歷史回溯按鈕
              TextButton.icon(
                onPressed: _showHistoryDialog,
                icon: const Icon(
                  Icons.history_toggle_off_rounded,
                  color: Colors.orangeAccent,
                ),
                label: const Text(
                  '時光縮時',
                  style: TextStyle(
                    color: Colors.orangeAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _isCooldown
                          ? Colors.grey.shade200
                          : AppColors.primaryBlue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _isCooldown ? '⏳ $_cooldownSeconds s' : '免費顏料就緒',
                      style: TextStyle(
                        color: _isCooldown
                            ? Colors.grey
                            : AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '💧 x $_currentPaintDrops',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.blueAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _isBuying ? null : _showPurchaseDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: _isBuying
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              color: Colors.white,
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
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _palette
                  .map(
                    (color) => GestureDetector(
                      onTap: () => setState(() => _selectedColor = color),
                      child: Container(
                        margin: const EdgeInsets.only(right: 12),
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedColor == color
                                ? Colors.black
                                : Colors.transparent,
                            width: 3,
                          ),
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
              return Center(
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
                            color: Colors.grey.shade200,
                            border: Border.all(color: Colors.grey.shade400),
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
              );
            },
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 🕒 歷史回溯播放視窗部件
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

  /// 從 Firestore 抓取壓縮資料並還原為像素幀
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
      debugPrint("還原時光失敗: $e");
    }
  }

  /// RLE 解壓縮演算法：還原 "Hex:Length" 字串為繪圖 Map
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

      // 00000000 代表透明，不需存入 Map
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
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.history_rounded, color: Colors.orangeAccent),
          SizedBox(width: 8),
          Text(
            '圖騰時光縮時',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: SizedBox(
        width: 300,
        // 🛡️ 移除原本的 height: 400，讓元件根據內容動態計算高度
        child: _isLoading
            ? const SizedBox(
                height: 300, // 讀取時給一個預設高度比較好看
                child: Center(
                  child: CircularProgressIndicator(color: Colors.orangeAccent),
                ),
              )
            : _frames.isEmpty
            ? const SizedBox(
                height: 300,
                child: Center(
                  child: Text(
                    '此圖騰尚無時光快照',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            : SingleChildScrollView(
                // 🛡️ 加入滾動視圖，確保在任何小螢幕手機都不會 Overflow
                child: Column(
                  mainAxisSize: MainAxisSize.min, // 🛡️ 讓 Column 只佔據需要的最小高度
                  children: [
                    // 歷史畫布展示區
                    AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          border: Border.all(color: Colors.black12),
                        ),
                        child: CustomPaint(
                          painter: CanvasPainter(
                            gridSize: widget.gridSize,
                            pixelMap: _frames[_currentFrameIndex],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '快照進度: ${_currentFrameIndex + 1} / ${_frames.length}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    Slider(
                      value: _currentFrameIndex.toDouble(),
                      min: 0,
                      max: (_frames.length - 1).toDouble(),
                      onChanged: (val) =>
                          setState(() => _currentFrameIndex = val.toInt()),
                      activeColor: Colors.orangeAccent,
                    ),
                    IconButton(
                      onPressed: _togglePlayback,
                      icon: Icon(
                        _isPlaying
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                        size: 48,
                        color: Colors.orangeAccent,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// 繪圖引擎 (與主 Widget 共用)
class CanvasPainter extends CustomPainter {
  final int gridSize;
  final Map<String, Color> pixelMap;

  CanvasPainter({required this.gridSize, required this.pixelMap});

  @override
  void paint(Canvas canvas, Size size) {
    final double cellSize = size.width / gridSize;

    final Paint gridPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    for (int i = 0; i <= gridSize; i++) {
      double pos = i * cellSize;
      // 畫垂直線
      canvas.drawLine(Offset(pos, 0), Offset(pos, size.height), gridPaint);
      // 畫水平線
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
