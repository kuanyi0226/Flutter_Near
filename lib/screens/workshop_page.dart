import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../materials/inventory_dictionary.dart';
import '../services/achievement_service.dart';
import '../services/game_core_service.dart';
import '../services/workshop_service.dart';
import '../widgets/inventory_item_info_dialog.dart';
import '../widgets/phase_diagram_widget.dart';

class WorkshopPage extends StatefulWidget {
  const WorkshopPage({super.key});

  @override
  State<WorkshopPage> createState() => _WorkshopPageState();
}

class _WorkshopPageState extends State<WorkshopPage> {
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _userStream;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _slotsStream;
  Map<String, dynamic> _inventory = const {};
  int _currentEnergy = GameCoreService.maxEnergy;
  int _currentCoin = 0;
  bool _isHarvesting = false;

  @override
  void initState() {
    super.initState();
    final user = AppData.stationUser;
    if (user == null) return;
    final userRef = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);
    _userStream = userRef.snapshots();
    _slotsStream = userRef.collection('workshop').doc('slots').snapshots();
  }

  int _maxQuantityFor(WorkshopRecipe recipe) {
    if (_currentCoin < recipe.coinCost) return 0;
    var maxQuantity = recipe.energyCostPerUnit <= 0
        ? 20
        : _currentEnergy ~/ recipe.energyCostPerUnit;
    for (final entry in recipe.requiredItems.entries) {
      final owned = (_inventory[entry.key] as num?)?.toInt() ?? 0;
      maxQuantity = maxQuantity.clamp(0, owned ~/ entry.value);
    }
    return maxQuantity.clamp(0, 20);
  }

  Future<void> _showRecipeSelector(int slotIndex) async {
    final recipe = await showModalBottomSheet<WorkshopRecipe>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.backgroundDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (_) => const _RecipeSelectorSheet(),
    );
    if (recipe == null || !mounted) return;
    await _showCraftingConfig(slotIndex, recipe);
  }

  Future<void> _showCraftingConfig(int slotIndex, WorkshopRecipe recipe) async {
    final maxQuantity = _maxQuantityFor(recipe);
    var quantity = maxQuantity > 0 ? 1 : 0;
    var selectedT = 25.0;
    var selectedP = 100.0;
    var isSubmitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final energy = quantity * recipe.energyCostPerUnit;
          final hours = quantity * recipe.hoursPerUnit;
          return Dialog(
            backgroundColor: AppColors.cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: BorderSide(
                color: AppColors.primaryBlue.withValues(alpha: .45),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .88,
                maxWidth: 560,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InventoryImage(item: recipe.displayItem, size: 74),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            recipe.displayName,
                            style: const TextStyle(
                              color: AppColors.titleText,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _RequirementsPanel(
                      recipe: recipe,
                      inventory: _inventory,
                      quantity: quantity <= 0 ? 1 : quantity,
                    ),
                    const SizedBox(height: 14),
                    if (maxQuantity <= 0)
                      const _InlineNotice(
                        icon: Icons.lock_outline_rounded,
                        message: '目前精力、站緣幣或材料不足，無法製作這份配方。',
                      )
                    else ...[
                      Row(
                        children: [
                          const Text(
                            '製作數量',
                            style: TextStyle(
                              color: AppColors.bodyText,
                              fontSize: 13,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$quantity',
                            style: const TextStyle(
                              color: AppColors.primaryBlue,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
                      if (maxQuantity > 1)
                        Slider(
                          value: quantity.toDouble(),
                          min: 1,
                          max: maxQuantity.toDouble(),
                          divisions: maxQuantity - 1,
                          activeColor: AppColors.primaryBlue,
                          inactiveColor: AppColors.bodyText.withValues(
                            alpha: .15,
                          ),
                          onChanged: isSubmitting
                              ? null
                              : (value) => setDialogState(
                                  () => quantity = value.round(),
                                ),
                        ),
                      _CostStrip(
                        energy: energy,
                        hours: hours,
                        coin: recipe.coinCost,
                      ),
                    ],
                    if (recipe.requiresPhaseDiagram) ...[
                      const SizedBox(height: 18),
                      const Text(
                        '三相圖參數',
                        style: TextStyle(
                          color: AppColors.titleText,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // 保留既有三相圖機制與判定，不改動 Widget 內容。
                      PhaseDiagramWidget(
                        onPointSelected: (t, p) {
                          selectedT = t;
                          selectedP = p;
                        },
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSubmitting
                                ? null
                                : () => Navigator.pop(dialogContext),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.bodyText,
                              side: BorderSide(
                                color: AppColors.primaryBlue.withValues(
                                  alpha: .4,
                                ),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            child: const Text('取消'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: _PrimaryActionButton(
                            label: '開始製作',
                            icon: Icons.play_arrow_rounded,
                            isBusy: isSubmitting,
                            onPressed: maxQuantity <= 0 || isSubmitting
                                ? null
                                : () async {
                                    setDialogState(() => isSubmitting = true);
                                    try {
                                      await WorkshopService.startCrafting(
                                        slotIndex: slotIndex,
                                        recipe: recipe,
                                        quantity: quantity,
                                        t: selectedT,
                                        p: selectedP,
                                      );
                                      if (!mounted || !dialogContext.mounted) {
                                        return;
                                      }
                                      Navigator.pop(dialogContext);
                                      _showMessage('共鳴爐已啟動');
                                    } catch (error) {
                                      if (!dialogContext.mounted) return;
                                      setDialogState(
                                        () => isSubmitting = false,
                                      );
                                      _showMessage(
                                        _cleanError(error),
                                        isError: true,
                                      );
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _harvest(int slotIndex, Map<String, dynamic> slotData) async {
    if (_isHarvesting) return;
    setState(() => _isHarvesting = true);
    try {
      final result = await WorkshopService.harvestSlot(
        slotIndex: slotIndex,
        slotData: slotData,
      );
      if (!mounted) return;
      final recipeId = slotData['recipeId'] as String? ?? '';
      if (recipeId == 'process_lumen_sand' &&
          result.itemId != '[material]wasteland_slag') {
        AchievementService.trackProgress(
          achievementId: 'process_lumen_sand_count',
          count: result.quantity,
        );
      }
      await _showHarvestDialog(result);
    } catch (error) {
      _showMessage(_cleanError(error), isError: true);
    } finally {
      if (mounted) setState(() => _isHarvesting = false);
    }
  }

  Future<void> _showHarvestDialog(WorkshopHarvestResult result) {
    final item = InventoryDictionary.get(result.itemId);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: .45)),
        ),
        title: const Text(
          '製作完成',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _InventoryImage(item: item, size: 116),
            const SizedBox(height: 14),
            Text(
              '${item.nameZh} × ${result.quantity}',
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('收下'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? AppColors.accentPink
              : AppColors.primaryBlue,
        ),
      );
  }

  String _cleanError(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  @override
  Widget build(BuildContext context) {
    final userStream = _userStream;
    final slotsStream = _slotsStream;
    if (userStream == null || slotsStream == null) {
      return const Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: Center(
          child: Text('請先登入', style: TextStyle(color: AppColors.bodyText)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.primaryBlue,
        title: const Text(
          '個人工作坊',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      body: Stack(
        children: [
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: userStream,
            builder: (context, userSnapshot) {
              if (userSnapshot.hasError) {
                return _WorkshopError(onRetry: () => setState(() {}));
              }
              if (!userSnapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryBlue,
                  ),
                );
              }
              final userData = userSnapshot.data?.data() ?? const {};
              _inventory = Map<String, dynamic>.from(
                userData['inventory'] as Map? ?? const {},
              );
              _currentEnergy = GameCoreService.getCurrentEnergy(
                userData['energy'] is Map
                    ? Map<String, dynamic>.from(userData['energy'] as Map)
                    : null,
              );
              _currentCoin = (userData['coin'] as num?)?.toInt() ?? 0;
              if (userData.isNotEmpty) {
                final cachedUser = AppData.stationUser!;
                AppData.stationUser = cachedUser.copyWith(
                  userName:
                      userData['userName'] as String? ?? cachedUser.userName,
                  imgUrl: userData['imgUrl'] as String? ?? cachedUser.imgUrl,
                  coin: _currentCoin,
                  oldWorldGold:
                      (userData['old_world_gold'] as num?)?.toInt() ??
                      cachedUser.old_world_gold,
                  settings: userData['settings'] is Map
                      ? Map<String, dynamic>.from(userData['settings'] as Map)
                      : cachedUser.settings,
                  energy: userData['energy'] is Map
                      ? Map<String, dynamic>.from(userData['energy'] as Map)
                      : cachedUser.energy,
                );
              }

              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: slotsStream,
                builder: (context, slotsSnapshot) {
                  if (slotsSnapshot.hasError) {
                    return _WorkshopError(onRetry: () => setState(() {}));
                  }
                  if (!slotsSnapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primaryBlue,
                      ),
                    );
                  }
                  final slots = slotsSnapshot.data?.data() ?? const {};
                  return SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _WorkshopHeader(
                            energy: _currentEnergy,
                            coin: _currentCoin,
                            activeSlots: slots.length,
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            '製作槽',
                            style: TextStyle(
                              color: AppColors.titleText,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final columns = constraints.maxWidth >= 700
                                    ? 4
                                    : 2;
                                return GridView.builder(
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: 8,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: columns,
                                        crossAxisSpacing: 12,
                                        mainAxisSpacing: 12,
                                        childAspectRatio: 1.04,
                                      ),
                                  itemBuilder: (context, index) {
                                    final raw = slots[index.toString()];
                                    final slotData = raw is Map
                                        ? Map<String, dynamic>.from(raw)
                                        : null;
                                    return _WorkshopSlotCard(
                                      index: index,
                                      slotData: slotData,
                                      onEmptyTap: () =>
                                          _showRecipeSelector(index),
                                      onHarvest: slotData == null
                                          ? null
                                          : () => _harvest(index, slotData),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RecipeSelectorSheet extends StatefulWidget {
  const _RecipeSelectorSheet();

  @override
  State<_RecipeSelectorSheet> createState() => _RecipeSelectorSheetState();
}

class _RecipeSelectorSheetState extends State<_RecipeSelectorSheet> {
  final TextEditingController _search = TextEditingController();
  WorkshopRecipeCategory? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final filtered = WorkshopService.recipes
        .where((recipe) {
          final categoryMatches =
              _category == null || recipe.category == _category;
          final queryMatches =
              query.isEmpty ||
              recipe.displayName.toLowerCase().contains(query) ||
              recipe.requiredItems.keys.any((id) {
                final material = InventoryDictionary.get(id);
                return material.nameZh.toLowerCase().contains(query);
              });
          return categoryMatches && queryMatches;
        })
        .toList(growable: false);

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .88,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '選擇欲製作之配方',
                          style: TextStyle(
                            color: AppColors.titleText,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '可搜尋成品或原料',
                          style: TextStyle(
                            color: AppColors.bodyText,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: AppColors.titleText),
                decoration: InputDecoration(
                  hintText: '搜尋成品或材料',
                  hintStyle: TextStyle(
                    color: AppColors.bodyText.withValues(alpha: .65),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  filled: true,
                  fillColor: AppColors.cardBackground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: BorderSide(
                      color: AppColors.primaryBlue.withValues(alpha: .35),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: BorderSide(
                      color: AppColors.primaryBlue.withValues(alpha: .35),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppColors.primaryBlue.withValues(alpha: .24),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<WorkshopRecipeCategory?>(
                    value: _category,
                    isExpanded: true,
                    dropdownColor: AppColors.cardBackground,
                    iconEnabledColor: AppColors.primaryBlue,
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontSize: 13,
                    ),
                    items: [
                      const DropdownMenuItem<WorkshopRecipeCategory?>(
                        value: null,
                        child: Text('全部配方'),
                      ),
                      for (final category in WorkshopRecipeCategory.values)
                        DropdownMenuItem<WorkshopRecipeCategory?>(
                          value: category,
                          child: Text(_categoryLabel(category)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _category = value),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          '沒有符合的配方',
                          style: TextStyle(color: AppColors.bodyText),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 620 ? 3 : 2;
                          return GridView.builder(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: filtered.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio: .78,
                                ),
                            itemBuilder: (context, index) {
                              final recipe = filtered[index];
                              return _RecipeCard(
                                recipe: recipe,
                                onTap: () => Navigator.pop(context, recipe),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecipeCard extends StatelessWidget {
  final WorkshopRecipe recipe;
  final VoidCallback onTap;

  const _RecipeCard({required this.recipe, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final requirement = recipe.requiredItems.entries
        .map(
          (entry) =>
              '${InventoryDictionary.get(entry.key).nameZh}×${entry.value}',
        )
        .join(' · ');
    return Material(
      color: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: .28)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: _InventoryImage(item: recipe.displayItem, size: 64),
              ),
              const SizedBox(height: 9),
              Text(
                recipe.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                requirement,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.bodyText,
                  fontSize: 10,
                  height: 1.35,
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  const Icon(
                    Icons.bolt_rounded,
                    color: AppColors.primaryBlue,
                    size: 14,
                  ),
                  Text(
                    '${recipe.energyCostPerUnit}',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.schedule_rounded,
                    color: AppColors.primaryBlue,
                    size: 13,
                  ),
                  Text(
                    '${recipe.hoursPerUnit}h',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 10,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.primaryBlue,
                    size: 17,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkshopSlotCard extends StatefulWidget {
  final int index;
  final Map<String, dynamic>? slotData;
  final VoidCallback onEmptyTap;
  final VoidCallback? onHarvest;

  const _WorkshopSlotCard({
    required this.index,
    required this.slotData,
    required this.onEmptyTap,
    required this.onHarvest,
  });

  @override
  State<_WorkshopSlotCard> createState() => _WorkshopSlotCardState();
}

class _WorkshopSlotCardState extends State<_WorkshopSlotCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _WorkshopSlotCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slotData != widget.slotData) _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    if (widget.slotData == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slot = widget.slotData;
    if (slot == null) {
      return Material(
        color: AppColors.cardBackground.withValues(alpha: .76),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: .24)),
        ),
        child: InkWell(
          onTap: widget.onEmptyTap,
          borderRadius: BorderRadius.circular(4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.add_box_outlined,
                color: AppColors.primaryBlue,
                size: 34,
              ),
              const SizedBox(height: 9),
              Text(
                '製作槽 ${widget.index + 1}',
                style: const TextStyle(color: AppColors.bodyText, fontSize: 10),
              ),
              const SizedBox(height: 3),
              const Text(
                '載入配方',
                style: TextStyle(
                  color: AppColors.titleText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final recipeId = slot['recipeId'] as String? ?? 'process_lumen_sand';
    final recipe = WorkshopService.getRecipeById(recipeId);
    final start = slot['startTime'] as Timestamp?;
    final quantity = (slot['qty'] as num?)?.toInt() ?? 1;
    final hours = (slot['hoursPerUnit'] as num?)?.toInt() ?? 1;
    final finishTime = start?.toDate().add(Duration(hours: quantity * hours));
    final remaining = finishTime?.difference(DateTime.now()) ?? Duration.zero;
    final isFinished = finishTime != null && !remaining.isNegative
        ? remaining == Duration.zero
        : true;
    final ready = finishTime != null && !DateTime.now().isBefore(finishTime);
    final item =
        recipe?.displayItem ?? InventoryDictionary.get('[material]lumen_sand');

    return Material(
      color: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(
          color: ready
              ? AppColors.primaryBlue
              : AppColors.primaryBlue.withValues(alpha: .28),
        ),
      ),
      child: InkWell(
        onTap: ready ? widget.onHarvest : null,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    '製作槽 ${widget.index + 1}',
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 9,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: ready
                          ? AppColors.primaryBlue
                          : AppColors.bodyText.withValues(alpha: .4),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              _InventoryImage(item: item, size: 48),
              const SizedBox(height: 6),
              Text(
                recipe?.displayName ?? '未知配方',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                ready
                    ? '點擊收成'
                    : isFinished
                    ? '同步中'
                    : _durationLabel(remaining),
                style: TextStyle(
                  color: ready ? AppColors.primaryBlue : AppColors.bodyText,
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkshopHeader extends StatelessWidget {
  final int energy;
  final int coin;
  final int activeSlots;

  const _WorkshopHeader({
    required this.energy,
    required this.coin,
    required this.activeSlots,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.bodyText.withValues(alpha: .16)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _HeaderMetric(label: '精力', value: '$energy'),
          ),
          Container(
            width: 1,
            height: 28,
            color: AppColors.bodyText.withValues(alpha: .14),
          ),
          Expanded(
            child: _HeaderMetric(label: '站緣幣', value: '$coin'),
          ),
          Container(
            width: 1,
            height: 28,
            color: AppColors.bodyText.withValues(alpha: .14),
          ),
          Expanded(
            child: _HeaderMetric(label: '製作中', value: '$activeSlots'),
          ),
        ],
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.bodyText, fontSize: 10),
        ),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.primaryBlue,
            fontWeight: FontWeight.w900,
            fontSize: 15,
          ),
        ),
      ],
    );
  }
}

class _RequirementsPanel extends StatelessWidget {
  final WorkshopRecipe recipe;
  final Map<String, dynamic> inventory;
  final int quantity;

  const _RequirementsPanel({
    required this.recipe,
    required this.inventory,
    required this.quantity,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withValues(alpha: .22)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: recipe.requiredItems.entries
            .map((entry) {
              final item = InventoryDictionary.get(entry.key);
              final required = entry.value * quantity;
              final owned = (inventory[entry.key] as num?)?.toInt() ?? 0;
              final enough = owned >= required;
              final accent = enough
                  ? AppColors.primaryBlue
                  : AppColors.accentPink;
              return Material(
                color: AppColors.cardBackground,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                  side: BorderSide(color: accent.withValues(alpha: .42)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () =>
                      unawaited(showInventoryItemInfoDialog(context, item)),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 6, 8, 6),
                        child: Text(
                          '${item.nameZh} $owned / $required',
                          style: TextStyle(
                            color: accent,
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      Positioned(
                        left: 5,
                        top: 4,
                        child: Icon(
                          Icons.search_rounded,
                          color: accent.withValues(alpha: .78),
                          size: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}

class _CostStrip extends StatelessWidget {
  final int energy;
  final int hours;
  final int coin;

  const _CostStrip({
    required this.energy,
    required this.hours,
    required this.coin,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth = (constraints.maxWidth - 14) / 3;
        final compact = cellWidth < 110;
        return Row(
          children: [
            Expanded(
              child: _CostCell(
                icon: Icons.bolt_rounded,
                label: '精力',
                value: '$energy',
                compact: compact,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _CostCell(
                icon: Icons.schedule_rounded,
                label: '時間',
                value: '${hours}h',
                compact: compact,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _CostCell(
                icon: Icons.monetization_on_rounded,
                label: '費用',
                value: '$coin',
                compact: compact,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CostCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool compact;

  const _CostCell({
    required this.icon,
    required this.label,
    required this.value,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withValues(alpha: .62),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(icon, size: compact ? 13 : 15, color: AppColors.primaryBlue),
          SizedBox(width: compact ? 2 : 5),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: TextStyle(
                color: AppColors.bodyText,
                fontSize: compact ? 9 : 10,
              ),
            ),
          ),
          _CostValue(value: value, width: compact ? 28 : 46),
        ],
      ),
    );
  }
}

class _CostValue extends StatelessWidget {
  final String value;
  final double width;

  const _CostValue({required this.value, required this.width});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          value,
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(
            color: AppColors.titleText,
            fontFamily: 'monospace',
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
        ),
      ),
    );
  }
}

class _InventoryImage extends StatelessWidget {
  final InventoryItemDef item;
  final double size;

  const _InventoryImage({required this.item, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.backgroundDark,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withValues(alpha: .34)),
      ),
      child: item.imagePath.isEmpty
          ? const Icon(Icons.inventory_2_outlined, color: AppColors.primaryBlue)
          : ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Image.asset(
                item.imagePath,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
    );
  }
}

class _PrimaryActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isBusy;
  final VoidCallback? onPressed;

  const _PrimaryActionButton({
    required this.label,
    required this.icon,
    required this.isBusy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        color: onPressed == null
            ? AppColors.bodyText.withValues(alpha: .18)
            : AppColors.primaryBlue,
        boxShadow: onPressed == null
            ? null
            : const [BoxShadow(color: AppColors.glowShadow, blurRadius: 14)],
      ),
      child: TextButton.icon(
        onPressed: onPressed,
        icon: isBusy
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.backgroundDark,
                ),
              )
            : Icon(icon, color: AppColors.backgroundDark),
        label: Text(
          label,
          style: const TextStyle(
            color: AppColors.backgroundDark,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  final IconData icon;
  final String message;

  const _InlineNotice({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.accentPink.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.accentPink.withValues(alpha: .34)),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.accentPink, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkshopError extends StatelessWidget {
  final VoidCallback onRetry;

  const _WorkshopError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.signal_wifi_connected_no_internet_4_rounded,
            color: AppColors.bodyText,
            size: 38,
          ),
          const SizedBox(height: 10),
          const Text('工作坊訊號暫時中斷', style: TextStyle(color: AppColors.bodyText)),
          TextButton(onPressed: onRetry, child: const Text('重新連線')),
        ],
      ),
    );
  }
}

String _categoryLabel(WorkshopRecipeCategory category) => switch (category) {
  WorkshopRecipeCategory.phaseProcessing => '相位加工',
  WorkshopRecipeCategory.stationSupply => '站點用品',
  WorkshopRecipeCategory.other => '其他',
};

String _durationLabel(Duration duration) {
  final safe = duration.isNegative ? Duration.zero : duration;
  final hours = safe.inHours.toString().padLeft(2, '0');
  final minutes = safe.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}
