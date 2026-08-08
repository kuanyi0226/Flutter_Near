import 'package:flutter/material.dart';

import '../../../materials/app_colors.dart';
import '../first_brew_config.dart';
import '../first_brew_models.dart';
import '../first_brew_service.dart';

class BrewingRecipePage extends StatefulWidget {
  final FirstBrewService service;
  final String stationId;
  final int slotIndex;
  final String userId;
  final String userName;
  final Map<String, dynamic> inventory;

  const BrewingRecipePage({
    super.key,
    required this.service,
    required this.stationId,
    required this.slotIndex,
    required this.userId,
    required this.userName,
    required this.inventory,
  });

  @override
  State<BrewingRecipePage> createState() => _BrewingRecipePageState();
}

class _BrewingRecipePageState extends State<BrewingRecipePage> {
  final Map<String, int> _selected = <String, int>{};
  late int _brewHours;
  bool _submitting = false;

  FirstBrewConfig get _config => widget.service.firstBrewConfig;

  int get _totalSelected =>
      _selected.values.fold<int>(0, (sum, value) => sum + value);

  int _held(String key) => (widget.inventory[key] as num?)?.toInt() ?? 0;

  @override
  void initState() {
    super.initState();
    _brewHours = _config.brewDurations
        .map((option) => option.hours)
        .firstWhere(
          (hours) => widget.service.canStartBrewDuration(hours),
          orElse: () => _config.brewDurations.first.hours,
        );
    for (final material in widget.service.getMaterialDefinitions()) {
      _selected[material.inventoryKey] = 0;
    }
  }

  void _change(String key, int delta) {
    if (_submitting) return;
    final current = _selected[key] ?? 0;
    final next = current + delta;
    if (next < 0 || next > _held(key)) return;
    if (delta > 0 && _totalSelected >= _config.maxIngredientUnits) return;
    setState(() => _selected[key] = next);
  }

  Future<void> _start() async {
    if (_submitting) return;
    if (_held(FirstBrewConfig.oakBarrelKey) <= 0) {
      _message(
        '${widget.service.getInventoryDefinition(FirstBrewConfig.oakBarrelKey).nameZh}不足。',
      );
      return;
    }
    if (_totalSelected <= 0) {
      _message('至少投入一份釀酒素材。');
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await widget.service.startBrewing(
        stationId: widget.stationId,
        slotIndex: widget.slotIndex,
        userId: widget.userId,
        userName: widget.userName,
        ingredients: Map<String, int>.from(_selected),
        brewHours: _brewHours,
      );
      if (!mounted) return;
      Navigator.of(context).pop<FirstBrewStartResult>(result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _message(_cleanError(error));
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _cleanError(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('StateError: ', '')
      .replaceFirst('Exception: ', '');

  @override
  Widget build(BuildContext context) {
    final baseAttributes = widget.service.calculateBaseAttributes(_selected);
    final dominant = widget.service.calculateDominantAttribute(baseAttributes);
    final color = widget.service.calculatePreviewWineColor(
      _selected,
      _brewHours,
    );
    final intensity = widget.service.calculateIntensity(_brewHours);
    final barrelDef = widget.service.getInventoryDefinition(
      FirstBrewConfig.oakBarrelKey,
    );

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        elevation: 0,
        title: const Text('調配初釀'),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _OakBarrelCard(
                imagePath: barrelDef.imagePath,
                name: barrelDef.nameZh,
                count: _held(FirstBrewConfig.oakBarrelKey),
              ),
              const SizedBox(height: 14),
              _AttributePanel(attributes: baseAttributes),
              const SizedBox(height: 18),
              // add materials
              const _SectionTitle(title: '投入素材'),
              const SizedBox(height: 10),
              ...widget.service.getMaterialDefinitions().map((material) {
                final item = material.inventoryDefinition;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _IngredientRow(
                    imagePath: item.imagePath,
                    name: item.nameZh,
                    attributeName: FirstBrewConfig.attributeNameZh(
                      material.attribute,
                    ),
                    held: _held(material.inventoryKey),
                    selected: _selected[material.inventoryKey] ?? 0,
                    canMinus:
                        !_submitting &&
                        (_selected[material.inventoryKey] ?? 0) > 0,
                    canPlus:
                        !_submitting &&
                        (_selected[material.inventoryKey] ?? 0) <
                            _held(material.inventoryKey) &&
                        _totalSelected < _config.maxIngredientUnits,
                    onMinus: () => _change(material.inventoryKey, -1),
                    onPlus: () => _change(material.inventoryKey, 1),
                  ),
                );
              }),
              const SizedBox(height: 8),
              _WinePreview(
                color: color,
                dominantLabel: FirstBrewConfig.attributeNameZh(dominant),
                intensity: intensity,
                total: _totalSelected,
                max: _config.maxIngredientUnits,
              ),
              const SizedBox(height: 20),
              // brew time
              const _SectionTitle(title: '釀造時間'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _config.brewDurations
                    .map((option) {
                      final selected = option.hours == _brewHours;
                      final durationAvailable = widget.service
                          .canStartBrewDuration(option.hours);
                      return ChoiceChip(
                        selected: selected,
                        onSelected: _submitting || !durationAvailable
                            ? null
                            : (_) => setState(() => _brewHours = option.hours),
                        label: Text(
                          '${option.hours} 小時 · 濃烈度 ${option.intensity}',
                        ),
                        selectedColor: const Color(0xFF8A4B42),
                        backgroundColor: AppColors.cardBackground,
                        side: BorderSide(
                          color: selected
                              ? const Color(0xFFC98867)
                              : Colors.white12,
                        ),
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : AppColors.bodyText,
                          fontSize: 12,
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _submitting ? null : _start,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: const Color(0xFF9A564B),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.local_bar_rounded),
                label: Text(_submitting ? '正在封存配方…' : '開始釀造'),
              ),
              const SizedBox(height: 10),
              Text(
                '開始後會立即消耗 1 個${barrelDef.nameZh}與全部投入素材。成品完成後需在 ${_config.claimWindowHours} 小時內收取。',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(
      color: AppColors.titleText,
      fontSize: 16,
      fontWeight: FontWeight.bold,
    ),
  );
}

class _OakBarrelCard extends StatelessWidget {
  final String imagePath;
  final String name;
  final int count;

  const _OakBarrelCard({
    required this.imagePath,
    required this.name,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF241C18),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF8F6A50).withOpacity(0.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: Image.asset(
              imagePath,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.inventory_2_rounded,
                color: Color(0xFFC08A61),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '每次釀造必須消耗 1 個',
                  style: TextStyle(color: AppColors.bodyText, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '× $count',
            style: const TextStyle(
              color: Color(0xFFD7A57B),
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _WinePreview extends StatelessWidget {
  final Color color;
  final String dominantLabel;
  final int intensity;
  final int total;
  final int max;

  const _WinePreview({
    required this.color,
    required this.dominantLabel,
    required this.intensity,
    required this.total,
    required this.max,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.55)),
      ),
      child: Row(
        children: [
          Container(
            width: 70,
            height: 92,
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(child: _MiniWineBottle(color: color)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '目前酒色預覽',
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '主調：$dominantLabel　濃烈度：$intensity / 5',
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '投入：$total / $max',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: max == 0 ? 0 : total / max,
                    minHeight: 6,
                    color: color,
                    backgroundColor: Colors.white10,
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

class _MiniWineBottle extends StatelessWidget {
  final Color color;

  const _MiniWineBottle({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 72,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: 30,
            height: 54,
            decoration: BoxDecoration(
              color: color.withOpacity(0.92),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(8),
                bottom: Radius.circular(10),
              ),
              border: Border.all(color: Colors.white24),
            ),
          ),
          Positioned(
            top: 2,
            child: Container(
              width: 13,
              height: 24,
              decoration: BoxDecoration(
                color: color.withOpacity(0.85),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(3),
                ),
                border: Border.all(color: Colors.white24),
              ),
            ),
          ),
          Positioned(
            bottom: 20,
            child: Container(
              width: 25,
              height: 13,
              color: const Color(0xFFE2D5BE).withOpacity(0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class _IngredientRow extends StatelessWidget {
  final String imagePath;
  final String name;
  final String attributeName;
  final int held;
  final int selected;
  final bool canMinus;
  final bool canPlus;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  const _IngredientRow({
    required this.imagePath,
    required this.name,
    required this.attributeName,
    required this.held,
    required this.selected,
    required this.canMinus,
    required this.canPlus,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Image.asset(
              imagePath,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  const Icon(Icons.eco_rounded, color: AppColors.bodyText),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$attributeName屬性 · 持有 $held',
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: canMinus ? onMinus : null,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '$selected',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            onPressed: canPlus ? onPlus : null,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _AttributePanel extends StatelessWidget {
  final FirstBrewAttributes attributes;

  const _AttributePanel({required this.attributes});

  @override
  Widget build(BuildContext context) {
    final values = <FirstBrewAttribute, int>{
      FirstBrewAttribute.sweetness: attributes.sweetness,
      FirstBrewAttribute.aroma: attributes.aroma,
      FirstBrewAttribute.acidity: attributes.acidity,
      FirstBrewAttribute.body: attributes.body,
      FirstBrewAttribute.tannin: attributes.tannin,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '基礎風味比例',
            style: TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          ...values.entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      FirstBrewConfig.attributeNameZh(entry.key),
                      style: const TextStyle(color: AppColors.bodyText),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: entry.value / 100,
                        minHeight: 7,
                        color: FirstBrewConfig.baseColors[entry.key],
                        backgroundColor: Colors.white10,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${entry.value}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            '完成時每項風味會產生 -3 ～ +3 的細微差異。',
            style: TextStyle(color: Colors.white38, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
