import 'package:flutter/material.dart';

import '../classes/artifact.dart';
import 'inventory_dictionary.dart';

/// 收藏品的顯示資料集中在這裡，避免背包、交易所、信件與聊天室各自維護圖片路徑。
class CollectableCatalog {
  static const String brewImagePath =
      'assets/img/collections/collectable/wine_bottle.png';

  static String imagePathForKey(String inventoryKey) {
    final ref = CollectableRef.parse(inventoryKey);
    return switch (ref.craftType) {
      'vinyl' => InventoryDictionary.get('[item]mini_vinyl').imagePath,
      'brew' => brewImagePath,
      _ => '',
    };
  }

  static IconData iconForKey(String inventoryKey) {
    final ref = CollectableRef.parse(inventoryKey);
    return switch (ref.craftType) {
      'vinyl' => Icons.album_rounded,
      'brew' => Icons.wine_bar_rounded,
      _ => Icons.inventory_2_rounded,
    };
  }

  static String typeLabelForKey(String inventoryKey) {
    final ref = CollectableRef.parse(inventoryKey);
    return switch (ref.craftType) {
      'vinyl' => '黑膠唱片',
      'brew' => '釀造酒',
      _ => ref.craftType?.toUpperCase() ?? 'COLLECTABLE',
    };
  }

  static Color? colorFromArtifact(CraftedArtifact? artifact) {
    if (artifact == null || artifact.craftType != 'brew') return null;
    return colorFromHex(artifact.craftData['colorHex']?.toString());
  }

  static Color? colorFromHex(String? raw) {
    var value = raw?.trim() ?? '';
    if (value.startsWith('#')) value = value.substring(1);
    if (value.startsWith('0x') || value.startsWith('0X')) {
      value = value.substring(2);
    }
    if (value.length == 6) value = 'FF$value';
    if (value.length != 8) return null;
    final parsed = int.tryParse(value, radix: 16);
    return parsed == null ? null : Color(parsed);
  }
}
