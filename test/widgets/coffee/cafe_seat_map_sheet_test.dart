import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/models/coffee/cafe_dining_room_state.dart';
import 'package:near/widgets/coffee/cafe_seat_map_sheet.dart';

void main() {
  final now = DateTime.utc(2026, 7, 20, 12);

  CafeDiningRoomState roomWithOneOccupiedSeat() {
    return CafeDiningRoomState.fromMap({
      'seats': {
        'table_1_a': {
          'uid': 'other-user',
          'userName': '過客',
          'menuItemId': 'stardust_canele',
          'menuItemName': '星塵可麗露',
          'expiresAt': now.add(const Duration(minutes: 10)),
        },
        'table_1_b': {
          'uid': 'expired-user',
          'userName': '離席過客',
          'menuItemId': 'glimmer_basque',
          'menuItemName': '微光巴斯克',
          'expiresAt': now.subtract(const Duration(minutes: 1)),
        },
      },
    });
  }

  testWidgets('2D 座位表顯示八席與目前空位數', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeSeatMapSheet(room: roomWithOneOccupiedSeat(), now: now),
        ),
      ),
    );

    expect(find.text('目前空位 7 / 8'), findsOneWidget);
    for (var table = 1; table <= 4; table++) {
      expect(find.byKey(Key('cafe_seat_map_table_$table')), findsOneWidget);
      expect(find.byKey(Key('cafe_map_seat_table_${table}_a')), findsOneWidget);
      expect(find.byKey(Key('cafe_map_seat_table_${table}_b')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('已占用座位不可選，空位可選後前往選餐', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await CafeSeatMapSheet.show(
                    context,
                    room: roomWithOneOccupiedSeat(),
                    now: now,
                  );
                },
                child: const Text('開啟座位表'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('開啟座位表'));
    await tester.pumpAndSettle();

    final occupied = tester.widget<InkWell>(
      find.byKey(const Key('cafe_map_seat_table_1_a')),
    );
    expect(occupied.onTap, isNull);

    await tester.tap(find.byKey(const Key('cafe_map_seat_table_2_b')));
    await tester.pump();
    expect(find.text('B 席・已選擇'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cafe_seat_map_continue')));
    await tester.pumpAndSettle();
    expect(result, 'table_2_b');
    expect(tester.takeException(), isNull);
  });
}
