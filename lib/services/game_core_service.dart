// lib/services/game_core_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../materials/app_data.dart';
import '../classes/station_user.dart';

class GameCoreService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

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

    final docRef = _db.collection('users').doc(user.uid);
    String today = DateFormat('yyyyMMdd').format(DateTime.now());

    int newEnergy = 0;
    int newCoin = 0;

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) throw Exception('User data not found.');

      final data = snapshot.data()!;
      final currentCoin = data['coin'] ?? 0;
      final energyData = data['energy'] as Map<String, dynamic>?;

      int currentEnergy = getCurrentEnergy(energyData);

      if (currentCoin < coinCost) {
        throw Exception('站緣幣不足。');
      }
      if (currentEnergy < energyCost) {
        throw Exception('精力不足。');
      }

      newEnergy = currentEnergy - energyCost;
      newCoin = currentCoin - coinCost;

      transaction.update(docRef, {
        'coin': FieldValue.increment(-coinCost),
        'energy': {'current': newEnergy, 'lastUpdated': today},
      });
    });

    // 🌟 在 Transaction 成功後，同步更新本地 AppData 狀態
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: newCoin,
      notification: user.notification,
      energy: {'current': newEnergy, 'lastUpdated': today},
    );
  }

  // Add items to inventory using a dynamic key pattern
  static Future<void> addToInventory({
    required String itemCategory,
    required String itemId,
    required int amount,
  }) async {
    final user = AppData.stationUser;
    if (user == null) return;

    // 🌟 關鍵修復：使用 FieldPath 來包裝帶有特殊符號 '[' 和 ']' 的 key
    // 這樣 Firestore 就不會誤判字串路徑
    final fieldPath = FieldPath(['inventory', '[$itemCategory]$itemId']);

    await _db.collection('users').doc(user.uid).update({
      fieldPath: FieldValue.increment(amount),
    });
  }
}
