import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/models/coffee/cafe_interaction_action.dart';
import 'package:near/widgets/coffee/cafe_interaction_overlay.dart';

void main() {
  testWidgets('對面無人時仍顯示互動入口與等待狀態', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeInteractionOverlay(
            enabled: false,
            hasPartner: false,
            onAction: (_) async => true,
          ),
        ),
      ),
    );

    expect(find.text('等待對面座位入座後即可互動'), findsOneWidget);
    expect(find.text('打招呼'), findsOneWidget);
    expect(find.text('點頭'), findsOneWidget);
    expect(find.text('微笑'), findsOneWidget);
    expect(find.text('乾杯'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byType(OutlinedButton).first)
          .onPressed,
      isNull,
    );
  });

  testWidgets('後端成功前不顯示成功字樣，成功後才顯示動作回饋', (tester) async {
    final result = Completer<bool>();
    CafeInteractionAction? calledAction;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeInteractionOverlay(
            enabled: true,
            onAction: (action) {
              calledAction = action;
              return result.future;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('打招呼'));
    await tester.pump();

    expect(calledAction, CafeInteractionAction.wave);
    expect(find.text('你向對面揮手打招呼'), findsNothing);

    result.complete(true);
    await tester.pump();
    expect(find.text('你向對面揮手打招呼'), findsOneWidget);
  });

  testWidgets('冷卻或送出失敗時不顯示成功字樣', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeInteractionOverlay(
            enabled: true,
            onAction: (_) async => false,
          ),
        ),
      ),
    );

    await tester.tap(find.text('點頭'));
    await tester.pump();

    expect(find.text('你向對面點了點頭'), findsNothing);
    expect(find.byKey(const ValueKey('no_feedback')), findsOneWidget);
  });
}
