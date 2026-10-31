import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;
import 'package:near/classes/artifact.dart';
import 'package:near/classes/rv/rv_component.dart';
import 'package:near/classes/rv/rv_guest_interaction.dart';
import 'package:near/classes/rv/rv_message.dart';
import 'package:near/materials/rv_component_info.dart';
import 'package:near/materials/inventory_dictionary.dart';
import 'package:near/screens/rv_page.dart';
import 'package:near/screens/drawer/resource_catalog_page.dart';
import 'package:near/services/rv/rv_service.dart';
import 'package:near/services/rv/rv_playlist_controller.dart';
import 'package:near/services/station/radio_service.dart';
import 'package:near/widgets/avatar_projection_widget.dart';
import 'package:near/widgets/rv/rv_avatar_projector_art.dart';
import 'package:near/widgets/rv/rv_avatar_projector_sheet.dart';
import 'package:near/widgets/rv/rv_room_scene.dart';
import 'package:near/widgets/rv/rv_records_sheet.dart';
import 'package:near/widgets/rv/rv_guest_history_sheet.dart';
import 'package:near/widgets/rv/rv_message_board_sheet.dart';
import 'package:near/widgets/station_expedition_scene.dart';

class MemoryRVService extends RVService {
  RVStatus status;
  int saves = 0;
  int visits = 0;
  String? viewer = 'owner';
  List<RVGuestInteraction> guestInteractions = const [];
  Map<String, int> decorationInventory = const {
    '[decoration]lighthouse_model': 1,
    '[decoration]jack_o_lantern': 1,
  };
  List<String> ownedAvatarIds = const ['basketball_boy'];
  final _statusUpdates = StreamController<RVStatus>.broadcast();
  MemoryRVService(this.status);
  @override
  String? get currentUid => viewer;
  @override
  Future<RVStatus> load(String uid, {String? ownerName}) async => status;
  @override
  Stream<RVStatus> watch(String uid, {String? ownerName}) async* {
    yield status;
    yield* _statusUpdates.stream;
  }

  void emit(RVStatus value) {
    status = value;
    _statusUpdates.add(value);
  }

  void fail(Object error) {
    _statusUpdates.addError(error, StackTrace.current);
  }

  @override
  Future<void> recordVisit(String ownerUid) async {
    visits++;
  }

  @override
  Future<Map<String, int>> loadDecorationInventory() async =>
      decorationInventory;

  @override
  Future<List<String>> loadOwnedAvatarIds(String ownerUid) async =>
      ownedAvatarIds;

  @override
  Future<List<RVMessage>> loadMessageBoard(String ownerUid) async => const [];

  @override
  Future<List<RVGuestInteraction>> loadGuestInteractions(
    String ownerUid,
  ) async => [...guestInteractions]..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<RVStatus> save({
    required RVStatus base,
    required List<RVComponent> components,
    required String mutationId,
  }) async {
    saves++;
    return status = RVStatus(
      revision: base.revision + 1,
      components: List.of(components),
      unsupportedComponents: base.unsupportedComponents,
      ownerName: '旅人',
    );
  }
}

class FakeRadio implements RadioService {
  Timer? completion;
  final starts = <String>[];
  final startPositions = <int>[];
  int stops = 0;
  @override
  Future<List<CraftedArtifact>> getVinylArtifacts(Iterable<String> ids) async =>
      ids
          .toSet()
          .map(
            (id) => CraftedArtifact(
              id: id,
              craftType: 'vinyl',
              name: id,
              creatorId: '',
              creatorName: '',
              stationId: '',
              createdAt: DateTime(2026),
              craftData: {'id': id},
            ),
          )
          .toList();
  @override
  Future<Map<String, CraftedArtifact>> getArtifacts(
    Iterable<String> ids,
  ) async => {
    for (final id in ids.toSet())
      id: CraftedArtifact(
        id: id,
        craftType: 'vinyl',
        name: id,
        creatorId: '',
        creatorName: '',
        stationId: '',
        createdAt: DateTime(2026),
        craftData: {'id': id},
      ),
  };
  @override
  Future<Map<String, dynamic>> loadUserInventory(String uid) async => {
    '[collectable]vinyl_a': 1,
    '[collectable]vinyl_b': 1,
  };
  @override
  Future<bool> playMusicData(
    Map<String, dynamic> data, {
    Duration startDelay = const Duration(milliseconds: 70),
    int startPositionMs = 0,
    Set<String> mutedTrackIds = const {},
    Set<String> soloTrackIds = const {},
    StudioInstrumentDownloadConfirmation? confirmInstrumentDownload,
    void Function()? onCompleted,
    bool Function()? isPlaybackAllowed,
  }) async {
    if (isPlaybackAllowed?.call() == false) return false;
    starts.add(data['id'] as String);
    startPositions.add(startPositionMs);
    completion = Timer(const Duration(seconds: 1), () => onCompleted?.call());
    return true;
  }

  @override
  Future<void> stopMusicPlayback({bool stopVoices = true}) async {
    stops++;
    completion?.cancel();
  }

  @override
  Future<void> disposeStudioAudio() async {
    completion?.cancel();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class DownloadRadio extends FakeRadio {
  final downloadGate = Completer<void>();
  int playAttempts = 0;

  @override
  Future<bool> playMusicData(
    Map<String, dynamic> data, {
    Duration startDelay = const Duration(milliseconds: 70),
    int startPositionMs = 0,
    Set<String> mutedTrackIds = const {},
    Set<String> soloTrackIds = const {},
    StudioInstrumentDownloadConfirmation? confirmInstrumentDownload,
    void Function()? onCompleted,
    bool Function()? isPlaybackAllowed,
  }) async {
    playAttempts++;
    final confirmed =
        await confirmInstrumentDownload?.call([
          RadioService.xylophoneInstrument,
        ]) ??
        false;
    if (!confirmed) return false;
    await downloadGate.future;
    if (isPlaybackAllowed?.call() == false) return false;
    starts.add(data['id'] as String);
    return true;
  }
}

const diary = RVComponent(id: 'diary', kind: RVComponentKind.diary, x: 2, y: 0);
const player = RVComponent(
  id: 'player',
  kind: RVComponentKind.turntable,
  x: 6,
  y: 2,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('房車素材保留指定最長邊與透明度', (tester) async {
    await tester.runAsync(() async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final bundled = manifest.listAssets();
      expect(
        bundled.where((path) => path.startsWith('assets/img/rv/raw/')),
        isEmpty,
      );
      expect(bundled, isNot(contains('assets/img/rv_diary.png')));
      expect(bundled, isNot(contains('assets/img/rv_turntable.png')));
      for (final info in RVComponentCatalog.components.values) {
        final path = info.imagePath!;
        expect(bundled, contains(path));
        final bytes = await rootBundle.load(path);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final frame = await codec.getNextFrame();
        expect(frame.image.width > 0 && frame.image.height > 0, isTrue);
        final expectedLongestEdge = info.kind == RVComponentKind.ntuFuBell
            ? 512
            : 256;
        expect(
          frame.image.width > frame.image.height
              ? frame.image.width
              : frame.image.height,
          expectedLongestEdge,
        );
        final rgba = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(rgba!.getUint8(3), 0);
        frame.image.dispose();
        codec.dispose();
      }
      for (final path in [
        RVComponentCatalog.flowerpotSeedlingImage,
        RVComponentCatalog.flowerpotGrowingImage,
        RVComponentCatalog.flowerpotDeadImage,
      ]) {
        expect(bundled, contains(path));
        final bytes = await rootBundle.load(path);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final frame = await codec.getNextFrame();
        expect((frame.image.width, frame.image.height), (256, 256));
        expect(
          (await frame.image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.getUint8(3),
          0,
        );
        frame.image.dispose();
        codec.dispose();
      }
      for (final id in [
        '[material]red_rose',
        '[material]lily',
        '[material]hyacinth',
        '[material]sunflower',
        '[material]carnation',
        '[material]red_spider_lily',
        '[material]pink_tulip',
        '[material]calla_lily',
        '[item]red_rose_seed',
        '[item]lily_seed',
        '[item]hyacinth_seed',
        '[item]sunflower_seed',
        '[item]carnation_seed',
        '[item]red_spider_lily_seed',
        '[item]pink_tulip_seed',
        '[item]calla_lily_seed',
        '[item]fertilizer',
      ]) {
        final bytes = await rootBundle.load(
          InventoryDictionary.get(id).imagePath,
        );
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final frame = await codec.getNextFrame();
        expect((frame.image.width, frame.image.height), (256, 256));
        final rgba = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(rgba!.getUint8(3), 0);
        frame.image.dispose();
        codec.dispose();
      }
    });
  });

  test('留言板使用橫向 5×3 牆面規格與橫向圖片內容', () {
    final info = RVComponentCatalog.components[RVComponentKind.messageBoard]!;
    expect(info.surface, RVSurface.wall);
    expect(info.gridWidth, 5);
    expect(info.gridDepth, 3);
    expect(
      info.imageContentBounds.width,
      greaterThan(info.imageContentBounds.height),
    );

    const text = '第一行\n第二行不自動換行';
    const board = RVComponent(
      id: 'message-board-a',
      kind: RVComponentKind.messageBoard,
      x: 2,
      y: 1,
      messageBoardText: text,
      messageBoardTextAlignment: RVMessageBoardTextAlignment.center,
    );
    expect(board.toLayoutMap()['messageBoardText'], text);
    expect(board.toLayoutMap()['messageBoardTextAlignment'], 'center');
    expect(RVComponent.fromMap(board.toMap()).messageBoardText, text);
    expect(
      RVComponent.fromMap(board.toMap()).messageBoardTextAlignment,
      RVMessageBoardTextAlignment.center,
    );
    final legacy = Map<String, dynamic>.from(board.toMap())
      ..remove('messageBoardText')
      ..remove('messageBoardTextAlignment');
    expect(RVComponent.fromMap(legacy).messageBoardText, isEmpty);
    expect(
      RVComponent.fromMap(legacy).messageBoardTextAlignment,
      RVMessageBoardTextAlignment.left,
    );
    expect(
      () => RVComponent.fromMap({
        ...board.toMap(),
        'messageBoardText': List.filled(5001, '字').join(),
      }),
      throwsFormatException,
    );
  });

  testWidgets('留言板只保留手動換行並用整體縮放避免超出黑板', (tester) async {
    const text = '第一行\n第二行不自動換行';
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 400,
          height: 240,
          child: RVFurnitureArt(
            component: RVComponent(
              id: 'message-board-a',
              kind: RVComponentKind.messageBoard,
              x: 0,
              y: 0,
              messageBoardText: text,
              messageBoardTextAlignment: RVMessageBoardTextAlignment.right,
            ),
          ),
        ),
      ),
    );

    final textWidget = tester.widget<Text>(find.text(text));
    expect(textWidget.softWrap, isFalse);
    expect(textWidget.maxLines, isNull);
    expect(textWidget.overflow, TextOverflow.visible);
    expect(textWidget.textAlign, TextAlign.right);
    expect(
      find.ancestor(of: find.text(text), matching: find.byType(FittedBox)),
      findsWidgets,
    );
  });

  testWidgets('留言板編輯預覽縮小長文字並可選擇左右對齊', (tester) async {
    final service = MemoryRVService(const RVStatus(revision: 0));
    RVMessageBoardTextAlignment? savedAlignment;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 760,
            child: RVMessageBoardSheet(
              ownerUid: 'owner',
              owner: true,
              component: const RVComponent(
                id: 'message-board-a',
                kind: RVComponentKind.messageBoard,
                x: 0,
                y: 0,
              ),
              service: service,
              onTextSave: (text, alignment) async {
                savedAlignment = alignment;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byTooltip('置左'), findsOneWidget);
    expect(find.byTooltip('置中'), findsOneWidget);
    expect(find.byTooltip('置右'), findsOneWidget);
    await tester.tap(find.byTooltip('置右'));
    final fieldFinder = find.byKey(
      const ValueKey('rv-message-board-owner-text-field'),
    );
    RenderEditable editableForField() {
      RenderEditable? result;
      void findEditable(RenderObject child) {
        if (child is RenderEditable) {
          result = child;
          return;
        }
        if (result == null) child.visitChildren(findEditable);
      }

      findEditable(tester.renderObject(fieldFinder));
      expect(result, isNotNull);
      return result!;
    }

    final lengths = <int>[
      for (var length = 10; length <= 180; length += 2) length,
      200,
      256,
      500,
      1000,
    ];
    for (final length in lengths) {
      final value = 'hello${List.filled(length, '0').join()}';
      await tester.enterText(fieldFinder, value);
      await tester.pump();
      final renderEditable = editableForField();
      final start = renderEditable.getLocalRectForCaret(
        const TextPosition(offset: 0),
      );
      final end = renderEditable.getLocalRectForCaret(
        TextPosition(offset: value.length),
      );
      expect(
        end.top,
        closeTo(start.top, .5),
        reason:
            '沒有手動換行時，長度 $length 不應在編輯預覽自動折行；'
            'editable=${renderEditable.size}',
      );
    }

    final field = tester.widget<TextField>(fieldFinder);
    expect(field.textAlign, TextAlign.right);
    expect(
      find.ancestor(of: fieldFinder, matching: find.byType(FittedBox)),
      findsOneWidget,
    );
    await tester.enterText(fieldFinder, '第一行\n第二行');
    await tester.pump();
    final editable = editableForField();
    final firstLine = editable.getLocalRectForCaret(
      const TextPosition(offset: 0),
    );
    final secondLine = editable.getLocalRectForCaret(
      const TextPosition(offset: 7),
    );
    expect(secondLine.top, greaterThan(firstLine.top));
    await tester.tap(find.text('儲存文字'));
    await tester.pump();
    expect(savedAlignment, RVMessageBoardTextAlignment.right);
  });

  test('英靈投影儀保存每台獨立的投影與特效狀態，舊資料預設開啟特效', () {
    final info = RVComponentCatalog.byKind(RVComponentKind.avatarProjector);
    expect(info.surface, RVSurface.floor);
    expect(info.gridWidth, 4);
    expect(info.gridDepth, 1);
    expect(info.maxPlacementCount, isNull);

    const projector = RVComponent(
      id: 'projector-a',
      kind: RVComponentKind.avatarProjector,
      x: 4,
      y: 2,
      avatarId: 'basketball_boy',
      avatarEffectEnabled: false,
    );
    expect(projector.toLayoutMap()['avatarEffectEnabled'], isFalse);
    expect(RVComponent.fromMap(projector.toMap()).avatarEffectEnabled, isFalse);

    final legacy = Map<String, dynamic>.from(projector.toMap())
      ..remove('avatarEffectEnabled');
    expect(RVComponent.fromMap(legacy).avatarEffectEnabled, isTrue);
  });

  testWidgets('英靈投影儀依每台設定切換動態特效或一般半透明圖片', (tester) async {
    const effectProjector = RVComponent(
      id: 'effect-projector',
      kind: RVComponentKind.avatarProjector,
      x: 0,
      y: 0,
      avatarId: 'basketball_boy',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 120,
          height: 210,
          child: RVAvatarProjectorArt(component: effectProjector),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(AvatarProjectionWidget), findsOneWidget);
    expect(
      find.byKey(const ValueKey('rv-avatar-projection-effect')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('rv-avatar-projector-screen-surface')),
      findsOneWidget,
    );
    final effectProjectionRect = tester.getRect(
      find.byKey(const ValueKey('rv-avatar-projection-viewport')),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 120,
          height: 210,
          child: RVAvatarProjectorArt(
            component: RVComponent(
              id: 'static-projector',
              kind: RVComponentKind.avatarProjector,
              x: 0,
              y: 0,
              avatarId: 'basketball_boy',
              avatarEffectEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(AvatarProjectionWidget), findsNothing);
    expect(
      find.byKey(const ValueKey('rv-avatar-projection-static')),
      findsOneWidget,
    );
    final staticProjectionRect = tester.getRect(
      find.byKey(const ValueKey('rv-avatar-projection-viewport')),
    );
    expect(staticProjectionRect, effectProjectionRect);
    expect(staticProjectionRect.width, greaterThan(120));
  });

  testWidgets('只有房車主人能切換該投影儀的特效設定', (tester) async {
    bool? savedEffect;
    const component = RVComponent(
      id: 'projector-setting',
      kind: RVComponentKind.avatarProjector,
      x: 0,
      y: 0,
      avatarId: 'basketball_boy',
      avatarEffectEnabled: false,
    );
    final service = MemoryRVService(const RVStatus());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RVAvatarProjectorSheet(
            ownerUid: 'owner',
            owner: true,
            component: component,
            service: service,
            onSave: (avatarId, effectEnabled) async {
              savedEffect = effectEnabled;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    final toggle = find.byKey(
      const ValueKey('rv-avatar-projector-effect-toggle'),
    );
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();
    expect(savedEffect, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RVAvatarProjectorSheet(
            ownerUid: 'owner',
            owner: false,
            component: component,
            service: service,
            onSave: (_, _) async => true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(toggle, findsNothing);
  });

  testWidgets('家具縮圖使用等比例縮放，不把花盆與植物壓扁', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 88,
            height: 88,
            child: RVFurnitureThumbnail(
              component: RVComponent(
                id: 'thumbnail-pot',
                kind: RVComponentKind.flowerpot,
                x: 0,
                y: 0,
                plant: RVPlantState(
                  instanceId: 'thumbnail-seedling',
                  species: RVPlantSpecies.redRose,
                  growth: 0,
                  plantedAt: now,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final proportionalFit = find.descendant(
      of: find.byType(RVFurnitureThumbnail),
      matching: find.byWidgetPredicate(
        (widget) => widget is FittedBox && widget.fit == BoxFit.contain,
      ),
    );
    expect(proportionalFit, findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('倉庫縮圖依家具占格寬度呈現，場景圖片填滿對應網格寬度', (tester) async {
    const pot = RVComponent(
      id: 'thumbnail-pot-size',
      kind: RVComponentKind.flowerpot,
      x: 0,
      y: 0,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                key: ValueKey('thumbnail-cell-diary'),
                width: 100,
                height: 100,
                child: RVFurnitureThumbnail(
                  key: ValueKey('thumbnail-diary'),
                  component: diary,
                ),
              ),
              SizedBox(
                key: ValueKey('thumbnail-cell-player'),
                width: 100,
                height: 100,
                child: RVFurnitureThumbnail(
                  key: ValueKey('thumbnail-player'),
                  component: player,
                ),
              ),
              SizedBox(
                key: ValueKey('thumbnail-cell-pot'),
                width: 100,
                height: 100,
                child: RVFurnitureThumbnail(
                  key: ValueKey('thumbnail-pot'),
                  component: pot,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    double previewWidth(String key) => tester
        .getSize(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(FractionallySizedBox),
          ),
        )
        .width;
    expect(previewWidth('thumbnail-diary'), closeTo(68, .01));
    expect(previewWidth('thumbnail-player'), closeTo(100, .01));
    expect(previewWidth('thumbnail-pot'), closeTo(48, .01));

    final turntableImage = tester.widget<Image>(
      find.descendant(
        of: find.byKey(const ValueKey('thumbnail-player')),
        matching: find.byType(Image),
      ),
    );
    expect(turntableImage.fit, BoxFit.fill);
  });

  test('新增花種使用指定成熟值與穩定 ID', () {
    expect(RVPlantSpecies.carnation.maturityGrowth, 90);
    expect(RVPlantSpecies.redSpiderLily.maturityGrowth, 100);
    expect(RVPlantSpecies.pinkTulip.maturityGrowth, 60);
    expect(RVPlantSpecies.callaLily.maturityGrowth, 70);
    expect(RVPlantSpecies.carnation.id, 'carnation');
    expect(RVPlantSpecies.redSpiderLily.id, 'red_spider_lily');
    expect(RVPlantSpecies.pinkTulip.id, 'pink_tulip');
    expect(RVPlantSpecies.callaLily.id, 'calla_lily');
  });

  test('新增花卉與種子素材維持透明畫布且底部裁切乾淨', () {
    for (final id in [
      '[material]carnation',
      '[material]red_spider_lily',
      '[material]pink_tulip',
      '[material]calla_lily',
      '[item]carnation_seed',
      '[item]red_spider_lily_seed',
      '[item]pink_tulip_seed',
      '[item]calla_lily_seed',
    ]) {
      final image = image_lib.decodePng(
        File(InventoryDictionary.get(id).imagePath).readAsBytesSync(),
      );
      expect(image, isNotNull, reason: '$id 無法解碼。');
      expect((image!.width, image.height), (256, 256));
      expect(image.getPixel(0, 0).a, 0);
      final nearBottomHasContent = Iterable<int>.generate(
        256,
      ).any((x) => image.getPixel(x, 254).a > 0);
      expect(nearBottomHasContent, isTrue, reason: '$id 底部仍有過多透明 padding。');
    }
  });

  testWidgets('所有植物階段與成熟花種都完整伸入花盆前緣', (tester) async {
    final now = DateTime.now();
    final plants = <RVComponent>[
      RVComponent(
        id: 'seedling',
        kind: RVComponentKind.flowerpot,
        x: 0,
        y: 0,
        plant: RVPlantState(
          instanceId: 'seedling-plant',
          species: RVPlantSpecies.redRose,
          growth: 0,
          plantedAt: now,
        ),
      ),
      RVComponent(
        id: 'growing',
        kind: RVComponentKind.flowerpot,
        x: 0,
        y: 0,
        plant: RVPlantState(
          instanceId: 'growing-plant',
          species: RVPlantSpecies.redRose,
          growth: 15,
          plantedAt: now,
        ),
      ),
      for (final species in RVPlantSpecies.values)
        RVComponent(
          id: 'mature-${species.id}',
          kind: RVComponentKind.flowerpot,
          x: 0,
          y: 0,
          plant: RVPlantState(
            instanceId: 'mature-${species.id}-plant',
            species: species,
            growth: species.maturityGrowth,
            plantedAt: now,
          ),
        ),
      RVComponent(
        id: 'dead',
        kind: RVComponentKind.flowerpot,
        x: 0,
        y: 0,
        plant: RVPlantState(
          instanceId: 'dead-plant',
          species: RVPlantSpecies.redRose,
          growth: 0,
          plantedAt: now.subtract(const Duration(days: 8)),
        ),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final component in plants)
                SizedBox(
                  key: ValueKey('rv-art-${component.id}'),
                  width: 100,
                  height: 150,
                  child: RVFurnitureArt(component: component),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final component in plants) {
      final art = tester.getRect(
        find.byKey(ValueKey('rv-art-${component.id}')),
      );
      final plant = tester.getRect(
        find.byKey(ValueKey('rv-plant-${component.id}')),
      );
      final pot = tester.getRect(
        find.byKey(ValueKey('rv-pot-${component.id}')),
      );
      expect(plant.top, greaterThanOrEqualTo(art.top));
      expect(plant.bottom, lessThanOrEqualTo(art.bottom));
      expect(plant.bottom, greaterThan(pot.top));
    }
    expect(tester.takeException(), isNull);
  });

  test('花盆限制五個，植物階段與七日枯萎使用同一份狀態', () {
    final plantedAt = DateTime.utc(2026, 10, 1);
    final growingRose = RVPlantState(
      instanceId: 'plant-a',
      species: RVPlantSpecies.redRose,
      growth: 15,
      plantedAt: plantedAt,
      lastWateredAt: DateTime.utc(2026, 10, 2),
      waterDay: '2026_10_02',
    );
    expect(
      growingRose.stageAt(DateTime.utc(2026, 10, 3)),
      RVPlantStage.growing,
    );
    expect(growingRose.stageAt(DateTime.utc(2026, 10, 9)), RVPlantStage.dead);
    final matureRose = RVPlantState(
      instanceId: 'plant-mature',
      species: RVPlantSpecies.redRose,
      growth: 30,
      plantedAt: plantedAt,
    );
    expect(matureRose.stageAt(DateTime.utc(2026, 10, 20)), RVPlantStage.mature);
    final info = RVComponentCatalog.components[RVComponentKind.flowerpot]!;
    final first = RVComponent(
      id: 'pot-a',
      kind: RVComponentKind.flowerpot,
      x: 0,
      y: 0,
      plant: growingRose,
    );
    final second = RVComponent(
      id: 'pot-b',
      kind: RVComponentKind.flowerpot,
      x: 3,
      y: 0,
    );
    expect(RVComponent.canAdd(info, [first]), isTrue);
    final additionalPots = List.generate(
      3,
      (index) => RVComponent(
        id: 'pot-extra-$index',
        kind: RVComponentKind.flowerpot,
        x: 6 + index * 3,
        y: 0,
      ),
    );
    expect(
      RVComponent.canAdd(info, [first, second, ...additionalPots]),
      isFalse,
    );
    expect(first.toLayoutMap(), isNot(contains('plant')));
    expect(first.toMap(), contains('plant'));
    final callableMap = first.toMap();
    final callablePlant = Map<String, dynamic>.from(
      callableMap['plant'] as Map,
    );
    callablePlant['plantedAt'] = {
      '_seconds': plantedAt.millisecondsSinceEpoch ~/ 1000,
      '_nanoseconds': 0,
    };
    callablePlant['lastWateredAt'] = {
      'seconds': DateTime.utc(2026, 10, 2).millisecondsSinceEpoch ~/ 1000,
      'nanoseconds': 0,
    };
    callableMap['plant'] = callablePlant;
    expect(RVComponent.fromMap(callableMap).plant?.growth, 15);
    callablePlant['growth'] = 40;
    expect(RVComponent.fromMap(callableMap).plant?.growth, 30);
  });

  test('佔格不允許碰撞、越界或超過物件數量限制', () {
    final legacy = <String, dynamic>{
      'id': 'existing-player',
      'kind': 'turntable',
      'surface': 'floor',
      'x': 6,
      'y': 2,
      'records': ['existing-vinyl'],
    };
    expect(RVComponent.fromMap(legacy).toMap(), legacy);
    expect(RVComponent.canPlace(diary.moved(2, 2), [diary]), isTrue);
    expect(RVComponent.canPlace(diary.moved(6, 2), [player]), isFalse);
    expect(RVComponent.canPlace(diary.moved(22, 0), []), isFalse);
    expect(RVComponent.canPlace(diary.moved(0, -1), []), isFalse);
    expect(() => RVStatus.fromMap({'schemaVersion': 2}), throwsFormatException);
    expect(
      () => RVStatus.fromMap({
        'schemaVersion': 1,
        'revision': 1,
        'components': [
          diary.toMap(),
          diary.moved(8, 0).toMap()..['id'] = 'second-diary',
        ],
      }),
      throwsFormatException,
    );
  });

  test('裝飾上限為 50 個，未支援的新家具會跳過並保留原始資料', () {
    expect(RVComponent.maxFunctionalSlots, 10);
    expect(RVComponent.maxDecorations, 50);
    expect(RVComponent.maxComponents, 60);

    final futureComponent = <String, dynamic>{
      'id': 'future-decoration',
      'kind': 'future_decoration',
      'surface': 'floor',
      'x': 10,
      'y': 5,
      'records': const <String>[],
    };
    final status = RVStatus.fromMap({
      'schemaVersion': 1,
      'revision': 7,
      'components': [diary.toMap(), futureComponent],
    });

    expect(status.components.map((component) => component.id), [diary.id]);
    expect(status.unsupportedComponents.single, futureComponent);
    expect(
      () => RVStatus.fromMap({
        'schemaVersion': 1,
        'revision': 7,
        'components': [diary.toMap()..remove('x')],
      }),
      throwsFormatException,
    );
  });

  test('牆面與地板各自吸附鄰近網格，碰撞只檢查同一表面', () {
    const wallItem = RVComponent(
      id: 'wall',
      kind: RVComponentKind.diary,
      surface: RVSurface.wall,
      x: 2,
      y: 1,
    );
    final snappedWall = RVSnapGrid.nearest(
      item: wallItem,
      deltaX: 18,
      deltaY: 28,
      columnWidth: 30,
      wallRowHeight: 40,
      floorRowHeight: 18,
    );
    final snappedFloor = RVSnapGrid.nearest(
      item: diary,
      deltaX: 18,
      deltaY: 28,
      columnWidth: 30,
      wallRowHeight: 40,
      floorRowHeight: 18,
    );
    expect((snappedWall.x, snappedWall.y), (3, 2));
    expect((snappedFloor.x, snappedFloor.y), (3, 2));
    expect(RVComponent.canPlace(wallItem, [diary]), isTrue);
    expect(
      RVComponent.canPlace(wallItem, [
        const RVComponent(
          id: 'another-wall-item',
          kind: RVComponentKind.diary,
          surface: RVSurface.wall,
          x: 3,
          y: 1,
        ),
      ]),
      isFalse,
    );
    const style = RVRoomDesign(
      wall: 'muted_green_wall_v1',
      floor: 'aged_wood_floor_v1',
    );
    expect(style.wall, isNot(style.floor));
    expect(
      RVStatus.fromMap({
        'schemaVersion': 1,
        'revision': 1,
        'components': const [],
        'wallStyle': style.wall,
        'floorStyle': style.floor,
      }).design.wall,
      style.wall,
    );
  });

  testWidgets('站點選擇場景左上角房車入口可點擊', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationExpeditionScene(
            stations: const [],
            onStationTap: (_) {},
            onOpenStationList: () {},
            onBack: () {},
            onOpenRV: () => opened++,
            isLoading: true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('進入房車'), findsOneWidget);
    await tester.tap(find.byKey(const Key('station-enter-rv-button')));
    await tester.pump();
    expect(opened, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('黑膠完整播放、間隔 3 秒、整輪休息 30 秒、背景停止', (tester) async {
    final radio = FakeRadio();
    final controller = RVPlaylistController(
      radio: radio,
      confirmDownload: (_) async => true,
    );
    await controller.setRecords(['a', 'b']);
    controller.setActive(true);
    await tester.pump();
    expect(radio.starts, ['a']);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 2999));
    expect(radio.starts, ['a']);
    await tester.pump(const Duration(milliseconds: 1));
    expect(radio.starts, ['a', 'b']);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 29));
    expect(radio.starts.length, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(radio.starts, ['a', 'b', 'a']);
    controller.setActive(false);
    await tester.pump();
    await tester.pump(const Duration(minutes: 2));
    expect(radio.starts.length, 3);
    controller.dispose();
    await tester.pump();
  });

  testWidgets('黑膠暫停後從原歌曲進度繼續，不從頭播放', (tester) async {
    final radio = FakeRadio();
    var now = DateTime(2026);
    final controller = RVPlaylistController(
      radio: radio,
      confirmDownload: (_) async => true,
      now: () => now,
    );
    await controller.setRecords(['a']);
    controller.setActive(true);
    await tester.pump();
    expect(radio.starts, ['a']);
    expect(radio.startPositions, [0]);

    now = now.add(const Duration(milliseconds: 570));
    await tester.pump(const Duration(milliseconds: 570));
    controller.toggleMute();
    await tester.pump();
    expect(controller.muted, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(radio.starts, ['a']);

    controller.toggleMute();
    await tester.pump();
    expect(controller.muted, isFalse);
    expect(radio.starts, ['a', 'a']);
    expect(radio.startPositions.last, inInclusiveRange(450, 550));

    controller.dispose();
    await tester.pump();
  });

  testWidgets('全域關閉 BGM 後暫停，解除後從原歌曲進度繼續', (tester) async {
    final radio = FakeRadio();
    var now = DateTime(2026);
    final controller = RVPlaylistController(
      radio: radio,
      confirmDownload: (_) async => true,
      now: () => now,
    );
    await controller.setRecords(['a']);
    controller.setActive(true);
    await tester.pump();

    now = now.add(const Duration(milliseconds: 570));
    await tester.pump(const Duration(milliseconds: 570));
    controller.setSystemMuted(true);
    await tester.pump();
    expect(controller.systemMuted, isTrue);
    expect(radio.starts, ['a']);

    controller.setSystemMuted(false);
    await tester.pump();
    expect(controller.systemMuted, isFalse);
    expect(radio.starts, ['a', 'a']);
    expect(radio.startPositions.last, inInclusiveRange(450, 550));

    controller.dispose();
    await tester.pump();
  });

  testWidgets('相同歌單不重播，內容或順序改變與唱片機移除才刷新', (tester) async {
    final radio = FakeRadio();
    final controller = RVPlaylistController(
      radio: radio,
      confirmDownload: (_) async => true,
    );
    await controller.setRecords(['a']);
    controller.setActive(true);
    await tester.pump();
    final stopsBeforeRefresh = radio.stops;

    await controller.setRecords(['a']);
    await tester.pump();

    expect(radio.starts, ['a']);
    expect(radio.stops, stopsBeforeRefresh);

    await controller.setRecords(['b', 'a']);
    await tester.pump();
    expect(radio.starts, ['a', 'b']);
    expect(radio.stops, greaterThan(stopsBeforeRefresh));
    final stopsBeforeRemoval = radio.stops;

    await controller.setRecords([]);
    await tester.pump();
    expect(radio.starts, ['a', 'b']);
    expect(radio.stops, greaterThan(stopsBeforeRemoval));
    controller.dispose();
    await tester.pump();
  });

  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets('實際 RVPage ${size.width}：物件上限、儲存前不寫入、編輯區保留可用場景', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = MemoryRVService(const RVStatus());
      await tester.pumpWidget(
        MaterialApp(
          home: RVPage(
            uid: 'owner',
            ownerName: '旅人',
            service: service,
            radioService: FakeRadio(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.getSize(find.byType(RVRoomScene));
      expect(find.text('旅人的房車'), findsOneWidget);
      await tester.tap(find.text('編輯房車'));
      await tester.pumpAndSettle();
      final editingSize = tester.getSize(find.byType(RVRoomScene));
      expect(editingSize.height, lessThan(before.height));
      expect(editingSize.height, greaterThan(size.height * .45));
      await tester.tap(find.byKey(const ValueKey('rv-add-diary')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rv-add-turntable')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rv-add-diary')));
      await tester.pumpAndSettle();
      expect(find.text('已達該家具數量上限'), findsOneWidget);
      expect(find.textContaining('功能槽 2 / 10'), findsOneWidget);
      expect(service.saves, 0);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(service.saves, 1);
      expect(service.status.components.length, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets('已有植物的花盆仍可儲存房車佈置', (tester) async {
    final service = MemoryRVService(
      RVStatus(
        components: [
          RVComponent(
            id: 'planted-pot',
            kind: RVComponentKind.flowerpot,
            x: 4,
            y: 2,
            plant: RVPlantState(
              instanceId: 'plant-instance',
              species: RVPlantSpecies.redRose,
              growth: 1,
              plantedAt: DateTime.utc(2026, 10, 17),
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(service.saves, 1);
    expect(service.status.components.single.plant, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('倉庫家具不需長按即可直接拖入房車格線', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(const RVStatus());
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('rv-add-diary'))),
    );
    await gesture.moveTo(const Offset(195, 390));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('功能槽 1 / 10'), findsOneWidget);
    final blockedDiary = find.byKey(const ValueKey('rv-add-diary'));
    expect(
      find.descendant(
        of: blockedDiary,
        matching: find.byType(Draggable<RVComponentInfo>),
      ),
      findsNothing,
    );
    final blockedGesture = await tester.startGesture(
      tester.getCenter(blockedDiary),
    );
    await blockedGesture.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(find.text('已達該家具數量上限'), findsOneWidget);
    await blockedGesture.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('功能槽 1 / 10'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('倉庫拖曳只顯示房車格線中的吸附家具預覽', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(const RVStatus());
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('rv-add-flowerpot'))),
    );
    await gesture.moveTo(const Offset(195, 390));
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.byKey(const ValueKey('rv-drag-feedback-flowerpot')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('__catalog_preview__')), findsOneWidget);

    await gesture.cancel();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('房車倉庫以功能槽與裝飾分類，裝飾只顯示背包仍可取出的物品', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(const RVStatus())
      ..decorationInventory = const {
        '[decoration]lighthouse_model': 100,
        '[decoration]jack_o_lantern': 2,
      };
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();

    expect(find.textContaining('功能槽 0 / 10'), findsOneWidget);
    expect(find.byKey(const ValueKey('rv-add-diary')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rv-functional-count-diary')),
        matching: find.text('0/1'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rv-functional-count-flowerpot')),
        matching: find.text('0/5'),
      ),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView).last, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rv-add-avatar_projector')),
        matching: find.byType(RVAvatarProjectorArt),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rv-functional-count-avatar_projector')),
        matching: find.text('0/∞'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('rv-add-lighthouse_model')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('rv-warehouse-decoration')));
    await tester.pumpAndSettle();
    expect(find.textContaining('裝飾 0 / 50'), findsOneWidget);
    expect(find.byKey(const ValueKey('rv-add-diary')), findsNothing);
    expect(
      find.byKey(const ValueKey('rv-add-lighthouse_model')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('rv-add-jack_o_lantern')), findsOneWidget);
    expect(find.text('x100'), findsOneWidget);
    expect(find.text('x2'), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('rv-add-lighthouse_model')))
          .width,
      105,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('背包沒有裝飾時裝飾倉庫保持空白且不提供拖放', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(const RVStatus())
      ..decorationInventory = const {};
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rv-warehouse-decoration')));
    await tester.pumpAndSettle();

    expect(find.text('背包中沒有可放置的房車裝飾'), findsOneWidget);
    expect(find.byKey(const ValueKey('rv-add-lighthouse_model')), findsNothing);
    expect(find.byKey(const ValueKey('rv-add-jack_o_lantern')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('資源圖鑑排除房車裝飾類別', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ResourceCatalogPage()));
    await tester.pumpAndSettle();

    expect(find.text('裝飾'), findsNothing);
    expect(find.text('燈塔模型'), findsNothing);
    expect(find.text('南瓜燈'), findsNothing);
  });

  test('房車裝飾名稱與圖片只取自 inventory dictionary', () {
    for (final info in RVComponentCatalog.decorations) {
      final inventoryId = info.inventoryId;
      expect(inventoryId, isNotNull);
      final item = InventoryDictionary.get(inventoryId!);
      expect(info.nameZh, item.nameZh);
      expect(info.nameEn, item.nameEn);
      expect(info.imagePath, item.imagePath);
    }
  });

  testWidgets('十個功能槽已滿時不產生拖曳預覽並顯示上限提示', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(
      RVStatus(
        components: [
          diary,
          player,
          const RVComponent(
            id: 'legacy-extra-slot',
            kind: RVComponentKind.turntable,
            x: 16,
            y: 2,
          ),
          ...List.generate(
            7,
            (index) => RVComponent(
              id: 'legacy-slot-$index',
              kind: RVComponentKind.diary,
              x: index,
              y: 4,
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();

    final blockedDiary = find.byKey(const ValueKey('rv-add-diary'));
    expect(
      find.descendant(
        of: blockedDiary,
        matching: find.byType(Draggable<RVComponentInfo>),
      ),
      findsNothing,
    );
    final gesture = await tester.startGesture(tester.getCenter(blockedDiary));
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(find.text('功能槽最多只能擺放 10 個。'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('功能槽 10 / 10'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('主人先查看歌單，按編輯後才停止背景並可排序', (tester) async {
    var editing = false;
    List<String>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RVRecordsSheet(
            uid: 'owner',
            component: const RVComponent(
              id: 'player',
              kind: RVComponentKind.turntable,
              x: 0,
              y: 0,
              records: ['b', 'a'],
            ),
            radio: FakeRadio(),
            editable: true,
            onEditingChanged: (value) => editing = value,
            onSave: (records) async {
              saved = records;
              return false;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('目前唱片歌單'), findsOneWidget);
    expect(find.text('編輯歌單'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    expect(editing, isFalse);
    await tester.tap(find.text('編輯歌單'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(editing, isTrue);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(2));
    await tester.tap(find.text('依名稱排序'));
    await tester.pump();
    await tester.tap(find.text('儲存唱片順序'));
    await tester.pump();
    expect(saved, ['a', 'b']);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('房車下載確認只出現一次，關閉後顯示下載進度', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final radio = DownloadRadio();
    final service = MemoryRVService(
      const RVStatus(
        components: [
          RVComponent(
            id: 'player',
            kind: RVComponentKind.turntable,
            x: 6,
            y: 2,
            records: ['a'],
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: radio),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('需要下載樂器音檔'), findsOneWidget);
    await tester.tap(find.text('下載並播放'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('需要下載樂器音檔'), findsNothing);
    expect(find.text('正在下載並準備樂器音檔…'), findsOneWidget);
    expect(radio.playAttempts, 1);
    radio.downloadGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('需要下載樂器音檔'), findsNothing);
    expect(radio.playAttempts, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('查看目前歌單維持背景播放，按編輯歌單才停止', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final radio = FakeRadio();
    final service = MemoryRVService(
      const RVStatus(
        components: [
          RVComponent(
            id: 'player',
            kind: RVComponentKind.turntable,
            x: 6,
            y: 2,
            records: ['a'],
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: radio),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final stopsBeforeViewer = radio.stops;
    await tester.tap(find.text('查看唱片歌單'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('目前唱片歌單'), findsOneWidget);
    expect(radio.stops, stopsBeforeViewer);
    await tester.tap(find.text('編輯歌單'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(radio.stops, greaterThan(stopsBeforeViewer));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('房車主人可從編輯按鈕旁開啟由新到舊的訪客記錄', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(const RVStatus())
      ..guestInteractions = [
        RVGuestInteraction(
          id: 'water',
          type: RVGuestInteractionType.water,
          actorUid: 'visitor-a',
          actorName: '小光',
          at: DateTime(2026, 10, 17, 12),
          targetItemId: '[material]red_rose',
        ),
        RVGuestInteraction(
          id: 'visit',
          type: RVGuestInteractionType.visit,
          actorUid: 'visitor-b',
          actorName: '阿遠',
          at: DateTime(2026, 10, 18, 8),
        ),
        RVGuestInteraction(
          id: 'fertilize',
          type: RVGuestInteractionType.fertilize,
          actorUid: 'visitor-c',
          actorName: '沐雨',
          at: DateTime(2026, 10, 16, 9),
          targetItemId: '[material]hyacinth',
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('訪客記錄'), findsOneWidget);
    await tester.tap(find.text('訪客記錄'));
    await tester.pumpAndSettle();
    expect(find.byType(RVGuestHistorySheet), findsOneWidget);
    expect(find.text('阿遠訪問了你的房車'), findsOneWidget);
    expect(find.text('小光為你的紅玫瑰澆水'), findsOneWidget);
    expect(find.text('沐雨為你的風信子施肥'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('阿遠訪問了你的房車')).dy,
      lessThan(tester.getTopLeft(find.text('小光為你的紅玫瑰澆水')).dy),
    );
    final rosePath = InventoryDictionary.get('[material]red_rose').imagePath;
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == rosePath,
      ),
      findsOneWidget,
    );
  });

  testWidgets('訪客紀錄沒有任何文件時顯示正常空狀態', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = MemoryRVService(const RVStatus());
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: FakeRadio()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('訪客記錄'));
    await tester.pumpAndSettle();

    expect(find.text('還沒有訪客留下互動記錄。'), findsOneWidget);
    expect(find.text('暫時無法讀取訪客記錄。'), findsNothing);
    expect(find.text('重新載入'), findsNothing);
  });

  testWidgets('訪客看不到編輯按鈕', (tester) async {
    final service = MemoryRVService(const RVStatus(components: [diary, player]))
      ..viewer = 'visitor';
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(
          uid: 'owner',
          ownerName: '旅人',
          service: service,
          radioService: FakeRadio(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('編輯房車'), findsNothing);
    expect(find.text('訪客記錄'), findsNothing);
    expect(find.byType(RVRoomScene), findsOneWidget);
    expect(service.visits, 1);
    service.emit(const RVStatus(components: [diary, player], revision: 1));
    await tester.pump();
    expect(service.visits, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('房車以單一 status stream 即時套用其他使用者的物件互動結果', (tester) async {
    final service = MemoryRVService(const RVStatus());
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(
          uid: 'owner',
          ownerName: '旅人',
          service: service,
          radioService: FakeRadio(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('live-pot')), findsNothing);

    service.emit(
      RVStatus(
        revision: 1,
        components: [
          RVComponent(
            id: 'live-pot',
            kind: RVComponentKind.flowerpot,
            x: 4,
            y: 2,
            plant: RVPlantState(
              instanceId: 'live-plant',
              species: RVPlantSpecies.lily,
              growth: 1,
              plantedAt: DateTime.now(),
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('live-pot')), findsOneWidget);
    expect(find.text('花盆 1 · 澆水'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('房車資料格式錯誤會顯示真正原因，不誤報為網路問題', (tester) async {
    final service = MemoryRVService(const RVStatus());
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(
          uid: 'owner',
          ownerName: '旅人',
          service: service,
          radioService: FakeRadio(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    service.fail(const FormatException('植物成長值不相容。'));
    await tester.pumpAndSettle();

    expect(find.text('房車資料格式異常：植物成長值不相容。'), findsOneWidget);
    expect(find.textContaining('請確認網路'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('澆水或施肥造成的即時狀態刷新不會重播背景歌單', (tester) async {
    final now = DateTime.now();
    final radio = FakeRadio();
    final service = MemoryRVService(
      RVStatus(
        components: [
          const RVComponent(
            id: 'music-player',
            kind: RVComponentKind.turntable,
            x: 6,
            y: 2,
            records: ['a'],
          ),
          RVComponent(
            id: 'watered-pot',
            kind: RVComponentKind.flowerpot,
            x: 2,
            y: 2,
            plant: RVPlantState(
              instanceId: 'watered-plant',
              species: RVPlantSpecies.lily,
              growth: 0,
              plantedAt: now,
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RVPage(uid: 'owner', service: service, radioService: radio),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(radio.starts, ['a']);
    final stopsBeforePlantUpdate = radio.stops;

    service.emit(
      RVStatus(
        revision: 1,
        components: [
          const RVComponent(
            id: 'music-player',
            kind: RVComponentKind.turntable,
            x: 6,
            y: 2,
            records: ['a'],
          ),
          RVComponent(
            id: 'watered-pot',
            kind: RVComponentKind.flowerpot,
            x: 2,
            y: 2,
            plant: RVPlantState(
              instanceId: 'watered-plant',
              species: RVPlantSpecies.lily,
              growth: 1,
              plantedAt: now,
              lastWateredAt: now,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(radio.starts, ['a']);
    expect(radio.stops, stopsBeforePlantUpdate);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('被前方家具遮住時仍能拖動選取的後方家具', (tester) async {
    final scroll = ScrollController();
    RVComponent? moved;
    final back = diary.moved(2, 0);
    final front = player.moved(2, 2);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 400,
            child: RVRoomScene(
              components: [back, front],
              editing: true,
              selectedId: back.id,
              onSelect: (_) {},
              onMove: (c) => moved = c,
              controller: scroll,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(ValueKey(back.id)),
      const Offset(70, 0),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(moved, isNotNull);
    expect(moved!.x, greaterThan(back.x));
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('傅鐘圖片寬度貼齊佔格寬度並保持原始比例', (tester) async {
    final scroll = ScrollController();
    const bell = RVComponent(
      id: 'ntu-fu-bell-scale',
      kind: RVComponentKind.ntuFuBell,
      x: 8,
      y: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 400,
            child: RVRoomScene(
              components: const [bell],
              editing: false,
              selectedId: null,
              onSelect: (_) {},
              onMove: (_) {},
              controller: scroll,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final info = bell.info;
    final furniture = find.byKey(ValueKey(bell.id));
    final size = tester.getSize(furniture);
    final artRect = tester.getRect(
      find.descendant(of: furniture, matching: find.byType(RVFurnitureArt)),
    );
    final cell = math.min(
      390 / 12,
      400 / (RVComponent.wallRows + RVComponent.floorRows),
    );
    final expectedWidth = info.gridWidth * cell;
    final contentAspect =
        info.imageContentBounds.height *
        info.imageCanvasSize.height /
        (info.imageContentBounds.width * info.imageCanvasSize.width);
    expect(size.width, closeTo(expectedWidth, .01));
    expect(
      size.height,
      closeTo(
        expectedWidth * contentAspect * info.imageDisplayHeightScale,
        .01,
      ),
    );
    expect(artRect.size, size);

    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('功能按鈕貼近家具並自動避開其他功能按鈕', (tester) async {
    final scroll = ScrollController();
    final pot = RVComponent(
      id: 'pot-near',
      kind: RVComponentKind.flowerpot,
      x: 7,
      y: 2,
      plant: RVPlantState(
        instanceId: 'seedling-near',
        species: RVPlantSpecies.redRose,
        growth: 1,
        plantedAt: DateTime.now(),
      ),
    );
    const nearbyPlayer = RVComponent(
      id: 'player-near',
      kind: RVComponentKind.turntable,
      x: 2,
      y: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 400,
            child: RVRoomScene(
              components: [nearbyPlayer, pot],
              editing: false,
              owner: true,
              viewerUid: 'owner',
              selectedId: null,
              onSelect: (_) {},
              onMove: (_) {},
              controller: scroll,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final potAction = tester.getRect(
      find.byKey(const ValueKey('rv-action-pot-near')),
    );
    final playerAction = tester.getRect(
      find.byKey(const ValueKey('rv-action-player-near')),
    );
    expect(potAction.overlaps(playerAction), isFalse);

    final potArt = tester.getRect(
      find.byKey(const ValueKey('rv-pot-pot-near')),
    );
    final plantArt = tester.getRect(
      find.byKey(const ValueKey('rv-plant-pot-near')),
    );
    expect(potAction.center.dx, closeTo(potArt.center.dx, 1));

    final visibleTop = math.min(potArt.top, plantArt.top);
    final visibleBottom = math.max(potArt.bottom, plantArt.bottom);
    final gapAbove = visibleTop - potAction.bottom;
    final gapBelow = potAction.top - visibleBottom;
    const allowedGaps = [7.0, 47.0, 87.0];
    expect(
      allowedGaps
          .map(
            (gap) => math.min((gapAbove - gap).abs(), (gapBelow - gap).abs()),
          )
          .reduce(math.min),
      lessThan(1),
    );

    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('花盆採收後功能按鈕仍固定在花盆本體附近且不與其他按鈕重疊', (tester) async {
    final scroll = ScrollController();
    final now = DateTime.now();
    final maturePot = RVComponent(
      id: 'harvest-pot',
      kind: RVComponentKind.flowerpot,
      x: 8,
      y: 2,
      plant: RVPlantState(
        instanceId: 'mature-plant',
        species: RVPlantSpecies.redRose,
        growth: RVPlantSpecies.redRose.maturityGrowth,
        plantedAt: now,
      ),
    );
    const nearbyPlayer = RVComponent(
      id: 'harvest-player',
      kind: RVComponentKind.turntable,
      x: 3,
      y: 2,
    );

    Widget scene(List<RVComponent> components) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 390,
          height: 400,
          child: RVRoomScene(
            components: components,
            editing: false,
            owner: true,
            viewerUid: 'owner',
            selectedId: null,
            onSelect: (_) {},
            onMove: (_) {},
            controller: scroll,
          ),
        ),
      ),
    );

    await tester.pumpWidget(scene([nearbyPlayer, maturePot]));
    await tester.pumpAndSettle();
    final before = tester.getRect(
      find.byKey(const ValueKey('rv-action-harvest-pot')),
    );
    final playerBefore = tester.getRect(
      find.byKey(const ValueKey('rv-action-harvest-player')),
    );
    expect(before.overlaps(playerBefore), isFalse);

    await tester.pumpWidget(scene([nearbyPlayer, maturePot.withPlant(null)]));
    await tester.pumpAndSettle();
    final after = tester.getRect(
      find.byKey(const ValueKey('rv-action-harvest-pot')),
    );
    final playerAfter = tester.getRect(
      find.byKey(const ValueKey('rv-action-harvest-player')),
    );
    expect(after.center.dx, closeTo(before.center.dx, .1));
    expect(after.top, greaterThan(before.top));
    expect(after.overlaps(playerAfter), isFalse);

    final potBody = tester.getRect(
      find.byKey(const ValueKey('rv-pot-harvest-pot')),
    );
    final gapAbove = potBody.top - after.bottom;
    final gapBelow = after.top - potBody.bottom;
    expect(after.center.dx, closeTo(potBody.center.dx, 1));
    final allowedGaps = [7.0, 47.0, 87.0];
    expect(
      allowedGaps
          .map(
            (gap) => math.min((gapAbove - gap).abs(), (gapBelow - gap).abs()),
          )
          .reduce(math.min),
      lessThan(1),
    );

    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('家具選取框依網格尺寸顯示，2×2 花盆使用正方形範圍', (tester) async {
    final scroll = ScrollController();
    const pot = RVComponent(
      id: 'pot-selection',
      kind: RVComponentKind.flowerpot,
      x: 4,
      y: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 400,
            child: RVRoomScene(
              components: const [pot],
              editing: true,
              selectedId: pot.id,
              onSelect: (_) {},
              onMove: (_) {},
              controller: scroll,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selection = tester.getSize(
      find.byKey(const ValueKey('rv-selection-pot-selection')),
    );
    expect(selection.width, closeTo(selection.height, .01));
    expect(selection.width, closeTo(2 * (400 / 15), .01));

    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('房車實際頁面截圖', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fontFile = File('/System/Library/Fonts/STHeiti Light.ttc');
    if (fontFile.existsSync()) {
      final loader = FontLoader('PreviewChinese')
        ..addFont(
          Future.value(ByteData.sublistView(fontFile.readAsBytesSync())),
        );
      await loader.load();
    }
    final iconFile = File(
      '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (iconFile.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(ByteData.sublistView(iconFile.readAsBytesSync())),
        );
      await iconLoader.load();
    }
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'PreviewChinese', useMaterial3: true),
        home: RepaintBoundary(
          key: key,
          child: RVPage(
            uid: 'owner',
            ownerName: '微光旅人',
            service: MemoryRVService(
              RVStatus(
                components: [
                  player,
                  RVComponent(
                    id: 'preview-mature-pot',
                    kind: RVComponentKind.flowerpot,
                    x: 0,
                    y: 4,
                    plant: RVPlantState(
                      instanceId: 'preview-mature',
                      species: RVPlantSpecies.hyacinth,
                      growth: 80,
                      plantedAt: DateTime.now(),
                    ),
                  ),
                  RVComponent(
                    id: 'preview-seedling-pot',
                    kind: RVComponentKind.flowerpot,
                    x: 4,
                    y: 4,
                    plant: RVPlantState(
                      instanceId: 'preview-seedling',
                      species: RVPlantSpecies.redRose,
                      growth: 1,
                      plantedAt: DateTime.now(),
                    ),
                  ),
                ],
              ),
            ),
            radioService: FakeRadio(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '/tmp/near-rv-preview.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
    await tester.tap(find.text('編輯房車'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '/tmp/near-rv-editor-preview.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
