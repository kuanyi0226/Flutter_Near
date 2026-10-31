import 'package:flutter/material.dart';

import '../classes/rv/rv_component_types.dart';
import 'inventory_dictionary.dart';

/// 物件定義 ID 與房車中每件已擺放物件的實例 ID 分開管理。
class RVComponentInfo {
  // 圖片畫布尺寸由各素材定義；裁切與場景縮放必須使用相同畫布尺寸，
  // 才能保留窄高家具與非正方形畫作的原始比例。
  static const imageExtent = 256.0;

  final String id;
  final RVComponentKind kind;
  final String nameZh;
  final String nameEn;
  final RVComponentCategory category;
  final RVSurface surface;
  final int gridWidth;
  final int gridDepth;
  final double visualHeight;
  final RVComponentInteraction interaction;
  final int recordCapacity;
  final int? maxPlacementCount;
  final String? ownerActionLabel;
  final String? visitorActionLabel;
  final String? inventoryId;
  final String? imagePath;
  final Size imageCanvasSize;

  /// 場景中的圖片寬高倍率。寬度 1 代表剛好填滿家具佔用的網格寬度；
  /// 高度倍率則套用在依原圖比例算出的高度上，不影響家具實際佔格。
  final double imageDisplayWidthScale;
  final double imageDisplayHeightScale;

  /// 以 0～1 記錄透明畫布內的有效範圍，縮圖後仍維持相同比例與落地位置。
  final Rect imageContentBounds;

  /// 未使用圖片的物件，可在資訊表指定 Flutter 圖形的建構方式。
  final WidgetBuilder? graphicBuilder;

  const RVComponentInfo({
    required this.id,
    required this.kind,
    required this.nameZh,
    required this.nameEn,
    required this.category,
    required this.surface,
    required this.gridWidth,
    required this.gridDepth,
    required this.visualHeight,
    this.interaction = RVComponentInteraction.none,
    this.recordCapacity = 0,
    this.maxPlacementCount,
    this.ownerActionLabel,
    this.visitorActionLabel,
    this.inventoryId,
    this.imagePath,
    this.imageCanvasSize = const Size(256, 256),
    this.imageDisplayWidthScale = 1,
    this.imageDisplayHeightScale = 1,
    this.imageContentBounds = const Rect.fromLTWH(0, 0, 1, 1),
    this.graphicBuilder,
  }) : assert((imagePath != null) != (graphicBuilder != null)),
       assert(imageDisplayWidthScale > 0),
       assert(imageDisplayHeightScale > 0);

  String? actionLabel({required bool owner}) =>
      owner ? ownerActionLabel : visitorActionLabel;
}

abstract final class RVComponentCatalog {
  static const maxRecords = 5;
  // 留言板內側可寫區域；文字必須完整縮放在這個範圍內。
  static const messageBoardWritingBounds = Rect.fromLTRB(
    22 / 256,
    72 / 256,
    234 / 256,
    183 / 256,
  );
  static const flowerpotSeedlingImage = 'assets/img/rv/rv_plant_seedling.png';
  static const flowerpotGrowingImage = 'assets/img/rv/rv_plant_growing.png';
  static const flowerpotDeadImage = 'assets/img/rv/rv_plant_dead.png';
  static const flowerpotSeedlingImageBounds = Rect.fromLTRB(
    78 / 256,
    102 / 256,
    175 / 256,
    228 / 256,
  );
  static const flowerpotGrowingImageBounds = Rect.fromLTRB(
    65 / 256,
    19 / 256,
    196 / 256,
    251 / 256,
  );
  static const flowerpotDeadImageBounds = Rect.fromLTRB(
    57 / 256,
    48 / 256,
    207 / 256,
    229 / 256,
  );
  static const Map<String, Rect> flowerMaterialImageBounds = {
    'red_rose': Rect.fromLTRB(79 / 256, 10 / 256, 182 / 256, 256 / 256),
    'lily': Rect.fromLTRB(40 / 256, 6 / 256, 236 / 256, 253 / 256),
    'hyacinth': Rect.fromLTRB(72 / 256, 6 / 256, 184 / 256, 251 / 256),
    'sunflower': Rect.fromLTRB(56 / 256, 1 / 256, 204 / 256, 254 / 256),
    'carnation': Rect.fromLTRB(73 / 256, 1 / 256, 183 / 256, 255 / 256),
    'red_spider_lily': Rect.fromLTRB(42 / 256, 1 / 256, 215 / 256, 255 / 256),
    'pink_tulip': Rect.fromLTRB(92 / 256, 1 / 256, 165 / 256, 255 / 256),
    'calla_lily': Rect.fromLTRB(69 / 256, 1 / 256, 187 / 256, 255 / 256),
  };

  static Rect flowerMaterialImageBoundsFor(String speciesId) =>
      flowerMaterialImageBounds[speciesId] ?? const Rect.fromLTWH(0, 0, 1, 1);

  static final Map<RVComponentKind, RVComponentInfo> components = {
    RVComponentKind.diary: RVComponentInfo(
      id: 'diary',
      kind: RVComponentKind.diary,
      nameZh: '日記展示櫃',
      nameEn: 'Diary Display',
      category: RVComponentCategory.functionalSlot,
      surface: RVSurface.floor,
      gridWidth: 3,
      gridDepth: 2,
      visualHeight: 5.8,
      interaction: RVComponentInteraction.diary,
      maxPlacementCount: 1,
      ownerActionLabel: '查看日記',
      visitorActionLabel: '查看日記',
      imagePath: 'assets/img/rv/rv_diary.png',
      imageContentBounds: Rect.fromLTRB(
        64 / 1254,
        134 / 1254,
        1191 / 1254,
        1172 / 1254,
      ),
    ),
    RVComponentKind.turntable: RVComponentInfo(
      id: 'turntable',
      kind: RVComponentKind.turntable,
      nameZh: '家用黑膠唱片機',
      nameEn: 'Home Vinyl Record Player',
      category: RVComponentCategory.functionalSlot,
      surface: RVSurface.floor,
      gridWidth: 5,
      gridDepth: 2,
      visualHeight: 5.0,
      interaction: RVComponentInteraction.records,
      recordCapacity: maxRecords,
      maxPlacementCount: 1,
      ownerActionLabel: '查看唱片歌單',
      visitorActionLabel: '查看唱片歌單',
      imagePath: 'assets/img/rv/rv_turntable.png',
      imageContentBounds: Rect.fromLTRB(
        7 / 1254,
        266 / 1254,
        1248 / 1254,
        1068 / 1254,
      ),
    ),
    RVComponentKind.flowerpot: RVComponentInfo(
      id: 'flowerpot',
      kind: RVComponentKind.flowerpot,
      nameZh: '花盆',
      nameEn: 'Flowerpot',
      category: RVComponentCategory.functionalSlot,
      surface: RVSurface.floor,
      gridWidth: 2,
      gridDepth: 2,
      visualHeight: 5.2,
      interaction: RVComponentInteraction.flowerpot,
      maxPlacementCount: 5,
      imagePath: 'assets/img/rv/rv_flowerpot.png',
      imageContentBounds: Rect.fromLTRB(
        11 / 256,
        73 / 256,
        245 / 256,
        240 / 256,
      ),
    ),
    RVComponentKind.messageBoard: const RVComponentInfo(
      id: 'message_board',
      kind: RVComponentKind.messageBoard,
      nameZh: '留言板',
      nameEn: 'Message Board',
      category: RVComponentCategory.functionalSlot,
      surface: RVSurface.wall,
      // 橫向留言板：橫 5 格、直 3 格。
      gridWidth: 5,
      gridDepth: 3,
      visualHeight: 3,
      interaction: RVComponentInteraction.messageBoard,
      maxPlacementCount: 1,
      ownerActionLabel: '查看留言板',
      visitorActionLabel: '查看留言板',
      imagePath: 'assets/img/rv/rv_message_board.png',
      imageContentBounds: Rect.fromLTRB(
        6 / 256,
        56 / 256,
        250 / 256,
        199 / 256,
      ),
    ),
    RVComponentKind.avatarProjector: const RVComponentInfo(
      id: 'avatar_projector',
      kind: RVComponentKind.avatarProjector,
      nameZh: '英靈投影儀',
      nameEn: 'Hero Projection Display',
      category: RVComponentCategory.functionalSlot,
      surface: RVSurface.floor,
      // 使用者規格「1×4」：橫向 4 格、地板深度 1 格。
      gridWidth: 4,
      gridDepth: 1,
      visualHeight: 7,
      interaction: RVComponentInteraction.avatarProjector,
      ownerActionLabel: '查看',
      visitorActionLabel: '查看',
      imagePath: 'assets/img/rv/rv_avatar_projector.png',
      // 場景畫布包含 Flutter 繪製的直立螢幕；PNG 本身只含底座。
      imageCanvasSize: Size(256, 448),
      imageContentBounds: Rect.fromLTWH(0, 0, 1, 1),
    ),
    RVComponentKind.lighthouseModel: RVComponentInfo(
      id: 'lighthouse_model',
      kind: RVComponentKind.lighthouseModel,
      nameZh: InventoryDictionary.get('[decoration]lighthouse_model').nameZh,
      nameEn: InventoryDictionary.get('[decoration]lighthouse_model').nameEn,
      category: RVComponentCategory.decoration,
      surface: RVSurface.floor,
      gridWidth: 2,
      gridDepth: 1,
      visualHeight: 3,
      inventoryId: '[decoration]lighthouse_model',
      imagePath: InventoryDictionary.get(
        '[decoration]lighthouse_model',
      ).imagePath,
      imageContentBounds: const Rect.fromLTRB(
        44 / 256,
        6 / 256,
        212 / 256,
        250 / 256,
      ),
    ),
    RVComponentKind.jackOLantern: RVComponentInfo(
      id: 'jack_o_lantern',
      kind: RVComponentKind.jackOLantern,
      nameZh: InventoryDictionary.get('[decoration]jack_o_lantern').nameZh,
      nameEn: InventoryDictionary.get('[decoration]jack_o_lantern').nameEn,
      category: RVComponentCategory.decoration,
      surface: RVSurface.floor,
      gridWidth: 2,
      gridDepth: 1,
      visualHeight: 2,
      inventoryId: '[decoration]jack_o_lantern',
      imagePath: InventoryDictionary.get(
        '[decoration]jack_o_lantern',
      ).imagePath,
      imageContentBounds: const Rect.fromLTRB(
        6 / 256,
        13 / 256,
        250 / 256,
        242 / 256,
      ),
    ),
    RVComponentKind.ntuFuBell: RVComponentInfo(
      id: 'ntu_fu_bell',
      kind: RVComponentKind.ntuFuBell,
      nameZh: InventoryDictionary.get('[decoration]ntu_fu_bell').nameZh,
      nameEn: InventoryDictionary.get('[decoration]ntu_fu_bell').nameEn,
      category: RVComponentCategory.decoration,
      surface: RVSurface.floor,
      gridWidth: 4,
      gridDepth: 2,
      visualHeight: 8,
      inventoryId: '[decoration]ntu_fu_bell',
      imagePath: InventoryDictionary.get('[decoration]ntu_fu_bell').imagePath,
      imageCanvasSize: const Size(243, 512),
      imageDisplayWidthScale: 1,
      imageDisplayHeightScale: 1.2,
      imageContentBounds: const Rect.fromLTWH(0, 0, 1, 1),
    ),
    RVComponentKind.nckuRongyuan: RVComponentInfo(
      id: 'ncku_rongyuan',
      kind: RVComponentKind.nckuRongyuan,
      nameZh: InventoryDictionary.get('[decoration]ncku_rongyuan').nameZh,
      nameEn: InventoryDictionary.get('[decoration]ncku_rongyuan').nameEn,
      category: RVComponentCategory.decoration,
      surface: RVSurface.wall,
      gridWidth: 5,
      gridDepth: 4,
      visualHeight: 3,
      inventoryId: '[decoration]ncku_rongyuan',
      imagePath: InventoryDictionary.get('[decoration]ncku_rongyuan').imagePath,
      imageCanvasSize: const Size(256, 205),
      imageContentBounds: const Rect.fromLTWH(0, 0, 1, 1),
    ),
  };

  static Iterable<RVComponentInfo> get functionalSlots => components.values
      .where((info) => info.category == RVComponentCategory.functionalSlot);

  static Iterable<RVComponentInfo> get decorations => components.values.where(
    (info) => info.category == RVComponentCategory.decoration,
  );

  static Iterable<RVComponentInfo> get editorItems => components.values.where(
    (info) => info.category != RVComponentCategory.circuit,
  );

  static RVComponentInfo byKind(RVComponentKind kind) => components[kind]!;

  static RVComponentInfo? findById(Object? id) {
    for (final info in components.values) {
      if (info.id == id) return info;
    }
    return null;
  }
}
