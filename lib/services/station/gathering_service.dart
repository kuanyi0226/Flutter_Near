// lib/services/gathering_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../game_core_service.dart';

class GatheringService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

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

    final int totalEnergyCost = quantity * energyPerUnit;

    // 1. 扣除資源
    await GameCoreService.consumeResources(
      energyCost: totalEnergyCost,
      coinCost: collectorCost,
    );

    final docRef = _db
        .collection('stations')
        .doc(stationId)
        .collection('gatherings')
        .doc('shared_field');

    await docRef.set({
      'slots': {
        slotIndex.toString(): {
          'state': 'gathering',
          'qty': quantity,
          'startTime': FieldValue.serverTimestamp(),
          'ownerId': user.uid, // 🌟 標記這台機器是誰的
        },
      },
    }, SetOptions(merge: true));
  }

  // Harvest or clear an expired slot
  static Future<void> harvestSlot({
    required String stationId,
    required int slotIndex,
    required Map<String, dynamic> slotData,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('User not logged in.');

    final Timestamp startTs = slotData['startTime'];
    final int qty = slotData['qty'] ?? 0;

    final DateTime startTime = startTs.toDate();
    final DateTime now = DateTime.now();

    final int requiredHours = qty * hoursPerUnit;
    final DateTime finishTime = startTime.add(Duration(hours: requiredHours));
    final DateTime expireTime = finishTime.add(
      const Duration(hours: expireHours),
    );

    final docRef = _db
        .collection('stations')
        .doc(stationId)
        .collection('gatherings')
        .doc('shared_field');

    if (now.isAfter(expireTime)) {
      // Expired: Just clear the slot, no items rewarded
      await docRef.update({
        'slots.${slotIndex.toString()}': {'state': 'empty'},
      });
      throw Exception('The lumen sand has dissipated into the wasteland.');
    } else if (now.isAfter(finishTime)) {
      // Success: Add items and clear the slot
      await GameCoreService.addToInventory(
        itemCategory: 'material',
        itemId: 'lumen_sand',
        amount: qty,
      );

      await docRef.update({
        'slots.${slotIndex.toString()}': {'state': 'empty'},
      });
    } else {
      throw Exception('採集尚未結束');
    }
  }
}
