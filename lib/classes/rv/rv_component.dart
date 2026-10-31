import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../../materials/rv_component_info.dart';
import '../../materials/inventory_dictionary.dart';
import 'rv_component_types.dart';

export 'rv_component_types.dart';

enum RVPlantSpecies {
  redRose,
  lily,
  hyacinth,
  sunflower,
  carnation,
  redSpiderLily,
  pinkTulip,
  callaLily,
}

enum RVPlantStage { seedling, growing, mature, dead }

enum RVMessageBoardTextAlignment { left, center, right }

extension RVPlantSpeciesInfo on RVPlantSpecies {
  String get id => switch (this) {
    RVPlantSpecies.redRose => 'red_rose',
    RVPlantSpecies.lily => 'lily',
    RVPlantSpecies.hyacinth => 'hyacinth',
    RVPlantSpecies.sunflower => 'sunflower',
    RVPlantSpecies.carnation => 'carnation',
    RVPlantSpecies.redSpiderLily => 'red_spider_lily',
    RVPlantSpecies.pinkTulip => 'pink_tulip',
    RVPlantSpecies.callaLily => 'calla_lily',
  };

  int get maturityGrowth => switch (this) {
    RVPlantSpecies.redRose => 30,
    RVPlantSpecies.lily => 40,
    RVPlantSpecies.hyacinth || RVPlantSpecies.sunflower => 80,
    RVPlantSpecies.carnation => 90,
    RVPlantSpecies.redSpiderLily => 100,
    RVPlantSpecies.pinkTulip => 60,
    RVPlantSpecies.callaLily => 70,
  };

  String get materialId => '[material]$id';
  String get seedId => '[item]${id}_seed';
  InventoryItemDef get materialDefinition =>
      InventoryDictionary.get(materialId);
  String get nameZh => materialDefinition.nameZh;
  String get nameEn => materialDefinition.nameEn;
  String get materialImage => materialDefinition.imagePath;

  static RVPlantSpecies? fromId(Object? value) {
    for (final species in RVPlantSpecies.values) {
      if (species.id == value) return species;
    }
    return null;
  }
}

class RVPlantState {
  static const witherAfter = Duration(days: 7);

  final String instanceId;
  final RVPlantSpecies species;
  final int growth;
  final DateTime plantedAt;
  final DateTime? lastWateredAt;
  final String? waterDay;
  final List<String> wateredActors;
  final List<String> fertilizedActors;

  const RVPlantState({
    required this.instanceId,
    required this.species,
    required this.growth,
    required this.plantedAt,
    this.lastWateredAt,
    this.waterDay,
    this.wateredActors = const [],
    this.fertilizedActors = const [],
  });

  RVPlantStage stageAt(DateTime now) {
    final lastCare = lastWateredAt ?? plantedAt;
    // 成熟後固定維持可採收；七日未澆水只讓尚未成熟的植物枯萎。
    if (growth >= species.maturityGrowth) return RVPlantStage.mature;
    if (!now.isBefore(lastCare.add(witherAfter))) return RVPlantStage.dead;
    if (growth >= species.maturityGrowth / 2) return RVPlantStage.growing;
    return RVPlantStage.seedling;
  }

  String actorKey(String uid) =>
      sha256.convert(utf8.encode('$instanceId:$uid')).toString();

  bool wateredToday(String uid, DateTime now) =>
      waterDay == rvPlantDayKey(now) && wateredActors.contains(actorKey(uid));

  bool fertilizedBy(String uid) => fertilizedActors.contains(actorKey(uid));

  Map<String, dynamic> toMap() => {
    'instanceId': instanceId,
    'species': species.id,
    'growth': growth,
    'plantedAt': Timestamp.fromDate(plantedAt),
    if (lastWateredAt != null)
      'lastWateredAt': Timestamp.fromDate(lastWateredAt!),
    if (waterDay != null) 'waterDay': waterDay,
    'wateredActors': wateredActors,
    'fertilizedActors': fertilizedActors,
  };

  factory RVPlantState.fromMap(Map<String, dynamic> map) {
    final species = RVPlantSpeciesInfo.fromId(map['species']);
    final growth = map['growth'];
    final plantedAt = _rvPlantDate(map['plantedAt']);
    final lastWateredAt = _rvPlantDate(map['lastWateredAt']);
    final wateredActors = map['wateredActors'];
    final fertilizedActors = map['fertilizedActors'];
    if (map['instanceId'] is! String ||
        species == null ||
        growth is! int ||
        growth < 0 ||
        plantedAt == null ||
        (map['lastWateredAt'] != null && lastWateredAt == null) ||
        wateredActors is! List ||
        fertilizedActors is! List ||
        wateredActors.any((value) => value is! String) ||
        fertilizedActors.any((value) => value is! String) ||
        wateredActors.length > 500 ||
        fertilizedActors.length > 200) {
      throw const FormatException('花盆植物資料格式不正確。');
    }
    return RVPlantState(
      instanceId: map['instanceId'] as String,
      species: species,
      // 舊版後端曾可能留下超過成熟門檻的值；成熟後的額外數值沒有
      // 遊戲語意，讀取時安全收斂，避免一株植物讓整間房車無法開啟。
      growth: growth.clamp(0, species.maturityGrowth).toInt(),
      plantedAt: plantedAt,
      lastWateredAt: lastWateredAt,
      waterDay: map['waterDay'] is String ? map['waterDay'] as String : null,
      wateredActors: List<String>.unmodifiable(wateredActors),
      fertilizedActors: List<String>.unmodifiable(fertilizedActors),
    );
  }
}

DateTime? _rvPlantDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is String) return DateTime.tryParse(value);
  if (value is Map) {
    final map = Map<Object?, Object?>.from(value);
    final seconds = map['_seconds'] ?? map['seconds'];
    final nanoseconds = map['_nanoseconds'] ?? map['nanoseconds'] ?? 0;
    if (seconds is num && nanoseconds is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        seconds.toInt() * 1000 + nanoseconds.toInt() ~/ 1000000,
        isUtc: true,
      );
    }
  }
  return null;
}

String rvPlantDayKey(DateTime value) {
  final taipei = value.toUtc().add(const Duration(hours: 8));
  String two(int number) => number.toString().padLeft(2, '0');
  return '${taipei.year}_${two(taipei.month)}_${two(taipei.day)}';
}

/// 座標使用格數，不依賴手機像素；所有房車物件共用此模型。
class RVComponent {
  static const columns = 24;
  static const wallRows = 9;
  static const floorRows = 6;
  static const maxFunctionalSlots = 10;
  static const maxDecorations = 50;
  static const maxComponents = maxFunctionalSlots + maxDecorations;
  // 保留既有名稱，避免舊呼叫端在功能槽上限語意下失效。
  static const maxSlots = maxFunctionalSlots;
  static const maxRecords = RVComponentCatalog.maxRecords;

  final String id;
  final RVComponentKind kind;
  final RVSurface? _surface;
  final int x;
  final int y;
  final List<String> records;
  final RVPlantState? plant;
  final String? avatarId;
  final bool avatarEffectEnabled;
  final String messageBoardText;
  final RVMessageBoardTextAlignment messageBoardTextAlignment;

  const RVComponent({
    required this.id,
    required this.kind,
    RVSurface? surface,
    required this.x,
    required this.y,
    this.records = const [],
    this.plant,
    this.avatarId,
    this.avatarEffectEnabled = true,
    this.messageBoardText = '',
    this.messageBoardTextAlignment = RVMessageBoardTextAlignment.left,
  }) : _surface = surface;

  RVComponentInfo get info => RVComponentCatalog.byKind(kind);
  RVSurface get surface => _surface ?? info.surface;
  int get width => info.gridWidth;
  int get depth => info.gridDepth;
  double get visualHeight => info.visualHeight;
  String get label => info.nameZh;
  String get asset => info.imagePath ?? '';

  String? actionLabel({
    required bool owner,
    required String? viewerUid,
    required DateTime now,
  }) {
    if (kind != RVComponentKind.flowerpot) {
      return info.actionLabel(owner: owner);
    }
    final currentPlant = plant;
    if (currentPlant == null) return owner ? '種植' : null;
    switch (currentPlant.stageAt(now)) {
      case RVPlantStage.dead:
        return owner ? '剷除' : null;
      case RVPlantStage.mature:
        return owner ? '採收' : null;
      case RVPlantStage.seedling:
      case RVPlantStage.growing:
        if (viewerUid == null) return null;
        if (!currentPlant.wateredToday(viewerUid, now)) return '澆水';
        if (!currentPlant.fertilizedBy(viewerUid)) return '施肥';
        return null;
    }
  }

  RVComponent moved(int x, int y) => RVComponent(
    id: id,
    kind: kind,
    surface: surface,
    x: x,
    y: y,
    records: records,
    plant: plant,
    avatarId: avatarId,
    avatarEffectEnabled: avatarEffectEnabled,
    messageBoardText: messageBoardText,
    messageBoardTextAlignment: messageBoardTextAlignment,
  );

  RVComponent withPlant(RVPlantState? value) => RVComponent(
    id: id,
    kind: kind,
    surface: surface,
    x: x,
    y: y,
    records: records,
    plant: value,
    avatarId: avatarId,
    avatarEffectEnabled: avatarEffectEnabled,
    messageBoardText: messageBoardText,
    messageBoardTextAlignment: messageBoardTextAlignment,
  );

  RVComponent withAvatarId(String? value) => RVComponent(
    id: id,
    kind: kind,
    surface: surface,
    x: x,
    y: y,
    records: records,
    plant: plant,
    avatarId: value,
    avatarEffectEnabled: avatarEffectEnabled,
    messageBoardText: messageBoardText,
    messageBoardTextAlignment: messageBoardTextAlignment,
  );

  RVComponent withAvatarProjection({
    required String? avatarId,
    required bool effectEnabled,
  }) => RVComponent(
    id: id,
    kind: kind,
    surface: surface,
    x: x,
    y: y,
    records: records,
    plant: plant,
    avatarId: avatarId,
    avatarEffectEnabled: effectEnabled,
    messageBoardText: messageBoardText,
    messageBoardTextAlignment: messageBoardTextAlignment,
  );

  RVComponent withMessageBoardText(String value) => RVComponent(
    id: id,
    kind: kind,
    surface: surface,
    x: x,
    y: y,
    records: records,
    plant: plant,
    avatarId: avatarId,
    avatarEffectEnabled: avatarEffectEnabled,
    messageBoardText: value,
    messageBoardTextAlignment: messageBoardTextAlignment,
  );

  RVComponent withMessageBoardContent({
    required String text,
    required RVMessageBoardTextAlignment alignment,
  }) => RVComponent(
    id: id,
    kind: kind,
    surface: surface,
    x: x,
    y: y,
    records: records,
    plant: plant,
    avatarId: avatarId,
    avatarEffectEnabled: avatarEffectEnabled,
    messageBoardText: text,
    messageBoardTextAlignment: alignment,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'kind': info.id,
    'surface': surface.name,
    'x': x,
    'y': y,
    'records': records,
    if (plant != null) 'plant': plant!.toMap(),
    if (avatarId != null) 'avatarId': avatarId,
    if (kind == RVComponentKind.avatarProjector)
      'avatarEffectEnabled': avatarEffectEnabled,
    if (kind == RVComponentKind.messageBoard)
      'messageBoardText': messageBoardText,
    if (kind == RVComponentKind.messageBoard)
      'messageBoardTextAlignment': messageBoardTextAlignment.name,
  };

  /// 佈置交易只提交位置與唱片；植物狀態只能由後端種植交易改變。
  Map<String, dynamic> toLayoutMap() => {
    'id': id,
    'kind': info.id,
    'surface': surface.name,
    'x': x,
    'y': y,
    'records': records,
    if (avatarId != null) 'avatarId': avatarId,
    if (kind == RVComponentKind.avatarProjector)
      'avatarEffectEnabled': avatarEffectEnabled,
    if (kind == RVComponentKind.messageBoard)
      'messageBoardText': messageBoardText,
    if (kind == RVComponentKind.messageBoard)
      'messageBoardTextAlignment': messageBoardTextAlignment.name,
  };

  factory RVComponent.fromMap(Map<String, dynamic> map) {
    final component = RVComponent.fromMapIfSupported(map);
    if (component == null) {
      throw const FormatException('無法讀取房車物件，請更新 App 後再試。');
    }
    return component;
  }

  /// 較新版 App 新增的家具不應阻擋整間房車載入；未知 kind 回傳 null，
  /// 已支援家具若資料損壞仍維持嚴格驗證。
  static RVComponent? fromMapIfSupported(Map<String, dynamic> map) {
    final rawKind = map['kind'];
    if (rawKind is! String) {
      throw const FormatException('房車物件種類格式不正確。');
    }
    final info = RVComponentCatalog.findById(rawKind);
    if (info == null) return null;
    final surface = RVSurface.values
        .where((v) => v.name == map['surface'])
        .firstOrNull;
    if (surface == null ||
        map['id'] is! String ||
        map['x'] is! int ||
        map['y'] is! int ||
        map['records'] is! List) {
      throw const FormatException('無法讀取房車物件，請更新 App 後再試。');
    }
    final rawRecords = map['records'] as List;
    if (rawRecords.any((v) => v is! String) ||
        rawRecords.length > info.recordCapacity) {
      throw const FormatException('房車唱片資料格式不正確。');
    }
    if (info.kind != RVComponentKind.flowerpot && map['plant'] != null) {
      throw const FormatException('此房車物件不能種植植物。');
    }
    if (map['avatarId'] != null &&
        (info.kind != RVComponentKind.avatarProjector ||
            map['avatarId'] is! String ||
            (map['avatarId'] as String).isEmpty)) {
      throw const FormatException('英靈投影資料格式不正確。');
    }
    if (map['avatarEffectEnabled'] != null &&
        (info.kind != RVComponentKind.avatarProjector ||
            map['avatarEffectEnabled'] is! bool)) {
      throw const FormatException('英靈投影特效資料格式不正確。');
    }
    final rawMessageBoardText = map['messageBoardText'];
    if (rawMessageBoardText != null &&
        (info.kind != RVComponentKind.messageBoard ||
            rawMessageBoardText is! String ||
            rawMessageBoardText.length > 5000 ||
            RegExp(
              r'[\u0000-\u0009\u000B\u000C\u000E-\u001F\u007F]',
            ).hasMatch(rawMessageBoardText))) {
      throw const FormatException('留言板文字格式不正確。');
    }
    final rawMessageBoardTextAlignment = map['messageBoardTextAlignment'];
    final messageBoardTextAlignment = rawMessageBoardTextAlignment == null
        ? RVMessageBoardTextAlignment.left
        : RVMessageBoardTextAlignment.values
              .where((value) => value.name == rawMessageBoardTextAlignment)
              .firstOrNull;
    if (messageBoardTextAlignment == null ||
        (rawMessageBoardTextAlignment != null &&
            info.kind != RVComponentKind.messageBoard)) {
      throw const FormatException('留言板文字對齊格式不正確。');
    }
    final plant = map['plant'] is Map
        ? RVPlantState.fromMap(Map<String, dynamic>.from(map['plant'] as Map))
        : null;
    return RVComponent(
      id: map['id'] as String,
      kind: info.kind,
      surface: surface,
      x: map['x'] as int,
      y: map['y'] as int,
      records: List<String>.unmodifiable(rawRecords),
      plant: plant,
      avatarId: map['avatarId'] as String?,
      avatarEffectEnabled: map['avatarEffectEnabled'] as bool? ?? true,
      messageBoardText: rawMessageBoardText as String? ?? '',
      messageBoardTextAlignment: messageBoardTextAlignment,
    );
  }

  static bool canPlace(RVComponent item, Iterable<RVComponent> others) {
    if (item.x < 0 ||
        item.y < 0 ||
        item.x + item.width > columns ||
        item.y + item.depth >
            (item.surface == RVSurface.wall ? wallRows : floorRows)) {
      return false;
    }
    return !others.any(
      (other) =>
          other.id != item.id &&
          other.surface == item.surface &&
          item.x < other.x + other.width &&
          item.x + item.width > other.x &&
          item.y < other.y + other.depth &&
          item.y + item.depth > other.y,
    );
  }

  static bool canAdd(RVComponentInfo info, Iterable<RVComponent> components) {
    final categoryCount = components
        .where((item) => item.info.category == info.category)
        .length;
    if (info.category == RVComponentCategory.functionalSlot &&
        categoryCount >= maxFunctionalSlots) {
      return false;
    }
    if (info.category == RVComponentCategory.decoration &&
        categoryCount >= maxDecorations) {
      return false;
    }
    final limit = info.maxPlacementCount;
    if (limit == null) return true;
    return components.where((item) => item.kind == info.kind).length < limit;
  }

  static bool respectsPlacementLimits(Iterable<RVComponent> components) {
    final items = components.toList(growable: false);
    if (items.length > maxComponents ||
        items
                .where(
                  (item) =>
                      item.info.category == RVComponentCategory.functionalSlot,
                )
                .length >
            maxFunctionalSlots ||
        items
                .where(
                  (item) =>
                      item.info.category == RVComponentCategory.decoration,
                )
                .length >
            maxDecorations) {
      return false;
    }
    for (final info in RVComponentCatalog.components.values) {
      final limit = info.maxPlacementCount;
      if (limit != null &&
          items.where((item) => item.kind == info.kind).length > limit) {
        return false;
      }
    }
    return true;
  }
}

/// 牆面與地板各自有樣式代碼；新外觀可擴充繪製器，位置資料不用遷移。
class RVRoomDesign {
  static const defaultWall = 'muted_green_wall_v1';
  static const defaultFloor = 'aged_wood_floor_v1';
  final String wall;
  final String floor;
  const RVRoomDesign({this.wall = defaultWall, this.floor = defaultFloor});

  factory RVRoomDesign.fromMap(Map<String, dynamic> data) => RVRoomDesign(
    wall: data['wallStyle'] is String
        ? data['wallStyle'] as String
        : defaultWall,
    floor: data['floorStyle'] is String
        ? data['floorStyle'] as String
        : defaultFloor,
  );
}

/// 拖動時即時吸附至最近的牆面格或地板格；兩層垂直格距分開計算。
class RVSnapGrid {
  static RVComponent nearest({
    required RVComponent item,
    required double deltaX,
    required double deltaY,
    required double columnWidth,
    required double wallRowHeight,
    required double floorRowHeight,
  }) {
    final rowHeight = item.surface == RVSurface.wall
        ? wallRowHeight
        : floorRowHeight;
    final rowCount = item.surface == RVSurface.wall
        ? RVComponent.wallRows
        : RVComponent.floorRows;
    return item.moved(
      (item.x + deltaX / columnWidth).round().clamp(
        0,
        RVComponent.columns - item.width,
      ),
      (item.y + deltaY / rowHeight).round().clamp(0, rowCount - item.depth),
    );
  }
}

class RVStatus {
  final int revision;
  final List<RVComponent> components;
  final List<Map<String, dynamic>> unsupportedComponents;
  final String? ownerName;
  final RVRoomDesign design;
  const RVStatus({
    this.revision = 0,
    this.components = const [],
    this.unsupportedComponents = const [],
    this.ownerName,
    this.design = const RVRoomDesign(),
  });

  factory RVStatus.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const RVStatus();
    if (map['schemaVersion'] != 1 ||
        map['revision'] is! int ||
        map['components'] is! List) {
      throw const FormatException('房車資料版本不相容，請更新 App。');
    }
    final raw = map['components'] as List;
    if (raw.length > RVComponent.maxComponents || raw.any((v) => v is! Map)) {
      throw const FormatException('房車配置不正確。');
    }
    final ids = <String>{};
    final items = <RVComponent>[];
    final unsupported = <Map<String, dynamic>>[];
    for (final value in raw) {
      final componentMap = Map<String, dynamic>.from(value as Map);
      final id = componentMap['id'];
      if (id is! String || !ids.add(id)) {
        throw const FormatException('房車物件識別資料不正確。');
      }
      final component = RVComponent.fromMapIfSupported(componentMap);
      if (component == null) {
        unsupported.add(Map<String, dynamic>.unmodifiable(componentMap));
      } else {
        items.add(component);
      }
    }
    if (!RVComponent.respectsPlacementLimits(items) ||
        items.any((v) => !RVComponent.canPlace(v, items))) {
      throw const FormatException('房車物件位置不正確。');
    }
    return RVStatus(
      revision: map['revision'] as int,
      components: List.unmodifiable(items),
      unsupportedComponents: List.unmodifiable(unsupported),
      ownerName: map['ownerName'] is String ? map['ownerName'] as String : null,
      design: RVRoomDesign.fromMap(map),
    );
  }
}
