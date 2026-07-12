// lib/services/avatar_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/avatar_info.dart';

class AvatarService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 透過 avatarId 獲取完整的英靈資訊 (包含名稱、圖片路徑、顏色等)
  static AvatarInfoDef getAvatarInfo(String avatarId) {
    return AvatarDictionary.get(avatarId);
  }

  /// 收藏記憶殘片到背包
  static Future<void> saveMemoryFragment(
    String userId,
    String avatarId,
    int fragmentIndex,
  ) async {
    final docRef = _db.collection('users').doc(userId);

    try {
      await docRef.update({
        FieldPath(['inventory', '[avatar_memory]$avatarId']):
            FieldValue.arrayUnion([fragmentIndex]),
      });
    } catch (e) {
      await docRef.set({
        'inventory': {
          '[avatar_memory]$avatarId': FieldValue.arrayUnion([fragmentIndex]),
        },
      }, SetOptions(merge: true));
    }
  }
}
