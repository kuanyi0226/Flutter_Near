// lib/screens/drawer/inventory_page.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import '../../materials/avatar_info.dart';
import '../../materials/app_colors.dart';
import '../../classes/artifact.dart';
import '../../services/station/radio_service.dart';
import '../../widgets/turntable_widget.dart';
import '../../widgets/stamp_book_widget.dart';

class _InventoryImageFallback extends StatelessWidget {
  final IconData icon;

  const _InventoryImageFallback({this.icon = Icons.widgets_rounded});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.backgroundDark,
      child: Center(child: Icon(icon, color: AppColors.bodyText, size: 34)),
    );
  }
}

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  static const String _gramophoneInventoryKey = '[item]old_world_gramophone';

  final RadioService _radioService = RadioService();

  bool _isLoading = true;

  List<MapEntry<String, int>> _materialItems = [];
  List<MapEntry<String, int>> _usableItems = [];
  List<MapEntry<String, int>> _collectableItems = [];
  List<MapEntry<String, List<int>>> _memoryItems = [];

  /// inventoryKey -> cached / fetched artifact.
  Map<String, CraftedArtifact> _artifactByInventoryKey = {};

  // 用來記錄玩家已經合成過哪些英靈
  List<String> _unlockedAvatars = [];

  // 玩家目前已擁有的守護神 ID。
  final Set<String> _ownedGuardianIds = <String>{};
  bool _isSummoningGuardian = false;

  int _currentTab = 0;
  int? _selectedMaterialIndex;
  int? _selectedItemIndex;
  int? _selectedCollectableIndex;
  int? _selectedMemoryIndex;

  @override
  void initState() {
    super.initState();
    _fetchInventoryOnce();
  }

  @override
  void dispose() {
    unawaited(_radioService.disposeStudioAudio());
    super.dispose();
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
        List<MapEntry<String, int>> loadedCollectables = [];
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
          } else if (key.startsWith(CollectableRef.inventoryPrefix)) {
            // 玩家製作品 / 收藏品。Artifact-backed 的資料稍後 Local-first 查詢。
            if (value is num) {
              final qty = value.toInt();
              if (qty > 0) {
                loadedCollectables.add(MapEntry(key, qty));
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

        final artifactByInventoryKey = await _loadArtifactsForCollectables(
          loadedCollectables,
        );

        if (mounted) {
          setState(() {
            _materialItems = loadedMats;
            _usableItems = loadedItems;
            _collectableItems = loadedCollectables;
            _artifactByInventoryKey = artifactByInventoryKey;
            _memoryItems = loadedMems;
            _unlockedAvatars = loadedAvatars; // 儲存已解鎖狀態
            _ownedGuardianIds
              ..clear()
              ..addAll(loadedGuardianIds);

            if (_materialItems.isNotEmpty) _selectedMaterialIndex = 0;
            if (_usableItems.isNotEmpty) _selectedItemIndex = 0;
            if (_collectableItems.isNotEmpty) _selectedCollectableIndex = 0;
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

  Future<Map<String, CraftedArtifact>> _loadArtifactsForCollectables(
    List<MapEntry<String, int>> collectables,
  ) async {
    final refs = collectables
        .map((entry) => CollectableRef.parse(entry.key))
        .where((ref) => ref.isArtifactBacked)
        .toList(growable: false);

    if (refs.isEmpty) return <String, CraftedArtifact>{};

    final artifactIds = refs
        .map((ref) => ref.artifactId!)
        .toSet()
        .toList(growable: false);

    try {
      final byId = await _radioService.getArtifacts(artifactIds);
      final result = <String, CraftedArtifact>{};

      for (final ref in refs) {
        final artifact = byId[ref.artifactId];
        if (artifact != null) {
          result[ref.inventoryKey] = artifact;
        }
      }

      return result;
    } catch (e) {
      debugPrint('載入收藏品 artifact 失敗: $e');
      return <String, CraftedArtifact>{};
    }
  }

  Future<void> _openTurntable() async {
    final vinylArtifactIds = _collectableItems
        .map((entry) => CollectableRef.parse(entry.key))
        .where((ref) => ref.isArtifactBacked && ref.craftType == 'vinyl')
        .map((ref) => ref.artifactId!)
        .toSet()
        .toList(growable: false);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.72),
      builder: (_) => TurntableWidget(
        vinylArtifactIds: vinylArtifactIds,
        radioService: _radioService,
      ),
    );
  }

  Widget _buildTurntableActionButton() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ElevatedButton.icon(
          onPressed: _openTurntable,
          icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
          label: const Text(
            '播放音樂',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: AppColors.backgroundDark,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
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

        // inventory 是巢狀 map；使用 merge 會保留被 remove 的舊 key。
        // 這裡已確認 userRef 存在，使用 update 才能確實移除最後一個迎神契。
        transaction.update(userRef, {'inventory': inventory});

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
              _buildTabItem('收藏', 2),
              const SizedBox(width: 12),
              _buildTabItem('記憶殘片', 3),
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
    const int minimumSlots = 25;

    int itemCount = 0;
    if (_currentTab == 0) itemCount = _materialItems.length;
    if (_currentTab == 1) itemCount = _usableItems.length;
    if (_currentTab == 2) itemCount = _collectableItems.length;
    if (_currentTab == 3) itemCount = _memoryItems.length;

    // 前 25 格維持 5x5；超過 25 件後 itemCount 直接繼續增加。
    // GridView 會每 5 個自動建立下一 row，並保持垂直捲動。
    final slotCount = itemCount < minimumSlots ? minimumSlots : itemCount;

    return GridView.builder(
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: slotCount,
      itemBuilder: (context, index) {
        bool hasItem = index < itemCount;

        bool isSelected = false;
        if (_currentTab == 0) isSelected = (_selectedMaterialIndex == index);
        if (_currentTab == 1) isSelected = (_selectedItemIndex == index);
        if (_currentTab == 2) {
          isSelected = (_selectedCollectableIndex == index);
        }
        if (_currentTab == 3) isSelected = (_selectedMemoryIndex == index);

        return GestureDetector(
          onTap: () {
            if (hasItem) {
              setState(() {
                if (_currentTab == 0) _selectedMaterialIndex = index;
                if (_currentTab == 1) _selectedItemIndex = index;
                if (_currentTab == 2) _selectedCollectableIndex = index;
                if (_currentTab == 3) _selectedMemoryIndex = index;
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
    if (_currentTab == 2)
      return _buildCollectableSlot(_collectableItems[index]);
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

  Widget _buildCollectableSlot(MapEntry<String, int> itemData) {
    final ref = CollectableRef.parse(itemData.key);
    final artifact = _artifactByInventoryKey[itemData.key];
    final isVinyl = ref.craftType == 'vinyl';
    final isBrew = ref.craftType == 'brew';

    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.backgroundDark,
                borderRadius: BorderRadius.circular(9),
              ),
              child: artifact == null && ref.isArtifactBacked
                  ? const Center(
                      child: Icon(
                        Icons.cloud_off_rounded,
                        color: Colors.white24,
                        size: 34,
                      ),
                    )
                  : isVinyl
                  ? Padding(
                      padding: const EdgeInsets.all(5),
                      child: Image.asset(
                        InventoryDictionary.get(
                          RadioService.miniVinylInventoryKey,
                        ).imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Icon(
                            Icons.album_rounded,
                            color: AppColors.primaryBlue,
                            size: 38,
                          ),
                        ),
                      ),
                    )
                  : isBrew && artifact != null
                  ? Padding(
                      padding: const EdgeInsets.all(5),
                      child: Image.asset(
                        'assets/img/collections/collectable/wine_bottle.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Icon(
                            Icons.wine_bar,
                            color: AppColors.primaryBlue,
                            size: 38,
                          ),
                        ),
                      ),
                    )
                  : const Center(
                      child: Icon(
                        Icons.inventory_2_rounded,
                        color: AppColors.primaryBlue,
                        size: 38,
                      ),
                    ),
            ),
          ),
        ),
        if (itemData.value > 1)
          Positioned(
            right: 6,
            top: 4,
            child: Text(
              'x${itemData.value}',
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
              ),
            ),
          ),
        if (artifact != null)
          Positioned(
            left: 5,
            right: 5,
            bottom: 4,
            child: Text(
              artifact.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 8,
                shadows: [Shadow(color: Colors.black, blurRadius: 3)],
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
      if (itemData.key == _gramophoneInventoryKey) {
        actionButton = _buildTurntableActionButton();
      } else if (canSummonGuardian) {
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

    if (_currentTab == 2) {
      if (_selectedCollectableIndex == null ||
          _selectedCollectableIndex! >= _collectableItems.length) {
        return _emptyDetail();
      }

      final itemData = _collectableItems[_selectedCollectableIndex!];
      final ref = CollectableRef.parse(itemData.key);
      final artifact = _artifactByInventoryKey[itemData.key];

      if (artifact == null) {
        final title = ref.isArtifactBacked ? '製品資料尚未取得' : '收藏品';
        final description = ref.isArtifactBacked
            ? '本機沒有此製品資料，且目前無法從 artifacts/${ref.artifactId} 取得。'
            : '這是一件不需要 artifact 查表的收藏品。ID：${ref.rawId}';

        return _detailLayout(
          ref.craftType == 'vinyl'
              ? '黑膠唱片'
              : ref.craftType == 'brew'
              ? '釀造酒'
              : (ref.craftType?.toUpperCase() ?? 'COLLECTABLE'),
          title,
          description,
          '',
          null,
          fallbackIcon: ref.craftType == 'vinyl'
              ? Icons.album_rounded
              : ref.craftType == 'brew'
              ? Icons.wine_bar_rounded
              : Icons.inventory_2_rounded,
        );
      }

      return _buildArtifactDetail(artifact);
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

  Widget _buildArtifactDetail(CraftedArtifact artifact) {
    final created = artifact.createdAt.toLocal();
    final dateText =
        '${created.year.toString().padLeft(4, '0')}.'
        '${created.month.toString().padLeft(2, '0')}.'
        '${created.day.toString().padLeft(2, '0')}';

    final craftData = artifact.craftData;
    final isVinyl = artifact.craftType == 'vinyl';
    final isBrew = artifact.craftType == 'brew';

    final commonMetadata = <String>[
      '製作者：${artifact.creatorName}',
      if (artifact.stationName.isNotEmpty)
        '製作站點：${artifact.stationName}'
      else if (artifact.stationId.isNotEmpty)
        '製作站點：${artifact.stationId}',
      '製作日期：$dateText',
    ];

    if (isBrew) {
      final sweetness = (craftData['sweetness'] as num?)?.toInt() ?? 0;
      final aroma = (craftData['aroma'] as num?)?.toInt() ?? 0;
      final acidity = (craftData['acidity'] as num?)?.toInt() ?? 0;
      final body = (craftData['body'] as num?)?.toInt() ?? 0;
      final tannin = (craftData['tannin'] as num?)?.toInt() ?? 0;
      final intensity = (craftData['intensity'] as num?)?.toInt() ?? 0;
      final color = _parseHexColor(craftData['colorHex']);
      final metadata = <String>[
        ...commonMetadata,
        '封存時間：${_formatBrewAge(artifact.createdAt)}',
        '',
        '甜：$sweetness　香：$aroma　酸：$acidity',
        '醇：$body　澀：$tannin',
        '濃烈度：$intensity',
      ].join('\n');

      return _detailLayout(
        '釀造酒',
        artifact.name,
        metadata,
        '',
        null,
        fallbackIcon: Icons.wine_bar_rounded,
        imageOverride: Center(child: _buildBrewBottle(color)),
      );
    }

    final vinylDef = InventoryDictionary.get(
      RadioService.miniVinylInventoryKey,
    );

    return _detailLayout(
      isVinyl ? '黑膠唱片' : artifact.craftType.toUpperCase(),
      artifact.name,
      commonMetadata.join('\n'),
      isVinyl ? vinylDef.imagePath : '',
      null,
      fallbackIcon: isVinyl ? Icons.album_rounded : Icons.inventory_2_rounded,
      imageFit: isVinyl ? BoxFit.contain : BoxFit.cover,
    );
  }

  Color _parseHexColor(dynamic raw) {
    final value = raw?.toString().trim() ?? '';
    final normalized = value.replaceFirst('#', '');
    if (normalized.length == 6) {
      final parsed = int.tryParse(normalized, radix: 16);
      if (parsed != null) return Color(0xFF000000 | parsed);
    }
    return const Color(0xFF8E4A55);
  }

  String _formatBrewAge(DateTime createdAt) {
    final now = DateTime.now();
    var days = now.difference(createdAt.toLocal()).inDays;
    if (days < 0) days = 0;
    if (days < 365) return '$days 日';
    final years = days ~/ 365;
    final remainingDays = days % 365;
    return '$years年$remainingDays日';
  }

  Widget _buildBrewBottle(Color color, {bool compact = false}) {
    final width = compact ? 31.0 : 46.0;
    final height = compact ? 61.0 : 91.0;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: width * 0.86,
            height: height * 0.72,
            decoration: BoxDecoration(
              color: color.withOpacity(0.90),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(compact ? 5 : 7),
                bottom: Radius.circular(compact ? 7 : 10),
              ),
              border: Border.all(color: Colors.white24),
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.22),
                  blurRadius: compact ? 6 : 12,
                ),
              ],
            ),
          ),
          Positioned(
            top: 1,
            child: Container(
              width: width * 0.36,
              height: height * 0.34,
              decoration: BoxDecoration(
                color: color.withOpacity(0.84),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(compact ? 2 : 3),
                ),
                border: Border.all(color: Colors.white24),
              ),
            ),
          ),
          Positioned(
            bottom: height * 0.27,
            child: Container(
              width: width * 0.70,
              height: height * 0.16,
              decoration: BoxDecoration(
                color: const Color(0xFFE5D8BE).withOpacity(0.92),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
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
    IconData fallbackIcon = Icons.widgets_rounded,
    BoxFit imageFit = BoxFit.cover,
    Widget? imageOverride,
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
                  if (imageOverride != null)
                    imageOverride
                  else if (imagePath.isNotEmpty)
                    Image.asset(
                      imagePath,
                      fit: imageFit,
                      alignment: Alignment.topCenter,
                      errorBuilder: (context, error, stackTrace) =>
                          _InventoryImageFallback(icon: fallbackIcon),
                    )
                  else
                    _InventoryImageFallback(icon: fallbackIcon),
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
