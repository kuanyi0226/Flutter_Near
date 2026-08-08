// lib/classes/artifact.dart

import 'package:cloud_firestore/cloud_firestore.dart';

/// 玩家自行製作、需要以 artifact id 查表的收藏品資料。
///
/// Firestore:
///   artifacts/{id}
///
/// Inventory:
///   [collectable]vinyl_{id}
///   [collectable]brew_{id}
///   [collectable]pottery_{id}
///   ...
class CraftedArtifact {
  final String id;

  // vinyl / brew / pottery / textile / stamp ...
  final String craftType;
  final String name;
  final String creatorId;
  final String creatorName;
  final String stationId;
  final String stationName;
  final DateTime createdAt;
  final Map<String, dynamic> craftData;

  const CraftedArtifact({
    required this.id,
    required this.craftType,
    required this.name,
    required this.creatorId,
    required this.creatorName,
    required this.stationId,
    this.stationName = '',
    required this.createdAt,
    required this.craftData,
  });

  factory CraftedArtifact.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? const <String, dynamic>{};
    return CraftedArtifact.fromMap(data, fallbackId: document.id);
  }

  factory CraftedArtifact.fromMap(
    Map<String, dynamic> map, {
    String? fallbackId,
  }) {
    return CraftedArtifact(
      id: (map['id'] as String?)?.trim().isNotEmpty == true
          ? map['id'] as String
          : (fallbackId ?? ''),
      craftType: (map['craftType'] as String? ?? 'unknown').trim(),
      name: (map['name'] as String? ?? '未命名製品').trim(),
      creatorId: (map['creatorId'] as String? ?? '').trim(),
      creatorName: (map['creatorName'] as String? ?? '未知製作者').trim(),
      stationId: (map['stationId'] as String? ?? '').trim(),
      stationName: (map['stationName'] as String? ?? '').trim(),
      createdAt: _parseDateTime(map['createdAt']),
      craftData: Map<String, dynamic>.from(
        map['craftData'] as Map? ?? const <String, dynamic>{},
      ),
    );
  }

  /// 寫入 Firestore 時使用。
  ///
  /// [createdAtValue] 可傳入 FieldValue.serverTimestamp()，
  /// 讓伺服器時間作為最終時間來源。
  Map<String, dynamic> toFirestoreMap({Object? createdAtValue}) {
    return <String, dynamic>{
      'id': id,
      'craftType': craftType,
      'name': name,
      'creatorId': creatorId,
      'creatorName': creatorName,
      'stationId': stationId,
      'stationName': stationName,
      'createdAt': createdAtValue ?? Timestamp.fromDate(createdAt.toUtc()),
      'craftData': craftData,
    };
  }

  /// SQLite cache 使用純 JSON 可序列化資料，不存 Timestamp。
  Map<String, dynamic> toCacheMap() {
    return <String, dynamic>{
      'id': id,
      'craftType': craftType,
      'name': name,
      'creatorId': creatorId,
      'creatorName': creatorName,
      'stationId': stationId,
      'stationName': stationName,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'craftData': craftData,
    };
  }

  static DateTime _parseDateTime(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true).toLocal();
    }
    if (raw is String) {
      return DateTime.tryParse(raw)?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}

/// 將 inventory 的 [collectable] key 解析成通用參考。
///
/// vinyl 與 brew 需要 artifacts/{id} 查表；未來新增 pottery、textile
/// 等，只要加入 [artifactBackedCraftTypes]，InventoryPage 不用改資料流。
///
/// 不需要查表的收藏品也能存在，例如：
///   [collectable]founders_badge
/// 這種 key 的 [artifactId] 會是 null，不會產生 Firestore read。
class CollectableRef {
  static const String inventoryPrefix = '[collectable]';

  static const Set<String> artifactBackedCraftTypes = <String>{
    'vinyl',
    'brew',
    // Future:
    // 'pottery',
    // 'textile',
    // 'stamp',
  };

  final String inventoryKey;
  final String rawId;
  final String? craftType;
  final String? artifactId;

  const CollectableRef({
    required this.inventoryKey,
    required this.rawId,
    required this.craftType,
    required this.artifactId,
  });

  bool get isArtifactBacked => artifactId != null && artifactId!.isNotEmpty;

  factory CollectableRef.parse(String inventoryKey) {
    if (!inventoryKey.startsWith(inventoryPrefix)) {
      return CollectableRef(
        inventoryKey: inventoryKey,
        rawId: inventoryKey,
        craftType: null,
        artifactId: null,
      );
    }

    final raw = inventoryKey.substring(inventoryPrefix.length);

    for (final type in artifactBackedCraftTypes) {
      final typePrefix = '${type}_';
      if (raw.startsWith(typePrefix)) {
        final id = raw.substring(typePrefix.length).trim();
        return CollectableRef(
          inventoryKey: inventoryKey,
          rawId: raw,
          craftType: type,
          artifactId: id.isEmpty ? null : id,
        );
      }
    }

    // 無 artifact id 的靜態收藏品。
    return CollectableRef(
      inventoryKey: inventoryKey,
      rawId: raw,
      craftType: null,
      artifactId: null,
    );
  }

  static String inventoryKeyForArtifact({
    required String craftType,
    required String artifactId,
  }) {
    return '$inventoryPrefix${craftType}_$artifactId';
  }
}
