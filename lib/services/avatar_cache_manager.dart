import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class NearAvatarCacheManager {
  NearAvatarCacheManager._();

  static final CacheManager instance = CacheManager(
    Config(
      'near_avatar_cache_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 300,
      repo: JsonCacheInfoRepository(databaseName: 'near_avatar_cache_v1'),
      fileService: HttpFileService(),
    ),
  );
}
