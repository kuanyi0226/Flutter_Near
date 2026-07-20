import 'package:flutter/material.dart';

import '../../models/coffee/cafe_dining_room_state.dart';
import '../../models/coffee/cafe_interaction_action.dart';
import '../../models/coffee/cafe_menu_item.dart';
import '../../models/coffee/cafe_seat_state.dart';
import 'cafe_hologram_avatar.dart';
import 'cafe_table_action_effect.dart';

class CafeIsometricScene extends StatelessWidget {
  final CafeDiningRoomState room;
  final DateTime now;
  final String currentUid;
  final String? selectedSeatId;
  final bool animationsEnabled;
  final bool reducedMotion;
  final int? focusedTableNumber;
  final ValueChanged<String> onSeatTap;

  const CafeIsometricScene({
    super.key,
    required this.room,
    required this.now,
    required this.currentUid,
    required this.selectedSeatId,
    required this.animationsEnabled,
    required this.reducedMotion,
    this.focusedTableNumber,
    required this.onSeatTap,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AnimatedSwitcher(
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 320),
          child: focusedTableNumber == null
              ? _DiningRoomOverview(
                  key: const ValueKey('cafe_room_overview'),
                  room: room,
                  now: now,
                  currentUid: currentUid,
                  animationsEnabled: animationsEnabled,
                  reducedMotion: reducedMotion,
                )
              : _FocusedTableScene(
                  key: ValueKey('focused_table_$focusedTableNumber'),
                  tableNumber: focusedTableNumber!,
                  room: room,
                  now: now,
                  currentUid: currentUid,
                  animationsEnabled: animationsEnabled,
                  reducedMotion: reducedMotion,
                ),
        ),
      ),
    );
  }
}

class _DiningRoomOverview extends StatelessWidget {
  final CafeDiningRoomState room;
  final DateTime now;
  final String currentUid;
  final bool animationsEnabled;
  final bool reducedMotion;

  const _DiningRoomOverview({
    super.key,
    required this.room,
    required this.now,
    required this.currentUid,
    required this.animationsEnabled,
    required this.reducedMotion,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/cafe_3d/sprites/cafe_dining_room_interior_front.webp',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.high,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x33000000),
                    Colors.transparent,
                    Color(0x44000000),
                  ],
                  stops: [0, .55, 1],
                ),
              ),
            ),
            for (final placement in _tablePlacements)
              Positioned.fill(
                child: _PerspectiveTableOverlay(
                  key: Key('cafe_table_${placement.tableNumber}'),
                  placement: placement,
                  room: room,
                  now: now,
                  currentUid: currentUid,
                  animationsEnabled: animationsEnabled,
                  reducedMotion: reducedMotion,
                  sceneWidth: width,
                  sceneHeight: height,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PerspectiveTableOverlay extends StatelessWidget {
  final _PerspectiveTablePlacement placement;
  final CafeDiningRoomState room;
  final DateTime now;
  final String currentUid;
  final bool animationsEnabled;
  final bool reducedMotion;
  final double sceneWidth;
  final double sceneHeight;

  const _PerspectiveTableOverlay({
    super.key,
    required this.placement,
    required this.room,
    required this.now,
    required this.currentUid,
    required this.animationsEnabled,
    required this.reducedMotion,
    required this.sceneWidth,
    required this.sceneHeight,
  });

  @override
  Widget build(BuildContext context) {
    final seatAId = 'table_${placement.tableNumber}_a';
    final seatBId = 'table_${placement.tableNumber}_b';
    final seatA = room.activeSeat(seatAId, now);
    final seatB = room.activeSeat(seatBId, now);
    final actionSeat = _latestRecentActionSeat([seatA, seatB]);
    final action = CafeInteractionAction.fromId(actionSeat?.lastAction);
    final baseScale = (sceneWidth / 390).clamp(.76, 1.0);
    return Stack(
      children: [
        _seat(
          seatId: seatAId,
          occupant: seatA,
          anchor: placement.seatA,
          scale: baseScale * placement.seatA.scale,
        ),
        _seat(
          seatId: seatBId,
          occupant: seatB,
          anchor: placement.seatB,
          scale: baseScale * placement.seatB.scale,
        ),
        if (actionSeat?.actionAt != null && action != null)
          Positioned(
            left: sceneWidth * placement.label.dx - 20,
            top: sceneHeight * placement.label.dy - 48,
            child: CafeTableActionEffect(
              key: ValueKey(
                'overview_${actionSeat!.seatId}_${actionSeat.actionAt!.microsecondsSinceEpoch}',
              ),
              action: action,
              compact: true,
              reducedMotion: reducedMotion,
            ),
          ),
        Positioned(
          left: sceneWidth * placement.label.dx - 10,
          top: sceneHeight * placement.label.dy - 10,
          child: IgnorePointer(
            child: Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF151A19).withValues(alpha: .82),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x668BAAA3)),
              ),
              child: Text(
                '${placement.tableNumber}',
                style: const TextStyle(
                  color: Color(0xFFD6BE8C),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _seat({
    required String seatId,
    required CafeSeatState? occupant,
    required _SeatAnchor anchor,
    required double scale,
  }) {
    if (occupant == null) return const SizedBox.shrink();
    return Positioned(
      key: Key('cafe_occupant_$seatId'),
      left: sceneWidth * anchor.x - 36 * scale,
      top: sceneHeight * anchor.y - 51 * scale,
      child: IgnorePointer(
        child: Transform.scale(
          alignment: Alignment.topLeft,
          scale: scale,
          child: CafeHologramAvatar(
            seat: occupant,
            isCurrentUser: occupant.uid == currentUid,
            animationsEnabled: animationsEnabled,
            reducedMotion: reducedMotion,
            showName: true,
          ),
        ),
      ),
    );
  }
}

class _FocusedTableScene extends StatelessWidget {
  final int tableNumber;
  final CafeDiningRoomState room;
  final DateTime now;
  final String currentUid;
  final bool animationsEnabled;
  final bool reducedMotion;

  const _FocusedTableScene({
    super.key,
    required this.tableNumber,
    required this.room,
    required this.now,
    required this.currentUid,
    required this.animationsEnabled,
    required this.reducedMotion,
  });

  @override
  Widget build(BuildContext context) {
    final mySeat = room.activeSeatForUser(currentUid, now);
    final partner = mySeat == null
        ? null
        : room.tablePartner(mySeat.seatId, now);
    final actionSeat = _latestRecentActionSeat([mySeat, partner]);
    final action = CafeInteractionAction.fromId(actionSeat?.lastAction);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/cafe_3d/sprites/cafe_table_focus_front.webp',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.high,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x22000000),
                    Colors.transparent,
                    Color(0x55000000),
                  ],
                  stops: [0, .70, 1],
                ),
              ),
            ),
            if (partner != null)
              Positioned(
                left: width * .5 - 36,
                top: height * .265,
                child: CafeHologramAvatar(
                  seat: partner,
                  isCurrentUser: false,
                  animationsEnabled: animationsEnabled,
                  reducedMotion: reducedMotion,
                  showName: true,
                ),
              ),
            if (partner != null)
              _FocusedFood(
                seat: partner,
                left: width * .58,
                top: height * .36,
                foodSize: width * .13,
              ),
            if (mySeat != null)
              _FocusedFood(
                seat: mySeat,
                left: width * .25,
                top: height * .43,
                foodSize: width * .17,
              ),
            if (actionSeat?.actionAt != null && action != null)
              Positioned(
                left: width * .5 - 52,
                top: height * .47,
                child: CafeTableActionEffect(
                  key: ValueKey(
                    'focused_${actionSeat!.seatId}_${actionSeat.actionAt!.microsecondsSinceEpoch}',
                  ),
                  action: action,
                  reducedMotion: reducedMotion,
                ),
              ),
            if (partner == null)
              Positioned(
                left: width * .25,
                right: width * .25,
                top: height * .30,
                child: const Text(
                  '對面座位仍空著',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FocusedFood extends StatelessWidget {
  final CafeSeatState seat;
  final double left;
  final double top;
  final double foodSize;

  const _FocusedFood({
    required this.seat,
    required this.left,
    required this.top,
    required this.foodSize,
  });

  @override
  Widget build(BuildContext context) {
    final item = CafeMenuItem.findById(seat.menuItemId);
    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: item == null
            ? null
            : Image.asset(
                item.assetPath,
                width: foodSize.clamp(46, 72),
                height: foodSize.clamp(46, 72),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
      ),
    );
  }
}

class _PerspectiveTablePlacement {
  final int tableNumber;
  final _SeatAnchor seatA;
  final _SeatAnchor seatB;
  final Offset label;

  const _PerspectiveTablePlacement(
    this.tableNumber,
    this.seatA,
    this.seatB,
    this.label,
  );
}

class _SeatAnchor {
  final double x;
  final double y;
  final double scale;

  const _SeatAnchor(this.x, this.y, this.scale);
}

CafeSeatState? _latestRecentActionSeat(Iterable<CafeSeatState?> seats) {
  CafeSeatState? latest;
  for (final seat in seats) {
    final actionAt = seat?.actionAt;
    if (seat == null ||
        actionAt == null ||
        CafeInteractionAction.fromId(seat.lastAction) == null ||
        !_actionIsRecent(actionAt)) {
      continue;
    }
    if (latest?.actionAt == null || actionAt.isAfter(latest!.actionAt!)) {
      latest = seat;
    }
  }
  return latest;
}

bool _actionIsRecent(DateTime actionAt) {
  final age = DateTime.now().difference(actionAt);
  return age >= const Duration(seconds: -2) &&
      age <= const Duration(seconds: 4);
}

const _tablePlacements = [
  _PerspectiveTablePlacement(
    1,
    _SeatAnchor(.266, .449, .72),
    _SeatAnchor(.244, .501, .78),
    Offset(.270, .505),
  ),
  _PerspectiveTablePlacement(
    2,
    _SeatAnchor(.705, .449, .72),
    _SeatAnchor(.760, .501, .78),
    Offset(.730, .505),
  ),
  _PerspectiveTablePlacement(
    3,
    _SeatAnchor(.245, .530, .86),
    _SeatAnchor(.095, .620, 1.0),
    Offset(.225, .575),
  ),
  _PerspectiveTablePlacement(
    4,
    _SeatAnchor(.755, .530, .86),
    _SeatAnchor(.905, .620, 1.0),
    Offset(.775, .575),
  ),
];
