import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/materials/cafe_topic_cards.dart';
import 'package:near/models/coffee/cafe_topic_round_state.dart';
import 'package:near/widgets/coffee/cafe_topic_card.dart';

void main() {
  CafeTopicRoundState round({
    Set<String> completed = const {},
    bool revealReady = false,
  }) {
    final now = DateTime.now();
    return CafeTopicRoundState(
      tableId: 'table_1',
      roundId: 'round_1',
      sessionSeed: 4,
      sequence: 0,
      participantUids: const ['me', 'partner'],
      completedUids: completed,
      appearsAt: now.subtract(const Duration(seconds: 1)),
      expiresAt: now.add(const Duration(minutes: 3)),
      advanceAfter: revealReady ? now.add(const Duration(minutes: 2)) : null,
      revealReady: revealReady,
    );
  }

  Widget buildCard({
    required CafeTopicRoundState topic,
    required Future<bool> Function(String? answer) onSubmit,
    Future<CafeTopicReveal?> Function()? onLoadReveal,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: CafeTopicCard(
          round: topic,
          currentUid: 'me',
          onSubmit: onSubmit,
          onLoadReveal: onLoadReveal ?? () async => null,
          onAdvance: () async => true,
        ),
      ),
    );
  }

  testWidgets('話題浮現後可回答，輸入期間不寫入', (tester) async {
    String? submittedAnswer;
    final topic = round();
    await tester.pumpWidget(
      buildCard(
        topic: topic,
        onSubmit: (answer) async {
          submittedAnswer = answer;
          return true;
        },
      ),
    );

    final prompt = CafeTopicCards.forRound(sessionSeed: 4, sequence: 0);
    expect(find.text(prompt.question), findsOneWidget);
    expect(submittedAnswer, isNull);

    await tester.tap(find.byKey(const Key('cafe_topic_open')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cafe_topic_answer')), '我喜歡窗邊');
    expect(submittedAnswer, isNull);

    await tester.tap(find.byKey(const Key('cafe_topic_submit')));
    await tester.pumpAndSettle();
    expect(submittedAnswer, '我喜歡窗邊');
  });

  testWidgets('自己完成後只顯示等待，不揭露任何答案', (tester) async {
    await tester.pumpWidget(
      buildCard(
        topic: round(completed: {'me'}),
        onSubmit: (_) async => true,
      ),
    );
    await tester.tap(find.byKey(const Key('cafe_topic_open')));
    await tester.pumpAndSettle();

    expect(find.textContaining('等對方慢慢回答'), findsOneWidget);
    expect(find.byKey(const Key('cafe_topic_answer')), findsNothing);
  });

  testWidgets('兩人完成後才載入並揭露雙方答案', (tester) async {
    await tester.pumpWidget(
      buildCard(
        topic: round(completed: {'me', 'partner'}, revealReady: true),
        onSubmit: (_) async => true,
        onLoadReveal: () async => const CafeTopicReveal(
          roundId: 'round_1',
          answers: [
            CafeTopicAnswer(
              userName: '我',
              answer: '窗邊',
              skipped: false,
              isMine: true,
            ),
            CafeTopicAnswer(
              userName: '對面過客',
              answer: null,
              skipped: true,
              isMine: false,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('cafe_topic_open')));
    await tester.pumpAndSettle();

    expect(find.text('窗邊'), findsOneWidget);
    expect(find.text('這題先安靜跳過'), findsOneWidget);
  });
}
