// lib/services/house_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';

class HouseService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// 在指定站點置產 (消耗 1 個星火屋種)
  static Future<void> buyHouse(
    String stationId,
    String nameZh,
    String nameEn,
  ) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('使用者未登入');

    final userRef = _firestore.collection('users').doc(user.uid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (!snapshot.exists) throw Exception('找不到使用者資料');

      final data = snapshot.data() ?? <String, dynamic>{};
      final inventory = Map<String, dynamic>.from(
        data['inventory'] as Map? ?? const {},
      );
      const seedId = '[item]starfire_home_seed';
      final currentSeeds = (inventory[seedId] as num?)?.toInt() ?? 0;
      if (currentSeeds < 1) {
        throw Exception('星火屋種不足！請先在個人工作坊製作');
      }
      inventory[seedId] = currentSeeds - 1;

      transaction.update(userRef, {
        'inventory': inventory,
        'houses': FieldValue.arrayUnion([
          {'stationId': stationId, 'nameZh': nameZh, 'nameEn': nameEn},
        ]),
      });

      final stationHouseRef = _firestore
          .collection('stations')
          .doc(stationId)
          .collection('houses')
          .doc(user.uid);

      transaction.set(stationHouseRef, {
        'ownerId': user.uid,
        'ownerName': '${user.userName}的${AppData.house_name}',
        'purchaseDate': FieldValue.serverTimestamp(),
      });
    });
  }

  /// 監聽該站點所有的駐靈地房主
  static Stream<QuerySnapshot> streamStationHouses(String stationId) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('houses')
        .orderBy('purchaseDate')
        .snapshots();
  }

  /// 🌌 啟動次元連結：將結束時間寫入 dimEnd map 中
  static Future<void> startDimensionalConnection(
    String stationId,
    DateTime endTime,
  ) async {
    final userId = AppData.stationUser?.uid;
    if (userId == null) return;

    await _firestore.collection('users').doc(userId).update({
      'dimEnd.$stationId': Timestamp.fromDate(endTime),
    });
  }

  /// ✏️ 修改駐靈地房名
  static Future<void> updateHouseName(String stationId, String newName) async {
    final userId = AppData.stationUser?.uid;
    if (userId == null) return;

    await _firestore
        .collection('stations')
        .doc(stationId)
        .collection('houses')
        .doc(userId)
        .update({'ownerName': newName});
  }
}
