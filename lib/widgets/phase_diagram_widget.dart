// lib/widgets/phase_diagram_widget.dart
import 'package:flutter/material.dart';

class PhaseDiagramWidget extends StatefulWidget {
  final Function(double t, double p) onPointSelected;

  const PhaseDiagramWidget({super.key, required this.onPointSelected});

  @override
  State<PhaseDiagramWidget> createState() => _PhaseDiagramWidgetState();
}

class _PhaseDiagramWidgetState extends State<PhaseDiagramWidget> {
  // 預設從原點開始
  double _t = 25.0;
  double _p = 100.0;

  void _updatePosition(Offset localPosition, Size size) {
    setState(() {
      // 映射座標：X軸 -30 ~ 400
      _t = -30 + (localPosition.dx / size.width) * 430;
      _t = _t.clamp(-30, 400);

      // 映射座標：Y軸 5000 ~ 0 (Flutter Y軸向下為正)
      _p = 5000 - (localPosition.dy / size.height) * 5000;
      _p = _p.clamp(0, 5000);

      widget.onPointSelected(_t, _p);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 頂部的電子數據顯示
        Container(
          width: double.infinity, // 確保 Container 有足夠寬度讓 FittedBox 計算
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black45,
            border: Border.all(color: Colors.cyanAccent.withOpacity(0.3)),
            borderRadius: BorderRadius.circular(4),
          ),
          // 🌟 加入 FittedBox 確保文字永遠只有一行且自動縮小
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Text(
              '溫度(T): ${_t.toStringAsFixed(1)} | 壓力(P): ${_p.toStringAsFixed(1)}',
              maxLines: 1,
              style: const TextStyle(
                color: Colors.cyanAccent,
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 儀表面板主體
        Container(
          width: 300,
          height: 300,
          decoration: BoxDecoration(
            color: const Color(0xFF050A0E), // 更深邃的儀表背景色
            border: Border.all(
              color: Colors.cyanAccent.withOpacity(0.5),
              width: 2,
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              // 外發光
              BoxShadow(
                color: Colors.cyanAccent.withOpacity(0.15),
                blurRadius: 15,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Stack(
            children: [
              // 模擬 CRT 螢幕邊緣暗角 (內陰影)
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black87,
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              // 繪圖區與互動區
              GestureDetector(
                onPanUpdate: (details) => _updatePosition(
                  details.localPosition,
                  const Size(300, 300),
                ),
                onTapDown: (details) => _updatePosition(
                  details.localPosition,
                  const Size(300, 300),
                ),
                child: CustomPaint(
                  painter: _PhasePainter(currentT: _t, currentP: _p),
                  size: const Size(300, 300),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PhasePainter extends CustomPainter {
  final double currentT;
  final double currentP;

  _PhasePainter({required this.currentT, required this.currentP});

  Offset _getOffset(double t, double p, Size size) {
    double x = ((t + 30) / 430) * size.width;
    double y = size.height - ((p / 5000) * size.height);
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 🌟 1. 繪製科技感網格 (Grid)
    final gridPaint = Paint()
      ..color = Colors.cyanAccent.withOpacity(0.1)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    int gridCount = 10; // 將儀表切分為 10x10 的網格
    for (int i = 1; i < gridCount; i++) {
      double y = size.height * (i / gridCount);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);

      double x = size.width * (i / gridCount);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    // 🌟 (已移除中心十字粗線，讓網格保持純粹均勻)

    // 🌟 2. 繪製高科技感玩家游標 (雷達準星)
    Offset pos = _getOffset(currentT, currentP, size);

    // 準星外圈
    final cursorOuterPaint = Paint()
      ..color = Colors.amber.withOpacity(0.8)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(pos, 10, cursorOuterPaint);

    // 準星中心實心點
    final cursorInnerPaint = Paint()
      ..color = Colors.amber
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pos, 3, cursorInnerPaint);

    // 準星延伸線 (十字標記)
    final cursorLinePaint = Paint()
      ..color = Colors.amberAccent
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    double lineLength = 6.0;
    double gap = 12.0;
    // 上
    canvas.drawLine(
      Offset(pos.dx, pos.dy - gap),
      Offset(pos.dx, pos.dy - gap - lineLength),
      cursorLinePaint,
    );
    // 下
    canvas.drawLine(
      Offset(pos.dx, pos.dy + gap),
      Offset(pos.dx, pos.dy + gap + lineLength),
      cursorLinePaint,
    );
    // 左
    canvas.drawLine(
      Offset(pos.dx - gap, pos.dy),
      Offset(pos.dx - gap - lineLength, pos.dy),
      cursorLinePaint,
    );
    // 右
    canvas.drawLine(
      Offset(pos.dx + gap, pos.dy),
      Offset(pos.dx + gap + lineLength, pos.dy),
      cursorLinePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
