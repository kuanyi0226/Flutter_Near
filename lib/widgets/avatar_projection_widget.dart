// lib/widgets/avatar_projection_widget.dart
import 'dart:math';
import 'package:flutter/material.dart';

/// 英靈投影特效組件 (具備高擴充性)
class AvatarProjectionWidget extends StatefulWidget {
  final String imagePath;     // 立繪圖片路徑
  final Color themeColor;     // 特效主題色 (決定火焰與殘影的顏色)
  final double width;
  final double height;
  final bool showSparks;      // 是否顯示餘燼粒子

  const AvatarProjectionWidget({
    super.key,
    required this.imagePath,
    this.themeColor = Colors.cyanAccent, // 預設使用冰藍色
    this.width = 300,
    this.height = 450,
    this.showSparks = true,
  });

  @override
  State<AvatarProjectionWidget> createState() => _AvatarProjectionWidgetState();
}

class _AvatarProjectionWidgetState extends State<AvatarProjectionWidget> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_Spark> _sparks = [];
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    // 建立無限循環的動畫控制器，作為火焰脈動與粒子的引擎
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    // 初始化火花粒子
    if (widget.showSparks) {
      for (int i = 0; i < 25; i++) {
        _sparks.add(_Spark(_random, widget.width, widget.height));
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          // 計算火焰的脈動幅度 (利用 sin 函數產生呼吸感)
          double pulse = (sin(_controller.value * 2 * pi) + 1) / 2; 
          double shiftY = _controller.value;

          // 更新粒子位置
          if (widget.showSparks) {
            for (var spark in _sparks) {
              spark.update(widget.height);
            }
          }

          return Stack(
            alignment: Alignment.center,
            children: [
              // ==========================================
              // 第一層：背景的環境光暈 (Ambient Glow)
              // ==========================================
              Container(
                width: widget.width * 0.8,
                height: widget.height * 0.8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: widget.themeColor.withOpacity(0.15 + (pulse * 0.1)),
                      blurRadius: 60 + (pulse * 20),
                      spreadRadius: 20,
                    ),
                  ],
                ),
              ),

              // ==========================================
              // 第二層：英靈本體 (ShaderMask 動態火光遮罩)
              // ==========================================
              ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (Rect bounds) {
                  // 利用多重漸層交疊，並隨時間移動，模擬火焰往上竄升的視覺遮罩
                  return LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    stops: [
                      0.0,
                      0.2 + (pulse * 0.05),
                      0.8 - (pulse * 0.05),
                      1.0
                    ],
                    colors: const [
                      Colors.transparent,
                      Colors.white,   // 中間區塊顯示圖片
                      Colors.white,
                      Colors.transparent,
                    ],
                    transform: GradientRotation(_controller.value * 0.1), // 微微搖曳
                  ).createShader(bounds);
                },
                child: ColorFiltered(
                  // 使用 ColorFilter 將圖片渲染成幽靈般的單色火光調性
                  colorFilter: ColorFilter.matrix(_getColorMatrix(widget.themeColor, pulse)),
                  child: Image.asset(
                    widget.imagePath,
                    width: widget.width,
                    height: widget.height,
                    fit: BoxFit.contain,
                    // 如果圖片尚未載入或錯誤的防呆
                    errorBuilder: (ctx, err, stack) => Icon(
                      Icons.person_outline,
                      color: widget.themeColor.withOpacity(0.5),
                      size: 100,
                    ),
                  ),
                ),
              ),

              // ==========================================
              // 第三層：前排火焰餘燼 (Particles)
              // ==========================================
              if (widget.showSparks)
                CustomPaint(
                  size: Size(widget.width, widget.height),
                  painter: _SparksPainter(_sparks, widget.themeColor),
                ),
            ],
          );
        },
      ),
    );
  }

  /// 計算混色矩陣：讓圖片保留原本的明暗層次，但整體染上我們指定的 themeColor
  List<double> _getColorMatrix(Color color, double pulse) {
    double r = color.red / 255.0;
    double g = color.green / 255.0;
    double b = color.blue / 255.0;
    
    // 加入一點脈動亮度，讓火光有呼吸感
    double lum = 0.8 + (pulse * 0.2); 

    return [
      r * lum, 0, 0, 0, 0,
      0, g * lum, 0, 0, 0,
      0, 0, b * lum, 0, 0,
      0, 0, 0, 0.85, 0, // 0.85 是整體透明度 (微微半透明更像全息投影)
    ];
  }
}

// ==========================================
// 輕量級餘燼粒子系統
// ==========================================
class _Spark {
  double x, y, size, speed;
  double opacity;
  final Random rnd;
  final double maxWidth;

  _Spark(this.rnd, this.maxWidth, double maxHeight)
      : x = rnd.nextDouble() * maxWidth,
        y = rnd.nextDouble() * maxHeight,
        size = rnd.nextDouble() * 3 + 1,
        speed = rnd.nextDouble() * 2 + 1,
        opacity = rnd.nextDouble();

  void update(double maxHeight) {
    y -= speed; // 向上飄動
    x += sin(y * 0.05) * 0.5; // 左右搖擺

    // 隨著上升逐漸透明
    opacity = (y / maxHeight).clamp(0.0, 1.0);

    // 飄出頂部後，從底部重生
    if (y < 0) {
      y = maxHeight;
      x = rnd.nextDouble() * maxWidth;
      opacity = 1.0;
    }
  }
}

class _SparksPainter extends CustomPainter {
  final List<_Spark> sparks;
  final Color color;

  _SparksPainter(this.sparks, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    for (var spark in sparks) {
      final paint = Paint()
        ..color = color.withOpacity(spark.opacity * 0.8)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0); // 讓火花帶有微發光感

      canvas.drawCircle(Offset(spark.x, spark.y), spark.size, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}