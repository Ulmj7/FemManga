import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/features/debug/debug_states_screen.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:dollsmanga_mobile_app/features/settings/settings_screen.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_screen.dart';

import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';

import 'mobile_app_test.dart' show MemoryStorage, fixture;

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
              .then(ByteData.sublistView),
        );
      await loader.load();
    }
  });
  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(430, 932),
    const Size(768, 1024),
    const Size(1024, 768),
  ]) {
    for (final entry in <String, Widget>{
      'detail': const MangaDetailScreen(id: 'test'),
      if (Platform.isLinux)
        'reader': const ReaderScreen(mangaId: 'test', chapterId: 'free'),
      'reader_empty': const ReaderScreen(
        mangaId: 'absent',
        chapterId: 'absent',
      ),
      'settings': const SettingsScreen(),
      'reels_empty': const ReelsScreen(),
      'states': const DebugStatesScreen(),
    }.entries) {
      testWidgets('${entry.key} ${size.width.toInt()} golden', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = LocalState(MemoryStorage());
        await store.restore();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localStateProvider.overrideWithValue(store),
              chatRepositoryProvider.overrideWithValue(MockChatRepository()),
              catalogProvider.overrideWithValue(
                const LocalCatalog(manga: [fixture]),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: MediaQuery(
                data: MediaQueryData(size: size, disableAnimations: true),
                child: RepaintBoundary(
                  key: const ValueKey('golden'),
                  child: entry.value,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(const ValueKey('golden')),
          matchesGoldenFile(
            '$_goldenRoot/mobile/${entry.key}_${size.width.toInt()}.png',
          ),
        );
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
