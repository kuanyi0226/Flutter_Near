import 'package:flutter_test/flutter_test.dart';
import 'package:near/materials/cafe_topic_cards.dart';
import 'package:near/models/coffee/cafe_dining_room_state.dart';
import 'package:near/models/coffee/cafe_menu_item.dart';
import 'package:near/models/coffee/cafe_seat_state.dart';

void main() {
  group('CafeMenuItem', () {
    test('菜單使用固定 ID、價格與租期', () {
      expect(CafeMenuItem.diningMenu, hasLength(4));
      expect(CafeMenuItem.findById('ember_caramel_pudding')?.price, 2);
      expect(
        CafeMenuItem.findById('wasteland_apple_pie')?.seatDuration,
        const Duration(minutes: 20),
      );
      expect(CafeMenuItem.findById('餘燼焦糖布丁'), isNull);
    });
  });

  group('CafeSeatState', () {
    test('expiresAt 到期或缺少時視為空位', () {
      final now = DateTime.utc(2026, 7, 19, 12);
      final expired = CafeSeatState.fromMap('table_1_a', {
        'uid': 'u1',
        'expiresAt': now.subtract(const Duration(seconds: 1)),
      });
      final missingExpiry = CafeSeatState.fromMap('table_1_b', {'uid': 'u2'});
      expect(expired.isExpiredAt(now), isTrue);
      expect(missingExpiry.isExpiredAt(now), isTrue);
    });

    test('舊資料與錯誤型別可安全解析', () {
      final seat = CafeSeatState.fromMap('table_1_a', {
        'uid': 123,
        'userName': null,
        'menuItemId': ['bad'],
        'expiresAt': 'not-a-date',
      });
      expect(seat.uid, isEmpty);
      expect(seat.userName, '過客');
      expect(seat.menuItemId, isEmpty);
      expect(seat.expiresAt, isNull);
    });
  });

  group('CafeDiningRoomState', () {
    final now = DateTime.utc(2026, 7, 19, 12);
    final future = now.add(const Duration(minutes: 5));

    test('同一玩家只能占一席', () {
      final room = CafeDiningRoomState.fromMap({
        'seats': {
          'table_1_a': {'uid': 'u1', 'expiresAt': future},
        },
      });
      expect(room.canUserTakeSeat('u1', 'table_2_a', now), isFalse);
      expect(room.canUserTakeSeat('u2', 'table_2_a', now), isTrue);
    });

    test('空位分配略過有效座位並重用過期座位', () {
      final room = CafeDiningRoomState.fromMap({
        'seats': {
          'table_1_a': {'uid': 'u1', 'expiresAt': future},
          'table_1_b': {
            'uid': 'u2',
            'expiresAt': now.subtract(const Duration(seconds: 1)),
          },
        },
      });
      expect(room.firstEmptySeat(now), 'table_1_b');
    });

    test('只解析固定八席，不接受任意欄位', () {
      final room = CafeDiningRoomState.fromMap({
        'seats': {
          'table_1_a': {'uid': 'u1', 'expiresAt': future},
          'admin_seat': {'uid': 'u2', 'expiresAt': future},
        },
      });
      expect(room.seats.keys, ['table_1_a']);
    });

    test('防禦式解析每桌話題輪次', () {
      final room = CafeDiningRoomState.fromMap({
        'topicTables': {
          'table_2': {
            'roundId': 'round_2',
            'sessionSeed': 12,
            'sequence': 3,
            'participantUids': ['u1', 'u2', 'extra'],
            'completedUids': ['u1'],
            'appearsAt': now,
            'expiresAt': now.add(const Duration(minutes: 3)),
            'revealReady': false,
          },
          'table_99': {'roundId': 'ignored'},
        },
      });

      final topic = room.topicForSeat('table_2_b');
      expect(topic?.roundId, 'round_2');
      expect(topic?.participantUids, ['u1', 'u2']);
      expect(topic?.userCompleted('u1'), isTrue);
      expect(room.topicForSeat('table_3_a'), isNull);
    });
  });

  test('本地話題題庫同一 session 的前 24 題不重複', () {
    final ids = <String>{};
    for (
      var sequence = 0;
      sequence < CafeTopicCards.prompts.length;
      sequence++
    ) {
      ids.add(CafeTopicCards.forRound(sessionSeed: 37, sequence: sequence).id);
    }
    expect(ids, hasLength(CafeTopicCards.prompts.length));
  });
}
