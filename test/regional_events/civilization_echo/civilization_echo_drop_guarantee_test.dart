import 'package:flutter_test/flutter_test.dart';
import 'package:near/regional_events/civilization_echo/civilization_echo_characters.dart';
import 'package:near/regional_events/civilization_echo/civilization_echo_config.dart';
import 'package:near/regional_events/civilization_echo/civilization_echo_controller.dart';
import 'package:near/regional_events/civilization_echo/civilization_echo_models.dart';

void main() {
  test('工廠與森林每關的實際掉落表都有該關可保底的素材', () {
    for (final dungeon in CivilizationEchoCatalog.dungeons) {
      for (final stage in dungeon.stages) {
        final objectIds =
            stage.population?.objectIds ??
            stage.objects.map((spawn) => spawn.objectId);
        final itemIds = objectIds
            .expand(
              (id) => dungeon
                  .dropTableFor(dungeon.objectFor(id).dropTableId)
                  .entries
                  .map((entry) => entry.itemId),
            )
            .toSet();
        expect(itemIds, isNotEmpty, reason: '${dungeon.id}/${stage.id}');
      }
    }
  });

  test('四關各有當關素材，正常掉落的關卡不會額外補發', () {
    const itemIds = [
      '[material]mechanical_parts',
      '[material]purified_water',
      '[material]circuit_board',
      '[material]polymer_plastic',
    ];
    final objects = <String, PurifiableObjectDefinition>{};
    final dropTables = <String, CivilizationDropTable>{};
    final stages = <CivilizationStageDefinition>[];

    for (var index = 0; index < itemIds.length; index++) {
      final id = 'object_$index';
      objects[id] = PurifiableObjectDefinition(
        id: id,
        name: id,
        type: PurifiableObjectType.leafPile,
        pollution: 1,
        experience: 0,
        dropTableId: id,
        soundLayer: 'none',
      );
      dropTables[id] = CivilizationDropTable(
        id: id,
        rollCount: 1,
        entries: [
          CivilizationDropEntry(
            itemId: itemIds[index],
            probability: index == 2 ? 1 : 0,
            minQuantity: 1,
            maxQuantity: 1,
          ),
        ],
      );
      stages.add(
        CivilizationStageDefinition(
          id: 'stage_$index',
          name: 'stage_$index',
          objective: 'test',
          worldWidth: 1200,
          horizontalPadding: 200,
          playerStartX: 500,
          objects: [PurifiableObjectSpawn(spawnId: id, objectId: id, x: 500)],
          hazards: const [],
          completionText: 'done',
          finalStage: index == itemIds.length - 1,
        ),
      );
    }

    final run = CivilizationEchoRun(
      runId: 'test',
      seed: 1,
      dateKey: '2026-09-23',
      stationId: 'station',
      dungeon: CivilizationDungeonDefinition(
        id: 'test',
        name: 'test',
        entryDescription: 'test',
        story: 'test',
        backgroundAsset: 'none',
        stages: stages,
        objects: objects,
        dropTables: dropTables,
      ),
      character: CivilizationEchoCharacterCatalog.sakuraMiko,
    );
    final controller = CivilizationEchoController(run: run);
    addTearDown(controller.dispose);

    for (var index = 0; index < itemIds.length; index++) {
      controller.start();
      controller.beginOrdinaryPurification();
      for (var tick = 0; tick < 10 && !controller.stageCompleted; tick++) {
        controller.update(.05);
      }
      expect(controller.stageCompleted, isTrue, reason: 'stage $index');
      expect(run.temporaryInventory.totalQuantity, index + 1);
      expect(run.temporaryInventory.quantities[itemIds[index]], 1);

      if (index < itemIds.length - 1) {
        for (var tick = 0; tick < 50 && !controller.canAdvance; tick++) {
          controller.update(.05);
        }
        expect(controller.canAdvance, isTrue);
        controller.advanceStage();
      }
    }

    expect(run.completed, isTrue);
    expect(run.temporaryInventory.totalQuantity, 4);
  });
}
