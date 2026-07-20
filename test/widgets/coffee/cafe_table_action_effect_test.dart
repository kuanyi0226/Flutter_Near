import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/models/coffee/cafe_interaction_action.dart';
import 'package:near/widgets/coffee/cafe_table_action_effect.dart';

void main() {
  testWidgets('每個互動動作都有獨立餐桌特效', (tester) async {
    for (final action in CafeInteractionAction.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CafeTableActionEffect(action: action, reducedMotion: true),
          ),
        ),
      );

      expect(find.byKey(Key('cafe_table_effect_${action.id}')), findsOneWidget);
      expect(find.text(action.label), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
