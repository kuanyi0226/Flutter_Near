import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/regional_events/thor_storm_outage_game.dart';

void main() {
  testWidgets('三個階段的互動畫布都會撐滿可玩區域', (tester) async {
    for (final stage in ThorStormStage.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 320,
              height: 520,
              child: ThorStormOutageGame(
                stage: stage,
                seed: 7,
                paused: false,
                onScoreChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));

      final game = find.byType(ThorStormOutageGame);
      final paint = find.descendant(
        of: game,
        matching: find.byType(CustomPaint),
      );
      expect(tester.getSize(game), const Size(320, 520));
      expect(tester.getSize(paint.last), const Size(320, 520));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('妙爾尼爾必須後拉命中光圈，召回與崩解後維持 40 分', (tester) async {
    var score = 0;
    var finaleCount = 0;
    var completionCount = 0;
    var feedback = '';

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: ThorStormOutageGame(
              stage: ThorStormStage.defeatGiant,
              seed: 19,
              paused: false,
              onScoreChanged: (value) => score = value,
              onFeedback: (value) => feedback = value,
              onFinaleStarted: () => finaleCount++,
              onStageCompleted: () => completionCount++,
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(ThorStormOutageGame));
    Offset at(double x, double y) =>
        Offset(rect.left + rect.width * x, rect.top + rect.height * y);

    await tester.tapAt(at(.5, .30));
    await tester.pump();
    expect(score, 0);

    // 第一個柱頂點擊只負責修復，不再用來切換腳本旁白。
    await tester.tapAt(at(.20, .70));
    await tester.pump();
    expect(score, 3);
    expect(feedback, isEmpty);

    for (final x in [.50, .80]) {
      await tester.tapAt(at(x, .70));
      await tester.pump();
    }
    expect(score, 10);

    // 只點一下不會投擲。
    await tester.tapAt(at(.5, .84));
    await tester.pump(const Duration(milliseconds: 300));
    expect(score, 10);

    for (var hit = 1; hit <= 3; hit++) {
      // 從錘子向下後拉，反方向彈射到巨人身上的命中圈。
      final hammerGesture = await tester.startGesture(at(.5, .84));
      await tester.pump(const Duration(milliseconds: 80));
      await hammerGesture.moveTo(at(.5, .90));
      await tester.pump(const Duration(milliseconds: 80));
      await hammerGesture.moveTo(at(.5, .98));
      await tester.pump(const Duration(milliseconds: 80));
      await hammerGesture.up();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(score, 10 + hit * 5, reason: feedback);

      await tester.tapAt(at(.5, .38));
      await tester.pump(const Duration(milliseconds: 1200));
    }
    expect(score, 30);

    // 太早點擊第一個節點不算成功。
    await tester.tapAt(at(.22, .64));
    await tester.pump();
    expect(score, 30);

    for (final node in const [
      Offset(.22, .64),
      Offset(.38, .51),
      Offset(.62, .51),
      Offset(.78, .64),
      Offset(.50, .35),
    ]) {
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.tapAt(at(node.dx, node.dy));
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(score, 40);
    expect(finaleCount, 1);

    await tester.pump(const Duration(milliseconds: 1900));
    expect(score, 40);
    expect(completionCount, 1);
    expect(tester.takeException(), isNull);
  });
}
