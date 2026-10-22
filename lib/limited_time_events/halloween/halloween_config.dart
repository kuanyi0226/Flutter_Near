class HalloweenShopItem {
  final String itemId;
  final int price;
  final bool purchaseOnce;

  const HalloweenShopItem({
    required this.itemId,
    required this.price,
    required this.purchaseOnce,
  });

  factory HalloweenShopItem.fromJson(Map<String, dynamic> json) {
    final itemId = (json['itemId'] ?? '').toString().trim();
    final price = (json['price'] as num?)?.toInt() ?? 0;
    if (itemId.isEmpty || price <= 0) {
      throw const FormatException('萬聖商店商品設定不合法');
    }
    return HalloweenShopItem(
      itemId: itemId,
      price: price,
      purchaseOnce: json['purchaseOnce'] == true,
    );
  }
}

class HalloweenConfig {
  static const String eventId = '2026_halloween';
  static const String redCandyId = '[material]red_candy';
  static const String wispId = '[material]halloween_wisp';
  static const String badgeId = '2026_halloween';

  final int dailyCandy;
  final int badgeCandyRequired;
  final int fireEnergyStep;
  final List<HalloweenShopItem> shopItems;

  const HalloweenConfig({
    required this.dailyCandy,
    required this.badgeCandyRequired,
    required this.fireEnergyStep,
    required this.shopItems,
  });

  factory HalloweenConfig.fromJson(Map<String, dynamic> json) {
    final eventId = (json['eventId'] ?? '').toString();
    if (eventId != HalloweenConfig.eventId) {
      throw const FormatException('萬聖狂歡 eventId 不合法');
    }
    final shopItems = (json['shopItems'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map(
          (item) => HalloweenShopItem.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
    return HalloweenConfig(
      dailyCandy: (json['dailyCandy'] as num?)?.toInt() ?? 5,
      badgeCandyRequired: (json['badgeCandyRequired'] as num?)?.toInt() ?? 15,
      fireEnergyStep: (json['fireEnergyStep'] as num?)?.toInt() ?? 20,
      shopItems: shopItems,
    );
  }
}
