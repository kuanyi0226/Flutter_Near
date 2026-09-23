import 'package:flutter/material.dart';

import '../../classes/artifact.dart';
import '../../materials/app_colors.dart';
import '../../materials/collectable_catalog.dart';
import 'collectable_info_widget.dart';

enum CollectablePickerAction { share, feast }

class CollectablePickerResult {
  final String inventoryKey;
  final CraftedArtifact? artifact;
  final CollectablePickerAction action;

  const CollectablePickerResult({
    required this.inventoryKey,
    required this.artifact,
    required this.action,
  });
}

class CollectablePickerDialog extends StatefulWidget {
  final List<MapEntry<String, int>> collectables;
  final Map<String, CraftedArtifact> artifacts;

  const CollectablePickerDialog({
    super.key,
    required this.collectables,
    required this.artifacts,
  });

  @override
  State<CollectablePickerDialog> createState() =>
      _CollectablePickerDialogState();
}

class _CollectablePickerDialogState extends State<CollectablePickerDialog> {
  int _selectedIndex = 0;
  int _selectedCategory = 0;

  List<MapEntry<String, int>> get _filteredCollectables {
    if (_selectedCategory == 0) return widget.collectables;
    final category = _selectedCategory == 1 ? 'brew' : 'vinyl';
    return widget.collectables
        .where((entry) => CollectableRef.parse(entry.key).craftType == category)
        .toList(growable: false);
  }

  MapEntry<String, int>? get _selected {
    final collectables = _filteredCollectables;
    return collectables.isEmpty ? null : collectables[_selectedIndex];
  }

  void _finish(CollectablePickerAction action) {
    final selected = _selected;
    if (selected == null) return;
    Navigator.of(context).pop(
      CollectablePickerResult(
        inventoryKey: selected.key,
        artifact: widget.artifacts[selected.key],
        action: action,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final artifact = selected == null ? null : widget.artifacts[selected.key];
    final isBrew =
        CollectableRef.parse(selected?.key ?? '').craftType == 'brew';
    final screenSize = MediaQuery.sizeOf(context);
    final dialogMaxHeight = (screenSize.height - 48)
        .clamp(320.0, 680.0)
        .toDouble();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: dialogMaxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.collections_bookmark_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '收藏品',
                      style: TextStyle(
                        color: AppColors.titleText,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.bodyText,
                    ),
                  ),
                ],
              ),
              const Divider(color: Colors.white10),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final (index, label) in ['全部', '佳釀', '唱片'].indexed)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: index == 2 ? 0 : 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() {
                            _selectedCategory = index;
                            _selectedIndex = 0;
                          }),
                          child: Container(
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _selectedCategory == index
                                  ? AppColors.primaryBlue.withOpacity(0.18)
                                  : AppColors.backgroundDark,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _selectedCategory == index
                                    ? AppColors.primaryBlue
                                    : Colors.white10,
                              ),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                color: _selectedCategory == index
                                    ? AppColors.primaryBlue
                                    : AppColors.bodyText,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // 手機寬度使用上下布局，避免資訊面板被左側固定欄壓縮。
                    if (constraints.maxWidth < 500) {
                      final selectionHeight = (constraints.maxHeight - 24)
                          .clamp(56.0, 104.0);
                      return Column(
                        children: [
                          SizedBox(
                            height: selectionHeight,
                            child: _buildHorizontalSelection(),
                          ),
                          const Divider(color: Colors.white10, height: 1),
                          Expanded(
                            child: _buildInfoPanel(
                              selected: selected,
                              artifact: artifact,
                              padding: const EdgeInsets.only(top: 12),
                            ),
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 190, child: _buildSelectionGrid()),
                        const VerticalDivider(color: Colors.white10, width: 1),
                        Expanded(
                          child: _buildInfoPanel(
                            selected: selected,
                            artifact: artifact,
                            padding: const EdgeInsets.only(left: 14, top: 8),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              _buildActions(
                selected: selected,
                artifact: artifact,
                isBrew: isBrew,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionGrid() {
    final collectables = _filteredCollectables;
    return GridView.builder(
      padding: const EdgeInsets.only(top: 8, right: 10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 7,
        mainAxisSpacing: 7,
      ),
      itemCount: collectables.length,
      itemBuilder: (context, index) =>
          _buildSelectionTile(entry: collectables[index], index: index),
    );
  }

  Widget _buildHorizontalSelection() {
    final collectables = _filteredCollectables;
    return ListView.separated(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      scrollDirection: Axis.horizontal,
      itemCount: collectables.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (context, index) => SizedBox(
        width: 82,
        child: _buildSelectionTile(entry: collectables[index], index: index),
      ),
    );
  }

  Widget _buildSelectionTile({
    required MapEntry<String, int> entry,
    required int index,
  }) {
    final isSelected = index == _selectedIndex;
    final name =
        widget.artifacts[entry.key]?.name ??
        switch (CollectableRef.parse(entry.key).craftType) {
          'brew' => '佳釀',
          'vinyl' => '唱片',
          _ => '收藏品',
        };
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.backgroundDark,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : Colors.white10,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Stack(
          children: [
            Center(child: _PickerImage(inventoryKey: entry.key)),
            Positioned(
              left: 5,
              right: 5,
              bottom: 4,
              child: Text(
                name,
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
            if (entry.value > 1)
              Positioned(
                right: 3,
                top: 2,
                child: Text(
                  'x${entry.value}',
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 9,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoPanel({
    required MapEntry<String, int>? selected,
    required CraftedArtifact? artifact,
    required EdgeInsets padding,
  }) {
    if (selected == null) {
      return const Center(
        child: Text('沒有可展示的收藏品', style: TextStyle(color: AppColors.bodyText)),
      );
    }

    return SingleChildScrollView(
      padding: padding,
      child: CollectableInfoPanel(
        collectableKey: selected.key,
        artifact: artifact,
      ),
    );
  }

  Widget _buildActions({
    required MapEntry<String, int>? selected,
    required CraftedArtifact? artifact,
    required bool isBrew,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoColumns = isBrew && constraints.maxWidth >= 370;
        final buttonWidth = useTwoColumns
            ? (constraints.maxWidth - 8) / 2
            : constraints.maxWidth;

        final shareButton = SizedBox(
          width: buttonWidth,
          child: OutlinedButton.icon(
            onPressed: selected == null
                ? null
                : () => _finish(CollectablePickerAction.share),
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('展示'),
          ),
        );

        final buttons = <Widget>[shareButton];
        if (isBrew) {
          buttons.add(
            SizedBox(
              width: buttonWidth,
              child: FilledButton.icon(
                onPressed: artifact == null
                    ? null
                    : () => _finish(CollectablePickerAction.feast),
                icon: const Icon(Icons.local_bar_rounded),
                label: const Text(
                  '舉行星釀宴會',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        return Wrap(
          spacing: useTwoColumns ? 8 : 0,
          runSpacing: 8,
          children: buttons,
        );
      },
    );
  }
}

class _PickerImage extends StatelessWidget {
  final String inventoryKey;

  const _PickerImage({required this.inventoryKey});

  @override
  Widget build(BuildContext context) {
    final imagePath = CollectableCatalog.imagePathForKey(inventoryKey);
    if (imagePath.isEmpty) {
      return Icon(
        Icons.inventory_2_rounded,
        color: AppColors.primaryBlue,
        size: 28,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(5),
      child: Image.asset(
        imagePath,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(
          Icons.inventory_2_rounded,
          color: AppColors.primaryBlue,
          size: 28,
        ),
      ),
    );
  }
}
