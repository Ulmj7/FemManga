import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/features/home/home_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/theater/theater_item.dart';
import 'package:dollsmanga_mobile_app/features/home/theater/theater_poster_card.dart';
import 'package:dollsmanga_mobile_app/features/home/theater/theater_stage.dart';

final _goldenRoot = Platform.isLinux ? 'goldens/linux' : 'goldens';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final configFile = File('.dart_tool/package_config.json');
    final config =
        jsonDecode(await configFile.readAsString()) as Map<String, dynamic>;
    final flutter = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((p) => p['name'] == 'flutter');
    final root = configFile.absolute.uri
        .resolve('${flutter['rootUri']}/')
        .resolve('../../bin/cache/artifacts/material_fonts/');
    for (final font in {
      'Ahem': 'Roboto-Regular.ttf',
      'Roboto': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      final loader = FontLoader(font.key)
        ..addFont(
          File.fromUri(root.resolve(font.value))
              .readAsBytes()
              .then((bytes) => ByteData.sublistView(bytes)),
        );
      await loader.load();
    }
  });
  Future<void> mount(
    WidgetTester tester, {
    int count = 3,
    bool reduce = true,
    ValueChanged<TheaterItem>? selected,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(size: size, disableAnimations: reduce),
          child: Scaffold(
            body: TheaterStage(
              items: List.generate(
                count,
                (i) => TheaterItem(id: '$i', title: 'Test $i'),
              ),
              onItemSelected: selected ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1800));
  }

  int active(WidgetTester tester) => int.parse(
    tester
        .widgetList<TheaterPosterCard>(find.byType(TheaterPosterCard))
        .singleWhere((card) => card.active)
        .item
        .id,
  );

  test('circular offsets cover small counts and wrap', () {
    expect([for (var i = 0; i < 2; i++) circularOffset(i, 1, 2)], [-1, 0]);
    expect(
      [for (var i = 0; i < 5; i++) circularOffset(i, 0, 5)],
      [0, 1, 2, -2, -1],
    );
    expect(circularOffset(0, 4, 5), 1);
  });

  testWidgets('empty stage collapses, single item has no navigation', (
    tester,
  ) async {
    await mount(tester, count: 0);
    expect(find.byKey(const ValueKey('theater-stage')), findsNothing);
    await mount(tester, count: 1);
    expect(find.byKey(const ValueKey('indicator-0')), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(active(tester), 0);
  });

  testWidgets('side tap selects and center tap opens the selected manga', (
    tester,
  ) async {
    String? selected;
    await mount(tester, selected: (item) => selected = item.id);
    // Tap the visible right card, outside the central card and curtain.
    await tester.tapAt(const Offset(325, 205));
    await tester.pump();
    expect(active(tester), 1);
    expect(selected, isNull);
    await tester.tapAt(const Offset(195, 205));
    expect(selected, '1');
  });

  testWidgets(
    'swipe changes selection without navigation, vertical drag does not',
    (tester) async {
      var calls = 0;
      await mount(tester, selected: (_) => calls++);
      await tester.dragFrom(const Offset(195, 205), const Offset(-100, 0));
      await tester.pump();
      expect(active(tester), 1);
      expect(calls, 0);
      await tester.dragFrom(const Offset(195, 205), const Offset(0, 100));
      await tester.pump();
      expect(active(tester), 1);
    },
  );

  testWidgets('indicators wrap and desktop keyboard selects', (tester) async {
    await mount(tester, count: 5, size: const Size(1024, 900));
    await tester.tap(find.byKey(const ValueKey('indicator-4')));
    await tester.pump();
    expect(active(tester), 4);
    await tester.tap(find.byTooltip('Дараагийн гаргалт'));
    await tester.pump();
    expect(active(tester), 0);
    final focus = tester
        .widgetList<Focus>(find.byType(Focus))
        .singleWhere((f) => f.focusNode?.debugLabel == 'Theater carousel')
        .focusNode!;
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(active(tester), 4);
  });

  testWidgets('autoplay pauses in background and resets on resume', (
    tester,
  ) async {
    await mount(tester, reduce: false);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(active(tester), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10));
    expect(active(tester), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 4));
    expect(active(tester), 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(active(tester), 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion prevents autoplay', (tester) async {
    await mount(tester);
    await tester.pump(const Duration(seconds: 20));
    expect(active(tester), 0);
  });

  testWidgets('two items stay separate and support repeated switching', (
    tester,
  ) async {
    await mount(tester, count: 2);
    for (final index in [1, 0, 1]) {
      await tester.tap(find.byKey(ValueKey('indicator-$index')));
      await tester.pump();
      expect(active(tester), index);
      expect(find.byType(TheaterPosterCard), findsNWidgets(2));
    }
  });

  testWidgets('missing artwork preserves card size and fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 120,
            height: 160,
            child: TheaterPosterCard(
              item: const TheaterItem(
                id: 'missing',
                title: 'Missing',
                posterAssetPath: 'assets/not-supplied.png',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(TheaterPosterCard)),
      const Size(120, 160),
    );
  });

  testWidgets('Home header callbacks and selection sheet work', (tester) async {
    var searches = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: HomeScreen(onSearchPressed: () => searches++),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Хайх'));
    expect(searches, 1);
    await tester.tap(find.byTooltip('Миний бүртгэл'));
    await tester.pumpAndSettle();
    expect(
      find.text('Бүртгэлийн үйлчилгээ хараахан холбогдоогүй байна.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Хаах'));
    await tester.pumpAndSettle();
    expect(find.text('Хаах'), findsNothing);
  });

  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1024, 900),
  ]) {
    testWidgets('Home renders at ${size.width.toInt()}px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(size: size, disableAnimations: true),
            child: const RepaintBoundary(
              key: ValueKey('home-golden'),
              child: HomeScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const ValueKey('theater-stage'))).height,
        size.width >= 1024
            ? 600
            : size.width >= 768
            ? 520
            : 360,
      );
      await expectLater(
        find.byKey(const ValueKey('home-golden')),
        matchesGoldenFile('$_goldenRoot/home_${size.width.toInt()}.png'),
      );
      if (size.width == 390) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -640));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('home-golden')),
          matchesGoldenFile('$_goldenRoot/home_notes_390.png'),
        );
      }
    });
  }
}
