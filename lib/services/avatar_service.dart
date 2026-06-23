// lib/services/avatar_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class AvatarService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 收藏記憶殘片到背包
  /// 🌟 完美遵守減少 Firebase Usage 策略：只用 1 次寫入 (0 次讀取) 且利用 arrayUnion 自動避免重複！
  static Future<void> saveMemoryFragment(
    String userId,
    String avatarId,
    int fragmentIndex,
  ) async {
    final docRef = _db.collection('users').doc(userId);

    try {
      // 🌟 使用 FieldPath 避免 '[avatar_memory]' 中的中括號造成 Firestore 路徑解析錯誤
      await docRef.update({
        FieldPath(['inventory', '[avatar_memory]$avatarId']):
            FieldValue.arrayUnion([fragmentIndex]),
      });
    } catch (e) {
      // 萬一玩家帳號太新，連 `inventory` 這個 map 都不存在，update 會失敗。
      // 我們捕獲錯誤並改用 set + merge 來安全創建它
      await docRef.set({
        'inventory': {
          '[avatar_memory]$avatarId': FieldValue.arrayUnion([fragmentIndex]),
        },
      }, SetOptions(merge: true));
    }
  }
}
