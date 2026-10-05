// lib/widgets/coffee_shop_widget.dart

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../../limited_time_events/core/limited_time_event_manager.dart';
import '../../limited_time_events/core/limited_time_event_reward.dart';
import '../../services/achievement_service.dart';
import '../../services/station/coffee_shop_service.dart';
import '../../services/mail_service.dart';
import '../coffee/cafe_dining_area.dart';
import '../coffee/cafe_navigation_bar.dart';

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

class _CoffeeShopWidgetState extends State<CoffeeShopWidget>
    with TickerProviderStateMixin {
  late CoffeeShopService _coffeeService;
  bool _isDrawing = false;
  bool _isViewing = false;
  String? _viewingSenderName;
  String? _viewingCoffeeId;
  String? _viewingSenderId; // thank you letter
  final DrawingController _drawController = DrawingController();

  late AnimationController _drinkAnimController;
  late Animation<double> _liquidScaleAnimation;
  late Animation<double> _liquidOpacityAnimation;
  bool _isDrinkingProcess = false;
  bool _isLeavingProcess = false;
  CafeSection _section = CafeSection.counter;

  @override
  void initState() {
    super.initState();
    _coffeeService = CoffeeShopService(stationId: widget.stationId);

    _drinkAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _liquidScaleAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _drinkAnimController, curve: Curves.easeInCubic),
    );
    _liquidOpacityAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _drinkAnimController,
        curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
      ),
    );
  }

  @override
  void dispose() {
    _drinkAnimController.dispose();
    super.dispose();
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

    // 🌟 效能/安全修復：在 await 之前先快取 ScaffoldMessenger
    final messenger = ScaffoldMessenger.of(context);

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
        messenger.showSnackBar(
          SnackBar(
            content: Text('購買成功！獲得專屬拉花特調 (剩餘站緣幣: $remainingCoins)'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );

        setState(() {
          _isDrawing = true;
          _isViewing = false;
          _isDrinkingProcess = false;
          _drawController.clear();
          _drinkAnimController.reset();
        });
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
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
    if (_drawController.points.isEmpty ||
        _isDrinkingProcess ||
        _isLeavingProcess) {
      return;
    }

    setState(() {
      _isLeavingProcess = true;
    });

    final user = AppData.stationUser;
    if (user == null) {
      setState(() => _isLeavingProcess = false);
      return;
    }

    // 🌟 效能/安全修復：在 await 之前先快取 ScaffoldMessenger
    final messenger = ScaffoldMessenger.of(context);

    try {
      bool isFull = await _coffeeService.isTableFull();
      if (isFull) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                '吧台已經放滿 ${CoffeeShopMenu.maxTableCapacity} 杯了！\n請先喝掉現有的咖啡才能放置新的。',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          setState(() => _isLeavingProcess = false);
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

      final limitedRewards =
          await LimitedTimeEventManager.instance.handleStationFacilityUse(
        userId: user.uid,
        stationId: widget.stationId,
        facilityId: LimitedTimeEventStationFacility.coffeeLeave,
      );

      if (mounted) {
        AchievementService.trackProgress(
          achievementId: 'coffee_leave_count',
          count: 1,
        );
        final activityRewardText = limitedRewards.isEmpty
            ? ''
            : '\n獲得活動素材：${limitedRewards.displayText}';
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '你將這杯特調留在了吧台上，將這份溫暖傳給下一位過客。'
              '$activityRewardText',
            ),
            backgroundColor: Colors.brown,
          ),
        );
        setState(() {
          _isDrawing = false;
          _isLeavingProcess = false;
        });
      }
    } catch (e) {
      debugPrint("留下咖啡失敗: $e");
      if (mounted) {
        setState(() => _isLeavingProcess = false);
      }
    }
  }

  // ☕ 喝掉咖啡 (🌟 加入回信系統與完美安全防護)
  Future<void> _drinkCoffee(bool isMine) async {
    if (_isDrinkingProcess) return;
    setState(() => _isDrinkingProcess = true);

    // 🌟 絕對安全防護：將 Context 依賴元件全部提早提取，避免 await 導致崩潰
    final messenger = ScaffoldMessenger.of(context);

    // 快取目標資訊，避免被重置
    final String? targetCoffeeId = _viewingCoffeeId;
    final String? targetUserId = _viewingSenderId;
    final String? targetUserName = _viewingSenderName;

    // 🌟 取得自己的 UID，用來比對是不是喝到自己的咖啡
    final String myUid = AppData.stationUser?.uid ?? '';
    final String myName = AppData.stationUser?.userName ?? '過客';

    try {
      // 1. 播放喝下去的動畫
      await _drinkAnimController.forward().orCancel;

      // 2. 判斷：如果是從吧台上拿起來的咖啡 (!isMine 代表不是剛買正在拉花的)
      if (!isMine && targetCoffeeId != null) {
        // 無論這杯咖啡是誰的，只要被喝掉，都要先從吧台移除
        await _coffeeService.drinkOthersCoffee(targetCoffeeId);

        // 🌟 核心修復：只有當咖啡的主人「不是」自己時，才跳出感謝信！
        if (targetUserId != null && targetUserId != myUid) {
          if (mounted) {
            final TextEditingController textCtrl = TextEditingController();
            final String? customMessage = await showDialog<String>(
              context: context,
              barrierDismissible: false, // 強制用戶點擊按鈕
              builder: (ctx) => AlertDialog(
                backgroundColor: const Color(0xFF3E2723),
                title: Text(
                  '要給 $targetUserName 留句話嗎？',
                  style: const TextStyle(color: Colors.amber),
                ),
                content: TextField(
                  controller: textCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: '留空將發送預設感謝...',
                    hintStyle: TextStyle(color: Colors.white38),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.amber),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, textCtrl.text),
                    child: const Text(
                      '寄出',
                      style: TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            );

            // 寄出感謝信給對方
            await MailService.sendCoffeeThankYou(
              targetUserId: targetUserId,
              stationId: widget.stationId,
              senderName: myName,
              customMessage: customMessage,
            );
          }
        }
      }

      // 3. 完成後的 UI 收尾
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('品嚐了一杯溫暖的咖啡...'),
            backgroundColor: Colors.orange,
          ),
        );
        setState(() {
          _isDrawing = false;
          _isViewing = false;
          _isDrinkingProcess = false;
          _drawController.clear();
          _viewingCoffeeId = null;
          _viewingSenderId = null; // 重置
        });
        _drinkAnimController.reset();
      }
    } on TickerCanceled {
      // 玩家在動畫期間退出頁面，安全忽略
    } catch (e) {
      debugPrint("喝咖啡發生錯誤: $e");
      if (mounted) {
        setState(() => _isDrinkingProcess = false);
      }
    }
  }

  void _openOthersCoffee(DocumentSnapshot doc) {
    if (_isDrinkingProcess) return;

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
      _viewingSenderId = data['senderId'] ?? '';
    });
    _drawController.setPoints(parsedArt);
  }

  Future<void> _selectSection(CafeSection section) async {
    if (section == _section) return;
    if (_section == CafeSection.counter && _isDrawing) {
      final shouldPause = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF2C211B),
          title: const Text(
            '暫停拉花？',
            style: TextStyle(color: Color(0xFFE4C48C)),
          ),
          content: const Text(
            '目前筆跡會保留；返回吧台後可以繼續。',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('繼續拉花'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('前往用餐區'),
            ),
          ],
        ),
      );
      if (shouldPause != true || !mounted) return;
    }
    setState(() => _section = section);
  }

  @override
  Widget build(BuildContext context) {
    final counter = _isDrawing || _isViewing
        ? _buildLatteArtView()
        : _buildShopInterior();
    return Column(
      children: [
        CafeNavigationBar(selected: _section, onSelected: _selectSection),
        Expanded(
          child: _section == CafeSection.counter
              ? counter
              : CafeDiningArea(stationId: widget.stationId),
        ),
      ],
    );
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
                colors: [
                  Colors.orange.withValues(alpha: 0.3),
                  Colors.transparent,
                ],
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
                  '來杯熱咖啡，休息一下吧',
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
                  color: Colors.black.withValues(alpha: 0.6),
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

                final List<_CoffeeData> coffeeDataList = coffees.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final String artJson = data['artJson'] ?? '[]';
                  final List<dynamic> decoded = jsonDecode(artJson);
                  final List<Offset?> points = decoded.map((p) {
                    if (p == null) return null;
                    final map = p as Map<String, dynamic>;
                    return Offset(map['x'].toDouble(), map['y'].toDouble());
                  }).toList();
                  return _CoffeeData(doc: doc, points: points);
                }).toList();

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
                      children: coffeeDataList.map((coffeeData) {
                        return GestureDetector(
                          onTap: () => _openOthersCoffee(coffeeData.doc),
                          child: _MiniCoffeeCup(points: coffeeData.points),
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
          border: Border.all(
            color: Colors.amber.withValues(alpha: 0.3),
            width: 1.5,
          ),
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

  Widget _buildLatteArtView() {
    return Container(
      color: const Color(0xFF2E1A11),
      child: Column(
        children: [
          const SizedBox(height: 16),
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
            _isViewing ? '喝掉它，或是將它留在桌上' : '用手指輕輕繪製，奶泡將絲滑流動',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),

          const Spacer(),

          Center(
            child: Container(
              width: math.min(MediaQuery.sizeOf(context).width - 40, 260),
              height: math.min(MediaQuery.sizeOf(context).width - 40, 260),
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
                    color: Colors.black.withValues(alpha: 0.8),
                    blurRadius: 30,
                    offset: const Offset(0, 15),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: AnimatedBuilder(
                  animation: _drinkAnimController,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: _liquidScaleAnimation.value,
                      child: Opacity(
                        opacity: _liquidOpacityAnimation.value,
                        child: child,
                      ),
                    );
                  },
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
                        onPanUpdate: (_isDrawing && !_isDrinkingProcess)
                            ? (details) => _drawController.addPoint(
                                details.localPosition,
                              )
                            : null,
                        onPanEnd: (_isDrawing && !_isDrinkingProcess)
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
                              size: const Size(
                                double.infinity,
                                double.infinity,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const Spacer(),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_isDrawing)
                  OutlinedButton.icon(
                    onPressed: _isDrinkingProcess
                        ? null
                        : _drawController.clear,
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    label: const Text(
                      '重拉',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: _isDrinkingProcess || _isLeavingProcess
                      ? null
                      : () => _drinkCoffee(_isDrawing),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown.shade700,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.local_drink),
                  label: const Text('自己喝掉'),
                ),
                if (_isDrawing)
                  ElevatedButton.icon(
                    onPressed: (_isDrinkingProcess || _isLeavingProcess)
                        ? null
                        : _leaveCoffee,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber.shade700,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.share),
                    label: const Text('留在吧台'),
                  ),
                if (_isViewing)
                  OutlinedButton.icon(
                    onPressed: _isDrinkingProcess
                        ? null
                        : () => setState(() {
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
// 內部資料結構
// ==========================================
class _CoffeeData {
  final DocumentSnapshot doc;
  final List<Offset?> points;
  const _CoffeeData({required this.doc, required this.points});
}

// ==========================================
// ☕ 迷你咖啡杯 Widget
// ==========================================
class _MiniCoffeeCup extends StatelessWidget {
  final List<Offset?> points;

  const _MiniCoffeeCup({required this.points});

  @override
  Widget build(BuildContext context) {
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
                  color: Colors.black.withValues(alpha: 0.6),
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
                    painter: MiniLatteArtPainter(points: points),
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

    Paint foamBasePaint = Paint()
      ..color = const Color(0xFFFFF8E1).withValues(alpha: 0.6)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0);

    Paint foamCorePaint = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.95)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8);

    Offset? lastPoint;

    for (int i = 0; i < points.length; i++) {
      final currentPoint = points[i];

      if (currentPoint == null) {
        lastPoint = null;
        continue;
      }

      if (lastPoint != null) {
        final double dx = currentPoint.dx - lastPoint.dx;
        final double dy = currentPoint.dy - lastPoint.dy;

        final double angle = math.atan2(dy, dx);
        final double distance = math.sqrt(dx * dx + dy * dy);

        double unitWidth = 12.0;
        double unitLength = distance * 1.2;
        unitLength = unitLength.clamp(unitWidth * 1.0, unitWidth * 2.5);

        canvas.save();
        canvas.translate(currentPoint.dx, currentPoint.dy);
        canvas.rotate(angle);

        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(0, 0),
            width: unitLength,
            height: unitWidth * 1.1,
          ),
          foamBasePaint,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(0, 0),
            width: unitLength * 0.8,
            height: unitWidth * 0.7,
          ),
          foamCorePaint,
        );

        canvas.restore();
      } else {
        canvas.drawCircle(currentPoint, 7.0, foamBasePaint);
        canvas.drawCircle(currentPoint, 4.0, foamCorePaint);
      }

      lastPoint = currentPoint;
    }
  }

  @override
  bool shouldRepaint(covariant LatteArtPainter oldDelegate) {
    return true;
  }
}

// ==========================================
// 🖌️ 迷你拉花繪圖引擎
// ==========================================
class MiniLatteArtPainter extends CustomPainter {
  final List<Offset?> points;

  const MiniLatteArtPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    canvas.scale(41.0 / 268.0, 14.0 / 268.0);

    final Paint paint = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.88)
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final Path path = Path();
    bool penDown = false;

    for (final point in points) {
      if (point == null) {
        penDown = false;
        continue;
      }
      if (!penDown) {
        path.moveTo(point.dx, point.dy);
        penDown = true;
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant MiniLatteArtPainter oldDelegate) {
    return oldDelegate.points != points;
  }
}
