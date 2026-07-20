import 'cafe_seat_state.dart';
import 'cafe_topic_round_state.dart';

class CafeDiningRoomState {
  static const seatIds = [
    'table_1_a',
    'table_1_b',
    'table_2_a',
    'table_2_b',
    'table_3_a',
    'table_3_b',
    'table_4_a',
    'table_4_b',
  ];

  final Map<String, CafeSeatState> seats;
  final Map<String, CafeTopicRoundState> topicRounds;

  const CafeDiningRoomState({
    this.seats = const {},
    this.topicRounds = const {},
  });

  factory CafeDiningRoomState.fromMap(Map<String, dynamic>? data) {
    final parsed = <String, CafeSeatState>{};
    final rawSeats = data?['seats'];
    if (rawSeats is Map) {
      for (final seatId in seatIds) {
        final raw = rawSeats[seatId];
        if (raw is Map) parsed[seatId] = CafeSeatState.fromMap(seatId, raw);
      }
    }

    final topics = <String, CafeTopicRoundState>{};
    final rawTopics = data?['topicTables'];
    if (rawTopics is Map) {
      for (var table = 1; table <= 4; table++) {
        final tableId = 'table_$table';
        final topic = CafeTopicRoundState.fromMap(tableId, rawTopics[tableId]);
        if (topic.isValid) topics[tableId] = topic;
      }
    }
    return CafeDiningRoomState(seats: parsed, topicRounds: topics);
  }

  CafeSeatState? activeSeat(String seatId, DateTime now) {
    final seat = seats[seatId];
    return seat != null && seat.isActiveAt(now) ? seat : null;
  }

  CafeSeatState? activeSeatForUser(String uid, DateTime now) {
    if (uid.isEmpty) return null;
    for (final seat in seats.values) {
      if (seat.uid == uid && seat.isActiveAt(now)) return seat;
    }
    return null;
  }

  CafeSeatState? tablePartner(String seatId, DateTime now) {
    final partnerId = seatId.endsWith('_a')
        ? '${seatId.substring(0, seatId.length - 1)}b'
        : '${seatId.substring(0, seatId.length - 1)}a';
    return activeSeat(partnerId, now);
  }

  String? firstEmptySeat(DateTime now) {
    for (final seatId in seatIds) {
      if (activeSeat(seatId, now) == null) return seatId;
    }
    return null;
  }

  bool canUserTakeSeat(String uid, String seatId, DateTime now) {
    return activeSeatForUser(uid, now) == null &&
        activeSeat(seatId, now) == null;
  }

  CafeTopicRoundState? topicForSeat(String seatId) {
    final parts = seatId.split('_');
    if (parts.length < 2) return null;
    return topicRounds['${parts[0]}_${parts[1]}'];
  }
}
