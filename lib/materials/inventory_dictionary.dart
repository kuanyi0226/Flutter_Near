// lib/materials/inventory_dictionary.dart

class InventoryItemDef {
  final String id;
  final String nameZh;
  final String nameEn;
  final String imagePath;
  final String description;

  const InventoryItemDef({
    required this.id,
    required this.nameZh,
    required this.nameEn,
    required this.imagePath,
    required this.description,
  });
}

class InventoryDictionary {
  // 定義所有的遊戲道具字典
  static const Map<String, InventoryItemDef> items = {
    '[material]lumen_sand': InventoryItemDef(
      id: '[material]lumen_sand',
      nameZh: '微光源砂',
      nameEn: 'Lumen Sand',
      imagePath: 'assets/img/collections/materials/lumen_sand.png',
      description:
          '廢土上散落的殘留物。它不是普通的灰塵，而是帶有微弱光芒、彷彿在訴說著過往記憶的發光砂礫。可以在每個站點透過採集器獲得。',
    ),
    '[material]stasis_amber': InventoryItemDef(
      id: '[material]stasis_amber',
      nameZh: '凝滯琥珀',
      nameEn: 'Stasis Amber',
      imagePath: 'assets/img/collections/materials/stasis_amber.png',
      description: '在低溫與壓力下，微光源砂被固化的模樣。代表著被小心封存、不願遺忘的記憶。',
    ),
    '[material]astral_essence': InventoryItemDef(
      id: '[material]astral_essence',
      nameZh: '星髓原液',
      nameEn: 'Astral Essence',
      imagePath: 'assets/img/collections/materials/astral_essence.png',
      description: '由微光源砂經熔解與重構後形成的液態星質精華，流動如星河殘響，承載著未凝結的宇宙記憶。',
    ),
    '[material]aurora_breath': InventoryItemDef(
      id: '[material]aurora_breath',
      nameZh: '極光吐息',
      nameEn: 'Aurora Breath',
      imagePath: 'assets/img/collections/materials/aurora_breath.png',
      description: '一團像極光一樣的彩色霧氣。霧氣呈現漩渦狀，給人一種溫暖、輕柔且正在向上消散的感覺。',
    ),
    '[material]genesis_core': InventoryItemDef(
      id: '[material]genesis_core',
      nameZh: '起源奇核',
      nameEn: 'Genesis Core',
      imagePath: 'assets/img/collections/materials/genesis_core.png',
      description:
          '這是一個魔幻的物體。中心是一顆冰冷的幾何結晶，結晶表面流動著發光的水珠，而最外圍環繞著一圈淡淡的彩色星霧。三種狀態完美和諧地結合在一起。',
    ),
    '[material]wasteland_slag': InventoryItemDef(
      id: '[material]wasteland_slag',
      nameZh: '廢棄殘渣',
      nameEn: 'Wasteland Slag',
      imagePath: 'assets/img/collections/materials/wasteland_slag.png',
      description:
          '共鳴爐在臨界崩潰後的產物。原本散發微光的星塵此時已完全碳化，融熔成一塊表面坑窪、暗淡無光的焦黑礦渣，並散發著刺鼻的硫磺味與微弱的餘熱。無法進行進一步的煉金加工，是廢土上最常見的工業廢料。',
    ),
    '[item]resonance_proposal': InventoryItemDef(
      id: '[item]resonance_proposal',
      nameZh: '共鳴議案',
      nameEn: 'Resonance Proposal',
      imagePath: 'assets/img/collections/items/resonance_proposal.png',
      description: '將居民共同的願望凝聚成可被整個站點感知的議案。唯有獲得足夠共鳴，它才能化為現實。',
    ),
  };

  // 取得道具定義，若查無此道具則回傳預設未知物品
  static InventoryItemDef get(String id) {
    return items[id] ??
        InventoryItemDef(
          id: id,
          nameZh: '未知遺物',
          nameEn: 'Unknown Artifact',
          imagePath: '',
          description: '被遺忘在廢土角落的神秘物品，其功能與來歷皆不可考。',
        );
  }
}
