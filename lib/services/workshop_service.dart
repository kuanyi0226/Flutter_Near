// lib/services/workshop_service.dart
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/app_data.dart';
import 'game_core_service.dart';

// 🌟 1. 擴充性極佳的配方模型：新增產物判定邏輯與三相圖開關
class WorkshopRecipe {
  final String id;
  final String name;
  final Map<String, int> requiredItems; // 需求道具與數量
  final int energyCostPerUnit;
  final int hoursPerUnit;
  final int coinCost;
  final bool requiresPhaseDiagram; // 🌟 是否需要玩三相圖小遊戲
  final String Function(double t, double p) getOutputItemId; // 🌟 決定最終產物 ID 的函數

  const WorkshopRecipe({
    required this.id,
    required this.name,
    required this.requiredItems,
    required this.energyCostPerUnit,
    required this.hoursPerUnit,
    required this.coinCost,
    this.requiresPhaseDiagram = false,
    required this.getOutputItemId,
  });
}

class WorkshopService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // 📝 2. 未來可在此無限擴充新配方，結構清晰
  static final List<WorkshopRecipe> recipes = [
    WorkshopRecipe(
      id: 'process_lumen_sand',
      name: '加工微光源砂',
      requiredItems: {'[material]lumen_sand': 5}, // 1 單位需要 5 個砂
      energyCostPerUnit: 10,
      hoursPerUnit: 4,
      coinCost: 15,
      requiresPhaseDiagram: true, // 🌟 需要三相圖
      getOutputItemId: determinePhaseOutput, // 🌟 使用複雜邏輯決定產物
    ),
    // 共鳴議案
    WorkshopRecipe(
      id: 'craft_resonance_proposal',
      name: '共鳴議案',
      requiredItems: {
        '[material]stasis_amber': 1,
        '[material]astral_essence': 1,
      }, // 需要凝滯琥珀 x1, 星髓原液 x1
      energyCostPerUnit: 10, // 假設需要較多精力
      hoursPerUnit: 8, // 耗時較長
      coinCost: 15, // 租用費較高
      requiresPhaseDiagram: false, // 🌟 不需要三相圖，直接合成
      getOutputItemId: (t, p) => '[item]resonance_proposal',
    ),
    // 祈願符
    WorkshopRecipe(
      id: 'craft_prayer_talisman',
      name: '祈願符',
      requiredItems: {
        '[material]genesis_core': 1,
        '[material]valhalla_echo': 1,
      },
      energyCostPerUnit: 5,
      hoursPerUnit: 1,
      coinCost: 5,
      requiresPhaseDiagram: false,
      getOutputItemId: (t, p) => '[item]prayer_talisman',
    ),
  ];

  // 取得配方的 Helper
  static WorkshopRecipe? getRecipeById(String id) {
    try {
      return recipes.firstWhere((r) => r.id == id);
    } catch (e) {
      return null;
    }
  }

  // 🧪 煉金核心數學邏輯：決定產物相位
  static String determinePhaseOutput(double t, double p) {
    // 1. 失敗區 (超臨界)
    if (t > 300 && p > 1300) return '[material]wasteland_slag'; // 廢棄殘渣

    // 2. 奇蹟區 (三相點)
    if ((t - 65).abs() <= 5 && (p - 358).abs() <= 50) {
      return '[material]genesis_core';
    }

    // 3. 常規狀態判定
    if (t < 65) {
      // 固氣共存線左側
      double solidGasP = 0.04 * pow(t + 30, 2);
      if (p > solidGasP) return '[material]stasis_amber';
      return '[material]aurora_breath';
    } else {
      // 固液、液氣共存線右側
      double solidLiquidP = 100 * (t - 61);
      double liquidGasP = 100 + 4 * t;

      if (p > solidLiquidP) return '[material]stasis_amber'; // 固態
      if (p > liquidGasP) return '[material]astral_essence'; // 液態
      return '[material]aurora_breath'; // 氣態
    }
  }

  // 啟動共鳴爐
  static Future<void> startCrafting({
    required int slotIndex,
    required WorkshopRecipe recipe,
    required int quantity,
    required double t,
    required double p,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    // 計算總需求 (除了 coinCost 是固定的基礎租用費)
    int totalEnergy = recipe.energyCostPerUnit * quantity;
    Map<String, int> totalItems = {};
    recipe.requiredItems.forEach((k, v) => totalItems[k] = v * quantity);

    // 1. 統一安全扣款與扣材料
    await GameCoreService.consumeForCrafting(
      coinCost: recipe.coinCost,
      energyCost: totalEnergy,
      requiredItems: totalItems,
    );

    // 2. 將任務寫入個人工作坊的單一 Document 以節省讀取
    final docRef = _db
        .collection('users')
        .doc(user.uid)
        .collection('workshop')
        .doc('slots');

    await docRef.set({
      slotIndex.toString(): {
        'state': 'crafting',
        'recipeId': recipe.id,
        'qty': quantity,
        't': t, // 若不需要三相圖，傳入的預設值也無妨，因為 getOutputItemId 寫死了
        'p': p,
        'startTime': FieldValue.serverTimestamp(),
        'hoursPerUnit': recipe.hoursPerUnit,
      },
    }, SetOptions(merge: true));
  }

  // 收成
  static Future<void> harvestSlot({
    required int slotIndex,
    required Map<String, dynamic> slotData,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final String recipeId = slotData['recipeId'] ?? 'process_lumen_sand';
    final recipe = getRecipeById(recipeId);
    if (recipe == null) throw Exception('未知的配方');

    final Timestamp startTs = slotData['startTime'];
    final int qty = slotData['qty'] ?? 0;
    final int hours = slotData['hoursPerUnit'] ?? 4;
    final double t = slotData['t'] ?? 0.0;
    final double p = slotData['p'] ?? 0.0;

    final DateTime finishTime = startTs.toDate().add(
      Duration(hours: qty * hours),
    );
    if (DateTime.now().isBefore(finishTime)) throw Exception('加工尚未完成。');

    // 🌟 3. 動態計算產物
    String resultItemId = recipe.getOutputItemId(t, p);

    // 加入背包
    await GameCoreService.addToInventory(
      itemCategory: resultItemId.split(']')[0].replaceAll('[', ''),
      itemId: resultItemId.split(']')[1],
      amount: qty,
    );

    // 清空插槽
    await _db
        .collection('users')
        .doc(user.uid)
        .collection('workshop')
        .doc('slots')
        .update({slotIndex.toString(): FieldValue.delete()});
  }
}
