import 'package:flutter_test/flutter_test.dart';
import 'package:near/classes/station_user.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/models/coffee/cafe_interaction_action.dart';
import 'package:near/models/coffee/cafe_menu_item.dart';
import 'package:near/services/station/cafe_dining_service.dart';

class _FakeBackend implements CafeDiningBackend {
  int occupyCalls = 0;
  String? lastSeatId;
  String? lastMenuItemId;
  String? lastAction;
  String? lastTopicRoundId;
  String? lastTopicAnswer;
  bool? lastTopicSkipped;
  bool leaveResult = true;

  @override
  Future<Map<String, dynamic>> occupySeat({
    required String stationId,
    required String seatId,
    required String menuItemId,
  }) async {
    occupyCalls++;
    lastSeatId = seatId;
    lastMenuItemId = menuItemId;
    return {'remainingCoins': 7};
  }

  @override
  Future<bool> leaveSeat({required String stationId}) async => leaveResult;

  @override
  Future<void> sendInteraction({
    required String stationId,
    required String action,
  }) async {
    lastAction = action;
  }

  @override
  Future<void> submitTopicResponse({
    required String stationId,
    required String roundId,
    required bool skipped,
    String? answer,
  }) async {
    lastTopicRoundId = roundId;
    lastTopicAnswer = answer;
    lastTopicSkipped = skipped;
  }

  @override
  Future<Map<String, dynamic>> fetchTopicReveal({
    required String stationId,
    required String roundId,
  }) async {
    return {
      'roundId': roundId,
      'answers': [
        {'userName': '我', 'answer': '窗邊', 'skipped': false, 'isMine': true},
        {'userName': '對面過客', 'answer': null, 'skipped': true, 'isMine': false},
      ],
    };
  }

  @override
  Future<bool> advanceTopic({
    required String stationId,
    required String roundId,
  }) async {
    lastTopicRoundId = roundId;
    return true;
  }
}

void main() {
  tearDown(() => AppData.stationUser = null);

  test('占位 service 只傳固定 ID 並同步 server 回傳餘額', () async {
    final backend = _FakeBackend();
    final service = CafeDiningService(stationId: 'station_1', backend: backend);
    AppData.stationUser = StationUser(
      uid: 'u1',
      coin: 10,
      settings: const {'bgmMuted': true},
    );

    final remaining = await service.occupySeat(
      seatId: 'table_2_b',
      menuItem: CafeMenuItem.diningMenu.first,
    );

    expect(remaining, 7);
    expect(backend.occupyCalls, 1);
    expect(backend.lastSeatId, 'table_2_b');
    expect(backend.lastMenuItemId, 'ember_caramel_pudding');
    expect(AppData.stationUser?.coin, 7);
    expect(AppData.stationUser?.settings['bgmMuted'], isTrue);
  });

  test('無效座位不會呼叫 backend', () async {
    final backend = _FakeBackend();
    final service = CafeDiningService(stationId: 'station_1', backend: backend);
    expect(
      () => service.occupySeat(
        seatId: 'table_99_a',
        menuItem: CafeMenuItem.diningMenu.first,
      ),
      throwsArgumentError,
    );
    expect(backend.occupyCalls, 0);
  });

  test('離席結果必須使用後端實際 released 狀態', () async {
    final backend = _FakeBackend()..leaveResult = false;
    final service = CafeDiningService(stationId: 'station_1', backend: backend);

    expect(await service.leaveSeat(), isFalse);
    backend.leaveResult = true;
    expect(await service.leaveSeat(), isTrue);
  });

  test('互動 cooldown 為 5 秒', () {
    final now = DateTime.utc(2026, 7, 19, 12);
    expect(
      CafeDiningService.interactionAllowed(
        now: now,
        lastSentAt: now.subtract(const Duration(seconds: 4)),
      ),
      isFalse,
    );
    expect(
      CafeDiningService.interactionAllowed(
        now: now,
        lastSentAt: now.subtract(const Duration(seconds: 5)),
      ),
      isTrue,
    );
  });

  test('四種互動都可送出，未知動作會在本機攔截', () async {
    final backend = _FakeBackend();
    final service = CafeDiningService(stationId: 'station_1', backend: backend);

    for (final action in CafeInteractionAction.values) {
      await service.sendInteraction(action.id);
      expect(backend.lastAction, action.id);
    }

    expect(
      () => service.sendInteraction('unknown-action'),
      throwsArgumentError,
    );
  });

  test('話題回答只在送出時寫入，跳過不附帶文字', () async {
    final backend = _FakeBackend();
    final service = CafeDiningService(stationId: 'station_1', backend: backend);

    await service.submitTopicResponse(roundId: 'round_1', answer: '  窗邊  ');
    expect(backend.lastTopicRoundId, 'round_1');
    expect(backend.lastTopicAnswer, '窗邊');
    expect(backend.lastTopicSkipped, isFalse);

    await service.submitTopicResponse(roundId: 'round_2');
    expect(backend.lastTopicAnswer, isNull);
    expect(backend.lastTopicSkipped, isTrue);
  });

  test('話題回答限制 80 字，揭露資料可安全解析', () async {
    final backend = _FakeBackend();
    final service = CafeDiningService(stationId: 'station_1', backend: backend);

    expect(
      () => service.submitTopicResponse(roundId: 'round_1', answer: 'a' * 81),
      throwsArgumentError,
    );

    final reveal = await service.fetchTopicReveal('round_1');
    expect(reveal.answers, hasLength(2));
    expect(reveal.answers.first.answer, '窗邊');
    expect(reveal.answers.last.skipped, isTrue);
  });
}
