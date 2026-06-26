// lib/screens/drawer/inventory_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import '../../materials/avatar_info.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  bool _isLoading = true;

  List<MapEntry<String, int>> _materialItems = [];
  List<MapEntry<String, int>> _usableItems = [];
  List<MapEntry<String, List<int>>> _memoryItems = [];

  // 用來記錄玩家已經合成過哪些英靈
  List<String> _unlockedAvatars = [];

  int _currentTab = 0;
  int? _selectedMaterialIndex;
  int? _selectedItemIndex;
  int? _selectedMemoryIndex;

  final Color _bgColor = const Color(0xFF2C1E16);
  final Color _panelColor = const Color(0xFF3E2723);
  final Color _slotColor = const Color(0xFF20130A);
  final Color _goldColor = const Color(0xFFD4AF37);
  final Color _textColor = const Color(0xFFF1E2C3);

  @override
  void initState() {
    super.initState();
    _fetchInventoryOnce();
  }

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

        // 🌟 2. 順便讀取玩家已解鎖的英靈清單 (不增加額外 Read 次數)
        final avatarsList = data['avatars'] as List<dynamic>? ?? [];

        List<MapEntry<String, int>> loadedMats = [];
        List<MapEntry<String, int>> loadedItems = [];
        List<MapEntry<String, List<int>>> loadedMems = [];
        List<String> loadedAvatars = avatarsList
            .map((e) => e.toString().replaceFirst('[selected]', ''))
            .toList();

        invMap.forEach((key, value) {
          if (key.startsWith('[avatar_memory]')) {
            String avatarId = key.replaceFirst('[avatar_memory]', '');
            if (value is List) {
              List<int> frags = List<int>.from(value);
              if (frags.isNotEmpty) {
                loadedMems.add(MapEntry(avatarId, frags));
              }
            }
          } else if (key.startsWith('[item]')) {
            // 🌟 獨立分流 [item] 開頭的道具
            if (value is num) {
              int qty = value.toInt();
              if (qty > 0) {
                loadedItems.add(MapEntry(key, qty));
              }
            }
          } else {
            if (value is num) {
              int qty = value.toInt();
              if (qty > 0) {
                loadedMats.add(MapEntry(key, qty));
              }
            }
          }
        });

        if (mounted) {
          setState(() {
            _materialItems = loadedMats;
            _usableItems = loadedItems;
            _memoryItems = loadedMems;
            _unlockedAvatars = loadedAvatars; // 儲存已解鎖狀態

            if (_materialItems.isNotEmpty) _selectedMaterialIndex = 0;
            if (_usableItems.isNotEmpty) _selectedItemIndex = 0;
            if (_memoryItems.isNotEmpty) _selectedMemoryIndex = 0;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('載入背包失敗: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 🌟 3. 新增合成投影的方法
  Future<void> _synthesizeAvatar(String avatarId) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    try {
      // 寫入 Firebase (利用 arrayUnion 防止重複並減少讀取)
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'avatars': FieldValue.arrayUnion([avatarId]),
      });

      // 成功後直接更新本地端狀態，讓按鈕消失
      setState(() {
        _unlockedAvatars.add(avatarId);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('合成成功！英靈已覺醒，可前往個人主頁查看。'),
            backgroundColor: Colors.cyan,
          ),
        );
      }
    } catch (e) {
      // 萬一玩家完全沒有 'avatars' 陣列，則建立一個
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'avatars': FieldValue.arrayUnion([avatarId]),
      }, SetOptions(merge: true));

      setState(() {
        _unlockedAvatars.add(avatarId);
      });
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
            fontFamily: 'serif',
            letterSpacing: 2,
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: _goldColor))
          : Column(
              children: [
                _buildTabs(),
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Divider(
                    color: _goldColor.withOpacity(0.5),
                    thickness: 2,
                  ),
                ),
                Expanded(flex: 4, child: _buildDetailPanel()),
              ],
            ),
    );
  }

  Widget _buildTabs() {
    return Align(
      alignment: AlignmentGeometry.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              _buildTabItem('素材', 0),
              const SizedBox(width: 12),
              _buildTabItem('道具', 1),
              const SizedBox(width: 12),
              _buildTabItem('記憶殘片', 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabItem(String title, int tabIndex) {
    bool isSelected = _currentTab == tabIndex;
    return GestureDetector(
      onTap: () => setState(() => _currentTab = tabIndex),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _goldColor : _slotColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _goldColor),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.black : _goldColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildGrid() {
    const int totalSlots = 25;

    // 🌟 根據分頁決定數量
    int itemCount = 0;
    if (_currentTab == 0) itemCount = _materialItems.length;
    if (_currentTab == 1) itemCount = _usableItems.length;
    if (_currentTab == 2) itemCount = _memoryItems.length;

    return GridView.builder(
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: totalSlots,
      itemBuilder: (context, index) {
        bool hasItem = index < itemCount;

        // 判斷選取狀態
        bool isSelected = false;
        if (_currentTab == 0) isSelected = (_selectedMaterialIndex == index);
        if (_currentTab == 1) isSelected = (_selectedItemIndex == index);
        if (_currentTab == 2) isSelected = (_selectedMemoryIndex == index);

        return GestureDetector(
          onTap: () {
            if (hasItem) {
              setState(() {
                if (_currentTab == 0) _selectedMaterialIndex = index;
                if (_currentTab == 1) _selectedItemIndex = index;
                if (_currentTab == 2) _selectedMemoryIndex = index;
              });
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
            child: hasItem ? _buildActiveSlot(index) : null,
          ),
        );
      },
    );
  }

  // 🌟 將格子的渲染集中管理
  Widget _buildActiveSlot(int index) {
    if (_currentTab == 0) return _buildGeneralItemSlot(_materialItems[index]);
    if (_currentTab == 1) return _buildGeneralItemSlot(_usableItems[index]);
    return _buildMemorySlot(_memoryItems[index]);
  }

  // 🌟 原 _buildMaterialSlot 改名為 _buildGeneralItemSlot (素材與道具共用)
  Widget _buildGeneralItemSlot(MapEntry<String, int> itemData) {
    final def = InventoryDictionary.get(itemData.key);
    final int qty = itemData.value;

    return Stack(
      children: [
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
        if (qty > 1)
          Positioned(
            right: 4,
            bottom: 2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 35),
              child: FittedBox(
                fit: BoxFit.scaleDown,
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
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMemorySlot(MapEntry<String, List<int>> itemData) {
    final def = AvatarDictionary.get(itemData.key);
    final int collectedCount = itemData.value.length;
    final bool isComplete = collectedCount >= 50; // 🌟 判斷是否集滿

    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(4.0),
            child: Image.asset(
              def.imagePath,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
        ),
        // 🌟 集滿 50 個就不再顯示裂痕
        if (!isComplete)
          Positioned.fill(
            child: CustomPaint(painter: _CrackPainter(def.color)),
          ),

        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: Colors.black87,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              isComplete ? '已集齊' : '$collectedCount / 50', // 🌟 集滿時顯示專屬文字
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isComplete ? Colors.amberAccent : def.color,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailPanel() {
    // 1. 素材面板
    if (_currentTab == 0) {
      if (_selectedMaterialIndex == null ||
          _selectedMaterialIndex! >= _materialItems.length) {
        return _emptyDetail();
      }
      final itemData = _materialItems[_selectedMaterialIndex!];
      final def = InventoryDictionary.get(itemData.key);
      return _detailLayout(
        def.nameEn,
        def.nameZh,
        def.description,
        def.imagePath,
        null,
      );
    }

    // 道具面板
    if (_currentTab == 1) {
      if (_selectedItemIndex == null ||
          _selectedItemIndex! >= _usableItems.length) {
        return _emptyDetail();
      }
      final itemData = _usableItems[_selectedItemIndex!];
      final def = InventoryDictionary.get(itemData.key);
      return _detailLayout(
        def.nameEn,
        def.nameZh,
        def.description,
        def.imagePath,
        null,
      );
    }

    // 3. 記憶殘片面板
    if (_selectedMemoryIndex == null ||
        _selectedMemoryIndex! >= _memoryItems.length) {
      return _emptyDetail();
    }

    final itemData = _memoryItems[_selectedMemoryIndex!];
    final def = AvatarDictionary.get(itemData.key);
    final bool isComplete = itemData.value.length >= 50;
    final bool isSynthesized = _unlockedAvatars.contains(def.id);

    // 動態按鈕區塊
    Widget actionButtons = Padding(
      padding: const EdgeInsets.only(top: 12.0),
      child: Wrap(
        spacing: 10.0,
        runSpacing: 10.0,
        children: [
          ElevatedButton.icon(
            icon: const Icon(
              Icons.menu_book_rounded,
              color: Colors.black,
              size: 18,
            ),
            label: const Text(
              '閱讀記憶',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: def.color,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => _showMemoryReader(def, itemData.value),
          ),

          // 條件達成：已集滿 50 碎片 且 還沒合成過，才顯示「合成投影」按鈕
          if (isComplete && !isSynthesized)
            ElevatedButton.icon(
              icon: const Icon(
                Icons.auto_fix_high_rounded,
                color: Colors.black,
                size: 18,
              ),
              label: const Text(
                '合成投影',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amberAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => _synthesizeAvatar(def.id),
            ),
        ],
      ),
    );

    return _detailLayout(
      def.nameEn,
      def.nameZh,
      def.description,
      def.imagePath,
      actionButtons,
      effectColor: isComplete ? null : def.color,
    );
  }

  Widget _emptyDetail() {
    return Center(
      child: Text(
        '未選擇物品',
        style: TextStyle(color: _textColor.withOpacity(0.5), fontSize: 18),
      ),
    );
  }

  Widget _detailLayout(
    String nameEn,
    String nameZh,
    String desc,
    String imagePath,
    Widget? extraAction, {
    Color? effectColor,
  }) {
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
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    imagePath,
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                  ),
                  if (effectColor != null)
                    CustomPaint(painter: _CrackPainter(effectColor)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    nameEn,
                    maxLines: 1,
                    style: TextStyle(
                      color: _goldColor,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'serif',
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  nameZh,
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
                      desc,
                      style: TextStyle(
                        color: _textColor.withOpacity(0.8),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
                if (extraAction != null) extraAction,
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showMemoryReader(AvatarInfoDef def, List<int> collectedFrags) {
    List<int> sortedFrags = List.from(collectedFrags)..sort();

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: const Color(0xFF161816),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(14),
                  ),
                  border: Border(
                    bottom: BorderSide(color: def.color.withOpacity(0.3)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_stories_rounded, color: def.color),
                    const SizedBox(width: 12),
                    Text(
                      '已還原記憶 (${sortedFrags.length}/50)',
                      style: TextStyle(
                        color: def.color,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.grey),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  physics: const BouncingScrollPhysics(),
                  itemCount: sortedFrags.length,
                  itemBuilder: (context, i) {
                    int fragIndex = sortedFrags[i];
                    final fragDef = def.fragments.firstWhere(
                      (f) => f.index == fragIndex,
                      orElse: () => def.fragments.first,
                    );

                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(8),
                        border: Border(
                          left: BorderSide(color: def.color, width: 4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '殘片 #$fragIndex',
                            style: TextStyle(
                              color: def.color,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            fragDef.content,
                            style: const TextStyle(
                              color: Colors.white70,
                              height: 1.6,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CrackPainter extends CustomPainter {
  final Color effectColor;

  _CrackPainter(this.effectColor);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = effectColor.withOpacity(0.7)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(size.width * 0.1, 0);
    path.lineTo(size.width * 0.3, size.height * 0.3);
    path.lineTo(size.width * 0.2, size.height * 0.5);
    path.lineTo(size.width * 0.5, size.height * 0.8);
    path.lineTo(size.width * 0.4, size.height);

    path.moveTo(size.width * 0.3, size.height * 0.3);
    path.lineTo(size.width * 0.8, size.height * 0.4);
    path.lineTo(size.width, size.height * 0.6);

    canvas.drawShadow(path, effectColor, 4, false);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
