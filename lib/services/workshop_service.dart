import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../materials/app_data.dart';
import '../materials/inventory_dictionary.dart';
import 'game_core_service.dart';

enum WorkshopRecipeCategory { phaseProcessing, stationSupply, other }

class WorkshopRecipe {
  final String id;
  final WorkshopRecipeCategory category;
  final Map<String, int> requiredItems;
  final int energyCostPerUnit;
  final int hoursPerUnit;
  final int coinCost;
  final bool requiresPhaseDiagram;
  final String? fixedOutputItemId;
  final String Function(double t, double p)? phaseOutputResolver;

  const WorkshopRecipe({
    required this.id,
    required this.category,
    required this.requiredItems,
    required this.energyCostPerUnit,
    required this.hoursPerUnit,
    required this.coinCost,
    this.requiresPhaseDiagram = false,
    this.fixedOutputItemId,
    this.phaseOutputResolver,
  }) : assert(fixedOutputItemId != null || phaseOutputResolver != null);

  String resolveOutputItemId(double t, double p) =>
      fixedOutputItemId ?? phaseOutputResolver!(t, p);

  InventoryItemDef get displayItem {
    final itemId = fixedOutputItemId ?? requiredItems.keys.first;
    return InventoryDictionary.get(itemId);
  }

  String get displayName => requiresPhaseDiagram
      ? '加工${InventoryDictionary.get(requiredItems.keys.first).nameZh}'
      : InventoryDictionary.get(fixedOutputItemId!).nameZh;
}

class WorkshopHarvestResult {
  final String itemId;
  final int quantity;

  const WorkshopHarvestResult({required this.itemId, required this.quantity});
}

class WorkshopService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static final List<WorkshopRecipe> recipes = [
    WorkshopRecipe(
      id: 'process_lumen_sand',
      category: WorkshopRecipeCategory.phaseProcessing,
      requiredItems: {'[material]lumen_sand': 5},
      energyCostPerUnit: 10,
      hoursPerUnit: 4,
      coinCost: 10,
      requiresPhaseDiagram: true,
      phaseOutputResolver: determinePhaseOutput,
    ),
    WorkshopRecipe(
      id: 'craft_resonance_proposal',
      category: WorkshopRecipeCategory.stationSupply,
      requiredItems: {
        '[material]stasis_amber': 1,
        '[material]astral_essence': 1,
      },
      energyCostPerUnit: 10,
      hoursPerUnit: 8,
      coinCost: 5,
      fixedOutputItemId: '[item]resonance_proposal',
    ),
    WorkshopRecipe(
      id: 'craft_paint_bottle',
      category: WorkshopRecipeCategory.stationSupply,
      requiredItems: {
        '[material]purified_water': 1,
        '[material]natural_dye': 1,
      },
      energyCostPerUnit: 3,
      hoursPerUnit: 1,
      coinCost: 0,
      fixedOutputItemId: '[item]paint_bottle',
    ),
    WorkshopRecipe(
      id: 'craft_plain_envelope',
      category: WorkshopRecipeCategory.stationSupply,
      requiredItems: {'[material]plant_fiber': 2},
      energyCostPerUnit: 2,
      hoursPerUnit: 1,
      coinCost: 0,
      fixedOutputItemId: '[item]plain_envelope',
    ),
    WorkshopRecipe(
      id: 'craft_heart_envelope',
      category: WorkshopRecipeCategory.stationSupply,
      requiredItems: {'[material]plant_fiber': 2, '[material]natural_dye': 1},
      energyCostPerUnit: 2,
      hoursPerUnit: 1,
      coinCost: 0,
      fixedOutputItemId: '[item]heart_envelope',
    ),
    WorkshopRecipe(
      id: 'craft_prayer_talisman',
      category: WorkshopRecipeCategory.other,
      requiredItems: {
        '[material]genesis_core': 1,
        '[material]valhalla_echo': 1,
      },
      energyCostPerUnit: 5,
      hoursPerUnit: 1,
      coinCost: 5,
      fixedOutputItemId: '[item]prayer_talisman',
    ),
    WorkshopRecipe(
      id: 'craft_key_of_reheritage',
      category: WorkshopRecipeCategory.other,
      requiredItems: {
        '[material]aurora_breath': 1,
        '[material]stasis_amber': 1,
      },
      energyCostPerUnit: 10,
      hoursPerUnit: 3,
      coinCost: 8,
      fixedOutputItemId: '[item]key_of_reheritage',
    ),
    WorkshopRecipe(
      id: 'craft_starfire_home_seed',
      category: WorkshopRecipeCategory.stationSupply,
      requiredItems: {
        '[material]stasis_amber': 5,
        '[material]astral_essence': 5,
        '[material]polymer_plastic': 3,
        '[material]circuit_board': 10,
        '[material]mechanical_parts': 5,
        '[material]raw_timber': 20,
      },
      energyCostPerUnit: 30,
      hoursPerUnit: 48,
      coinCost: 10,
      fixedOutputItemId: '[item]starfire_home_seed',
    ),
    WorkshopRecipe(
      id: 'craft_xylophone',
      category: WorkshopRecipeCategory.other,
      requiredItems: {
        '[material]mechanical_parts': 5,
        '[material]raw_timber': 10,
        '[material]plant_fiber': 5,
      },
      energyCostPerUnit: 15,
      hoursPerUnit: 10,
      coinCost: 0,
      fixedOutputItemId: '[item]xylophone',
    ),
  ];

  static WorkshopRecipe? getRecipeById(String id) {
    for (final recipe in recipes) {
      if (recipe.id == id) return recipe;
    }
    return null;
  }

  static String determinePhaseOutput(double t, double p) {
    if (t > 300 && p > 1300) return '[material]wasteland_slag';
    if ((t - 65).abs() <= 5 && (p - 358).abs() <= 50) {
      return '[material]genesis_core';
    }
    if (t < 65) {
      final solidGasP = 0.04 * pow(t + 30, 2);
      if (p > solidGasP) return '[material]stasis_amber';
      return '[material]aurora_breath';
    }
    final solidLiquidP = 100 * (t - 61);
    final liquidGasP = 100 + 4 * t;
    if (p > solidLiquidP) return '[material]stasis_amber';
    if (p > liquidGasP) return '[material]astral_essence';
    return '[material]aurora_breath';
  }

  static Future<void> startCrafting({
    required int slotIndex,
    required WorkshopRecipe recipe,
    required int quantity,
    required double t,
    required double p,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');
    if (quantity <= 0 || quantity > 20) throw Exception('製作數量不合法');

    final userRef = _db.collection('users').doc(user.uid);
    final slotsRef = userRef.collection('workshop').doc('slots');
    final totalEnergy = recipe.energyCostPerUnit * quantity;
    final totalItems = {
      for (final entry in recipe.requiredItems.entries)
        entry.key: entry.value * quantity,
    };
    final today = _todayKey();
    var newCoin = user.coin;
    var newEnergy = 0;

    await _db.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      final slotsSnapshot = await transaction.get(slotsRef);
      if (!userSnapshot.exists || userSnapshot.data() == null) {
        throw Exception('找不到使用者資料');
      }
      final slots = slotsSnapshot.data() ?? <String, dynamic>{};
      if (slots[slotIndex.toString()] != null) {
        throw Exception('這座共鳴爐目前正在運作');
      }

      final userData = userSnapshot.data()!;
      final currentCoin = (userData['coin'] as num?)?.toInt() ?? 0;
      final currentEnergy = GameCoreService.getCurrentEnergy(
        userData['energy'] is Map
            ? Map<String, dynamic>.from(userData['energy'] as Map)
            : null,
      );
      if (currentCoin < recipe.coinCost) throw Exception('站緣幣不足');
      if (currentEnergy < totalEnergy) throw Exception('精力不足');

      final inventory = Map<String, dynamic>.from(
        userData['inventory'] as Map? ?? const {},
      );
      for (final entry in totalItems.entries) {
        final current = (inventory[entry.key] as num?)?.toInt() ?? 0;
        if (current < entry.value) {
          final item = InventoryDictionary.get(entry.key);
          throw Exception('${item.nameZh}不足');
        }
        inventory[entry.key] = current - entry.value;
      }

      newCoin = currentCoin - recipe.coinCost;
      newEnergy = currentEnergy - totalEnergy;
      transaction.update(userRef, {
        'coin': newCoin,
        'energy': {'current': newEnergy, 'lastUpdated': today},
        'inventory': inventory,
      });
      transaction.set(slotsRef, {
        slotIndex.toString(): {
          'state': 'crafting',
          'recipeId': recipe.id,
          'qty': quantity,
          't': t,
          'p': p,
          'startTime': Timestamp.now(),
          'hoursPerUnit': recipe.hoursPerUnit,
        },
      }, SetOptions(merge: true));
    });

    AppData.stationUser = user.copyWith(
      coin: newCoin,
      energy: {'current': newEnergy, 'lastUpdated': today},
    );
  }

  static Future<WorkshopHarvestResult> harvestSlot({
    required int slotIndex,
    required Map<String, dynamic> slotData,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final userRef = _db.collection('users').doc(user.uid);
    final slotsRef = userRef.collection('workshop').doc('slots');
    late WorkshopHarvestResult result;

    await _db.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      final slotsSnapshot = await transaction.get(slotsRef);
      if (!userSnapshot.exists || userSnapshot.data() == null) {
        throw Exception('找不到使用者資料');
      }
      final remoteSlots = slotsSnapshot.data() ?? <String, dynamic>{};
      final remoteSlot = remoteSlots[slotIndex.toString()];
      if (remoteSlot is! Map) throw Exception('這個製作項目已經收成');
      final data = Map<String, dynamic>.from(remoteSlot);

      final recipeId = data['recipeId'] as String? ?? 'process_lumen_sand';
      final recipe = getRecipeById(recipeId);
      if (recipe == null) throw Exception('未知的配方');
      final startTs = data['startTime'] as Timestamp?;
      if (startTs == null) throw Exception('製作時間尚未同步');
      final quantity = (data['qty'] as num?)?.toInt() ?? 0;
      final hours = (data['hoursPerUnit'] as num?)?.toInt() ?? 4;
      final finishTime = startTs.toDate().add(
        Duration(hours: quantity * hours),
      );
      if (DateTime.now().isBefore(finishTime)) throw Exception('加工尚未完成');

      final t = (data['t'] as num?)?.toDouble() ?? 0;
      final p = (data['p'] as num?)?.toDouble() ?? 0;
      final itemId = recipe.resolveOutputItemId(t, p);
      final inventory = Map<String, dynamic>.from(
        userSnapshot.data()!['inventory'] as Map? ?? const {},
      );
      final current = (inventory[itemId] as num?)?.toInt() ?? 0;
      inventory[itemId] = current + quantity;

      transaction.update(userRef, {'inventory': inventory});
      transaction.update(slotsRef, {slotIndex.toString(): FieldValue.delete()});
      result = WorkshopHarvestResult(itemId: itemId, quantity: quantity);
    });

    return result;
  }

  static String _todayKey() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
  }
}
