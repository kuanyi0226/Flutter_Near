import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/regional_events/bastet_rat_disaster_game.dart';
import 'package:near/regional_events/regional_event_game_page.dart';
import 'package:near/regional_events/regional_event_models.dart';
import 'package:near/regional_events/regional_event_service.dart';

class _NoopRegionalEventBackend implements RegionalEventBackend {
  @override
  Future<Map<String, dynamic>> beginEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> completeEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
    required int performanceScore,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> exchangeShopItem(String shopItemId) =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> getOverview(String stationId) =>
      throw UnimplementedError();
}

void main() {
  test('最後一關結束後不會重複計入當前關卡分數', () {
    final scores = <String, int>{'find_mice': 20, 'repair_rifts': 25};

    expect(
      calculateRegionalEventDisplayedScore(
        stageScores: scores,
        currentStageId: 'calm_swarm',
        currentScore: 38,
      ),
      83,
    );

    scores['calm_swarm'] = 38;
    expect(
      calculateRegionalEventDisplayedScore(
        stageScores: scores,
        currentStageId: 'calm_swarm',
        currentScore: 38,
      ),
      83,
    );
  });

  testWidgets('玩家按下開始前顯示關卡提示且倒數不會流逝', (tester) async {
    final service = RegionalEventService(
      stationId: 'station',
      backend: _NoopRegionalEventBackend(),
    );
    final event = RegionalEventInstance(
      eventId: '2026-07-23_station_bastet_stardust_rat_disaster',
      stationId: 'station',
      dateKey: '2026-07-23',
      templateId: RegionalEventCatalog.bastet.templateId,
      status: RegionalEventStatus.active,
      startsAt: DateTime(2026, 7, 23),
      endsAt: DateTime(2026, 7, 24),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RegionalEventGamePage(
          event: event,
          service: service,
          stationName: '測試站點',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('芭絲特的行動提示'), findsOneWidget);
    expect(find.text('輕觸小鼠，淨化纏在牠們身上的黑暗星塵'), findsOneWidget);
    expect(find.text('開始'), findsOneWidget);
    expect(find.text('20s'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('20s'), findsOneWidget);

    await tester.tap(find.text('開始'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('芭絲特的行動提示'), findsNothing);
    expect(
      find.text(RegionalEventCatalog.bastet.stages.first.openingLine),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 1800));
    expect(
      find.text(RegionalEventCatalog.bastet.stages.first.briefingLine),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('17s'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('明顯太早不會吃掉音符，稍後同一拍仍可精準得分', (tester) async {
    var score = -1;

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: BastetRatDisasterGame(
              stage: BastetGameStage.calmSwarm,
              seed: 7,
              paused: false,
              onScoreChanged: (value) => score = value,
            ),
          ),
        ),
      ),
    );

    final game = find.byType(BastetRatDisasterGame);
    final rect = tester.getRect(game);
    final target = Offset(
      rect.left + rect.width * .5,
      rect.top + rect.height * .52,
    );

    await tester.tapAt(target);
    await tester.pump();
    expect(score, 0);

    await tester.pump(const Duration(milliseconds: 770));
    await tester.tapAt(target);
    await tester.pump();
    expect(score, 4);
  });

  testWidgets('稍晚命中仍給部分分數', (tester) async {
    var score = -1;

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: BastetRatDisasterGame(
              stage: BastetGameStage.calmSwarm,
              seed: 7,
              paused: false,
              onScoreChanged: (value) => score = value,
            ),
          ),
        ),
      ),
    );

    final game = find.byType(BastetRatDisasterGame);
    final rect = tester.getRect(game);
    final target = Offset(
      rect.left + rect.width * .5,
      rect.top + rect.height * .52,
    );

    await tester.pump(const Duration(milliseconds: 1000));
    await tester.tapAt(target);
    await tester.pump();
    expect(score, 2);
  });

  testWidgets('第一關找完所有鼠影後不等待倒數並直接完成', (tester) async {
    var completionCount = 0;
    const seed = 23;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: BastetRatDisasterGame(
              stage: BastetGameStage.findMice,
              seed: seed,
              paused: false,
              onScoreChanged: (_) {},
              onStageCompleted: () => completionCount++,
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(BastetRatDisasterGame));
    final random = math.Random(seed);
    for (var index = 0; index < 9; index++) {
      final target = Offset(
        rect.left + (.12 + random.nextDouble() * .76) * rect.width,
        rect.top + (.18 + random.nextDouble() * .66) * rect.height,
      );
      await tester.tapAt(target);
      await tester.pump();
    }
    expect(completionCount, 0);
    await tester.pump(const Duration(milliseconds: 520));
    expect(completionCount, 1);
  });

  testWidgets('第二關一次只縫合一條隨機裂縫，完成六條後才過關', (tester) async {
    const seed = 31;
    var score = 0;
    var completionCount = 0;
    final feedback = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: BastetRatDisasterGame(
              stage: BastetGameStage.repairRifts,
              seed: seed,
              paused: false,
              onScoreChanged: (value) => score = value,
              onFeedback: feedback.add,
              onStageCompleted: () => completionCount++,
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(BastetRatDisasterGame));
    final directions = <double>[];
    for (var riftIndex = 0; riftIndex < bastetRiftTotal; riftIndex++) {
      final points = buildBastetRiftPoints(seed, riftIndex);
      final direction = points.last - points.first;
      directions.add(math.atan2(direction.dy, direction.dx));
      final gesture = await tester.startGesture(
        Offset(
          rect.left + points.first.dx * rect.width,
          rect.top + points.first.dy * rect.height,
        ),
      );
      for (final point in points.skip(1)) {
        await gesture.moveTo(
          Offset(
            rect.left + point.dx * rect.width,
            rect.top + point.dy * rect.height,
          ),
          timeStamp: Duration(milliseconds: points.indexOf(point) * 12),
        );
      }
      await gesture.up();
      await tester.pump();
      expect(
        score,
        (riftIndex + 1) * 5,
        reason: feedback.isEmpty ? null : feedback.last,
      );
      expect(completionCount, 0);
      if (riftIndex < bastetRiftTotal - 1) {
        await tester.pump(const Duration(milliseconds: 350));
      }
    }

    expect(directions.toSet().length, greaterThan(1));
    await tester.pump(const Duration(milliseconds: 700));
    expect(completionCount, 1);
  });

  testWidgets('第二關必須從端點沿路徑連續滑到另一端', (tester) async {
    const seed = 47;
    var score = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: BastetRatDisasterGame(
              stage: BastetGameStage.repairRifts,
              seed: seed,
              paused: false,
              onScoreChanged: (value) => score = value,
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(BastetRatDisasterGame));
    final points = buildBastetRiftPoints(seed, 0);
    Offset screenPoint(Offset point) => Offset(
      rect.left + point.dx * rect.width,
      rect.top + point.dy * rect.height,
    );

    final middleStart = await tester.startGesture(
      screenPoint(points[points.length ~/ 2]),
    );
    await middleStart.moveTo(screenPoint(points.last));
    await middleStart.up();
    await tester.pump();
    expect(score, 0);

    final deviated = await tester.startGesture(screenPoint(points.first));
    await deviated.moveTo(
      Offset(rect.left + rect.width * .02, rect.top + rect.height * .02),
    );
    await deviated.moveTo(screenPoint(points.last));
    await deviated.up();
    await tester.pump();
    expect(score, 0);

    final interrupted = await tester.startGesture(screenPoint(points.first));
    for (final point in points.skip(1).take(6)) {
      await interrupted.moveTo(screenPoint(point));
    }
    await interrupted.up();
    await tester.pump();
    expect(score, 0);

    final valid = await tester.startGesture(screenPoint(points.first));
    for (final point in points.skip(1)) {
      await valid.moveTo(screenPoint(point));
    }
    await valid.up();
    await tester.pump();
    expect(score, 5);
  });

  testWidgets('十次節奏命中後播放鼠王敗退並完成關卡', (tester) async {
    var score = 0;
    var completionCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 520,
            child: BastetRatDisasterGame(
              stage: BastetGameStage.calmSwarm,
              seed: 9,
              paused: false,
              onScoreChanged: (value) => score = value,
              onStageCompleted: () => completionCount++,
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(BastetRatDisasterGame));
    final center = Offset(
      rect.left + rect.width * .5,
      rect.top + rect.height * .52,
    );
    for (var hit = 0; hit < 10; hit++) {
      await tester.pump(const Duration(milliseconds: 770));
      await tester.tapAt(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 480));
    }

    expect(score, 40);
    expect(completionCount, 0);
    await tester.pump(const Duration(milliseconds: 1450));
    expect(completionCount, 1);
  });
}
