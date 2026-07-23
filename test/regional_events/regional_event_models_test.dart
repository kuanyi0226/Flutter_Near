import 'package:flutter_test/flutter_test.dart';
import 'package:near/materials/regional_event_limits.dart'
    show RegionalEventLimits;
import 'package:near/regional_events/regional_event_models.dart';

void main() {
  test('鼠患三關倒數集中於前端設定且裂縫關為 60 秒', () {
    expect(RegionalEventLimits.bastetFindMiceSeconds, 20);
    expect(RegionalEventLimits.bastetRepairRiftsSeconds, 60);
    expect(RegionalEventLimits.bastetCalmSwarmSeconds, 30);
  });

  test('索爾三關倒數與事件機率集中於前端設定', () {
    expect(RegionalEventLimits.thorRepairGridSeconds, 60);
    expect(RegionalEventLimits.thorChargeSpiritSeconds, 55);
    expect(RegionalEventLimits.thorDefeatGiantSeconds, 90);
    expect(RegionalEventLimits.thorOccurrencePercent, 30);
  });

  group('RegionalEventCatalog', () {
    test('芭絲特事件保留可資料化擴充所需欄位', () {
      final event = RegionalEventCatalog.bastet;

      expect(event.templateId, 'bastet_stardust_rat_disaster');
      expect(event.eventType, 'regional_disaster');
      expect(event.guardianId, 'bastet');
      expect(event.occurrencePercent, 30);
      expect(event.participationLimit, 1);
      expect(event.participationMode, RegionalEventParticipationMode.dailyOnce);
      expect(event.availabilityMode, RegionalEventAvailabilityMode.recurring);
      expect(event.story, hasLength(7));
      expect(event.story.last.body, contains('芭絲特迎神契'));
    });

    test('獎勵與商店使用既有背包 key', () {
      final drop = RegionalEventCatalog.reward.primaryDrop;
      final shop = RegionalEventCatalog.shopItemFor(
        'bastet_invocation_contract',
      )!;

      expect(RegionalEventCatalog.reward.coinAmount, 10);
      expect(drop.itemId, '[material]broken_sistrum');
      expect(drop.name, '破碎的叉鈴');
      expect(drop.asset, 'assets/img/collections/materials/broken_sistrum.png');
      expect(drop.probability, .30);
      expect(shop.costAmount, 20);
      expect(shop.rewardItemId, '[item]guardian_summon_bastet');
      expect(shop.rewardName, '芭絲特迎神契');
      expect(RegionalEventCatalog.shopItems, contains(shop));
      expect(shop.unique, isFalse);
      final thorShop = RegionalEventCatalog.shopItemFor(
        'thor_invocation_contract',
      )!;
      expect(thorShop.costItemId, '[material]mjolnir_residual_thunder');
      expect(thorShop.rewardItemId, '[item]guardian_summon_thor');
      expect(thorShop.unique, isFalse);
    });

    test('索爾事件共用目錄並以資料描述三個階段', () {
      final event = RegionalEventCatalog.thor;
      final reward = RegionalEventCatalog.rewardFor(event.templateId);

      expect(event.gameType, 'thor_storm_restoration');
      expect(event.participationMode, RegionalEventParticipationMode.dailyOnce);
      expect(event.stages.map((stage) => stage.id), [
        'repair_grid',
        'charge_spirit',
        'defeat_giant',
      ]);
      expect(event.stages.last.briefingLine, contains('妙爾尼爾'));
      expect(reward.primaryDrop.itemId, '[material]mjolnir_residual_thunder');
      expect(RegionalEventCatalog.definitions[event.templateId], same(event));
    });
  });

  test('overview 對舊資料與缺漏欄位採安全預設值', () {
    final overview = RegionalEventOverview.fromMap({
      'dateKey': '2026-07-22',
      'dailyCompleted': true,
      'hasParticipatedToday': true,
      'eventStates': {
        'event': {
          'templateId': 'bastet_stardust_rat_disaster',
          'status': 'completed',
          'attemptCount': 2,
          'completionCount': 1,
          'lastScore': 82,
        },
      },
      'inventoryCounts': {'[material]broken_sistrum': 3.0},
      'brokenSistrumCount': 3.0,
      'event': {
        'eventId': 'event',
        'stationId': 'station',
        'dateKey': '2026-07-22',
        'templateId': 'bastet_stardust_rat_disaster',
        'status': 'active',
      },
    });

    expect(overview.dailyCompleted, isTrue);
    expect(overview.brokenSistrumCount, 3);
    expect(overview.hasParticipatedToday, isTrue);
    expect(overview.eventStates['event']?.completed, isTrue);
    expect(overview.inventoryCount('[material]broken_sistrum'), 3);
    expect(overview.event?.status, RegionalEventStatus.active);
    expect(overview.event?.startsAt.millisecondsSinceEpoch, 0);
    expect(overview.ownsBastetContract, isFalse);
    expect(overview.isParticipationLocked(RegionalEventCatalog.bastet), isTrue);
    expect(
      overview.isParticipationLocked(RegionalEventCatalog.thor),
      isTrue,
      reason: '完成任一區域事件後，其他每日事件也必須鎖住',
    );
  });
}
