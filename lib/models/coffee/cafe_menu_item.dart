enum CafeMenuCategory { dessert }

class CafeMenuItem {
  final String id;
  final String nameZh;
  final String description;
  final int price;
  final String assetPath;
  final CafeMenuCategory category;
  final Duration seatDuration;

  const CafeMenuItem({
    required this.id,
    required this.nameZh,
    required this.description,
    required this.price,
    required this.assetPath,
    required this.category,
    required this.seatDuration,
  });

  static const List<CafeMenuItem> diningMenu = [
    CafeMenuItem(
      id: 'ember_caramel_pudding',
      nameZh: '餘燼焦糖布丁',
      description: '帶著焦糖微苦香氣的避難所布丁',
      price: 2,
      assetPath: 'assets/cafe_3d/sprites/ember_caramel_pudding_front_left.webp',
      category: CafeMenuCategory.dessert,
      seatDuration: Duration(minutes: 15),
    ),
    CafeMenuItem(
      id: 'stardust_canele',
      nameZh: '星塵可麗露',
      description: '外層微焦，內裡柔軟的舊世點心',
      price: 3,
      assetPath: 'assets/cafe_3d/sprites/stardust_canele_front_left.webp',
      category: CafeMenuCategory.dessert,
      seatDuration: Duration(minutes: 15),
    ),
    CafeMenuItem(
      id: 'glimmer_basque',
      nameZh: '微光巴斯克',
      description: '以低溫保存乳酪製成的濃厚甜點',
      price: 4,
      assetPath: 'assets/cafe_3d/sprites/glimmer_basque_front_left.webp',
      category: CafeMenuCategory.dessert,
      seatDuration: Duration(minutes: 20),
    ),
    CafeMenuItem(
      id: 'wasteland_apple_pie',
      nameZh: '荒原蘋果派',
      description: '以倖存果實與香料烘烤的溫熱派點',
      price: 4,
      assetPath: 'assets/cafe_3d/sprites/wasteland_apple_pie_front_left.webp',
      category: CafeMenuCategory.dessert,
      seatDuration: Duration(minutes: 20),
    ),
  ];

  static CafeMenuItem? findById(String id) {
    for (final item in diningMenu) {
      if (item.id == id) return item;
    }
    return null;
  }
}
