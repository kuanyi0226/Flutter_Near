// lib/widgets/pixel_canvas_widget.dart

import 'dart:async';
import 'package:flutter/material.dart';
import '../services/canvas_service.dart';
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

  // Dynamic cooldown property: 15 seconds if buffed, 30 seconds default
  int get _activeCooldown {
    return widget.hasMascotBuff ? 1 : 2;
  }

  @override
  void initState() {
    super.initState();
    _canvasService = CanvasService(stationId: widget.stationId);
    _resumeCooldown(); // Check for existing cooldown when widget initializes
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

  /// Starts the cooldown timer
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
    if (_isCooldown) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('準備顏料中，請再等 $_cooldownSeconds 秒...')),
      );
      return;
    }

    // Calculate grid coordinates based on tap location
    final double cellSize = constraints.maxWidth / widget.gridSize;
    final int x = (details.localPosition.dx / cellSize).floor();
    final int y = (details.localPosition.dy / cellSize).floor();

    // Ensure the tap is within the valid grid boundaries
    if (x >= 0 && x < widget.gridSize && y >= 0 && y < widget.gridSize) {
      // Record the placement globally before starting local timer
      CanvasService.recordPlacement(widget.stationId);

      // Start the timer with the dynamically calculated cooldown
      _startTimer(_activeCooldown);

      // Send the pixel data to Firestore
      _canvasService.setPixel(
        x: x,
        y: y,
        color: _selectedColor,
        userId: AppData.stationUser?.uid ?? 'unknown',
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Status and Palette Row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: Colors.white,
          child: Row(
            children: [
              // Cooldown indicator
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _isCooldown
                      ? Colors.grey.shade200
                      : AppColors.primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  _isCooldown ? '$_cooldownSeconds s' : '顏料就緒',
                  style: TextStyle(
                    color: _isCooldown ? Colors.grey : AppColors.primaryBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              // Color palette generator
              ..._palette.map(
                (color) => GestureDetector(
                  onTap: () => setState(() => _selectedColor = color),
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _selectedColor == color
                            ? Colors.black
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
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
