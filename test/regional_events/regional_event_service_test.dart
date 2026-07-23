import 'package:flutter_test/flutter_test.dart';
import 'package:near/classes/station_user.dart';
import 'package:near/materials/app_data.dart';
import 'package:near/regional_events/regional_event_models.dart';
import 'package:near/regional_events/regional_event_service.dart';

class _FakeBackend implements RegionalEventBackend {
  int overviewCalls = 0;
  int beginCalls = 0;
  int completionCalls = 0;
  int exchangeCalls = 0;
  String? lastStationId;
  String? lastTemplateId;

  @override
  Future<Map<String, dynamic>> getOverview(String stationId) async {
    overviewCalls++;
    return {
      'dateKey': '2026-07-22',
      'dailyCompleted': false,
      'brokenSistrumCount': 9,
      'ownsBastetContract': false,
    };
  }

  @override
  Future<Map<String, dynamic>> beginEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
  }) async {
    beginCalls++;
    lastStationId = stationId;
    lastTemplateId = templateId;
    return {'attemptId': attemptId, 'alreadyStarted': false};
  }

  @override
  Future<Map<String, dynamic>> completeEvent({
    required String eventId,
    required String attemptId,
    required String stationId,
    required String templateId,
    required int performanceScore,
  }) async {
    completionCalls++;
    return {
      'remainingCoins': 18,
      'awardedCoins': 10,
      'receivedDrop': true,
      'brokenSistrumCount': 10,
      'alreadyCompleted': false,
    };
  }

  @override
  Future<Map<String, dynamic>> exchangeShopItem(String shopItemId) async {
    exchangeCalls++;
    return {
      'inventoryCounts': {
        '[material]broken_sistrum': 0,
        '[item]guardian_summon_bastet': 1,
      },
      'brokenSistrumCount': 0,
      'ownsBastetContract': true,
    };
  }
}

final _event = RegionalEventInstance(
  eventId: 'event',
  stationId: 'NCKU_E2',
  dateKey: '2026-07-22',
  templateId: RegionalEventCatalog.bastet.templateId,
  status: RegionalEventStatus.active,
  startsAt: DateTime(2026, 7, 22),
  endsAt: DateTime(2026, 7, 23),
);

void main() {
  tearDown(() => AppData.stationUser = null);

  test('同一頁面生命週期只請求一次 overview', () async {
    final backend = _FakeBackend();
    final service = RegionalEventService(
      stationId: 'NCKU_E2',
      backend: backend,
    );

    await service.loadOverview();
    await service.loadOverview();
    expect(backend.overviewCalls, 1);

    await service.loadOverview(force: true);
    expect(backend.overviewCalls, 2);
  });

  test('同一次進入只建立一筆 attempt，離開後可建立新 attempt', () async {
    final backend = _FakeBackend();
    final service = RegionalEventService(
      stationId: 'NCKU_E2',
      backend: backend,
    );
    await service.loadOverview();

    await service.beginEvent(_event);
    await service.beginEvent(_event);
    expect(backend.beginCalls, 1);
    expect(backend.lastStationId, 'NCKU_E2');
    expect(backend.lastTemplateId, RegionalEventCatalog.bastet.templateId);
    final inProgressOverview = await service.loadOverview();
    expect(inProgressOverview.dailyCompleted, isFalse);
    expect(inProgressOverview.hasParticipatedToday, isFalse);
    expect(inProgressOverview.eventStates['event']?.attemptCount, 0);

    service.releaseLocalAttempt('event');
    await service.beginEvent(_event);
    expect(backend.beginCalls, 2);
  });

  test('完成與兌換結果同步本機既有 AppData 狀態', () async {
    final backend = _FakeBackend();
    final service = RegionalEventService(
      stationId: 'NCKU_E2',
      backend: backend,
    );
    AppData.stationUser = StationUser(uid: 'user', coin: 8);
    await service.loadOverview();
    await service.beginEvent(_event);

    final completion = await service.completeEvent(
      eventId: 'event',
      performanceScore: 70,
    );
    expect(completion.receivedDrop, isTrue);
    expect(AppData.stationUser?.coin, 18);
    expect(backend.beginCalls, 1);
    expect(backend.completionCalls, 1);

    final overview = await service.exchangeShopItemById(
      'bastet_invocation_contract',
    );
    expect(overview.brokenSistrumCount, 0);
    expect(overview.ownsBastetContract, isTrue);
    expect(backend.exchangeCalls, 1);
  });
}
