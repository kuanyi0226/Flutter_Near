// lib/screens/drawer/inventory_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import '../../materials/avatar_info.dart';
import '../../materials/app_colors.dart';
import '../../widgets/stamp_book_widget.dart';

class _InventoryImageFallback extends StatelessWidget {
  const _InventoryImageFallback();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.backgroundDark,
      child: Center(
        child: Icon(Icons.widgets_rounded, color: AppColors.bodyText, size: 34),
      ),
    );
  }
}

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

  // 玩家目前已擁有的守護神 ID。
  final Set<String> _ownedGuardianIds = <String>{};
  bool _isSummoningGuardian = false;

  int _currentTab = 0;
  int? _selectedMaterialIndex;
  int? _selectedItemIndex;
  int? _selectedMemoryIndex;

  @override
  void initState() {
    super.initState();
    _fetchInventoryOnce();
  }

  Future<void> _fetchInventoryOnce() async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    try {
      final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
      final guardianListRef = userRef
          .collection('guardian')
          .doc('guardian_list');

      final snapshots = await Future.wait([
        userRef.get(),
        guardianListRef.get(),
      ]);

      final doc = snapshots[0] as DocumentSnapshot<Map<String, dynamic>>;
      final guardianListDoc =
          snapshots[1] as DocumentSnapshot<Map<String, dynamic>>;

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

        final loadedGuardianIds =
            List<String>.from(
                  guardianListDoc.data()?['guardian_ids'] as List? ??
                      const <String>[],
                )
                .map(_normalizeGuardianId)
                .where((id) => id.isNotEmpty)
                .toSet()
                .toList(growable: false);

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
            _ownedGuardianIds
              ..clear()
              ..addAll(loadedGuardianIds);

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
          SnackBar(
            content: const Text(
              '合成成功！英靈已覺醒，可前往個人主頁查看。',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppColors.primaryBlue,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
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

  static const String _guardianSummonPrefix = '[item]guardian_summon_';
  static const String _selectedGuardianPrefix = '[selected]';

  String _normalizeGuardianId(String rawId) {
    final trimmed = rawId.trim();

    if (trimmed.startsWith(_selectedGuardianPrefix)) {
      return trimmed.substring(_selectedGuardianPrefix.length).trim();
    }

    return trimmed;
  }

  String? _guardianIdFromSummonItem(String itemId) {
    if (!itemId.startsWith(_guardianSummonPrefix)) return null;

    final guardianId = itemId.substring(_guardianSummonPrefix.length).trim();
    return guardianId.isEmpty ? null : guardianId;
  }

  Future<void> _summonGuardian({
    required String summonItemId,
    required String guardianId,
  }) async {
    final normalizedGuardianId = _normalizeGuardianId(guardianId);

    if (_isSummoningGuardian ||
        _ownedGuardianIds.contains(normalizedGuardianId)) {
      return;
    }

    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    setState(() => _isSummoningGuardian = true);

    final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
    final guardianListRef = userRef.collection('guardian').doc('guardian_list');

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final userSnapshot = await transaction.get(userRef);
        final guardianSnapshot = await transaction.get(guardianListRef);

        if (!userSnapshot.exists) {
          throw Exception('找不到使用者資料');
        }

        final inventory = Map<String, dynamic>.from(
          userSnapshot.data()?['inventory'] as Map? ??
              const <String, dynamic>{},
        );
        final currentAmount = (inventory[summonItemId] as num?)?.toInt() ?? 0;

        if (currentAmount <= 0) {
          throw Exception('迎神契數量不足');
        }

        final guardianIds = List<String>.from(
          guardianSnapshot.data()?['guardian_ids'] as List? ?? const <String>[],
        );

        final alreadyOwned = guardianIds
            .map(_normalizeGuardianId)
            .any((id) => id == normalizedGuardianId);

        if (alreadyOwned) {
          throw Exception('已經擁有此守護神');
        }

        if (currentAmount == 1) {
          inventory.remove(summonItemId);
        } else {
          inventory[summonItemId] = currentAmount - 1;
        }

        guardianIds.add(normalizedGuardianId);

        transaction.set(userRef, {
          'inventory': inventory,
        }, SetOptions(merge: true));

        transaction.set(guardianListRef, {
          'guardian_ids': guardianIds,
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

      if (!mounted) return;

      setState(() {
        _ownedGuardianIds.add(normalizedGuardianId);

        final index = _usableItems.indexWhere(
          (entry) => entry.key == summonItemId,
        );
        if (index >= 0) {
          final current = _usableItems[index].value;
          if (current <= 1) {
            _usableItems.removeAt(index);
            if (_usableItems.isEmpty) {
              _selectedItemIndex = null;
            } else if ((_selectedItemIndex ?? 0) >= _usableItems.length) {
              _selectedItemIndex = _usableItems.length - 1;
            }
          } else {
            _usableItems[index] = MapEntry(summonItemId, current - 1);
          }
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            '迎神成功！守護神已加入你的守護神列表。',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppColors.primaryBlue,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSummoningGuardian = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.titleText),
        title: const Text(
          '背包',
          style: TextStyle(
            color: AppColors.titleText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StampBookWidget(),
                ),
              );
            },
            icon: const Icon(
              Icons.auto_stories_rounded,
              color: Color(0xFFD7B56D),
              size: 20,
            ),
            label: const Text(
              '紀念章冊',
              style: TextStyle(
                color: Color(0xFFD7B56D),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.primaryBlue,
                ),
              ),
            )
          : Column(
              children: [
                _buildTabs(),
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 20, // 💡 符合橫向 20 邊距規範
                      vertical: 8,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.cardBackground, // 💡 修改為卡片表面材質色
                      border: Border.all(
                        color: AppColors.primaryBlue.withOpacity(
                          0.15,
                        ), // 💡 採用細緻低干擾暗邊框
                        width: 1.0,
                      ),
                      borderRadius: BorderRadius.circular(
                        20.0,
                      ), // 💡 依據設計規範大容器統一使用 20.0 圓角
                      boxShadow: const [
                        BoxShadow(
                          color: AppColors.softShadow,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: _buildGrid(),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                  child: Divider(
                    color: Colors.white10, // 💡 改為極致暗邊界分割線
                    thickness: 1,
                  ),
                ),
                Expanded(flex: 4, child: _buildDetailPanel()),
              ],
            ),
    );
  }

  Widget _buildTabs() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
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
          color: isSelected
              ? AppColors.primaryBlue
              : AppColors.backgroundDark, // 💡 選中套用主要科技藍
          borderRadius: BorderRadius.circular(20.0), // 💡 統一使用 20.0 圓角
          border: Border.all(
            color: isSelected
                ? AppColors.primaryBlue
                : AppColors.primaryBlue.withOpacity(0.3),
            width: 1.0,
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected
                ? AppColors.backgroundDark
                : AppColors.titleText, // 💡 高對比反白文字
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildGrid() {
    const int totalSlots = 25;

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
              color: AppColors.backgroundDark, // 💡 格子背景採用深色
              borderRadius: BorderRadius.circular(12.0), // 💡 溫馨微圓角
              border: Border.all(
                color: isSelected
                    ? AppColors.primaryBlue
                    : Colors.white10, // 💡 選中時閃爍主要科技藍邊框
                width: isSelected ? 2.5 : 1.0,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.glowShadow, // 💡 加入設計規範科技藍微光
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11.0),
              child: hasItem ? _buildActiveSlot(index) : null,
            ),
          ),
        );
      },
    );
  }

  Widget _buildActiveSlot(int index) {
    if (_currentTab == 0) return _buildGeneralItemSlot(_materialItems[index]);
    if (_currentTab == 1) return _buildGeneralItemSlot(_usableItems[index]);
    return _buildMemorySlot(_memoryItems[index]);
  }

  Widget _buildGeneralItemSlot(MapEntry<String, int> itemData) {
    final def = InventoryDictionary.get(itemData.key);
    final int qty = itemData.value;

    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(6.0),
            child: def.imagePath.isEmpty
                ? const _InventoryImageFallback()
                : Image.asset(
                    def.imagePath,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const _InventoryImageFallback(),
                  ),
          ),
        ),
        if (qty > 1)
          Positioned(
            right: 6,
            bottom: 4,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 35),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  'x$qty',
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    shadows: [
                      Shadow(
                        color: AppColors.backgroundDark,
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
    final bool isComplete = collectedCount >= 50;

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
        if (!isComplete)
          Positioned.fill(
            child: CustomPaint(painter: _CrackPainter(def.color)),
          ),

        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: Colors.black, // 💡 精緻高透暗底
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              isComplete ? '已集齊' : '$collectedCount / 50',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isComplete ? AppColors.textTitle : AppColors.accentPink,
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

    if (_currentTab == 1) {
      if (_selectedItemIndex == null ||
          _selectedItemIndex! >= _usableItems.length) {
        return _emptyDetail();
      }
      final itemData = _usableItems[_selectedItemIndex!];
      final def = InventoryDictionary.get(itemData.key);
      final guardianId = _guardianIdFromSummonItem(itemData.key);
      final normalizedGuardianId = guardianId == null
          ? null
          : _normalizeGuardianId(guardianId);
      final canSummonGuardian =
          normalizedGuardianId != null &&
          !_ownedGuardianIds.contains(normalizedGuardianId);

      Widget? actionButton;
      if (canSummonGuardian) {
        actionButton = Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.glowShadow,
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                onPressed: _isSummoningGuardian
                    ? null
                    : () => _summonGuardian(
                        summonItemId: itemData.key,
                        guardianId: normalizedGuardianId,
                      ),
                icon: _isSummoningGuardian
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.backgroundDark,
                        ),
                      )
                    : const Icon(Icons.temple_buddhist_rounded, size: 16),
                label: Text(
                  _isSummoningGuardian ? '迎神中' : '迎神',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: AppColors.backgroundDark,
                  disabledBackgroundColor: AppColors.primaryBlue.withOpacity(
                    0.45,
                  ),
                  disabledForegroundColor: AppColors.backgroundDark.withOpacity(
                    0.7,
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return _detailLayout(
        def.nameEn,
        def.nameZh,
        def.description,
        def.imagePath,
        actionButton,
      );
    }

    if (_selectedMemoryIndex == null ||
        _selectedMemoryIndex! >= _memoryItems.length) {
      return _emptyDetail();
    }

    final itemData = _memoryItems[_selectedMemoryIndex!];
    final def = AvatarDictionary.get(itemData.key);
    final bool isComplete = itemData.value.length >= 50;
    final bool isSynthesized = _unlockedAvatars.contains(def.id);

    Widget actionButtons = Padding(
      padding: const EdgeInsets.only(top: 12.0),
      child: Wrap(
        spacing: 10.0,
        runSpacing: 10.0,
        children: [
          ElevatedButton.icon(
            icon: const Icon(
              Icons.menu_book_rounded,
              color: AppColors.backgroundDark, // 💡 反白
              size: 16,
            ),
            label: const Text(
              '閱讀記憶',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue, // 💡 閱讀記憶改用主要科技藍
              foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.0), // 💡 採用 16.0 圓角
              ),
            ),
            onPressed: () => _showMemoryReader(def, itemData.value),
          ),

          if (isComplete && !isSynthesized)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16.0),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.glowShadow, // 💡 合成按鈕套用微光特效
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: const Text(
                  '合成投影',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      AppColors.accentPink, // 💡 合成投影改用代表溫馨人情味的互動粉橘
                  foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16.0), // 💡 採用 16.0 圓角
                  ),
                ),
                onPressed: () => _synthesizeAvatar(def.id),
              ),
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
        style: TextStyle(
          color: AppColors.bodyText.withOpacity(0.5),
          fontSize: 16,
        ),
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
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 24), // 💡 符合標準 20 邊距規範
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground, // 💡 修改為卡片表面材質色
        borderRadius: BorderRadius.circular(20.0), // 💡 採用大卡片統一 20.0 圓角
        border: Border.all(color: Colors.white10, width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              color: AppColors.backgroundDark, // 💡 內部展示格改用深背景
              border: Border.all(color: Colors.white10, width: 1),
              borderRadius: BorderRadius.circular(14.0),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13.0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imagePath.isNotEmpty)
                    Image.asset(
                      imagePath,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      errorBuilder: (context, error, stackTrace) =>
                          const _InventoryImageFallback(),
                    )
                  else
                    const _InventoryImageFallback(),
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
                    style: const TextStyle(
                      color: AppColors.primaryBlue, // 💡 英文主名改用主要科技藍
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  nameZh,
                  style: const TextStyle(
                    color: AppColors.titleText, // 💡 中文名稱改用珍珠白
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Text(
                      desc,
                      style: const TextStyle(
                        color: AppColors.bodyText, // 💡 描述內文採用內文灰
                        fontSize: 13,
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
          backgroundColor: AppColors.cardBackground, // 💡 對話框全面改用表面材質色
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.0), // 💡 統一使用 20.0 圓角
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: Colors.black, // 💡 低調暗化頂欄
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20.0),
                  ),
                  border: Border(
                    bottom: BorderSide(color: def.color.withOpacity(0.2)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      color: def.color,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '已還原記憶 (${sortedFrags.length}/50)',
                      style: TextStyle(
                        color: def.color,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.bodyText,
                      ),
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
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundDark, // 💡 記憶塊內層改用深背景增加層次
                        borderRadius: BorderRadius.circular(12.0),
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
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            fragDef.content,
                            style: const TextStyle(
                              color: AppColors.titleText, // 💡 殘片文字改用標題珍珠白提升易讀性
                              height: 1.5,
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
      ..color = effectColor.withOpacity(0.6)
      ..strokeWidth = 1.2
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
