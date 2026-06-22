// lib/services/energy_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../materials/app_data.dart';
import '../classes/station_user.dart';

class EnergyService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const int MAX_STAMINA = 100;

  /// 檢查並惰性重置精力 (若跨日則補滿)
  static Future<void> checkAndResetStamina() async {
    final user = AppData.stationUser;
    if (user == null) return;

    final String today = DateFormat('yyyyMMdd').format(DateTime.now());
    final docRef = _db.collection('users').doc(user.uid);
    final snapshot = await docRef.get();

    if (!snapshot.exists) return;

    final data = snapshot.data()!;
    final staminaData = data['staminaData'] as Map<String, dynamic>? ?? {};
    final lastReset = staminaData['lastReset'] as String? ?? '';
    int currentStamina = staminaData['current'] as int? ?? MAX_STAMINA;

    if (lastReset != today) {
      // 跨日，重置精力
      await docRef.set({
        'staminaData': {'current': MAX_STAMINA, 'lastReset': today},
      }, SetOptions(merge: true));

      // 更新本地暫存 (假設你有在 StationUser 中擴充這些欄位)
      currentStamina = MAX_STAMINA;
    }

    // (可選) 這裡可以將 currentStamina 寫回 AppData 供全局 UI 使用
  }

  /// 消耗精力 (回傳 true 代表成功，false 代表精力不足)
  static Future<bool> consumeStamina(int amount) async {
    final user = AppData.stationUser;
    if (user == null) return false;

    // 先確保精力狀態是最新的
    await checkAndResetStamina();

    bool success = false;
    await _db.runTransaction((transaction) async {
      final docRef = _db.collection('users').doc(user.uid);
      final snapshot = await transaction.get(docRef);

      final staminaData = snapshot.data()?['staminaData'] ?? {};
      final currentStamina = staminaData['current'] ?? MAX_STAMINA;

      if (currentStamina >= amount) {
        transaction.set(docRef, {
          'staminaData': {
            'current': currentStamina - amount,
            'lastReset':
                staminaData['lastReset'] ??
                DateFormat('yyyyMMdd').format(DateTime.now()),
          },
        }, SetOptions(merge: true));
        success = true;
      }
    });
    return success;
  }
}
