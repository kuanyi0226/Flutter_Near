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

  // 專為工作坊打造的安全扣除機制 (同時扣幣、精力與多種材料)
  static Future<void> consumeForCrafting({
    required int coinCost,
    required int energyCost,
    required Map<String, int> requiredItems,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('未登入');

    final docRef = _db.collection('users').doc(user.uid);
    String today = DateFormat('yyyyMMdd').format(DateTime.now());

    int newEnergy = 0;
    int newCoin = 0;

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) throw Exception('找不到使用者資料');

      final data = snapshot.data()!;
      final currentCoin = data['coin'] ?? 0;
      final energyData = data['energy'] as Map<String, dynamic>?;
      int currentEnergy = getCurrentEnergy(energyData);

      if (currentCoin < coinCost) throw Exception('站緣幣不足。');
      if (currentEnergy < energyCost) throw Exception('防護服能源不足。');

      // 🌟 1. 取得最新的背包資料，並複製一份到本地 Map 進行操作
      final invMap = Map<String, dynamic>.from(
        data['inventory'] as Map<String, dynamic>? ?? {},
      );

      // 🌟 2. 檢查原料並在本地直接計算扣除後的數量
      requiredItems.forEach((key, requiredQty) {
        int currentQty = (invMap[key] as num?)?.toInt() ?? 0;
        if (currentQty < requiredQty) throw Exception('原料不足，無法啟動共鳴爐。');

        // 直接在記憶體中扣除數量
        invMap[key] = currentQty - requiredQty;
      });

      newEnergy = currentEnergy - energyCost;
      newCoin = currentCoin - coinCost;

      // 🌟 3. 準備更新資料 (恢復為 Map<String, dynamic>)
      Map<String, dynamic> updates = {
        'coin': FieldValue.increment(-coinCost),
        'energy': {'current': newEnergy, 'lastUpdated': today},
        // 將更新後的背包 Map 完整覆蓋回去
        // 因為在 Transaction 內，這操作是 100% 安全且不會被覆蓋的
        'inventory': invMap,
      };

      transaction.update(docRef, updates);
    });

    // 更新本地狀態
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: newCoin,
      notification: user.notification,
      energy: {'current': newEnergy, 'lastUpdated': today},
    );
  }
}
