import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../materials/app_data.dart';
import '../../models/coffee/cafe_dining_room_state.dart';
import '../../models/coffee/cafe_interaction_action.dart';
import '../../models/coffee/cafe_menu_item.dart';
import '../../models/coffee/cafe_topic_round_state.dart';
import '../crash_reporting_service.dart';

abstract class CafeDiningBackend {
  Future<Map<String, dynamic>> occupySeat({
    required String stationId,
    required String seatId,
    required String menuItemId,
  });

  Future<bool> leaveSeat({required String stationId});

  Future<void> sendInteraction({
    required String stationId,
    required String action,
  });

  Future<void> submitTopicResponse({
    required String stationId,
    required String roundId,
    required bool skipped,
    String? answer,
  });

  Future<Map<String, dynamic>> fetchTopicReveal({
    required String stationId,
    required String roundId,
  });

  Future<bool> advanceTopic({
    required String stationId,
    required String roundId,
  });
}

class FirebaseCafeDiningBackend implements CafeDiningBackend {
  final FirebaseFunctions functions;

  FirebaseCafeDiningBackend({FirebaseFunctions? functions})
    : functions = functions ?? FirebaseFunctions.instance;

  Future<HttpsCallableResult<dynamic>> _callFunction(
    String name,
    Map<String, dynamic> data,
  ) {
    return CrashReportingService.runBoundary(
      feature: 'cafe_dining',
      operation: '${name}_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => functions.httpsCallable(name).call<dynamic>(data),
    );
  }

  @override
  Future<Map<String, dynamic>> occupySeat({
    required String stationId,
    required String seatId,
    required String menuItemId,
  }) async {
    final result = await _callFunction('occupyCafeSeat', {
      'stationId': stationId,
      'seatId': seatId,
      'menuItemId': menuItemId,
    });
    return result.data is Map
        ? Map<String, dynamic>.from(result.data as Map)
        : const <String, dynamic>{};
  }

  @override
  Future<bool> leaveSeat({required String stationId}) async {
    final result = await _callFunction('leaveCafeSeat', {
      'stationId': stationId,
    });
    final data = result.data;
    return data is Map && data['released'] == true;
  }

  @override
  Future<void> sendInteraction({
    required String stationId,
    required String action,
  }) async {
    await _callFunction('interactAtCafeTable', {
      'stationId': stationId,
      'action': action,
    });
  }

  @override
  Future<void> submitTopicResponse({
    required String stationId,
    required String roundId,
    required bool skipped,
    String? answer,
  }) async {
    await _callFunction('submitCafeTopicResponse', {
      'stationId': stationId,
      'roundId': roundId,
      'skipped': skipped,
      'answer': answer,
    });
  }

  @override
  Future<Map<String, dynamic>> fetchTopicReveal({
    required String stationId,
    required String roundId,
  }) async {
    final result = await _callFunction('getCafeTopicReveal', {
      'stationId': stationId,
      'roundId': roundId,
    });
    return result.data is Map
        ? Map<String, dynamic>.from(result.data as Map)
        : const <String, dynamic>{};
  }

  @override
  Future<bool> advanceTopic({
    required String stationId,
    required String roundId,
  }) async {
    final result = await _callFunction('advanceCafeTopic', {
      'stationId': stationId,
      'roundId': roundId,
    });
    final data = result.data;
    return data is Map && data['advanced'] == true;
  }
}

class CafeDiningService {
  static const interactionCooldown = Duration(seconds: 5);

  final String stationId;
  final FirebaseFirestore? _firestore;
  final CafeDiningBackend _backend;

  CafeDiningService({
    required this.stationId,
    FirebaseFirestore? firestore,
    CafeDiningBackend? backend,
  }) : _firestore = firestore,
       _backend = backend ?? FirebaseCafeDiningBackend();

  DocumentReference<Map<String, dynamic>> get _roomRef =>
      (_firestore ?? FirebaseFirestore.instance)
          .collection('stations')
          .doc(stationId)
          .collection('cafe')
          .doc('dining_room');

  Stream<CafeDiningRoomState> streamRoom() {
    return _roomRef.snapshots().map(
      (snapshot) => CafeDiningRoomState.fromMap(snapshot.data()),
    );
  }

  Future<int> occupySeat({
    required String seatId,
    required CafeMenuItem menuItem,
  }) async {
    if (!CafeDiningRoomState.seatIds.contains(seatId)) {
      throw ArgumentError.value(seatId, 'seatId', '不是有效座位');
    }
    if (CafeMenuItem.findById(menuItem.id) == null) {
      throw ArgumentError.value(menuItem.id, 'menuItem', '不是有效餐點');
    }

    final result = await _backend.occupySeat(
      stationId: stationId,
      seatId: seatId,
      menuItemId: menuItem.id,
    );
    final remainingCoins = (result['remainingCoins'] as num?)?.toInt();
    if (remainingCoins != null) _updateLocalCoin(remainingCoins);
    return remainingCoins ?? AppData.stationUser?.coin ?? 0;
  }

  Future<bool> leaveSeat() => _backend.leaveSeat(stationId: stationId);

  Future<void> sendInteraction(String action) {
    if (CafeInteractionAction.fromId(action) == null) {
      throw ArgumentError.value(action, 'action', '不是有效互動');
    }
    return _backend.sendInteraction(stationId: stationId, action: action);
  }

  Future<void> submitTopicResponse({required String roundId, String? answer}) {
    if (roundId.isEmpty || roundId.length > 128 || roundId.contains('/')) {
      throw ArgumentError.value(roundId, 'roundId', '不是有效話題輪次');
    }
    final normalized = answer?.trim();
    if (normalized != null && (normalized.isEmpty || normalized.length > 80)) {
      throw ArgumentError.value(answer, 'answer', '回答需為 1 至 80 個字');
    }
    return _backend.submitTopicResponse(
      stationId: stationId,
      roundId: roundId,
      skipped: normalized == null,
      answer: normalized,
    );
  }

  Future<CafeTopicReveal> fetchTopicReveal(String roundId) async {
    if (roundId.isEmpty || roundId.length > 128 || roundId.contains('/')) {
      throw ArgumentError.value(roundId, 'roundId', '不是有效話題輪次');
    }
    final data = await _backend.fetchTopicReveal(
      stationId: stationId,
      roundId: roundId,
    );
    return CafeTopicReveal.fromMap(data);
  }

  Future<bool> advanceTopic(String roundId) {
    if (roundId.isEmpty || roundId.length > 128 || roundId.contains('/')) {
      throw ArgumentError.value(roundId, 'roundId', '不是有效話題輪次');
    }
    return _backend.advanceTopic(stationId: stationId, roundId: roundId);
  }

  static bool interactionAllowed({
    required DateTime now,
    DateTime? lastSentAt,
  }) {
    return lastSentAt == null ||
        now.difference(lastSentAt) >= interactionCooldown;
  }

  static void _updateLocalCoin(int coin) {
    final user = AppData.stationUser;
    if (user == null) return;
    AppData.stationUser = user.copyWith(coin: coin);
  }
}
