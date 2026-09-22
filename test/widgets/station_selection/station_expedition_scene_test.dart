import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/classes/station.dart';
import 'package:near/widgets/station_expedition_scene.dart';

void main() {
  final station = Station(
    parentId: 'ncku',
    id: 'ncku-library',
    nameZh: '成功大學總圖書館',
    nameEn: 'NCKU Main Library',
    lat: 22.999,
    lon: 120.219,
    radius: 100,
    tags: ['campus'],
  );

  Widget buildScene({
    List<Station>? stations,
    ValueChanged<Station>? onStationTap,
    VoidCallback? onOpenStationList,
    bool isLoading = false,
    String? errorMessage,
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body: StationExpeditionScene(
            stations: stations ?? [station],
            isLoading: isLoading,
            errorMessage: errorMessage,
            onRetry: () {},
            onBack: () {},
            onOpenStationList: onOpenStationList ?? () {},
            onStationTap: onStationTap ?? (_) {},
          ),
        ),
      ),
    );
  }

  testWidgets('renders a grounded station marker and forwards station taps', (
    tester,
  ) async {
    Station? selected;
    await tester.pumpWidget(
      buildScene(onStationTap: (station) => selected = station),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('成功大學總圖書館'), findsOneWidget);
    expect(
      find.byKey(const Key('station-marker-ncku-library')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('station-marker-ncku-library')));
    expect(selected?.id, 'ncku-library');
  });

  testWidgets('keeps the list control available when no station is nearby', (
    tester,
  ) async {
    var listOpened = false;
    await tester.pumpWidget(
      buildScene(
        stations: const [],
        onOpenStationList: () => listOpened = true,
      ),
    );

    expect(find.textContaining('暫時沒有可辨識的避難所'), findsOneWidget);
    await tester.tap(find.byKey(const Key('station-list-button')));
    expect(listOpened, isTrue);
  });

  testWidgets(
    'keeps nine stations readable, separated, and grounded on one baseline',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stations = List<Station>.generate(
        9,
        (index) => Station(
          parentId: 'nearby',
          id: 'station-$index',
          nameZh: '第${index + 1}個很長的附近倖存者站點名稱',
          nameEn: 'Nearby Station ${index + 1}',
          lat: 23 + index / 1000,
          lon: 120 + index / 1000,
          radius: 100,
          tags: const ['test'],
        ),
      );

      await tester.pumpWidget(buildScene(stations: stations));
      await tester.pump(const Duration(seconds: 2));

      final labelRects = <Rect>[];
      final beaconBottoms = <double>[];
      for (final station in stations) {
        final labelFinder = find.byKey(Key('station-label-${station.id}'));
        final beaconFinder = find.byKey(
          Key('station-beacon-image-${station.id}'),
        );

        expect(labelFinder, findsOneWidget);
        expect(beaconFinder, findsOneWidget);
        expect(find.text(station.nameZh), findsOneWidget);

        labelRects.add(tester.getRect(labelFinder));
        beaconBottoms.add(tester.getRect(beaconFinder).bottom);

        final text = tester.widget<Text>(find.text(station.nameZh));
        expect(text.maxLines, isNull);
        expect(text.overflow, isNull);
        expect(text.style?.fontSize, 11.5);
      }

      labelRects.sort((a, b) => a.left.compareTo(b.left));
      for (var index = 1; index < labelRects.length; index++) {
        expect(labelRects[index - 1].right, lessThan(labelRects[index].left));
      }

      final baseline = beaconBottoms.first;
      for (final bottom in beaconBottoms.skip(1)) {
        expect(bottom, closeTo(baseline, 0.01));
      }
      expect(baseline, greaterThan(844 * 0.55));
      expect(baseline, lessThan(844 * 0.75));

      final firstLabel = find.byKey(Key('station-label-${stations.first.id}'));
      final initialLeft = tester.getRect(firstLabel).left;
      await tester.drag(
        find.byType(StationExpeditionScene),
        const Offset(-180, 0),
      );
      await tester.pump();
      expect(tester.getRect(firstLabel).left, lessThan(initialLeft - 100));
    },
  );

  testWidgets('keeps stations tappable after panning to both scene edges', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final stations = List<Station>.generate(
      9,
      (index) => Station(
        parentId: 'nearby',
        id: 'edge-station-$index',
        nameZh: '邊界站點 ${index + 1}',
        nameEn: 'Edge Station ${index + 1}',
        lat: 23 + index / 1000,
        lon: 120 + index / 1000,
        radius: 100,
        tags: const ['test'],
      ),
    );
    Station? selected;
    await tester.pumpWidget(
      buildScene(
        stations: stations,
        onStationTap: (station) => selected = station,
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    final initialCenters = <String, double>{
      for (final station in stations)
        station.id: tester
            .getRect(find.byKey(Key('station-marker-${station.id}')))
            .center
            .dx,
    };
    final scene = find.byType(StationExpeditionScene);
    final panRight = await tester.startGesture(tester.getCenter(scene));
    await panRight.moveBy(const Offset(-20, 0));
    await panRight.moveBy(const Offset(-2000, 0));
    await panRight.up();
    await tester.pump();
    final initiallyRight = stations.firstWhere((station) {
      final currentCenter = tester
          .getRect(find.byKey(Key('station-marker-${station.id}')))
          .center
          .dx;
      return initialCenters[station.id]! > 390 &&
          currentCenter >= 0 &&
          currentCenter <= 390;
    });
    final rightMarker = find.byKey(Key('station-marker-${initiallyRight.id}'));
    expect(tester.getRect(rightMarker).center.dx, inInclusiveRange(0, 390));
    await tester.tap(rightMarker);
    expect(selected?.id, initiallyRight.id);

    selected = null;
    final panLeft = await tester.startGesture(tester.getCenter(scene));
    await panLeft.moveBy(const Offset(20, 0));
    await panLeft.moveBy(const Offset(4000, 0));
    await panLeft.up();
    await tester.pump();
    final currentlyLeft = stations.firstWhere((station) {
      final currentCenter = tester
          .getRect(find.byKey(Key('station-marker-${station.id}')))
          .center
          .dx;
      return initialCenters[station.id]! < 0 &&
          currentCenter >= 0 &&
          currentCenter <= 390;
    });
    final leftMarker = find.byKey(Key('station-marker-${currentlyLeft.id}'));
    expect(tester.getRect(leftMarker).center.dx, inInclusiveRange(0, 390));
    await tester.tap(leftMarker);
    expect(selected?.id, currentlyLeft.id);
  });
}
