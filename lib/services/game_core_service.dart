// lib/services/game_core_service.dart
import 'package:intl/intl.dart';
import '../materials/app_data.dart';
import 'transaction_service.dart';

class GameCoreService {
  // Maximum daily energy
  static const int maxEnergy = 100;

  // Get current energy, handling daily resets lazily
  static int getCurrentEnergy(Map<String, dynamic>? energyData) {
    if (energyData == null) return maxEnergy;

    String today = DateFormat('yyyyMMdd').format(DateTime.now());
    String lastUpdated = energyData['lastUpdated'] ?? '';

    if (lastUpdated != today) {
      return maxEnergy; // Reset to 100 if it's a new day
    }
    return energyData['current'] ?? maxEnergy;
  }

  // Consume energy and coins in a single transaction safely
  static Future<void> consumeResources({
    required int energyCost,
    required int coinCost,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('User not logged in.');

    final response = await EconomyTransactionService.execute(
      operation: 'consume_game_resources',
      payload: <String, dynamic>{
        'energyCost': energyCost,
        'coinCost': coinCost,
        'requiredItems': const <String, int>{},
      },
    );
    final newEnergy = (response['energy'] as num?)?.toInt() ?? 0;
    final newCoin = (response['coin'] as num?)?.toInt() ?? 0;
    final today =
        response['dateKey'] as String? ??
        DateFormat('yyyyMMdd').format(DateTime.now());

    // 🌟 在 Transaction 成功後，同步更新本地 AppData 狀態
    AppData.stationUser = user.copyWith(
      coin: newCoin,
      energy: {'current': newEnergy, 'lastUpdated': today},
    );
  }

  // Add items to inventory using a dynamic key pattern
  static Future<void> addToInventory({
    required String itemCategory,
    required String itemId,
    required int amount,
  }) async {
    throw UnsupportedError('addToInventory 不可直接發放道具，請使用會驗證來源的專用後端交易 API。');
  }

  // 專為工作坊打造的安全扣除機制 (同時扣幣、精力與多種材料)
  static Future<void> consumeForCrafting({
    required int coinCost,
    required int energyCost,
    required Map<String, int> requiredItems,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final response = await EconomyTransactionService.execute(
      operation: 'consume_game_resources',
      payload: <String, dynamic>{
        'energyCost': energyCost,
        'coinCost': coinCost,
        'requiredItems': requiredItems,
      },
    );
    final newEnergy = (response['energy'] as num?)?.toInt() ?? 0;
    final newCoin = (response['coin'] as num?)?.toInt() ?? 0;
    final today =
        response['dateKey'] as String? ??
        DateFormat('yyyyMMdd').format(DateTime.now());

    // 更新本地狀態
    AppData.stationUser = user.copyWith(
      coin: newCoin,
      energy: {'current': newEnergy, 'lastUpdated': today},
    );
  }
}
