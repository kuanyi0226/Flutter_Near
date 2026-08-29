// lib/services/house_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../transaction_service.dart';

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

    await EconomyTransactionService.execute(
      operation: 'buy_house',
      payload: <String, dynamic>{
        'stationId': stationId,
        'nameZh': nameZh,
        'nameEn': nameEn,
      },
    );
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
