// lib/widgets/coffee_shop_widget.dart

import 'dart:convert';
import 'dart:ui';
import 'dart:math' as math; // 🌟 新增數學計算
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/app_data.dart';
import '../services/achievement_service.dart';
import '../services/coffee_shop_service.dart';

// ==========================================
// 🚀 高效能液體流動繪圖控制器
// ==========================================
class DrawingController extends ChangeNotifier {
  List<Offset?> _points = [];
  List<Offset?> get points => _points;

  void addPoint(Offset? point) {
    _points.add(point);
    notifyListeners();
  }

  void setPoints(List<Offset?> newPoints) {
    _points = newPoints;
    notifyListeners();
  }

  void clear() {
    _points.clear();
    notifyListeners();
  }
}

class CoffeeShopWidget extends StatefulWidget {
  final String stationId;

  const CoffeeShopWidget({super.key, required this.stationId});

  @override
  State<CoffeeShopWidget> createState() => _CoffeeShopWidgetState();
}

class _CoffeeShopWidgetState extends State<CoffeeShopWidget> {
  late CoffeeShopService _coffeeService;
  bool _isDrawing = false;
  bool _isViewing = false;
  String? _viewingSenderName;
  String? _viewingCoffeeId;
  final DrawingController _drawController = DrawingController();

  @override
  void initState() {
    super.initState();
    _coffeeService = CoffeeShopService(stationId: widget.stationId);
  }

  // 🛒 嚴謹購買自助咖啡
  Future<void> _buyCoffee() async {
    final user = AppData.stationUser;
    final int price = CoffeeShopMenu.diyCoffeePrice;

    if (user == null || user.coin < price) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('站緣幣不足... 需要 $price 枚'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF3E2723),
        title: Text(
          '購買${CoffeeShopMenu.diyCoffeeName}',
          style: const TextStyle(
            color: Colors.amber,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          '即將花費 $price 枚站緣幣，為自己拉花一杯專屬特調。\n確定購買嗎？',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('確定購買'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final remainingCoins = await _coffeeService.deductCoin(user.uid, price);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('購買成功！獲得專屬拉花特調 (剩餘站緣幣: $remainingCoins)'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );

        setState(() {
          _isDrawing = true;
          _isViewing = false;
          _drawController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  // 📤 留下咖啡
  Future<void> _leaveCoffee() async {
    if (_drawController.points.isEmpty) return;
    final user = AppData.stationUser;
    if (user == null) return;

    try {
      bool isFull = await _coffeeService.isTableFull();
      if (isFull) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '吧台已經放滿 ${CoffeeShopMenu.maxTableCapacity} 杯了！\n請先喝掉現有的咖啡才能放置新的。',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
        return;
      }

      final String artJson = jsonEncode(
        _drawController.points
            .map((p) => p == null ? null : {'x': p.dx, 'y': p.dy})
            .toList(),
      );

      await _coffeeService.leaveCoffee(
        userId: user.uid,
        userName: user.userName,
        artJson: artJson,
      );

      if (mounted) {
        AchievementService.trackProgress(
          achievementId: 'coffee_leave_count',
          count: 1,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('你將這杯特調留在了吧台上，將這份溫暖傳給下一位過客。'),
            backgroundColor: Colors.brown,
          ),
        );
        setState(() => _isDrawing = false);
      }
    } catch (e) {
      debugPrint("留下咖啡失敗: $e");
    }
  }

  // ☕ 喝掉咖啡
  Future<void> _drinkCoffee(bool isMine) async {
    if (!isMine && _viewingCoffeeId != null) {
      await _coffeeService.drinkOthersCoffee(_viewingCoffeeId!);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('品嚐了一杯溫暖的咖啡... 精神好多了。'),
          backgroundColor: Colors.orange,
        ),
      );
      setState(() {
        _isDrawing = false;
        _isViewing = false;
        _drawController.clear();
        _viewingCoffeeId = null;
      });
    }
  }

  void _openOthersCoffee(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final String artJson = data['artJson'] ?? '[]';
    final List<dynamic> decoded = jsonDecode(artJson);

    List<Offset?> parsedArt = decoded.map((p) {
      if (p == null) return null;
      final map = p as Map<String, dynamic>;
      return Offset(map['x'].toDouble(), map['y'].toDouble());
    }).toList();

    setState(() {
      _isViewing = true;
      _viewingSenderName = data['senderName'] ?? '神秘客';
      _viewingCoffeeId = doc.id;
    });
    _drawController.setPoints(parsedArt);
  }

  @override
  Widget build(BuildContext context) {
    if (_isDrawing || _isViewing) {
      return _buildLatteArtView();
    }
    return _buildShopInterior();
  }

  // ==========================================
  // ☕ 溫馨客棧主視圖
  // ==========================================
  Widget _buildShopInterior() {
    return Container(
      decoration: const BoxDecoration(color: Color(0xFF2E1A11)),
      child: Column(
        children: [
          Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, 1),
                radius: 1.5,
                colors: [Colors.orange.withOpacity(0.3), Colors.transparent],
              ),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.local_cafe_rounded, color: Colors.amber, size: 40),
                SizedBox(height: 8),
                Text(
                  'SHELTER CAFE',
                  style: TextStyle(
                    color: Colors.amber,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4.0,
                    shadows: [
                      Shadow(color: Colors.orangeAccent, blurRadius: 15),
                    ],
                  ),
                ),
                Text(
                  '來杯熱咖啡，歇會兒吧',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              children: [
                _buildShopItem(
                  title: CoffeeShopMenu.diyCoffeeName,
                  subtitle: CoffeeShopMenu.diyCoffeeDesc,
                  icon: Icons.coffee_maker_rounded,
                  price: CoffeeShopMenu.diyCoffeePrice,
                  onTap: _buyCoffee,
                ),
              ],
            ),
          ),

          Container(
            height: 220,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5D4037), Color(0xFF3E2723)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.6),
                  blurRadius: 20,
                  offset: const Offset(0, -10),
                ),
              ],
              borderRadius: const BorderRadius.vertical(
                top: Radius.elliptical(300, 50),
              ),
            ),
            child: StreamBuilder<QuerySnapshot>(
              stream: _coffeeService.streamCoffees(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const SizedBox();
                final coffees = snapshot.data!.docs;

                return Column(
                  children: [
                    const SizedBox(height: 30),
                    Text(
                      '吧台上有 ${coffees.length}/${CoffeeShopMenu.maxTableCapacity} 杯過客留下的特調',
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 25),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: coffees.map((doc) {
                        return GestureDetector(
                          onTap: () => _openOthersCoffee(doc),
                          child: _buildMini3DCoffeeCup(
                            (doc.data() as Map)['artJson'] ?? '[]',
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShopItem({
    required String title,
    required String subtitle,
    required IconData icon,
    required int price,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 90,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.brown.shade800, Colors.brown.shade900],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.amber.withOpacity(0.3), width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 20),
            Icon(icon, color: Colors.amber.shade100, size: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.amber.shade200,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.monetization_on,
                    color: Colors.amber,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$price',
                    style: const TextStyle(
                      color: Colors.amber,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildMini3DCoffeeCup(String artJson) {
    final List<dynamic> decoded = jsonDecode(artJson);
    List<Offset?> parsedArt = decoded.map((p) {
      if (p == null) return null;
      final map = p as Map<String, dynamic>;
      return Offset(map['x'].toDouble(), map['y'].toDouble());
    }).toList();

    return SizedBox(
      width: 60,
      height: 45,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            right: 0,
            top: 10,
            child: Container(
              width: 18,
              height: 22,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          Container(
            width: 45,
            height: 35,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFB0BEC5),
                  Color(0xFF78909C),
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(22),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.6),
                  blurRadius: 5,
                  offset: const Offset(-2, 4),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            child: Container(
              width: 45,
              height: 18,
              decoration: BoxDecoration(
                color: const Color(0xFFECEFF1),
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.circular(50),
              ),
              padding: const EdgeInsets.all(2.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(50),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      colors: [Color(0xFF4E342E), Color(0xFF261410)],
                    ),
                  ),
                  child: CustomPaint(
                    painter: LatteArtPainter(
                      points: parsedArt,
                      scaleX: 41.0 / 268.0,
                      scaleY: 14.0 / 268.0,
                    ),
                    size: const Size(double.infinity, double.infinity),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatteArtView() {
    return Container(
      color: const Color(0xFF2E1A11),
      child: Column(
        children: [
          const SizedBox(height: 40),
          Text(
            _isViewing ? '來自 $_viewingSenderName 的特調' : '你的專屬寫實拉花',
            style: const TextStyle(
              color: Colors.amber,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _isViewing ? '喝掉它，或是將它留在桌上' : '用手指輕輕繪製，奶泡將如液體般有機流動',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),

          const Spacer(),

          Center(
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [
                    Color(0xFFFFFFFF),
                    Color(0xFFCFD8DC),
                    Color(0xFF90A4AE),
                  ],
                  stops: [0.85, 0.95, 1.0],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.8),
                    blurRadius: 30,
                    offset: const Offset(0, 15),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: ClipOval(
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        colors: [Color(0xFF4E342E), Color(0xFF261410)],
                        center: Alignment(-0.2, -0.2),
                        radius: 0.8,
                      ),
                    ),
                    child: GestureDetector(
                      onPanUpdate: _isDrawing
                          ? (details) =>
                                _drawController.addPoint(details.localPosition)
                          : null,
                      onPanEnd: _isDrawing
                          ? (details) => _drawController.addPoint(null)
                          : null,
                      child: AnimatedBuilder(
                        animation: _drawController,
                        builder: (context, child) {
                          return CustomPaint(
                            painter: LatteArtPainter(
                              points: _drawController.points,
                              scaleX: 1.0,
                              scaleY: 1.0,
                            ),
                            size: const Size(double.infinity, double.infinity),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const Spacer(),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (_isDrawing)
                  OutlinedButton.icon(
                    onPressed: _drawController.clear,
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    label: const Text(
                      '重拉',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: () => _drinkCoffee(_isDrawing),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown.shade700,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.local_drink),
                  label: const Text('自己喝掉'),
                ),
                if (_isDrawing)
                  ElevatedButton.icon(
                    onPressed: _leaveCoffee,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber.shade700,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.share),
                    label: const Text('留在吧台'),
                  ),
                if (_isViewing)
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _isViewing = false;
                      _drawController.clear();
                    }),
                    icon: const Icon(Icons.close, color: Colors.white70),
                    label: const Text(
                      '放回桌上',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// 🖌️ 寫實液體流動拉花繪圖引擎
// ==========================================
class LatteArtPainter extends CustomPainter {
  final List<Offset?> points;
  final double scaleX;
  final double scaleY;

  LatteArtPainter({
    required this.points,
    required this.scaleX,
    required this.scaleY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    if (scaleX != 1.0 || scaleY != 1.0) {
      canvas.scale(scaleX, scaleY);
    }

    // 🌟 1. 底層暈染畫筆 (較寬、軟、高度模糊)
    // 模擬奶泡開散到咖啡液面下的暈染層
    Paint foamBasePaint = Paint()
      ..color = const Color(0xFFFFF8E1)
          .withOpacity(0.6) // 象牙白、半透明
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle
          .fill // 🌟 改用填充模式，堆疊有機形狀
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0); // 🌟 重度模糊

    // 🌟 2. 上層濃稠畫筆 (較窄、 firmer、輕度模糊)
    // 模擬剛倒下去、浮在表面較為濃稠的奶泡核心
    Paint foamCorePaint = Paint()
      ..color = const Color(0xFFFFFFFF)
          .withOpacity(0.95) // 純白、不透明
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8); // 輕度模糊

    // 🌟 核心：液體流動渲染邏輯
    // 不再使用 Path 畫硬線，而是「堆疊一連串具有方向性的有機奶泡單元」

    Offset? lastPoint;

    for (int i = 0; i < points.length; i++) {
      final currentPoint = points[i];

      if (currentPoint == null) {
        lastPoint = null; // 斷筆
        continue;
      }

      // 如果有上一點，計算滑動的角度與方向
      if (lastPoint != null) {
        final double dx = currentPoint.dx - lastPoint.dx;
        final double dy = currentPoint.dy - lastPoint.dy;

        // 🌟 3D 拉花魔法：動態開散算法
        // 我們不在每一點畫圓，而是根據滑動方向畫一個「水滴狀 (Teardrop)」或「有機花瓣狀」的 Path。
        // 這模擬了奶泡倒下去時被液體張力拉扯、有機開散的過程。

        final double angle = math.atan2(dy, dx); // 計算滑動角度
        final double distance = math.sqrt(dx * dx + dy * dy); // 滑動距離

        // 🌟 有機奶泡單元路徑構建
        Path foamUnitPath = Path();

        // 基本形狀參數
        double unitWidth = 12.0; // 奶泡單元的基礎寬度
        double unitLength = distance * 1.2; // 奶泡單元的長度與滑動距離連動，模擬拉扯感

        // 限制單元大小，防止滑動太快時形狀過大
        unitLength = unitLength.clamp(unitWidth * 1.0, unitWidth * 2.5);

        // 🌟 構建具有方向性、斜視角的有機水滴路徑
        // 這是一個 2D 橢圓形，沿著 dx, dy 進行旋轉與壓扁，形成拉花特有的有機水滴。

        // 使用 Bezier 曲線構建有機橢圓
        // 這裡需要手刻一個斜視角的橢圓 (或稱做舊時代的「水滴」)
        final double cosAngle = math.cos(angle);
        final double sinAngle = math.sin(angle);

        // 構建一個有機形狀 Path (例如：16x16 的有機橢圓)
        // 並將其原點移至 currentPoint

        // 簡單的 3D 模擬橢圓 (斜視角)：長度是 dx, dy 方向，寬度是 perpendicular 方向

        // 計算垂直於角度的方向向量
        final double perpX = -sinAngle;
        final double perpY = cosAngle;

        // 🌟 堆疊雙層奶泡路徑 (創造層次與暈染)
        // 我們將同一串有機 Path 用不同的畫筆畫兩次，創造出內濃外淡的寫實液體融合感

        // 🌟 繪製單個「奶泡單元」 (花瓣/水滴)
        // 為了極致效能，我們不用 Path 堆疊幾百個 Path (這會爆炸)，
        // 而是直接在 canvas 上 draw 橢圓，手機 GPU 渲染這個最快。

        canvas.save(); // 🌟 保存狀態
        canvas.translate(currentPoint.dx, currentPoint.dy); // 將畫布原點移至該點
        canvas.rotate(angle); // 旋轉畫布至滑動方向

        // 在本地座標 (0,0) 繪製有機水滴 (用橢圓模擬)
        // 🌟 底層暈染單元 (較大、高度模糊)
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(0, 0),
            width: unitLength,
            height: unitWidth * 1.1,
          ),
          foamBasePaint,
        );
        // 🌟 上層濃稠單元 (較小、中心濃)
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(0, 0),
            width: unitLength * 0.8,
            height: unitWidth * 0.7,
          ),
          foamCorePaint,
        );

        canvas.restore(); // 🌟 還原畫布
      } else {
        // 第一筆或斷筆後的第一點，畫一個圓形奶滴即可
        canvas.drawCircle(currentPoint, 7.0, foamBasePaint);
        canvas.drawCircle(currentPoint, 4.0, foamCorePaint);
      }

      lastPoint = currentPoint;
    }
  }

  @override
  bool shouldRepaint(covariant LatteArtPainter oldDelegate) {
    return true; // 交由 AnimatedBuilder 精準控制重繪
  }
}
