import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/core/router/app_module.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_screen.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_dolls_app.dart';

/// Same app, but with two tabs swapped in the list.
class _SwappedTabs extends AppModules {
  const _SwappedTabs();

  @override
  List<TabModule> get tabs {
    final tabs = super.tabs;
    final calendar = tabs[1];
    tabs[1] = tabs[2];
    tabs[2] = calendar;
    return tabs;
  }
}

List<String> _tabLabels(WidgetTester tester) {
  final bar = find.byKey(const ValueKey('floating-tab-bar'));
  final tooltips = tester.widgetList<Tooltip>(
    find.descendant(of: bar, matching: find.byType(Tooltip)),
  );
  final positions = {
    for (final tooltip in tooltips)
      tooltip.message!: tester.getCenter(find.byTooltip(tooltip.message!)).dx,
  };
  return positions.keys.toList()
    ..sort((a, b) => positions[a]!.compareTo(positions[b]!));
}

void main() {
  testWidgets('tab bar follows the order of AppModules.tabs', (tester) async {
    await pumpDollsApp(tester);
    expect(_tabLabels(tester), ['Нүүр', 'Календарь', 'Reel', 'Rank', 'Чат']);
  });

  testWidgets('swapping two tabs swaps their icons and their screens', (
    tester,
  ) async {
    await pumpDollsApp(tester, modules: const _SwappedTabs());
    expect(_tabLabels(tester), ['Нүүр', 'Reel', 'Календарь', 'Rank', 'Чат']);

    await tester.tap(find.byTooltip('Reel'));
    await tester.pumpAndSettle();
    expect(find.byType(ReelsScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Календарь'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
  });
}
