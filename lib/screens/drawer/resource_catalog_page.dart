import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../../widgets/inventory_item_info_dialog.dart';

enum _ResourceCategory { all, material, item }

class ResourceCatalogPage extends StatefulWidget {
  const ResourceCatalogPage({super.key});

  @override
  State<ResourceCatalogPage> createState() => _ResourceCatalogPageState();
}

class _ResourceCatalogPageState extends State<ResourceCatalogPage> {
  final TextEditingController _searchController = TextEditingController();
  _ResourceCategory _category = _ResourceCategory.all;
  bool _showSearch = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<InventoryItemDef> get _filteredItems {
    final query = _searchController.text.trim().toLowerCase();

    return InventoryDictionary.items.values
        .where((item) => !item.id.startsWith('[decoration]'))
        .where((item) {
          final categoryMatches = switch (_category) {
            _ResourceCategory.all => true,
            _ResourceCategory.material => item.id.startsWith('[material]'),
            _ResourceCategory.item => item.id.startsWith('[item]'),
          };
          final queryMatches =
              query.isEmpty ||
              item.nameZh.toLowerCase().contains(query) ||
              item.nameEn.toLowerCase().contains(query) ||
              item.description.toLowerCase().contains(query);
          return categoryMatches && queryMatches;
        })
        .toList(growable: false);
  }

  void _toggleSearch() {
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredItems;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        iconTheme: const IconThemeData(color: AppColors.titleText),
        title: const Text(
          '資源圖鑑',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _showSearch ? '關閉搜尋' : '搜尋資源',
            onPressed: _toggleSearch,
            icon: Icon(
              _showSearch ? Icons.close_rounded : Icons.search_rounded,
              color: AppColors.primaryBlue,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          if (_showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: AppColors.titleText),
                decoration: InputDecoration(
                  hintText: '搜尋中文名稱、英文名稱或敘述',
                  hintStyle: TextStyle(
                    color: AppColors.bodyText.withValues(alpha: .65),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除搜尋',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.clear_rounded),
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
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Row(
              children: [
                _CategoryTag(
                  label: '全部',
                  selected: _category == _ResourceCategory.all,
                  onTap: () =>
                      setState(() => _category = _ResourceCategory.all),
                ),
                const SizedBox(width: 8),
                _CategoryTag(
                  label: '素材',
                  selected: _category == _ResourceCategory.material,
                  onTap: () =>
                      setState(() => _category = _ResourceCategory.material),
                ),
                const SizedBox(width: 8),
                _CategoryTag(
                  label: '道具',
                  selected: _category == _ResourceCategory.item,
                  onTap: () =>
                      setState(() => _category = _ResourceCategory.item),
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text(
                      '沒有符合的資源',
                      style: TextStyle(color: AppColors.bodyText),
                    ),
                  )
                : GridView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                    physics: const BouncingScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 8,
                          childAspectRatio: .64,
                        ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _ResourceCard(
                        item: item,
                        onTap: () => showInventoryItemInfoDialog(context, item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTag extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTag({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? AppColors.primaryBlue : AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: AppColors.primaryBlue.withValues(alpha: selected ? 1 : .3),
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected
                    ? AppColors.backgroundDark
                    : AppColors.titleText,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResourceCard extends StatelessWidget {
  final InventoryItemDef item;
  final VoidCallback onTap;

  const _ResourceCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: .2)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              Expanded(
                child: item.imagePath.isEmpty
                    ? const _ResourceImageFallback()
                    : Image.asset(
                        item.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            const _ResourceImageFallback(),
                      ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 28,
                child: Center(
                  child: Text(
                    item.nameZh,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontSize: 10,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResourceImageFallback extends StatelessWidget {
  const _ResourceImageFallback();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(
        Icons.inventory_2_outlined,
        color: AppColors.bodyText,
        size: 26,
      ),
    );
  }
}
