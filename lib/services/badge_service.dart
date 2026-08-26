import 'dart:convert';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class BadgeInfo {
  final String id;
  final String nameZh;
  final String nameEn;
  final String description;

  const BadgeInfo({
    required this.id,
    required this.nameZh,
    required this.nameEn,
    required this.description,
  });

  factory BadgeInfo.fromJson(Map<String, dynamic> json) {
    return BadgeInfo(
      id: json['id']?.toString().trim() ?? '',
      nameZh: json['nameZh']?.toString().trim() ?? '',
      nameEn: json['nameEn']?.toString().trim() ?? '',
      description: json['description']?.toString().trim() ?? '',
    );
  }

  static List<BadgeInfo> fromRemoteConfig(String raw) {
    if (raw.trim().isEmpty) return const <BadgeInfo>[];

    try {
      final decoded = jsonDecode(raw);
      final dynamic entries = decoded is List
          ? decoded
          : decoded is Map
          ? decoded['badges']
          : null;
      if (entries is! List) return const <BadgeInfo>[];

      return entries
          .whereType<Map>()
          .map((item) => BadgeInfo.fromJson(Map<String, dynamic>.from(item)))
          .where((badge) => badge.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <BadgeInfo>[];
    }
  }
}

class BadgeImageCacheManager {
  BadgeImageCacheManager._();

  static final CacheManager instance = CacheManager(
    Config(
      'near_badge_image_cache_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 200,
      repo: JsonCacheInfoRepository(databaseName: 'near_badge_image_cache_v1'),
      fileService: HttpFileService(),
    ),
  );
}

class BadgeService {
  BadgeService._();

  static const String selectedPrefix = '[selected]';
  static final Map<String, Future<String?>> _imageUrlCache =
      <String, Future<String?>>{};

  static String? selectedBadgeId(Map<String, dynamic>? data) {
    final rawBadges = data?['badges'];
    if (rawBadges is! List) return null;

    for (final value in rawBadges.whereType<String>()) {
      if (value.startsWith(selectedPrefix)) {
        return badgeIdFromValue(value.substring(selectedPrefix.length));
      }
    }
    return null;
  }

  static String? badgeIdFromValue(String? value) {
    var normalized = value?.trim() ?? '';
    if (normalized.isEmpty) return null;
    if (normalized.startsWith(selectedPrefix)) {
      normalized = normalized.substring(selectedPrefix.length).trim();
    }

    final match = RegExp(r'^(.+)_\d{8}$').firstMatch(normalized);
    return match?.group(1) ?? normalized;
  }

  static String storagePath(String badgeId) => 'resources/badges/$badgeId.png';

  static Future<String?> imageUrl(String badgeId) {
    return _imageUrlCache.putIfAbsent(badgeId, () async {
      try {
        return await FirebaseStorage.instance
            .ref(storagePath(badgeId))
            .getDownloadURL();
      } catch (_) {
        return null;
      }
    });
  }
}
