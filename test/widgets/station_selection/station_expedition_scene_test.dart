import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/classes/station.dart';
import 'package:near/widgets/station_selection/station_expedition_scene.dart';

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
}
