// lib/services/coffee_shop_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_data.dart'; // 🌟 新增引用
import '../transaction_service.dart';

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
    if (userId.trim().isEmpty) throw Exception('找不到使用者資料');
    final result = await EconomyTransactionService.execute(
      operation: 'deduct_coffee_coin',
      payload: <String, dynamic>{'stationId': stationId, 'price': price},
    );
    final newCoinBalance = (result['coin'] as num?)?.toInt() ?? 0;

    // 🌟 更新本地 AppData 快取，確保所有頁面同步
    final user = AppData.stationUser;
    if (user != null) {
      AppData.stationUser = user.copyWith(coin: newCoinBalance);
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
