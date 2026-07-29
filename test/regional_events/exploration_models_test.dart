import 'package:flutter_test/flutter_test.dart';
import 'package:near/regional_events/exploration_models.dart';
import 'package:near/regional_events/exploration_service.dart';

void main() {
  group('區域探索資料驅動流程', () {
    test('相同 seed 會產生相同關卡順序', () {
      final first = ExplorationCatalog.warehouse
          .sequenceForSeed(2048)
          .map((value) => value.encounterId)
          .toList();
      final second = ExplorationCatalog.warehouse
          .sequenceForSeed(2048)
          .map((value) => value.encounterId)
          .toList();

      expect(first, second);
      expect(first.length, 4);
      expect(first.last, 'vault_sync');
      expect(
        ExplorationCatalog.forest
            .sequenceForSeed(2048)
            .map((encounter) => encounter.encounterId),
        contains('mycelium_links'),
      );
    });

    test('同一掉落表與 seed 不會因重新進入而重骰', () {
      final encounter =
          ExplorationCatalog.warehouse.encounters['access_latches']!;
      final table = ExplorationCatalog.warehouse.dropTableFor(encounter);
      final first = table.roll(77);
      final second = table.roll(77);

      expect(first, second);
      expect(first.length, lessThanOrEqualTo(1));
    });

    test('每個小關只有四成五機率掉一種素材，其中約百分之五掉兩個', () {
      final encounter =
          ExplorationCatalog.warehouse.encounters['access_latches']!;
      final table = ExplorationCatalog.warehouse.dropTableFor(encounter);
      var dropped = 0;
      var doubled = 0;
      const sampleSize = 10000;

      for (var seed = 0; seed < sampleSize; seed++) {
        final result = table.roll(seed);
        expect(result.length, lessThanOrEqualTo(1));
        if (result.isEmpty) continue;
        dropped += 1;
        final quantity = result.values.single;
        expect(quantity, anyOf(1, 2));
        if (quantity == 2) doubled += 1;
      }

      expect(dropped / sampleSize, closeTo(.45, .02));
      expect(doubled / dropped, closeTo(.05, .02));
    });

    test('暫存背包合併數量並保留來源', () {
      final bag = TemporaryExplorationInventory();
      final encounter = ExplorationCatalog.forest.encounters['canopy_trace']!;
      final table = ExplorationCatalog.forest.dropTableFor(encounter);

      bag.addAll(
        {ExplorationCatalog.plantFiber: 2},
        source: encounter,
        dropTable: table,
      );
      bag.addAll(
        {ExplorationCatalog.plantFiber: 1},
        source: encounter,
        dropTable: table,
      );

      expect(bag.totalQuantity, 3);
      expect(bag.typeCount, 1);
      expect(bag.items.single.sources, contains(encounter.sourceLabel));
    });

    test('所有探索過程使用不同玩法，素材由地圖共用掉落池決定', () {
      final encounters = [
        ...ExplorationCatalog.warehouse.encounters.values,
        ...ExplorationCatalog.forest.encounters.values,
      ];

      expect(
        encounters.every((encounter) => encounter.durationSeconds > 0),
        isTrue,
      );
      expect(
        encounters.map((encounter) => encounter.interactionType).toSet().length,
        encounters.length,
      );
      expect(
        ExplorationCatalog.warehouse.encounters.values
            .where((encounter) => encounter.encounterId != 'vault_sync')
            .map((encounter) => encounter.dropTableId)
            .toSet(),
        {'warehouse_scavenge'},
      );
      expect(
        ExplorationCatalog.forest.encounters.values
            .where((encounter) => encounter.encounterId != 'heart_resonance')
            .map((encounter) => encounter.dropTableId)
            .toSet(),
        {'forest_scavenge'},
      );
      expect(
        ExplorationCatalog.forest.primaryMaterialIds,
        contains(ExplorationCatalog.naturalDye),
      );
    });

    test('最終玩法目標反映完整封存與多階段心根修復', () {
      final vault = ExplorationCatalog.warehouse.encounters['vault_sync']!;
      final sorting = ExplorationCatalog.warehouse.encounters['salvage_sort']!;
      final heart = ExplorationCatalog.forest.encounters['heart_resonance']!;

      expect(vault.completionTarget, 7);
      expect(vault.tutorial, contains('七個區域全部鎖定'));
      expect(sorting.tutorial, contains('累積遺失五件'));
      expect(heart.completionTarget, 9);
      expect(heart.tutorial, contains('四枚外圍根脈'));
      expect(heart.tutorial, contains('五片沉寂葉脈'));
    });

    test('穩定 hash 對相同 runId 保持一致', () {
      expect(
        stableExplorationSeed('run-one'),
        stableExplorationSeed('run-one'),
      );
      expect(
        stableExplorationSeed('run-one'),
        isNot(stableExplorationSeed('run-two')),
      );
    });

    test('站點依最後一個英文字母 ASCII 分配一張探索地圖', () {
      expect(ExplorationCatalog.stationLastLetterAscii('A-1B_站點'), 66);
      expect(ExplorationCatalog.stationLastLetterAscii('站點-123'), 0);
      expect(
        ExplorationCatalog.forStationId(
          'A-1',
          availableMaps: ExplorationCatalog.maps,
        ).mapId,
        ExplorationCatalog.forest.mapId,
      );
      expect(
        ExplorationCatalog.forStationId(
          'A-1B',
          availableMaps: ExplorationCatalog.maps,
        ).mapId,
        ExplorationCatalog.warehouse.mapId,
      );
      expect(
        ExplorationCatalog.forStationId(
          'A-999',
          availableMaps: ExplorationCatalog.maps,
        ).mapId,
        ExplorationCatalog.forStationId(
          'A-1',
          availableMaps: ExplorationCatalog.maps,
        ).mapId,
      );
      expect(
        ExplorationCatalog.forStationId(
          '站點-123',
          availableMaps: ExplorationCatalog.maps,
        ).mapId,
        ExplorationCatalog.warehouse.mapId,
      );
    });
  });
}
