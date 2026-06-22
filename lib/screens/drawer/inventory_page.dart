// lib/screens/drawer/inventory_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  bool _isLoading = true;
  List<MapEntry<String, int>> _inventoryItems = [];
  int? _selectedIndex;

  // 遊戲感色彩配置
  final Color _bgColor = const Color(0xFF2C1E16); // 深褐木質底色
  final Color _panelColor = const Color(0xFF3E2723); // 面板底色
  final Color _slotColor = const Color(0xFF20130A); // 空格底色
  final Color _goldColor = const Color(0xFFD4AF37); // 燙金色
  final Color _textColor = const Color(0xFFF1E2C3); // 羊皮紙文字色

  @override
  void initState() {
    super.initState();
    _fetchInventoryOnce();
  }

  // 🌟 只在進入畫面時讀取一次，絕對不使用 Stream 以節省 Firebase 讀取次數
  Future<void> _fetchInventoryOnce() async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        final invMap = data['inventory'] as Map<String, dynamic>? ?? {};

        List<MapEntry<String, int>> loadedItems = [];
        invMap.forEach((key, value) {
          int qty = (value as num).toInt();
          if (qty > 0) {
            loadedItems.add(MapEntry(key, qty));
          }
        });

        if (mounted) {
          setState(() {
            _inventoryItems = loadedItems;
            if (_inventoryItems.isNotEmpty) {
              _selectedIndex = 0; // 預設選中第一個物品
            }
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      print('載入背包失敗: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        elevation: 0,
        iconTheme: IconThemeData(color: _goldColor),
        title: Text(
          '背包',
          style: TextStyle(
            color: _goldColor,
            fontSize: 26,
            fontWeight: FontWeight.bold,
            fontFamily: 'serif', // 帶入復古襯線字體感
            letterSpacing: 2,
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: _goldColor))
          : Column(
              children: [
                // 🌟 上半部：背包格子區 (Grid)
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _panelColor,
                      border: Border.all(
                        color: _goldColor.withOpacity(0.5),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.5),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: _buildGrid(),
                  ),
                ),
                // 分隔線
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Divider(
                    color: _goldColor.withOpacity(0.5),
                    thickness: 2,
                  ),
                ),
                // 🌟 下半部：道具詳細資訊區 (Details)
                Expanded(flex: 4, child: _buildDetailPanel()),
              ],
            ),
    );
  }

  // 背包網格渲染
  Widget _buildGrid() {
    // 預設產生 25 個格子 (5x5) 填滿版面
    const int totalSlots = 25;

    return GridView.builder(
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: totalSlots,
      itemBuilder: (context, index) {
        bool hasItem = index < _inventoryItems.length;
        bool isSelected = _selectedIndex == index;

        return GestureDetector(
          onTap: () {
            if (hasItem) {
              setState(() => _selectedIndex = index);
            }
          },
          child: Container(
            decoration: BoxDecoration(
              color: _slotColor,
              border: Border.all(
                color: isSelected ? _goldColor : Colors.black87,
                width: isSelected ? 3.0 : 1.5,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: _goldColor.withOpacity(0.6),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.8),
                        blurRadius: 4,
                      ),
                    ],
            ),
            child: hasItem ? _buildItemSlot(_inventoryItems[index]) : null,
          ),
        );
      },
    );
  }

  // 渲染單一格子內的道具與數量
  Widget _buildItemSlot(MapEntry<String, int> itemData) {
    final def = InventoryDictionary.get(itemData.key);
    final int qty = itemData.value;

    return Stack(
      children: [
        // 道具圖片 (自動覆蓋滿版)
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(4.0),
            child: Image.asset(
              def.imagePath,
              fit: BoxFit.cover,
              errorBuilder: (ctx, err, stack) =>
                  Icon(Icons.broken_image, color: _goldColor.withOpacity(0.5)),
            ),
          ),
        ),
        // 數量標籤 (大於 1 才顯示)
        if (qty > 1)
          Positioned(
            right: 4,
            bottom: 2,
            // 使用 ConstrainedBox 來正確限制最大寬度
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 35, // 限制最大寬度為 35，防止數字太長擠壓到格子中心
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown, // 當字串過長時自動縮小，絕不超出框框
                alignment: Alignment.centerRight,
                child: Text(
                  'x$qty',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    shadows: [
                      Shadow(
                        color: Colors.black,
                        blurRadius: 4,
                        offset: Offset(1, 1),
                      ),
                      Shadow(
                        color: Colors.black,
                        blurRadius: 4,
                        offset: Offset(-1, -1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // 下半部資訊面板
  Widget _buildDetailPanel() {
    if (_selectedIndex == null || _selectedIndex! >= _inventoryItems.length) {
      return Center(
        child: Text(
          '未選擇物品',
          style: TextStyle(color: _textColor.withOpacity(0.5), fontSize: 18),
        ),
      );
    }

    final itemData = _inventoryItems[_selectedIndex!];
    final def = InventoryDictionary.get(itemData.key);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _goldColor.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 左側：大圖預覽
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: _slotColor,
              border: Border.all(color: _goldColor, width: 2),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 8),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                def.imagePath,
                fit: BoxFit.cover,
                errorBuilder: (ctx, err, stack) => Icon(
                  Icons.broken_image,
                  size: 48,
                  color: _goldColor.withOpacity(0.5),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // 右側：文字敘述
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  def.nameEn,
                  style: TextStyle(
                    color: _goldColor,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'serif',
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  def.nameZh,
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Text(
                      def.description,
                      style: TextStyle(
                        color: _textColor.withOpacity(0.8),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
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
