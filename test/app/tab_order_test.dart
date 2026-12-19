import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/core/router/app_module.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_module.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_screen.dart';
import 'package:dollsmanga_mobile_app/features/chat/chat_module.dart';
import 'package:dollsmanga_mobile_app/features/hi/hi_module.dart';
import 'package:dollsmanga_mobile_app/features/home/home_module.dart';
import 'package:dollsmanga_mobile_app/features/rank/rank_module.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_module.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_dolls_app.dart';

/// The same app with a different bottom-bar list, the way a developer
/// would edit `AppModules.tabs`.
class _Tabs extends AppModules {
  const _Tabs(this.list);

  final List<TabModule> Function() list;

  @override
  List<TabModule> get tabs => list();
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

  testWidgets('swapping two lines swaps their icons and their screens', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      modules: _Tabs(
        () => [homeModule, reelsModule, calendarModule, rankModule, chatModule],
      ),
    );
    expect(_tabLabels(tester), ['Нүүр', 'Reel', 'Календарь', 'Rank', 'Чат']);

    await tester.tap(find.byTooltip('Reel'));
    await tester.pumpAndSettle();
    expect(find.byType(ReelsScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Календарь'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
  });

  testWidgets('adding a line adds the icon, which opens its screen', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      modules: _Tabs(
        () => [
          homeModule,
          hiModule,
          calendarModule,
          reelsModule,
          rankModule,
          chatModule,
        ],
      ),
    );
    expect(_tabLabels(tester), [
      'Нүүр',
      'Hi',
      'Календарь',
      'Reel',
      'Rank',
      'Чат',
    ]);

    await tester.tap(find.byTooltip('Hi'));
    await tester.pumpAndSettle();
    // The Hi screen is open and its icon is the selected one.
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Hi' && w.style?.fontSize == 40,
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.waving_hand_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
