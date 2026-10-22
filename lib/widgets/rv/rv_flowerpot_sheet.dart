import 'package:flutter/material.dart';

import '../../classes/rv/rv_component.dart';
import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/rv/rv_service.dart';
import 'rv_room_scene.dart';

class RVFlowerpotSheet extends StatefulWidget {
  final String ownerUid;
  final int potNumber;
  final RVComponent component;
  final bool owner;
  final RVService service;
  final ValueChanged<RVStatus> onStatusChanged;

  const RVFlowerpotSheet({
    super.key,
    required this.ownerUid,
    required this.potNumber,
    required this.component,
    required this.owner,
    required this.service,
    required this.onStatusChanged,
  });

  @override
  State<RVFlowerpotSheet> createState() => _RVFlowerpotSheetState();
}

class _RVFlowerpotSheetState extends State<RVFlowerpotSheet> {
  late RVComponent _component;
  Map<String, int>? _inventory;
  bool _loadingInventory = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _component = widget.component;
    if (widget.owner && _component.plant == null) _loadInventory();
  }

  Future<void> _loadInventory() async {
    if (_loadingInventory) return;
    setState(() => _loadingInventory = true);
    try {
      final inventory = await widget.service.loadPlantInventory();
      if (mounted) setState(() => _inventory = inventory);
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _loadingInventory = false);
    }
  }

  Future<void> _submit(String action, {RVPlantSpecies? species}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final status = await widget.service.plantAction(
        ownerUid: widget.ownerUid,
        componentId: _component.id,
        action: action,
        species: species?.id,
      );
      widget.onStatusChanged(status);
      final matching = status.components
          .where((component) => component.id == _component.id)
          .firstOrNull;
      if (!mounted) return;
      if (matching == null || action == 'harvest' || action == 'remove') {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _component = matching;
        if (action == 'plant' && species != null && _inventory != null) {
          _inventory![species.seedId] = ((_inventory![species.seedId] ?? 1) - 1)
              .clamp(0, 999999)
              .toInt();
        }
        if (action == 'fertilize' && _inventory != null) {
          _inventory!['[item]fertilizer'] =
              ((_inventory!['[item]fertilizer'] ?? 1) - 1)
                  .clamp(0, 999999)
                  .toInt();
        }
      });
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message.replaceFirst('Exception: ', ''))),
    );
  }

  String _stageLabel(RVPlantState plant) =>
      switch (plant.stageAt(DateTime.now())) {
        RVPlantStage.seedling => '幼苗',
        RVPlantStage.growing => '成長期',
        RVPlantStage.mature => '成熟',
        RVPlantStage.dead => '枯萎',
      };

  @override
  Widget build(BuildContext context) {
    final plant = _component.plant;
    return Material(
      color: AppColors.cardBackground,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: RVPalette.cream.withValues(alpha: .35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                '花盆 ${widget.potNumber}',
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              if (plant == null) _seedChooser() else _plantStatus(plant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seedChooser() {
    if (!widget.owner) return const SizedBox.shrink();
    if (_loadingInventory && _inventory == null) {
      return const Center(
        child: CircularProgressIndicator(color: RVPalette.cream),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '從背包選擇一包種子',
          style: TextStyle(color: AppColors.bodyText, fontSize: 14),
        ),
        const SizedBox(height: 10),
        for (final species in RVPlantSpecies.values)
          _SeedTile(
            species: species,
            count: _inventory?[species.seedId] ?? 0,
            enabled: !_submitting && (_inventory?[species.seedId] ?? 0) > 0,
            onTap: () => _submit('plant', species: species),
          ),
      ],
    );
  }

  Widget _plantStatus(RVPlantState plant) {
    final action = _component.actionLabel(
      owner: widget.owner,
      viewerUid: widget.service.currentUid,
      now: DateTime.now(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 88,
              height: 88,
              child: RVFurnitureThumbnail(component: _component),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    InventoryDictionary.get(plant.species.materialId).nameZh,
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${_stageLabel(plant)} · 成長值 ${plant.growth}/${plant.species.maturityGrowth}',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (action != null) ...[
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _submitting
                ? null
                : () => _submit(switch (action) {
                    '種植' => 'plant',
                    '澆水' => 'water',
                    '施肥' => 'fertilize',
                    '採收' => 'harvest',
                    '剷除' => 'remove',
                    _ => action,
                  }),
            style: FilledButton.styleFrom(
              backgroundColor: RVPalette.cream,
              foregroundColor: RVPalette.ink,
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(_submitting ? '處理中…' : action),
          ),
        ],
      ],
    );
  }
}

class _SeedTile extends StatelessWidget {
  final RVPlantSpecies species;
  final int count;
  final bool enabled;
  final VoidCallback onTap;

  const _SeedTile({
    required this.species,
    required this.count,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final definition = InventoryDictionary.get(species.seedId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        enabled: enabled,
        onTap: enabled ? onTap : null,
        tileColor: AppColors.backgroundDark.withValues(alpha: .64),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: SizedBox(
          width: 48,
          height: 48,
          child: Image.asset(definition.imagePath, fit: BoxFit.contain),
        ),
        title: Text(
          definition.nameZh,
          style: const TextStyle(color: AppColors.titleText),
        ),
        trailing: Text(
          '× $count',
          style: TextStyle(
            color: enabled ? RVPalette.cream : AppColors.bodyText,
          ),
        ),
      ),
    );
  }
}
