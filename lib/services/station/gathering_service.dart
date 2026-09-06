// lib/services/gathering_service.dart
import '../../materials/app_data.dart';
import '../notification_service.dart';
import '../station_service.dart';
import '../transaction_service.dart';

class GatheringService {
  // Constants for game balance
  static const int collectorCost = 15;
  static const int energyPerUnit = 5;
  static const int hoursPerUnit = 2;
  static const int expireHours = 24;

  static Future<void> startGathering({
    required String stationId,
    required int slotIndex,
    required int quantity,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('User not logged in.');

    final result = await EconomyTransactionService.execute(
      operation: 'start_gathering',
      payload: <String, dynamic>{
        'stationId': stationId,
        'slotIndex': slotIndex,
        'quantity': quantity,
      },
    );
    final coin = (result['coin'] as num?)?.toInt() ?? user.coin;
    final energy = (result['energy'] as num?)?.toInt() ?? 0;
    final dateKey = result['dateKey']?.toString() ?? '';
    AppData.stationUser = user.copyWith(
      coin: coin,
      energy: <String, dynamic>{'current': energy, 'lastUpdated': dateKey},
    );

    final station = StationService.getStationById(stationId);
    final stationName = station?.nameZh.trim().isNotEmpty == true
        ? station!.nameZh.trim()
        : stationId;
    await NotificationService.scheduleSystemNotification(
      notificationType: 'gathering_complete',
      title: '採集已完成',
      body: '請於24小時內回到$stationName的採集場收集資源',
      scheduledAt: DateTime.now().add(Duration(hours: quantity * hoursPerUnit)),
    );
  }

  // Harvest or clear an expired slot
  static Future<void> harvestSlot({
    required String stationId,
    required int slotIndex,
    required Map<String, dynamic> slotData,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('User not logged in.');

    if (slotData.isEmpty) throw Exception('找不到採集資料');
    final result = await EconomyTransactionService.execute(
      operation: 'harvest_gathering',
      payload: <String, dynamic>{
        'stationId': stationId,
        'slotIndex': slotIndex,
      },
    );
    if (result['expired'] == true) {
      throw Exception('The lumen sand has dissipated into the wasteland.');
    }
  }
}
