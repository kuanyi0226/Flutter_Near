import 'package:flutter_test/flutter_test.dart';
import 'package:near/materials/inventory_dictionary.dart';
import 'package:near/services/workshop_service.dart';

void main() {
  group('個人工作坊配方', () {
    test('顏料瓶使用字典道具與正確材料', () {
      final recipe = WorkshopService.getRecipeById('craft_paint_bottle')!;

      expect(recipe.fixedOutputItemId, '[item]paint_bottle');
      expect(
        recipe.displayName,
        InventoryDictionary.get('[item]paint_bottle').nameZh,
      );
      expect(recipe.requiredItems, {
        '[material]purified_water': 1,
        '[material]natural_dye': 1,
      });
    });

    test('普通信封使用兩份植物纖維', () {
      final recipe = WorkshopService.getRecipeById('craft_plain_envelope')!;

      expect(recipe.fixedOutputItemId, '[item]plain_envelope');
      expect(
        recipe.displayName,
        InventoryDictionary.get('[item]plain_envelope').nameZh,
      );
      expect(recipe.requiredItems, {'[material]plant_fiber': 2});
    });

    test('愛心信封使用植物纖維與天然染料', () {
      final recipe = WorkshopService.getRecipeById('craft_heart_envelope')!;

      expect(recipe.fixedOutputItemId, '[item]heart_envelope');
      expect(
        recipe.displayName,
        InventoryDictionary.get('[item]heart_envelope').nameZh,
      );
      expect(recipe.requiredItems, {
        '[material]plant_fiber': 2,
        '[material]natural_dye': 1,
      });
    });
  });
}
