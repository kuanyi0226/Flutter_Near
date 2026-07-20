import 'package:flutter/material.dart';

import '../../models/coffee/cafe_dining_room_state.dart';

class CafeSeatMapSheet extends StatefulWidget {
  final CafeDiningRoomState room;
  final DateTime now;
  final String? initialSeatId;

  const CafeSeatMapSheet({
    super.key,
    required this.room,
    required this.now,
    this.initialSeatId,
  });

  static Future<String?> show(
    BuildContext context, {
    required CafeDiningRoomState room,
    required DateTime now,
    String? initialSeatId,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF211A16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) =>
          CafeSeatMapSheet(room: room, now: now, initialSeatId: initialSeatId),
    );
  }

  @override
  State<CafeSeatMapSheet> createState() => _CafeSeatMapSheetState();
}

class _CafeSeatMapSheetState extends State<CafeSeatMapSheet> {
  String? _selectedSeatId;

  @override
  void initState() {
    super.initState();
    final initialSeatId = widget.initialSeatId;
    if (initialSeatId != null &&
        widget.room.activeSeat(initialSeatId, widget.now) == null) {
      _selectedSeatId = initialSeatId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final emptyCount = CafeDiningRoomState.seatIds.where((seatId) {
      return widget.room.activeSeat(seatId, widget.now) == null;
    }).length;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .82,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '選擇座位',
                        style: TextStyle(
                          color: Color(0xFFE6C78F),
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        '選好後再挑選餐點',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '關閉',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white60),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: [
                Text(
                  '目前空位 $emptyCount / ${CafeDiningRoomState.seatIds.length}',
                  key: const Key('cafe_seat_map_empty_count'),
                  style: const TextStyle(
                    color: Color(0xFF9CEBE1),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                const _LegendDot(color: Color(0xFF6B9D98), label: '空位'),
                const SizedBox(width: 10),
                const _LegendDot(color: Color(0xFF514944), label: '已占用'),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFF4A3C32)),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.05,
              ),
              itemCount: 4,
              itemBuilder: (context, index) {
                final tableNumber = index + 1;
                return _TableCard(
                  tableNumber: tableNumber,
                  room: widget.room,
                  now: widget.now,
                  selectedSeatId: _selectedSeatId,
                  onSeatSelected: (seatId) {
                    setState(() => _selectedSeatId = seatId);
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: const BoxDecoration(
              color: Color(0xFF241C18),
              border: Border(top: BorderSide(color: Color(0xFF4A3C32))),
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('cafe_seat_map_continue'),
                onPressed: _selectedSeatId == null
                    ? null
                    : () => Navigator.pop(context, _selectedSeatId),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF80643D),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFF403731),
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.restaurant_menu, size: 18),
                label: Text(_selectedSeatId == null ? '請先選擇空位' : '選好座位・前往選餐'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TableCard extends StatelessWidget {
  final int tableNumber;
  final CafeDiningRoomState room;
  final DateTime now;
  final String? selectedSeatId;
  final ValueChanged<String> onSeatSelected;

  const _TableCard({
    required this.tableNumber,
    required this.room,
    required this.now,
    required this.selectedSeatId,
    required this.onSeatSelected,
  });

  @override
  Widget build(BuildContext context) {
    final seatAId = 'table_${tableNumber}_a';
    final seatBId = 'table_${tableNumber}_b';
    return Container(
      key: Key('cafe_seat_map_table_$tableNumber'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF302721),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF564638)),
      ),
      child: Column(
        children: [
          Expanded(
            child: _SeatButton(
              seatId: seatAId,
              label: 'A 席',
              occupied: room.activeSeat(seatAId, now) != null,
              selected: selectedSeatId == seatAId,
              onSelected: onSeatSelected,
            ),
          ),
          Container(
            height: 38,
            margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF6B5038),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0xFF9A774D)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x55000000),
                  blurRadius: 5,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              '第 $tableNumber 桌',
              style: const TextStyle(
                color: Color(0xFFF0D5A1),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: _SeatButton(
              seatId: seatBId,
              label: 'B 席',
              occupied: room.activeSeat(seatBId, now) != null,
              selected: selectedSeatId == seatBId,
              onSelected: onSeatSelected,
            ),
          ),
        ],
      ),
    );
  }
}

class _SeatButton extends StatelessWidget {
  final String seatId;
  final String label;
  final bool occupied;
  final bool selected;
  final ValueChanged<String> onSelected;

  const _SeatButton({
    required this.seatId,
    required this.label,
    required this.occupied,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final color = occupied
        ? const Color(0xFF514944)
        : selected
        ? const Color(0xFFE2BE74)
        : const Color(0xFF6B9D98);
    final status = occupied
        ? '已占用'
        : selected
        ? '已選擇'
        : '空位';
    return Semantics(
      button: true,
      enabled: !occupied,
      selected: selected,
      label: '$label・$status',
      child: Material(
        color: color.withValues(alpha: selected ? .22 : .10),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: Key('cafe_map_seat_$seatId'),
          onTap: occupied ? null : () => onSelected(seatId),
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: color, width: selected ? 2 : 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  occupied
                      ? Icons.event_seat
                      : selected
                      ? Icons.check_circle_outline
                      : Icons.event_seat_outlined,
                  color: color,
                  size: 17,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    '$label・$status',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: occupied ? Colors.white38 : color,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
      ],
    );
  }
}
