// lib/services/avatar_service.dart

import '../materials/avatar_info.dart';

class AvatarService {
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
    throw UnsupportedError('記憶殘片已由收音機後端交易 API 在轉台時直接發放。');
  }
}
