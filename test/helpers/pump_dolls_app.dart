import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/app/dolls_app.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

class InMemoryStorage implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async {
    value = v;
  }
}

/// Mounts the whole app (router, shell, modules) with in-memory device state
/// and reduced motion, like the homepage widget tests.
Future<void> pumpDollsApp(
  WidgetTester tester, {
  AppModules modules = const AppModules(),
  String initialLocation = HomeRoutes.home,
  CatalogRepository catalog = const LocalCatalog(),
  // ignore: avoid_annotating_with_dynamic
  List extraOverrides = const [],
  bool settle = true,
}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final store = LocalState(InMemoryStorage());
  await store.restore();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localStateProvider.overrideWithValue(store),
        catalogProvider.overrideWithValue(catalog),
        if (!extraOverrides.any(
          (override) => override.origin == chatRepositoryProvider,
        ))
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
        ...extraOverrides,
      ],
      child: DollsApp(modules: modules, initialLocation: initialLocation),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
    final weeklyTopClose = find.byKey(const ValueKey('weekly-top-close'));
    if (weeklyTopClose.evaluate().isNotEmpty) {
      await tester.tap(weeklyTopClose);
      await tester.pumpAndSettle();
    }
  } else {
    await tester.pump();
  }
}
