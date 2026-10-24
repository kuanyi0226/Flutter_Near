import '../../services/local_database_service.dart';
import '../../services/transaction_service.dart';
import '../core/limited_time_event_manager.dart';
import 'halloween_config.dart';
import 'halloween_models.dart';

class HalloweenService {
  HalloweenService({
    required this.eventId,
    required this.config,
    LocalDatabaseService? localDatabase,
  }) : _providedLocalDatabase = localDatabase;

  final String eventId;
  final HalloweenConfig config;
  final LocalDatabaseService? _providedLocalDatabase;

  LocalDatabaseService get _localDatabase =>
      _providedLocalDatabase ?? LocalDatabaseService.instance;

  Future<HalloweenStatus> loadStatus() =>
      LimitedTimeEventManager.instance.runWithAccess<HalloweenStatus>(
        eventId: eventId,
        access: LimitedTimeEventAccess.activeOrGraceData,
        unavailableMessage: '萬聖狂歡已結束。',
        action: () async => HalloweenStatus.fromMap(
          await EconomyTransactionService.execute(
            operation: 'halloween_status',
          ),
        ),
      );

  Future<Map<String, dynamic>> recordAction({
    required String userId,
    required String action,
    String? stationId,
  }) => LimitedTimeEventManager.instance.runWithAccess<Map<String, dynamic>>(
    eventId: eventId,
    access: LimitedTimeEventAccess.activeFeature,
    unavailableMessage: '萬聖狂歡目前未開放。',
    action: () async {
      final scope = stationId?.trim() ?? '';
      final dateKey = _taipeiDateKey(DateTime.now());
      final localKey = '$eventId:$dateKey:$action:$scope';
      if (await _localDatabase.getLocalSetting(userId: userId, key: localKey) ==
          'done') {
        return const <String, dynamic>{'alreadyRecorded': true};
      }
      final result = await EconomyTransactionService.execute(
        operation: 'halloween_record_action',
        payload: <String, dynamic>{
          'action': action,
          if (scope.isNotEmpty) 'stationId': scope,
        },
      );
      await _localDatabase.setLocalSetting(
        userId: userId,
        key: localKey,
        value: 'done',
      );
      return result;
    },
  );

  Future<HalloweenStatus> claimFires() =>
      LimitedTimeEventManager.instance.runWithAccess<HalloweenStatus>(
        eventId: eventId,
        access: LimitedTimeEventAccess.activeOrGraceData,
        unavailableMessage: '萬聖狂歡已結束。',
        action: () async => HalloweenStatus.fromMap(
          await EconomyTransactionService.execute(
            operation: 'halloween_claim_fires',
          ),
        ),
      );

  Future<HalloweenStatus> claimBadge() =>
      LimitedTimeEventManager.instance.runWithAccess<HalloweenStatus>(
        eventId: eventId,
        access: LimitedTimeEventAccess.activeOrGraceData,
        unavailableMessage: '萬聖狂歡已結束。',
        action: () async => HalloweenStatus.fromMap(
          await EconomyTransactionService.execute(
            operation: 'halloween_claim_badge',
          ),
        ),
      );

  Future<HalloweenStatus> buyItem(String itemId) =>
      LimitedTimeEventManager.instance.runWithAccess<HalloweenStatus>(
        eventId: eventId,
        access: LimitedTimeEventAccess.activeOrGraceData,
        unavailableMessage: '萬聖狂歡已結束。',
        action: () async => HalloweenStatus.fromMap(
          await EconomyTransactionService.execute(
            operation: 'halloween_buy_item',
            payload: <String, dynamic>{'itemId': itemId},
          ),
        ),
      );

  Future<bool> hasSentTrickOrTreatMessage({
    required String userId,
    required String stationId,
  }) => LimitedTimeEventManager.instance.runWithAccess<bool>(
    eventId: eventId,
    access: LimitedTimeEventAccess.activeFeature,
    unavailableMessage: '萬聖狂歡目前未開放。',
    action: () async {
      final key = _trickOrTreatMessageLocalKey(stationId);
      return await _localDatabase.getLocalSetting(userId: userId, key: key) ==
          'done';
    },
  );

  Future<String> createTrickOrTreatMessage({
    required String userId,
    required String stationId,
  }) => LimitedTimeEventManager.instance.runWithAccess<String>(
    eventId: eventId,
    access: LimitedTimeEventAccess.activeFeature,
    unavailableMessage: '萬聖狂歡目前未開放。',
    action: () async {
      final key = _trickOrTreatMessageLocalKey(stationId);
      if (await _localDatabase.getLocalSetting(userId: userId, key: key) ==
          'done') {
        throw Exception('今天已經在這個站點發送過不給糖就搗蛋了。');
      }
      final result = await EconomyTransactionService.execute(
        operation: 'halloween_create_message',
        payload: <String, dynamic>{'stationId': stationId},
      );
      await _localDatabase.setLocalSetting(
        userId: userId,
        key: key,
        value: 'done',
      );
      return result['messageId']?.toString() ?? '';
    },
  );

  Future<Map<String, dynamic>> respond({
    required String stationId,
    required String messageId,
    required String response,
  }) => LimitedTimeEventManager.instance.runWithAccess<Map<String, dynamic>>(
    eventId: eventId,
    access: LimitedTimeEventAccess.activeFeature,
    unavailableMessage: '萬聖狂歡目前未開放。',
    action: () => EconomyTransactionService.execute(
      operation: 'halloween_respond',
      payload: <String, dynamic>{
        'stationId': stationId,
        'messageId': messageId,
        'response': response,
      },
    ),
  );

  static String _taipeiDateKey(DateTime value) {
    final date = value.toUtc().add(const Duration(hours: 8));
    return '${date.year.toString().padLeft(4, '0')}'
        '${date.month.toString().padLeft(2, '0')}'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _trickOrTreatMessageLocalKey(String stationId) {
    final scope = stationId.trim();
    if (scope.isEmpty) throw ArgumentError.value(stationId, 'stationId');
    return '$eventId:${_taipeiDateKey(DateTime.now())}:'
        'halloween_trick_or_treat_message:$scope';
  }
}
