import 'package:flutter/material.dart';

import '../../models/coffee/cafe_menu_item.dart';
import '../../models/coffee/cafe_seat_state.dart';

class CafeOrderPanel extends StatelessWidget {
  final String? selectedSeatId;
  final CafeSeatState? selectedOccupant;
  final CafeSeatState? mySeat;
  final CafeMenuItem? selectedMenuItem;
  final bool isSubmitting;
  final VoidCallback? onOrder;
  final VoidCallback? onLeave;

  const CafeOrderPanel({
    super.key,
    required this.selectedSeatId,
    required this.selectedOccupant,
    required this.mySeat,
    required this.selectedMenuItem,
    required this.isSubmitting,
    this.onOrder,
    this.onLeave,
  });

  @override
  Widget build(BuildContext context) {
    final seatLabel = selectedSeatId == null
        ? '尚未選擇座位'
        : '第 ${_tableNumber(selectedSeatId!)} 桌・${selectedSeatId!.endsWith('_a') ? 'A' : 'B'} 席';
    final status = selectedOccupant == null
        ? '入座後選擇餐點'
        : selectedOccupant!.uid == mySeat?.uid
        ? '目前餐點：${selectedOccupant!.menuItemName}'
        : '已有過客入座・${selectedOccupant!.menuItemName}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      decoration: const BoxDecoration(
        color: Color(0xFF241C18),
        border: Border(top: BorderSide(color: Color(0xFF5A4938))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  seatLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE4C48C),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  selectedMenuItem == null
                      ? status
                      : '目前餐點：${selectedMenuItem!.nameZh}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (mySeat != null)
            OutlinedButton(
              onPressed: isSubmitting ? null : onLeave,
              child: const Text('離席'),
            )
          else
            FilledButton.icon(
              onPressed: isSubmitting ? null : onOrder,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF80643D),
                foregroundColor: Colors.white,
              ),
              icon: isSubmitting
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.restaurant_menu, size: 18),
              label: const Text('選餐入座'),
            ),
        ],
      ),
    );
  }

  String _tableNumber(String seatId) => seatId.split('_')[1];
}
