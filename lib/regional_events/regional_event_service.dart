import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../materials/app_data.dart';
import '../services/crash_reporting_service.dart';
import 'regional_event_models.dart';

abstract class RegionalEventBackend {
  Future<Map<String, dynamic>> getOverview(String stationId);

  Future<Map<String, dynamic>> beginEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
  });

  Future<Map<String, dynamic>> completeEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
    required int performanceScore,
  });

  Future<Map<String, dynamic>> exchangeShopItem(String shopItemId);
}

class FirebaseRegionalEventBackend implements RegionalEventBackend {
  final FirebaseFunctions functions;
  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final math.Random _random = math.Random.secure();

  FirebaseRegionalEventBackend({
    FirebaseFunctions? functions,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : functions = functions ?? FirebaseFunctions.instance,
       firestore = firestore ?? FirebaseFirestore.instance,
       auth = auth ?? FirebaseAuth.instance;

  @override
  Future<Map<String, dynamic>> getOverview(String stationId) async {
    final uid = auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再查看區域事件。');
    }
    final now = DateTime.now();
    final taipeiNow = now.toUtc().add(const Duration(hours: 8));
    final dateKey = _dateKey(taipeiNow);
    final startAt = DateTime.utc(
      taipeiNow.year,
      taipeiNow.month,
      taipeiNow.day,
    ).subtract(const Duration(hours: 8));
    final endAt = startAt.add(const Duration(days: 1));
    final definitions = RegionalEventCatalog.definitions.values.toList(
      growable: false,
    );
    final rolls = <String, int>{
      for (final definition in definitions)
        definition.templateId: _random.nextInt(100),
    };
    final userRef = firestore.collection('users').doc(uid);
    final dailyRef = userRef.collection('regional_event').doc(dateKey);
    final eventRefs = {
      for (final definition in definitions)
        definition.templateId: firestore
            .collection('stations')
            .doc(stationId)
            .collection('events')
            .doc('${dateKey}_${definition.templateId}'),
    };

    final overviewTransaction = firestore.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      final dailySnapshot = await transaction.get(dailyRef);
      final newDailyData = dailySnapshot.data() ?? const <String, dynamic>{};
      final eventSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final entry in eventRefs.entries) {
        eventSnapshots[entry.key] = await transaction.get(entry.value);
      }
      if (!userSnapshot.exists) {
        throw const RegionalEventException('找不到使用者資料。');
      }

      final rawInventory = userSnapshot.data()?['inventory'];
      final inventory = <String, int>{};
      if (rawInventory is Map) {
        for (final entry in rawInventory.entries) {
          if (entry.key is String && entry.value is num) {
            inventory[entry.key as String] = (entry.value as num).toInt().clamp(
              0,
              1 << 31,
            );
          }
        }
      }
      final dailyData = newDailyData;
      final anomalyData = dailyData['anomaly'] is Map
          ? Map<String, dynamic>.from(dailyData['anomaly'] as Map)
          : const <String, dynamic>{};
      final dailyStates = _normalizedDailyStates(anomalyData);
      final events = <Map<String, dynamic>>[];
      final responseStates = <String, dynamic>{};

      for (final definition in definitions) {
        final eventRef = eventRefs[definition.templateId]!;
        final eventSnapshot = eventSnapshots[definition.templateId]!;
        final eventId = '${dateKey}_${stationId}_${definition.templateId}';
        final generated = <String, dynamic>{
          'eventId': definition.templateId,
          'instanceId': eventId,
          'stationId': stationId,
          'templateId': definition.templateId,
          'eventType': definition.eventType,
          'guardianId': definition.guardianId,
          'availabilityMode': definition.availabilityMode.name,
          'participationMode': definition.participationMode.name,
          'dateKey': dateKey,
          'isOpen':
              rolls[definition.templateId]! < definition.occurrencePercent,
          'occurrenceRoll': rolls[definition.templateId],
          'startsAt': Timestamp.fromDate(startAt),
          'endsAt': Timestamp.fromDate(endAt),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        };
        final source = eventSnapshot.data() ?? generated;
        if (!eventSnapshot.exists) transaction.set(eventRef, generated);
        if (source['isOpen'] != true) continue;
        final startsAt = source['startsAt'] is Timestamp
            ? (source['startsAt'] as Timestamp).toDate()
            : startAt;
        final endsAt = source['endsAt'] is Timestamp
            ? (source['endsAt'] as Timestamp).toDate()
            : endAt;
        events.add({
          'eventId': eventId,
          'stationId': stationId,
          'dateKey': dateKey,
          'templateId': definition.templateId,
          'availabilityMode': definition.availabilityMode.name,
          'status': now.isBefore(startsAt)
              ? 'upcoming'
              : now.isBefore(endsAt)
              ? 'active'
              : 'expired',
          'startsAtMs': startsAt.millisecondsSinceEpoch,
          'endsAtMs': endsAt.millisecondsSinceEpoch,
          'updatedAtMs': source['updatedAt'] is Timestamp
              ? (source['updatedAt'] as Timestamp).millisecondsSinceEpoch
              : now.millisecondsSinceEpoch,
        });
        final state = dailyStates[definition.templateId];
        if (state != null && state.isNotEmpty) {
          responseStates[eventId] = {
            ...state,
            'eventId': eventId,
            'templateId': definition.templateId,
            'attemptCount': state['status'] == 'completed' ? 1 : 0,
            'completionCount': state['status'] == 'completed' ? 1 : 0,
          };
        }
      }

      final completed = definitions
          .where((definition) {
            final state = dailyStates[definition.templateId];
            return definition.participationMode ==
                    RegionalEventParticipationMode.dailyOnce &&
                state?['status'] == 'completed';
          })
          .toList(growable: false);
      final completedState = completed.isEmpty
          ? null
          : dailyStates[completed.first.templateId];
      return {
        'dateKey': dateKey,
        'event': events.isEmpty ? null : events.first,
        'events': events,
        'dailyCompleted': completed.isNotEmpty,
        'completedEventId': completedState?['eventId'],
        'hasParticipatedToday': completed.isNotEmpty,
        'eventStates': responseStates,
        'inventoryCounts': inventory,
        'brokenSistrumCount': inventory['[material]broken_sistrum'] ?? 0,
        'ownsBastetContract':
            (inventory['[item]guardian_summon_bastet'] ?? 0) > 0,
      };
    });

    return CrashReportingService.trackBoundaryFuture(
      feature: 'regional_event',
      operation: 'load_overview_transaction',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      future: overviewTransaction,
    );
  }

  static String _dateKey(DateTime taipeiDate) =>
      '${taipeiDate.year.toString().padLeft(4, '0')}-'
      '${taipeiDate.month.toString().padLeft(2, '0')}-'
      '${taipeiDate.day.toString().padLeft(2, '0')}';

  static Map<String, Map<String, dynamic>> _normalizedDailyStates(
    Map<String, dynamic> data,
  ) {
    final states = <String, Map<String, dynamic>>{};
    final rawEvents = data['events'];
    if (rawEvents is Map) {
      for (final entry in rawEvents.entries) {
        if (entry.value is! Map) continue;
        final state = Map<String, dynamic>.from(entry.value as Map);
        final key = entry.key is String ? entry.key as String : '';
        final templateId = RegionalEventCatalog.definitions.containsKey(key)
            ? key
            : state['templateId'] as String? ?? '';
        if (RegionalEventCatalog.definitions.containsKey(templateId)) {
          states[templateId] = state;
        }
      }
    }
    final limited = data['limitedTemplates'];
    if (limited is Map) {
      for (final entry in limited.entries) {
        if (entry.key is! String || entry.value is! Map) continue;
        final templateId = entry.key as String;
        final state = Map<String, dynamic>.from(entry.value as Map);
        if (state['status'] == 'completed' &&
            RegionalEventCatalog.definitions.containsKey(templateId)) {
          states[templateId] = {
            ...?states[templateId],
            ...state,
            'status': 'completed',
          };
        }
      }
    }
    if (data['completed'] == true) {
      final templateId =
          data['templateId'] as String? ??
          RegionalEventCatalog.bastet.templateId;
      if (RegionalEventCatalog.definitions.containsKey(templateId)) {
        states[templateId] = {
          ...?states[templateId],
          'eventId': data['eventId'],
          'stationId': data['stationId'],
          'status': 'completed',
        };
      }
    }
    return states;
  }

  @override
  Future<Map<String, dynamic>> beginEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
  }) async {
    final result = await CrashReportingService.runBoundary(
      feature: 'regional_event',
      operation: 'begin_event_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => functions.httpsCallable('beginRegionalEvent').call({
        'eventId': eventId,
        'attemptId': attemptId,
        'stationId': stationId,
        'templateId': templateId,
      }),
    );
    return _asMap(result.data);
  }

  @override
  Future<Map<String, dynamic>> completeEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
    required int performanceScore,
  }) async {
    final result = await CrashReportingService.runBoundary(
      feature: 'regional_event',
      operation: 'complete_event_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => functions.httpsCallable('completeRegionalEvent').call({
        'eventId': eventId,
        'attemptId': attemptId,
        'stationId': stationId,
        'templateId': templateId,
        'performanceScore': performanceScore,
      }),
    );
    return _asMap(result.data);
  }

  @override
  Future<Map<String, dynamic>> exchangeShopItem(String shopItemId) async {
    final result = await CrashReportingService.runBoundary(
      feature: 'regional_event',
      operation: 'exchange_shop_item_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => functions
          .httpsCallable('exchangeRegionalEventShopItem')
          .call({'shopItemId': shopItemId}),
    );
    return _asMap(result.data);
  }

  static Map<String, dynamic> _asMap(Object? value) {
    return value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};
  }
}

class RegionalEventService {
  final String stationId;
  final RegionalEventBackend _backend;
  Future<RegionalEventOverview>? _overviewRequest;
  RegionalEventOverview? _overview;
  final Map<String, String> _activeAttemptIds = {};
  final Map<String, RegionalEventInstance> _activeEvents = {};
  final math.Random _random = math.Random.secure();

  RegionalEventService({required this.stationId, RegionalEventBackend? backend})
    : _backend = backend ?? FirebaseRegionalEventBackend();

  Future<RegionalEventOverview> loadOverview({bool force = false}) {
    if (!force && _overviewRequest != null) return _overviewRequest!;
    final request = _backend
        .getOverview(stationId)
        .then(RegionalEventOverview.fromMap)
        .then((value) {
          _overview = value;
          return value;
        })
        .catchError((Object error) {
          _overviewRequest = null;
          throw RegionalEventException.from(error);
        });
    _overviewRequest = request;
    return request;
  }

  Future<RegionalEventCompletionResult> completeEvent({
    required String eventId,
    required int performanceScore,
  }) async {
    try {
      final attemptId = _activeAttemptIds[eventId];
      if (attemptId == null) {
        throw const RegionalEventException('事件尚未建立本次參與紀錄，請重新進入。');
      }
      final current = _overview;
      final event =
          _activeEvents[eventId] ??
          current?.availableEvents
              .where((value) => value.eventId == eventId)
              .firstOrNull;
      if (event == null) {
        throw const RegionalEventException('事件資料已更新，請重新進入。');
      }
      final data = await _backend.completeEvent(
        eventId: eventId,
        attemptId: attemptId,
        stationId: event.stationId,
        templateId: event.templateId,
        performanceScore: performanceScore,
      );
      final result = RegionalEventCompletionResult.fromMap(data);
      _activeAttemptIds.remove(eventId);
      _activeEvents.remove(eventId);
      _updateLocalCoin(result.remainingCoins);
      if (current != null) {
        final definition = RegionalEventCatalog.definitionFor(event.templateId);
        final states = Map<String, RegionalEventDailyEventState>.from(
          current.eventStates,
        );
        final inventoryCounts = Map<String, int>.from(current.inventoryCounts)
          ..addAll(result.inventoryCounts);
        if (result.inventoryCounts.isEmpty) {
          if (event.templateId == RegionalEventCatalog.bastet.templateId) {
            inventoryCounts['[material]broken_sistrum'] =
                result.brokenSistrumCount;
          } else if (result.receivedDrop) {
            final drop = RegionalEventCatalog.rewardFor(
              event.templateId,
            ).primaryDrop;
            inventoryCounts[drop.itemId] =
                (inventoryCounts[drop.itemId] ?? 0) + drop.amount;
          }
        }
        final previous = states[eventId];
        states[eventId] = RegionalEventDailyEventState(
          eventId: eventId,
          templateId: previous?.templateId ?? event.templateId,
          status: 'completed',
          attemptCount: previous?.attemptCount ?? 1,
          completionCount: (previous?.completionCount ?? 0) + 1,
          lastScore: performanceScore,
        );
        _overview = current.copyWith(
          dailyCompleted:
              definition?.participationMode ==
              RegionalEventParticipationMode.dailyOnce,
          completedEventId: eventId,
          hasParticipatedToday: true,
          eventStates: Map.unmodifiable(states),
          inventoryCounts: Map.unmodifiable(inventoryCounts),
          brokenSistrumCount:
              inventoryCounts['[material]broken_sistrum'] ??
              result.brokenSistrumCount,
        );
        _overviewRequest = Future.value(_overview!);
      }
      return result;
    } catch (error) {
      throw RegionalEventException.from(error);
    }
  }

  Future<void> beginEvent(RegionalEventInstance event) async {
    final eventId = event.eventId;
    final existing = _activeAttemptIds[eventId];
    if (existing != null) return;
    final attemptId =
        'attempt_${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(1 << 32)}';
    try {
      final data = await _backend.beginEvent(
        eventId: eventId,
        attemptId: attemptId,
        stationId: event.stationId,
        templateId: event.templateId,
      );
      final acceptedId = data['attemptId'] as String? ?? attemptId;
      _activeAttemptIds[eventId] = acceptedId;
      _activeEvents[eventId] = event;
      final current = _overview;
      if (current != null) {
        final states = Map<String, RegionalEventDailyEventState>.from(
          current.eventStates,
        );
        final previous = states[eventId];
        states[eventId] = RegionalEventDailyEventState(
          eventId: eventId,
          templateId: previous?.templateId ?? event.templateId,
          status: 'in_progress',
          attemptCount: previous?.attemptCount ?? 0,
          completionCount: previous?.completionCount ?? 0,
          lastScore: previous?.lastScore ?? 0,
        );
        _overview = current.copyWith(eventStates: Map.unmodifiable(states));
        _overviewRequest = Future.value(_overview!);
      }
    } catch (error) {
      throw RegionalEventException.from(error);
    }
  }

  void releaseLocalAttempt(String eventId) {
    _activeAttemptIds.remove(eventId);
    _activeEvents.remove(eventId);
  }

  /// 依商品 ID 進行交換，方便其他頁面共用。
  Future<RegionalEventOverview> exchangeShopItemById(String shopItemId) {
    final item = RegionalEventCatalog.shopItemFor(shopItemId);
    if (item == null) {
      throw const RegionalEventException('找不到這項事件商店商品。');
    }
    return exchangeShopItem(item);
  }

  Future<RegionalEventOverview> exchangeShopItem(
    RegionalEventShopItemDefinition item,
  ) async {
    try {
      final data = await _backend.exchangeShopItem(item.shopItemId);
      final current = _overview ?? await loadOverview(force: true);
      final rawCounts = data['inventoryCounts'];

      // 新版後端應回傳通用 inventoryCounts。若仍是舊格式，
      // 重新讀取 Overview，避免把芭絲特專用欄位錯套到索爾。
      if (rawCounts is! Map) {
        _overviewRequest = null;
        return loadOverview(force: true);
      }

      final inventoryCounts = Map<String, int>.from(current.inventoryCounts);
      for (final entry in rawCounts.entries) {
        if (entry.key is String && entry.value is num) {
          inventoryCounts[entry.key as String] = (entry.value as num)
              .toInt()
              .clamp(0, 1 << 31);
        }
      }

      final updated = current.copyWith(
        inventoryCounts: Map.unmodifiable(inventoryCounts),
        brokenSistrumCount: inventoryCounts['[material]broken_sistrum'] ?? 0,
        ownsBastetContract:
            (inventoryCounts['[item]guardian_summon_bastet'] ?? 0) > 0,
      );
      _overview = updated;
      _overviewRequest = Future.value(updated);
      return updated;
    } catch (error) {
      throw RegionalEventException.from(error);
    }
  }

  static void _updateLocalCoin(int coin) {
    final user = AppData.stationUser;
    if (user == null) return;
    AppData.stationUser = user.copyWith(coin: coin);
  }
}

class RegionalEventException implements Exception {
  final String message;

  const RegionalEventException(this.message);

  factory RegionalEventException.from(Object error) {
    if (error is RegionalEventException) return error;
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'unauthenticated':
          return const RegionalEventException('請先登入再查看區域事件。');
        case 'already-exists':
          return const RegionalEventException('這項限定物品已經在你的背包裡。');
        case 'resource-exhausted':
          return const RegionalEventException('事件兌換素材數量還不夠。');
        case 'failed-precondition':
          return RegionalEventException(error.message ?? '目前無法完成這項操作。');
        case 'invalid-argument':
          return RegionalEventException(error.message ?? '事件商店商品資料不正確。');
        case 'not-found':
          if ((error.message ?? '').trim().toUpperCase() == 'NOT FOUND') {
            return const RegionalEventException('事件入口暫時未連線，請稍後再試。');
          }
          return RegionalEventException(error.message ?? '找不到這個事件，請重新整理事件列表。');
        default:
          return RegionalEventException(error.message ?? '訊號暫時不穩，請稍後再試。');
      }
    }
    return const RegionalEventException('訊號暫時不穩，請稍後再試。');
  }

  @override
  String toString() => message;
}
