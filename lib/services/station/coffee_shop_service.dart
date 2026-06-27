// lib/services/coffee_shop_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart'; // 🌟 新增引用
import '../../classes/station_user.dart'; // 🌟 新增引用

// ==========================================
// 📜 菜單與定價系統
// ==========================================
class CoffeeShopMenu {
  static const String diyCoffeeName = '自助研磨咖啡';
  static const String diyCoffeeDesc = '投入 2 枚站緣幣，為自己拉花';
  static const int diyCoffeePrice = 2;

  static const int maxTableCapacity = 5;
}

// ==========================================
// 🔗 Firebase 與後端邏輯處理
// ==========================================
class CoffeeShopService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CoffeeShopService({required this.stationId});

  /// 1. 監聽桌上的咖啡 (Stream)
  Stream<QuerySnapshot> streamCoffees() {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('coffees')
        .orderBy('createdAt', descending: false)
        .limit(CoffeeShopMenu.maxTableCapacity)
        .snapshots();
  }

  /// 2. 🌟 嚴謹購買扣款邏輯 (使用 Transaction 防止超扣)
  Future<int> deductCoin(String userId, int price) async {
    final docRef = _firestore.collection('users').doc(userId);
    int newCoinBalance = 0;

    // 啟動資料庫交易
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) throw Exception('找不到使用者資料');

      final currentCoin = snapshot.data()?['coin'] ?? 0;

      // 在後端再次嚴格確認餘額
      if (currentCoin < price) {
        throw Exception('站緣幣不足！快去餵食光精靈吧');
      }

      newCoinBalance = currentCoin - price;

      // 原子化更新扣款
      transaction.update(docRef, {'coin': FieldValue.increment(-price)});
    });

    // 🌟 更新本地 AppData 快取，確保所有頁面同步
    final user = AppData.stationUser;
    if (user != null) {
      AppData.stationUser = StationUser(
        uid: user.uid,
        userName: user.userName,
        imgUrl: user.imgUrl,
        coin: newCoinBalance,
      );
    }

    return newCoinBalance; // 回傳給 UI 顯示剩餘數量
  }

  /// 3. 檢查桌上是否已滿
  Future<bool> isTableFull() async {
    final snapshot = await _firestore
        .collection('stations')
        .doc(stationId)
        .collection('coffees')
        .count()
        .get();

    return (snapshot.count ?? 0) >= CoffeeShopMenu.maxTableCapacity;
  }

  /// 4. 留下咖啡
  Future<void> leaveCoffee({
    required String userId,
    required String userName,
    required String artJson,
  }) async {
    await _firestore
        .collection('stations')
        .doc(stationId)
        .collection('coffees')
        .add({
          'senderId': userId,
          'senderName': userName,
          'artJson': artJson,
          'type': 'coffee',
          'createdAt': FieldValue.serverTimestamp(),
        });
  }

  /// 5. 喝掉別人的咖啡
  Future<void> drinkOthersCoffee(String coffeeId) async {
    await _firestore
        .collection('stations')
        .doc(stationId)
        .collection('coffees')
        .doc(coffeeId)
        .delete();
  }
}
