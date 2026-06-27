// lib/services/house_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart';
import '../../classes/station_user.dart';

class HouseService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// 在指定站點置產 (花費 100 站緣幣)，並回傳剩餘的站緣幣
  static Future<int> buyHouse(
    String stationId,
    String nameZh,
    String nameEn,
  ) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('使用者未登入');

    final userRef = _firestore.collection('users').doc(user.uid);
    int newCoinBalance = 0;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (!snapshot.exists) throw Exception('找不到使用者資料');

      final currentCoin = snapshot.data()?['coin'] ?? 0;
      if (currentCoin < 100) {
        throw Exception('站緣幣不足！需要 100 枚站緣幣才能銘刻座標');
      }

      newCoinBalance = currentCoin - 100;

      // ✅ houses 存 map，包含 stationId、nameZh、nameEn
      transaction.update(userRef, {
        'coin': FieldValue.increment(-100),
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

    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: newCoinBalance,
    );

    return newCoinBalance;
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
