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
          '廢土上散落的殘留物。它不是普通的灰塵，而是帶有微弱光芒、彷彿在訴說著過往記憶的發光砂礫。\n獲取方式：在每個站點「採集場」透過租用採集器獲得。',
    ),
    '[material]stasis_amber': InventoryItemDef(
      id: '[material]stasis_amber',
      nameZh: '凝滯琥珀',
      nameEn: 'Stasis Amber',
      imagePath: 'assets/img/collections/materials/stasis_amber.png',
      description:
          '在低溫與壓力下，微光源砂被固化的模樣。代表著被小心封存、不願遺忘的記憶。\n獲取方式：在首頁的「個人工作坊」進行「加工微光源砂」，在特定範圍的溫度、壓力下製作而成。',
    ),
    '[material]astral_essence': InventoryItemDef(
      id: '[material]astral_essence',
      nameZh: '星髓原液',
      nameEn: 'Astral Essence',
      imagePath: 'assets/img/collections/materials/astral_essence.png',
      description:
          '由微光源砂經熔解與重構後形成的液態星質精華，流動如星河殘響，承載著未凝結的宇宙記憶。\n獲取方式：在首頁的「個人工作坊」進行「加工微光源砂」，在特定範圍的溫度、壓力下製作而成。',
    ),
    '[material]aurora_breath': InventoryItemDef(
      id: '[material]aurora_breath',
      nameZh: '極光吐息',
      nameEn: 'Aurora Breath',
      imagePath: 'assets/img/collections/materials/aurora_breath.png',
      description:
          '一團像極光一樣的彩色霧氣。霧氣呈現漩渦狀，給人一種溫暖、輕柔且正在向上消散的感覺。\n獲取方式：在首頁的「個人工作坊」進行「加工微光源砂」，在特定範圍的溫度、壓力下製作而成。',
    ),
    '[material]genesis_core': InventoryItemDef(
      id: '[material]genesis_core',
      nameZh: '起源奇核',
      nameEn: 'Genesis Core',
      imagePath: 'assets/img/collections/materials/genesis_core.png',
      description:
          '這是一個魔幻的物體。中心是一顆冰冷的幾何結晶，結晶表面流動著發光的水珠，而最外圍環繞著一圈淡淡的彩色星霧。三種狀態完美和諧地結合在一起。\n獲取方式：在首頁的「個人工作坊」進行「加工微光源砂」，在特定範圍的溫度、壓力下製作而成。',
    ),
    '[material]wasteland_slag': InventoryItemDef(
      id: '[material]wasteland_slag',
      nameZh: '廢棄殘渣',
      nameEn: 'Wasteland Slag',
      imagePath: 'assets/img/collections/materials/wasteland_slag.png',
      description:
          '共鳴爐在臨界崩潰後的產物。原本散發微光的星塵此時已完全碳化，融熔成一塊表面坑窪、暗淡無光的焦黑礦渣，並散發著刺鼻的硫磺味與微弱的餘熱。無法進行進一步的煉金加工，是廢土上最常見的工業廢料。\n獲取方式：在首頁的「個人工作坊」進行「加工微光源砂」，在特定範圍的溫度、壓力下製作而成。',
    ),
    '[material]valhalla_echo': InventoryItemDef(
      id: '[material]valhalla_echo',
      nameZh: '英靈殘響',
      nameEn: 'Valhalla Echo',
      imagePath: 'assets/img/collections/materials/valhalla_echo.png',
      description:
          '重複的英靈記憶殘片在英靈殿中彼此重疊後，凝結成的微弱迴響。它不再保有完整的記憶內容，只留下情感、執念與曾經存在過的證明。將其握在手中時，偶爾能聽見來自遙遠歲月的模糊低語。\n獲取方式：在首頁蒼穹空間站「英靈殿」，獲得重複英靈記憶殘片時轉換而成。',
    ),
    '[material]broken_sistrum': InventoryItemDef(
      id: '[material]broken_sistrum',
      nameZh: '破碎的叉鈴',
      nameEn: 'Broken Sistrum',
      imagePath: 'assets/img/collections/materials/broken_sistrum.png',
      description:
          '在對抗星塵鼠災後留下的古老叉鈴碎片。殘缺金屬仍保存著芭絲特安撫躁動星塵的微弱節奏。可於區域事件商店合成芭絲特迎神契。\n獲取方式：完成站點「區域事件-區域異常(有機率發生的星塵鼠災)」有機率掉落。',
    ),
    '[material]mjolnir_residual_thunder': InventoryItemDef(
      id: '[material]mjolnir_residual_thunder',
      nameZh: '妙爾尼爾的殘雷',
      nameEn: 'Residual Thunder of Mjölnir',
      imagePath:
          'assets/img/collections/materials/mjolnir_residual_thunder.png',
      description:
          '在雷暴斷訊事件結束後凝聚而成的雷霆戰鎚殘骸。破碎的電光仍勉強維持著妙爾尼爾的輪廓，沒有金屬實體，卻保存著雷神之鎚不屈的力量。可於區域事件商店合成索爾迎神契。\n獲取方式：完成站點「區域事件-區域異常(有機率發生的雷暴斷訊)」有機率掉落。',
    ),
    '[material]mechanical_parts': InventoryItemDef(
      id: '[material]mechanical_parts',
      nameZh: '機械零件',
      nameEn: 'Mechanical Parts',
      imagePath: 'assets/img/collections/materials/mechanical_parts.png',
      description:
          '從廢棄倉儲設備中拆下的齒輪、軸承與固定件。經過清理後仍能用於修復站點機械。\n獲取方式：完成站點「區域事件-文明回響(廢棄工廠)」有機率掉落。',
    ),
    '[material]purified_water': InventoryItemDef(
      id: '[material]purified_water',
      nameZh: '純淨水',
      nameEn: 'Purified Water',
      imagePath: 'assets/img/collections/materials/purified_water.png',
      description:
          '由舊世封閉管線中回收並通過檢測的一瓶乾淨水源，是站點最安靜也最重要的補給。\n獲取方式：完成站點「區域事件-文明回響(廢棄工廠)」有機率掉落。',
    ),
    '[material]circuit_board': InventoryItemDef(
      id: '[material]circuit_board',
      nameZh: '電路板',
      nameEn: 'Circuit Board',
      imagePath: 'assets/img/collections/materials/circuit_board.png',
      description:
          '保存尚稱完整的舊世控制電路，可用來修復微光裝置與訊號設備。\n獲取方式：完成站點「區域事件-文明回響(廢棄工廠)」有機率掉落。',
    ),
    '[material]polymer_plastic': InventoryItemDef(
      id: '[material]polymer_plastic',
      nameZh: '高分子塑膠',
      nameEn: 'Polymer Plastic',
      imagePath: 'assets/img/collections/materials/polymer_plastic.png',
      description:
          '耐候性仍然良好的舊世複合塑膠，可重新塑形成密封件與設備外殼。\n獲取方式：完成站點「區域事件-文明回響(廢棄工廠)」有機率掉落。',
    ),
    '[material]plant_fiber': InventoryItemDef(
      id: '[material]plant_fiber',
      nameZh: '植物纖維',
      nameEn: 'Plant Fiber',
      imagePath: 'assets/img/collections/materials/plant_fiber.png',
      description:
          '從無人森林中溫和分離的韌性纖維，母株仍保有再生能力，可用於織補與製作繩索。\n獲取方式：完成站點「區域事件-文明回響(風暴後的森林)」有機率掉落。',
    ),
    '[material]raw_timber': InventoryItemDef(
      id: '[material]raw_timber',
      nameZh: '原木',
      nameEn: 'Raw Timber',
      imagePath: 'assets/img/collections/materials/raw_timber.png',
      description:
          '由枯死且確認不再生長的樹段取得，保留乾燥木紋與微弱樹脂氣味。\n獲取方式：完成站點「區域事件-文明回響(風暴後的森林)」有機率掉落。',
    ),
    '[material]natural_dye': InventoryItemDef(
      id: '[material]natural_dye',
      nameZh: '天然染劑',
      nameEn: 'Natural Dye',
      imagePath: 'assets/img/collections/materials/natural_dye.png',
      description:
          '由天然植物與礦物素材形成的染料粉末，可用於染色與物品外觀加工。\n獲取方式：完成站點「區域事件-文明回響(風暴後的森林)」有機率掉落。',
    ),
    '[material]red_rose': InventoryItemDef(
      id: '[material]red_rose',
      nameZh: '紅玫瑰',
      nameEn: 'Red Rose',
      imagePath: 'assets/img/collections/materials/red_rose.png',
      description: '在房車花盆中照料成熟後採收的完全盛開紅玫瑰，可用於日後製作插花與花束。',
    ),
    '[material]lily': InventoryItemDef(
      id: '[material]lily',
      nameZh: '百合',
      nameEn: 'Lily',
      imagePath: 'assets/img/collections/materials/lily.png',
      description: '在房車花盆中照料成熟後採收的完全盛開百合，可用於日後製作插花與花束。',
    ),
    '[material]hyacinth': InventoryItemDef(
      id: '[material]hyacinth',
      nameZh: '風信子',
      nameEn: 'Hyacinth',
      imagePath: 'assets/img/collections/materials/hyacinth.png',
      description: '在房車花盆中照料成熟後採收的完全盛開風信子，可用於日後製作插花與花束。',
    ),
    '[material]sunflower': InventoryItemDef(
      id: '[material]sunflower',
      nameZh: '向日葵',
      nameEn: 'Sunflower',
      imagePath: 'assets/img/collections/materials/sunflower.png',
      description: '在房車花盆中照料成熟後採收的完全盛開向日葵，可用於日後製作插花與花束。',
    ),
    '[material]carnation': InventoryItemDef(
      id: '[material]carnation',
      nameZh: '康乃馨',
      nameEn: 'Carnation',
      imagePath: 'assets/img/collections/materials/carnation.png',
      description: '在房車花盆中照料成熟後採收的康乃馨，可用於日後製作插花與花束。',
    ),
    '[material]red_spider_lily': InventoryItemDef(
      id: '[material]red_spider_lily',
      nameZh: '曼珠沙華',
      nameEn: 'Red Spider Lily',
      imagePath: 'assets/img/collections/materials/red_spider_lily.png',
      description: '在房車花盆中照料成熟後採收的曼珠沙華，可用於日後製作插花與花束。',
    ),
    '[material]pink_tulip': InventoryItemDef(
      id: '[material]pink_tulip',
      nameZh: '粉色鬱金香',
      nameEn: 'Pink Tulip',
      imagePath: 'assets/img/collections/materials/pink_tulip.png',
      description: '在房車花盆中照料成熟後採收的粉色鬱金香，可用於日後製作插花與花束。',
    ),
    '[material]calla_lily': InventoryItemDef(
      id: '[material]calla_lily',
      nameZh: '海芋',
      nameEn: 'Calla Lily',
      imagePath: 'assets/img/collections/materials/calla_lily.png',
      description: '在房車花盆中照料成熟後採收的海芋，可用於日後製作插花與花束。',
    ),
    '[decoration]lighthouse_model': InventoryItemDef(
      id: '[decoration]lighthouse_model',
      nameZh: '燈塔模型',
      nameEn: 'Lighthouse Model',
      imagePath: 'assets/img/collections/decorations/lighthouse_model.png',
      description: '以廢土燈塔為原型製成的小型手作模型，能源球仍留著溫柔微光，可於房車內擺放。',
    ),
    '[decoration]jack_o_lantern': InventoryItemDef(
      id: '[decoration]jack_o_lantern',
      nameZh: '南瓜燈',
      nameEn: 'Jack-o-lantern',
      imagePath: 'assets/img/collections/decorations/jack_o_lantern.png',
      description: '一顆帶著暖光笑臉的萬聖節南瓜燈，可於房車內擺放。',
    ),
    '[decoration]ntu_fu_bell': InventoryItemDef(
      id: '[decoration]ntu_fu_bell',
      nameZh: '台灣大學－傅鐘',
      nameEn: 'NTU Fu Bell',
      imagePath: 'assets/img/collections/decorations/ntu_fu_bell.png',
      description: '以台灣大學傅鐘為原型的高聳地面裝飾，可於房車內擺放。',
    ),
    '[decoration]ncku_rongyuan': InventoryItemDef(
      id: '[decoration]ncku_rongyuan',
      nameZh: '成功大學－榕園',
      nameEn: 'NCKU Rongyuan',
      imagePath: 'assets/img/collections/decorations/ncku_rongyuan.png',
      description: '以成功大學榕園國泰大榕為主題的掛牆油畫，可於房車內擺放。',
    ),
    '[item]red_rose_seed': InventoryItemDef(
      id: '[item]red_rose_seed',
      nameZh: '紅玫瑰種子',
      nameEn: 'Red Rose Seeds',
      imagePath: 'assets/img/collections/items/red_rose_seed.png',
      description: '可種入房車花盆的紅玫瑰種子。',
    ),
    '[item]lily_seed': InventoryItemDef(
      id: '[item]lily_seed',
      nameZh: '百合種子',
      nameEn: 'Lily Seeds',
      imagePath: 'assets/img/collections/items/lily_seed.png',
      description: '可種入房車花盆的百合種子。',
    ),
    '[item]hyacinth_seed': InventoryItemDef(
      id: '[item]hyacinth_seed',
      nameZh: '風信子種子',
      nameEn: 'Hyacinth Seeds',
      imagePath: 'assets/img/collections/items/hyacinth_seed.png',
      description: '可種入房車花盆的風信子種子。',
    ),
    '[item]sunflower_seed': InventoryItemDef(
      id: '[item]sunflower_seed',
      nameZh: '向日葵種子',
      nameEn: 'Sunflower Seeds',
      imagePath: 'assets/img/collections/items/sunflower_seed.png',
      description: '可種入房車花盆的向日葵種子。',
    ),
    '[item]carnation_seed': InventoryItemDef(
      id: '[item]carnation_seed',
      nameZh: '康乃馨種子',
      nameEn: 'Carnation Seeds',
      imagePath: 'assets/img/collections/items/carnation_seed.png',
      description: '可種入房車花盆的康乃馨種子。',
    ),
    '[item]red_spider_lily_seed': InventoryItemDef(
      id: '[item]red_spider_lily_seed',
      nameZh: '曼珠沙華種子',
      nameEn: 'Red Spider Lily Seeds',
      imagePath: 'assets/img/collections/items/red_spider_lily_seed.png',
      description: '可種入房車花盆的曼珠沙華種子。',
    ),
    '[item]pink_tulip_seed': InventoryItemDef(
      id: '[item]pink_tulip_seed',
      nameZh: '粉色鬱金香種子',
      nameEn: 'Pink Tulip Seeds',
      imagePath: 'assets/img/collections/items/pink_tulip_seed.png',
      description: '可種入房車花盆的粉色鬱金香種子。',
    ),
    '[item]calla_lily_seed': InventoryItemDef(
      id: '[item]calla_lily_seed',
      nameZh: '海芋種子',
      nameEn: 'Calla Lily Seeds',
      imagePath: 'assets/img/collections/items/calla_lily_seed.png',
      description: '可種入房車花盆的海芋種子。',
    ),
    '[item]fertilizer': InventoryItemDef(
      id: '[item]fertilizer',
      nameZh: '肥料',
      nameEn: 'Fertilizer',
      imagePath: 'assets/img/collections/items/fertilizer.png',
      description: '可為房車花盆中的植物增加 10 點成長值；每人對同一株植物只能施肥一次。',
    ),
    '[item]resonance_proposal': InventoryItemDef(
      id: '[item]resonance_proposal',
      nameZh: '共鳴議案',
      nameEn: 'Resonance Proposal',
      imagePath: 'assets/img/collections/items/resonance_proposal.png',
      description:
          '將居民共同的願望凝聚成可被整個站點感知的議案。唯有獲得足夠共鳴，它才能化為現實。可於站點「共識殿堂」提案。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]starfire_home_seed': InventoryItemDef(
      id: '[item]starfire_home_seed',
      nameZh: '星火屋種',
      nameEn: 'Starfire Home Seed',
      imagePath: 'assets/img/collections/items/starfire_home_seed.png',
      description:
          '封存著星火小屋的雛形，使用後星火將循著既定輪廓凝聚成一處棲身之所。可以在站點「星火小屋」建築小屋，即使不在該站點附近，也能透過「次元連結」使用站點功能。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]paint_bottle': InventoryItemDef(
      id: '[item]paint_bottle',
      nameZh: '顏料瓶',
      nameEn: 'Paint Bottle',
      imagePath: 'assets/img/collections/items/paint_bottle.png',
      description: '裝有七彩顏料的密封瓶，可在站點「圖騰」用於添加顏料。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]plain_envelope': InventoryItemDef(
      id: '[item]plain_envelope',
      nameZh: '普通信封',
      nameEn: 'Plain Envelope',
      imagePath: 'assets/img/collections/items/plain_envelope.png',
      description: '平平無奇的白色普通信封，可在站點「荒野通訊局」寄送一般信件。\n獲取方式：主頁「個人工作坊」製作。',
    ),

    '[item]heart_envelope': InventoryItemDef(
      id: '[item]heart_envelope',
      nameZh: '愛心信封',
      nameEn: 'Heart Envelope',
      imagePath: 'assets/img/collections/items/heart_envelope.png',
      description: '印有紅色愛心圖案的粉色信封，適合在站點「荒野通訊局」寄送較為親密或特別的信件。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]key_of_reheritage': InventoryItemDef(
      id: '[item]key_of_reheritage',
      nameZh: '傳承重映之鑰',
      nameEn: 'Key of Re-heritage',
      imagePath: 'assets/img/collections/items/key_of_reheritage.png',
      description:
          '蘊含光精靈純淨星光的神聖鑰匙，能在進入「文明回響」前洗去現有的文明英靈投影，重新映照不同文明世代的淨化技藝。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]prayer_talisman': InventoryItemDef(
      id: '[item]prayer_talisman',
      nameZh: '祈願符',
      nameEn: 'Prayer Talisman',
      imagePath: 'assets/img/collections/items/prayer_talisman.png',
      description: '在燈塔小祭壇進行一次一般祈願所需的符紙。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]charm': InventoryItemDef(
      id: '[item]charm',
      nameZh: '平安符',
      nameEn: 'Peace Charm',
      imagePath: 'assets/img/collections/items/charm.png',
      description: '未能召來神靈時留下的溫和祝福。\n獲取方式：站點「光精靈-燈塔祈願」。',
    ),

    '[item]xylophone': InventoryItemDef(
      id: '[item]xylophone',
      nameZh: '木琴',
      nameEn: 'Xylophone',
      imagePath: 'assets/img/collections/items/xylophone.png',
      description: '一組保存良好的簡易木琴。可以在站點電台的錄音室演奏它，將自己的演奏記錄進黑膠。\n獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]grand_piano': InventoryItemDef(
      id: '[item]grand_piano',
      nameZh: '鋼琴',
      nameEn: 'Grand Piano',
      imagePath: 'assets/img/collections/items/grand_piano.png',
      description:
          '一架保存完整的三角鋼琴。可以在站點電台的錄音室演奏它，將自己的演奏記錄進黑膠。\n獲取方式：主頁蒼穹空間站「萬國交易所-公營商棧」。',
    ),
    '[item]mini_vinyl': InventoryItemDef(
      id: '[item]mini_vinyl',
      nameZh: '迷你黑膠',
      nameEn: 'Mini Vinyl',
      imagePath: 'assets/img/collections/items/mini_vinyl.png',
      description:
          '尚未刻錄內容的小型黑膠唱片。完成一次錄音室創作後會消耗一張，並轉化為獨一無二的唱片收藏。獲取方式：主頁「個人工作坊」製作。',
    ),
    '[item]old_world_gramophone': InventoryItemDef(
      id: '[item]old_world_gramophone',
      nameZh: '舊時代唱片機',
      nameEn: 'Old World Gramophone',
      imagePath: 'assets/img/collections/items/old_world_gramophone.png',
      description:
          '一台保存至今仍能運作的復古大喇叭唱片機。可放入玩家壓製的黑膠唱片，讓唱臂落針並播放其中記錄的音樂。\n獲取方式：主頁蒼穹空間站「萬國交易所-公營商棧」。',
    ),
    '[item]guardian_token_konohanasakuya_hime': InventoryItemDef(
      id: '[item]guardian_token_konohanasakuya_hime',
      nameZh: '神櫻御守',
      nameEn: 'Token of Konohanasakuya-hime',
      imagePath: 'assets/img/guardian/token/konohanasakuya_hime_token.png',
      description: '一枚帶有櫻花氣息的神靈信物，記錄你與木花咲耶姬的相遇。',
    ),
    '[item]guardian_summon_konohanasakuya_hime': InventoryItemDef(
      id: '[item]guardian_summon_konohanasakuya_hime',
      nameZh: '木花咲耶姬迎神契',
      nameEn: 'Konohanasakuya-hime Summon Sigil',
      imagePath: 'assets/img/guardian/summon/konohanasakuya_hime_summon.png',
      description: '用來召喚守護神「木花咲耶姬」',
    ),
    '[item]guardian_token_caishen': InventoryItemDef(
      id: '[item]guardian_token_caishen',
      nameZh: '金錢母',
      nameEn: 'Caishen Fortune Token',
      imagePath: 'assets/img/guardian/token/caishen_token.png',
      description: '一枚蘊含財神祝福的金錢母，象徵財源流轉、生生不息，記錄你與財神的相遇。',
    ),

    '[item]guardian_summon_caishen': InventoryItemDef(
      id: '[item]guardian_summon_caishen',
      nameZh: '財神迎神契',
      nameEn: 'Caishen Summon Sigil',
      imagePath: 'assets/img/guardian/summon/caishen_summon.png',
      description: '用來迎請守護神「財神」。',
    ),
    '[item]guardian_token_apollo': InventoryItemDef(
      id: '[item]guardian_token_apollo',
      nameZh: '太陽徽章',
      nameEn: 'Sun Emblem of Apollo',
      imagePath: 'assets/img/guardian/token/apollo_token.png',
      description: '一枚承載晨曦光輝的太陽徽章，象徵光明、希望與榮耀，記錄你與阿波羅的相遇。',
    ),

    '[item]guardian_summon_apollo': InventoryItemDef(
      id: '[item]guardian_summon_apollo',
      nameZh: '阿波羅迎神契',
      nameEn: 'Apollo Summon Sigil',
      imagePath: 'assets/img/guardian/summon/apollo_summon.png',
      description: '用來迎請守護神「阿波羅」。',
    ),
    '[item]guardian_token_bastet': InventoryItemDef(
      id: '[item]guardian_token_bastet',
      nameZh: '芭絲特靈鈴',
      nameEn: 'Sacred Bell of Bastet',
      imagePath: 'assets/img/guardian/token/bastet_token.png',
      description: '一枚承載芭絲特祝福的靈鈴，象徵平安、歸來與靜夜守護，記錄你與芭絲特的相遇。',
    ),

    '[item]guardian_summon_bastet': InventoryItemDef(
      id: '[item]guardian_summon_bastet',
      nameZh: '芭絲特迎神契',
      nameEn: 'Bastet Summon Sigil',
      imagePath: 'assets/img/guardian/summon/bastet_summon.png',
      description: '用來迎請守護神「芭絲特」。',
    ),
    '[item]guardian_token_thor': InventoryItemDef(
      id: '[item]guardian_token_thor',
      nameZh: '雷霆橡實',
      nameEn: 'Thunderstruck Acorn',
      imagePath: 'assets/img/guardian/token/thor_token.png',
      description: '一顆承載索爾祝福的雷霆橡實，表面留有宛如閃電的焦痕，象徵勇氣、堅韌與歷經風暴後仍能再次成長，記錄你與索爾的相遇。',
    ),

    '[item]guardian_summon_thor': InventoryItemDef(
      id: '[item]guardian_summon_thor',
      nameZh: '索爾迎神契',
      nameEn: 'Thor Summon Sigil',
      imagePath: 'assets/img/guardian/summon/thor_summon.png',
      description: '用來迎請守護神「索爾」。',
    ),
    '[item]guardian_token_mazu': InventoryItemDef(
      id: '[item]guardian_token_mazu',
      nameZh: '歸航符',
      nameEn: 'Homeward Voyage Talisman',
      imagePath: 'assets/img/guardian/token/mazu_token.png',
      description:
          '一枚承載天后祝福的歸航符，以帆船與海浪象徵跨越風浪後平安歸來，祈願每一次遠行都有人守望、每一段漂泊終能找到歸途，記錄你與媽祖的相遇。',
    ),

    '[item]guardian_summon_mazu': InventoryItemDef(
      id: '[item]guardian_summon_mazu',
      nameZh: '媽祖迎神契',
      nameEn: 'Mazu Summon Sigil',
      imagePath: 'assets/img/guardian/summon/mazu_summon.png',
      description: '用來迎請守護神「媽祖」。',
    ),
    '[item]guardian_token_hecate': InventoryItemDef(
      id: '[item]guardian_token_hecate',
      nameZh: '獵犬布偶',
      nameEn: 'Night Hound Plush',
      imagePath: 'assets/img/guardian/token/hecate_token.png',
      description:
          '一隻承載赫卡忒祝福的黑色獵犬布偶，象徵黑夜中的陪伴、守望與引路。即使走進陌生的岔路，也願持有它的人不被恐懼吞沒，在幽暗中找到屬於自己的方向，記錄你與赫卡忒的相遇。',
    ),

    '[item]guardian_summon_hecate': InventoryItemDef(
      id: '[item]guardian_summon_hecate',
      nameZh: '赫卡忒迎神契',
      nameEn: 'Hecate Summon Sigil',
      imagePath: 'assets/img/guardian/summon/hecate_summon.png',
      description: '用來迎請守護神「赫卡忒」。',
    ),

    // Limited Time Event：初釀祭素材。活動結束後仍保留在背包中，
    // 因此名稱、圖片與描述永久由 InventoryDictionary 作為唯一資料來源。
    '[material]star_dew_fruit': InventoryItemDef(
      id: '[material]star_dew_fruit',
      nameZh: '星露果',
      nameEn: 'Star Dew Fruit',
      imagePath: 'assets/img/collections/materials/star_dew_fruit.png',
      description: '夜露凝在果皮上形成微弱星光的果實，釀造時會帶來柔和而明亮的甜味。\n獲取方式：限時活動素材。',
    ),
    '[material]first_bloom': InventoryItemDef(
      id: '[material]first_bloom',
      nameZh: '初識花',
      nameEn: 'First Bloom',
      imagePath: 'assets/img/collections/materials/first_bloom.png',
      description: '只在初秋短暫盛開的花朵，香氣清晰而短暫，是調整酒香的重要素材。\n獲取方式：限時活動素材。',
    ),
    '[material]wasteland_berry': InventoryItemDef(
      id: '[material]wasteland_berry',
      nameZh: '荒原莓',
      nameEn: 'Wasteland Berry',
      imagePath: 'assets/img/collections/materials/wasteland_berry.png',
      description: '在荒地邊緣頑強生長的酸味莓果，能讓初釀呈現更鮮明清爽的輪廓。\n獲取方式：限時活動素材。',
    ),
    '[material]september_wheat': InventoryItemDef(
      id: '[material]september_wheat',
      nameZh: '九月麥穗',
      nameEn: 'September Wheat',
      imagePath: 'assets/img/collections/materials/september_wheat.png',
      description: '九月成熟的金色麥穗，乾燥後仍留有溫暖穀香，能增加酒體的醇厚感。\n獲取方式：限時活動素材。',
    ),
    '[material]twilight_spice': InventoryItemDef(
      id: '[material]twilight_spice',
      nameZh: '夜色香料',
      nameEn: 'Night Spice',
      imagePath: 'assets/img/collections/materials/night_spice.png',
      description: '入夜後才散出氣味的深色香料，少量便能留下乾燥、收斂而深沉的尾韻澀味。\n獲取方式：限時活動素材。',
    ),
    '[material]oak_barrel': InventoryItemDef(
      id: '[material]oak_barrel',
      nameZh: '橡木桶',
      nameEn: 'Oak Barrel',
      imagePath: 'assets/img/collections/materials/oak_barrel.png',
      description: '保存狀況良好的舊世橡木桶。可於一年一度的初釀祭製作獨一無二風味的佳釀。\n獲取方式：限時活動素材。',
    ),
    '[material]red_candy': InventoryItemDef(
      id: '[material]red_candy',
      nameZh: '紅色糖果',
      nameEn: 'Red Candy',
      imagePath: 'assets/img/collections/materials/red_candy.png',
      description: '限時活動「萬聖狂歡」期間每日簽到取得的糖果，可以送給其他旅人。',
    ),
    '[material]halloween_wisp': InventoryItemDef(
      id: '[material]halloween_wisp',
      nameZh: '萬聖鬼火',
      nameEn: 'Halloween Wisp',
      imagePath: 'assets/img/collections/materials/halloween_wisp.png',
      description: '限時活動「萬聖狂歡」累積萬聖能量凝成的幽藍鬼火，可在萬聖狂歡活動商店兌換限定物品。',
    ),
  };

  /// 房車裝飾的顯示資料與庫存 ID 只由這份字典提供。
  static Iterable<InventoryItemDef> get decorations =>
      items.values.where((item) => item.id.startsWith('[decoration]'));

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
