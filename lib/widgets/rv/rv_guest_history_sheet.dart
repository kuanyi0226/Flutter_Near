import 'package:flutter/material.dart';

import '../../classes/rv/rv_guest_interaction.dart';
import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/rv/rv_service.dart';
import 'rv_room_scene.dart';

class RVGuestHistorySheet extends StatefulWidget {
  final String ownerUid;
  final RVService service;

  const RVGuestHistorySheet({
    super.key,
    required this.ownerUid,
    required this.service,
  });

  @override
  State<RVGuestHistorySheet> createState() => _RVGuestHistorySheetState();
}

class _RVGuestHistorySheetState extends State<RVGuestHistorySheet> {
  late Future<List<RVGuestInteraction>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.service.loadGuestInteractions(widget.ownerUid);
  }

  void _retry() => setState(() {
    _future = widget.service.loadGuestInteractions(widget.ownerUid);
  });

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.cardBackground,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(
      top: false,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.bodyText.withValues(alpha: .42),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Row(
              children: [
                Icon(Icons.door_front_door_outlined, color: RVPalette.cream),
                SizedBox(width: 10),
                Text(
                  '訪客記錄',
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: RVPalette.cream.withValues(alpha: .12)),
          Expanded(
            child: FutureBuilder<List<RVGuestInteraction>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(color: RVPalette.cream),
                  );
                }
                if (snapshot.hasError) {
                  return _HistoryMessage(
                    text: '暫時無法讀取訪客記錄。',
                    actionLabel: '重新載入',
                    onAction: _retry,
                  );
                }
                final interactions = snapshot.data ?? const [];
                if (interactions.isEmpty) {
                  return const _HistoryMessage(text: '還沒有訪客留下互動記錄。');
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  itemCount: interactions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _HistoryTile(interaction: interactions[index]),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _HistoryTile extends StatelessWidget {
  final RVGuestInteraction interaction;
  const _HistoryTile({required this.interaction});

  @override
  Widget build(BuildContext context) {
    final itemId = interaction.targetItemId;
    final item = itemId == null ? null : InventoryDictionary.get(itemId);
    final targetName = item?.nameZh ?? '花卉';
    final message = switch (interaction.type) {
      RVGuestInteractionType.visit => '${interaction.actorName}訪問了你的房車',
      RVGuestInteractionType.water =>
        '${interaction.actorName}為你的$targetName澆水',
      RVGuestInteractionType.fertilize =>
        '${interaction.actorName}為你的$targetName施肥',
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RVPalette.cream.withValues(alpha: .16)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: RVPalette.cream.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: item != null && item.imagePath.isNotEmpty
                ? Image.asset(
                    item.imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.local_florist_outlined,
                      color: RVPalette.cream,
                    ),
                  )
                : const Icon(
                    Icons.door_front_door_outlined,
                    color: RVPalette.cream,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _date(interaction.at),
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 14,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.year}/${local.month.toString().padLeft(2, '0')}/'
        '${local.day.toString().padLeft(2, '0')}';
  }
}

class _HistoryMessage extends StatelessWidget {
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _HistoryMessage({this.actionLabel, this.onAction, required this.text});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.bodyText),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    ),
  );
}
