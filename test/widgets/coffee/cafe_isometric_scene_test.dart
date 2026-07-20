import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/models/coffee/cafe_dining_room_state.dart';
import 'package:near/widgets/coffee/cafe_isometric_scene.dart';

void main() {
  final now = DateTime.utc(2026, 7, 19, 12);

  Widget buildScene(CafeDiningRoomState room, {int? focusedTableNumber}) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 320,
          height: 360,
          child: CafeIsometricScene(
            room: room,
            now: now,
            currentUid: 'me',
            selectedSeatId: null,
            animationsEnabled: false,
            reducedMotion: true,
            focusedTableNumber: focusedTableNumber,
            onSeatTap: (_) {},
          ),
        ),
      ),
    );
  }

  testWidgets('小尺寸畫面渲染時沒有 overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildScene(const CafeDiningRoomState()));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('3D 場景固定渲染四張桌子且不提供選位控制', (tester) async {
    await tester.pumpWidget(buildScene(const CafeDiningRoomState()));

    for (var table = 1; table <= 4; table++) {
      expect(find.byKey(Key('cafe_table_$table')), findsOneWidget);
      expect(find.byKey(Key('cafe_seat_table_${table}_a')), findsNothing);
      expect(find.byKey(Key('cafe_seat_table_${table}_b')), findsNothing);
    }
    expect(find.byIcon(Icons.add), findsNothing);
  });

  testWidgets('沒有頭像時顯示人物 fallback', (tester) async {
    final room = CafeDiningRoomState.fromMap({
      'seats': {
        'table_1_a': {
          'uid': 'me',
          'userName': '過客',
          'menuItemId': 'ember_caramel_pudding',
          'menuItemName': '餘燼焦糖布丁',
          'expiresAt': now.add(const Duration(minutes: 5)),
        },
      },
    });

    await tester.pumpWidget(buildScene(room));
    await tester.pump();

    expect(find.byIcon(Icons.face_rounded), findsOneWidget);
    expect(find.text('過客'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('全景模式不顯示桌上餐點', (tester) async {
    final room = CafeDiningRoomState.fromMap({
      'seats': {
        'table_1_a': {
          'uid': 'me',
          'userName': '過客',
          'menuItemId': 'ember_caramel_pudding',
          'menuItemName': '餘燼焦糖布丁',
          'expiresAt': now.add(const Duration(minutes: 5)),
        },
      },
    });

    await tester.pumpWidget(buildScene(room));

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName.contains(
              'ember_caramel_pudding',
            ),
      ),
      findsNothing,
    );
  });

  testWidgets('近期互動會在餐桌上顯示對應特效', (tester) async {
    final actionTime = DateTime.now();
    final room = CafeDiningRoomState.fromMap({
      'seats': {
        'table_1_a': {
          'uid': 'me',
          'userName': '過客',
          'menuItemId': 'ember_caramel_pudding',
          'menuItemName': '餘燼焦糖布丁',
          'expiresAt': now.add(const Duration(minutes: 5)),
          'lastAction': 'wave',
          'actionAt': actionTime,
        },
      },
    });

    await tester.pumpWidget(buildScene(room));

    expect(find.byKey(const Key('cafe_table_effect_wave')), findsOneWidget);
  });

  testWidgets('聚焦模式改用獨立座位視角並移除全景桌子', (tester) async {
    await tester.pumpWidget(
      buildScene(const CafeDiningRoomState(), focusedTableNumber: 3),
    );

    expect(find.byKey(const ValueKey('focused_table_3')), findsOneWidget);
    expect(find.byKey(const Key('cafe_table_1')), findsNothing);
    expect(find.byKey(const Key('cafe_table_2')), findsNothing);
    expect(find.byKey(const Key('cafe_table_3')), findsNothing);
    expect(find.byKey(const Key('cafe_table_4')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
