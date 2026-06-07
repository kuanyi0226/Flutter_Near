// lib/widgets/pixel_canvas_widget.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // Added for snapshot listener
import 'package:near/services/achievement_service.dart';
import '../services/canvas_service.dart';
import '../services/auth_service.dart'; // Added to call buy & consume methods
import '../materials/app_colors.dart';
import '../materials/app_data.dart';

class PixelCanvasWidget extends StatefulWidget {
  final String stationId;
  final int gridSize;
  final bool hasMascotBuff; // Flag to determine if the station buff is active

  const PixelCanvasWidget({
    super.key,
    required this.stationId,
    this.gridSize = 100,
    this.hasMascotBuff = false, // Default to false
  });

  @override
  State<PixelCanvasWidget> createState() => _PixelCanvasWidgetState();
}

class _PixelCanvasWidgetState extends State<PixelCanvasWidget> {
  late CanvasService _canvasService;
  StreamSubscription<DocumentSnapshot>? _userSub; // Listener for user drops

  // Palette colors for the canvas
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

  // Cooldown state variables
  bool _isCooldown = false;
  int _cooldownSeconds = 0;
  Timer? _timer;

  // Inventory & UI states
  int _currentPaintDrops = 0;
  bool _isBuying = false; // Prevents spam clicking the buy button

  // Dynamic cooldown property
  int get _activeCooldown {
    return widget.hasMascotBuff ? 90 : 180;
  }

  @override
  void initState() {
    super.initState();
    _canvasService = CanvasService(stationId: widget.stationId);
    _resumeCooldown(); // Check for existing cooldown when widget initializes

    // Listen to user's paint drops in real-time
    _listenToUserDrops();
  }

  /// Establish a real-time connection to the user's document for accurate drops tracking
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

  /// Checks if there is an active cooldown remaining from a previous visit
  void _resumeCooldown() {
    final remaining = CanvasService.getRemainingCooldown(
      widget.stationId,
      _activeCooldown,
    );
    if (remaining > 0) {
      _startTimer(remaining);
    }
  }

  /// Starts the free paint cooldown timer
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

  /// Handles tap events on the canvas to place a pixel
  void _onCanvasTap(TapUpDetails details, BoxConstraints constraints) {
    // Calculate grid coordinates based on tap location
    final double cellSize = constraints.maxWidth / widget.gridSize;
    final int x = (details.localPosition.dx / cellSize).floor();
    final int y = (details.localPosition.dy / cellSize).floor();

    // Ensure the tap is within the valid grid boundaries
    if (x >= 0 && x < widget.gridSize && y >= 0 && y < widget.gridSize) {
      // 1. Check if user has PREMIUM (purchased) paint drops
      if (_currentPaintDrops > 0) {
        // Optimistic UI update for immediate response
        setState(() {
          _currentPaintDrops--;
        });

        _canvasService.setPixel(
          x: x,
          y: y,
          color: _selectedColor,
          userId: AppData.stationUser?.uid ?? 'unknown',
        );

        // Deduct drop from Firestore in background (No cooldown triggered!)
        AuthService.consumePaintDrop();
        AchievementService.trackProgress(
          achievementId: 'pixel_count',
          count: 1,
        );
      }
      // 2. If no premium drops, use the FREE (cooldown) paint drop
      else {
        if (_isCooldown) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('免費顏料準備中，請再等 $_cooldownSeconds 秒...')),
          );
          return;
        }

        // Record placement for global cooldown manager
        CanvasService.recordPlacement(widget.stationId);

        // Start the free timer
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

  /// Shows a confirmation dialog before purchasing paint drops
  Future<void> _showPurchaseDialog() async {
    // Optional: Prevent API call if we already know they have 0 coins locally
    final currentCoins = AppData.stationUser?.coin ?? 0;
    if (currentCoins < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('站緣幣不足！快去餵食光精靈獲取吧'),
          backgroundColor: AppColors.accentPink,
        ),
      );
      return;
    }

    // Show the confirmation dialog
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            '購買顏料',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text('確定要花費 1 枚站緣幣，購買 10 滴無冷卻顏料嗎？'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('確認購買', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );

    // If the user clicks "Confirm", proceed to buy
    if (confirm == true) {
      _handleBuyDrops();
    }
  }

  /// Handler for the Buy Drops API call
  Future<void> _handleBuyDrops() async {
    setState(() => _isBuying = true);
    try {
      // Get the remaining coins from the backend transaction
      final remainingCoins = await AuthService.buyPaintDrops();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('購買成功！獲得 10 滴無冷卻顏料 (剩餘站緣幣: $remainingCoins)'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.accentPink,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBuying = false);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _userSub?.cancel(); // Important memory cleanup
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Action Bar: Status & Store
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              // Free Drop Status (Cooldown indicator)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _isCooldown
                      ? Colors.grey.shade200
                      : AppColors.primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  _isCooldown ? '⏳ $_cooldownSeconds s' : '免費顏料就緒',
                  style: TextStyle(
                    color: _isCooldown ? Colors.grey : AppColors.primaryBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),

              // Inventory Display
              Text(
                '💧 x $_currentPaintDrops',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.blueAccent,
                ),
              ),
              const SizedBox(width: 12),
              // Buy Button
              ElevatedButton.icon(
                // ⬅️ Change onPressed to trigger the dialog first
                onPressed: _isBuying ? null : _showPurchaseDialog,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 0,
                  ),
                  minimumSize: const Size(80, 32),
                  elevation: 0,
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
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),

        // Palette Row
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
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
                          boxShadow: [
                            if (_selectedColor == color)
                              BoxShadow(
                                color: color.withOpacity(0.5),
                                blurRadius: 6,
                                spreadRadius: 2,
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),

        // Slogan Text
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
          child: Text(
            '用顏料創造專屬於這個站點的圖騰吧！',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textBody,
              letterSpacing: 1.2,
            ),
          ),
        ),

        // Canvas Main Body
        Expanded(
          child: StreamBuilder<Map<String, Color>>(
            stream: _canvasService.streamCanvas(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('讀取畫布失敗'));
              }
              final pixelMap = snapshot.data ?? {};
              return Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Maintain a square aspect ratio for the canvas
                    final canvasSize =
                        constraints.maxWidth < constraints.maxHeight
                        ? constraints.maxWidth
                        : constraints.maxHeight;
                    return InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 10.0,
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

// Highly optimized custom painter for rendering the pixel grid
class CanvasPainter extends CustomPainter {
  final int gridSize;
  final Map<String, Color> pixelMap;

  CanvasPainter({required this.gridSize, required this.pixelMap});

  @override
  void paint(Canvas canvas, Size size) {
    final double cellSize = size.width / gridSize;
    final Paint paint = Paint()..style = PaintingStyle.fill;

    // Draw active pixels only to save rendering cost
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

    // Draw light grid lines
    final Paint gridPaint = Paint()
      ..color = Colors.black.withOpacity(0.05)
      ..strokeWidth = 0.5;

    for (int i = 0; i <= gridSize; i++) {
      canvas.drawLine(
        Offset(i * cellSize, 0),
        Offset(i * cellSize, size.height),
        gridPaint,
      );
      canvas.drawLine(
        Offset(0, i * cellSize),
        Offset(size.width, i * cellSize),
        gridPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CanvasPainter oldDelegate) =>
      oldDelegate.pixelMap != pixelMap;
}
