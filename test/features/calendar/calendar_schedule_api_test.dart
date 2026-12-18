import 'dart:async';

import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/calendar/application/schedule_providers.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_routes.dart';
import 'package:dollsmanga_mobile_app/features/calendar/domain/schedule.dart';
import 'package:dollsmanga_mobile_app/features/calendar/domain/schedule_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

const _seriesA = '11111111-1111-4111-8111-111111111111';
const _seriesB = '22222222-2222-4222-8222-222222222222';
const _seriesC = '33333333-3333-4333-8333-333333333333';

class _FakeSchedule implements ScheduleRepository {
  _FakeSchedule(this.respond);
  final Future<List<ScheduleDay>> Function(int call) respond;
  final requested = <int>[];

  int get calls => requested.length;

  @override
  Future<List<ScheduleDay>> fetch({int days = minScheduleDays}) {
    requested.add(days);
    return respond(requested.length);
  }
}

ScheduleItem _item(
  String id, {
  String series = _seriesA,
  String title = 'Манга',
  String? description,
  bool adult = false,
  bool available = true,
}) => ScheduleItem(
  id: id,
  description: description,
  series: ScheduleSeries(
    id: series,
    title: title,
    isAdult: adult,
    isAvailable: available,
  ),
);

/// Seven days from Sunday 2026-10-25, the dates the live server returned.
List<ScheduleDay> _week([Map<int, List<ScheduleItem>> items = const {}]) => [
  for (var i = 0; i < 7; i++)
    ScheduleDay(DateTime.utc(2026, 10, 25 + i), items[i] ?? const []),
];

Future<_FakeSchedule> _open(
  WidgetTester tester,
  Future<List<ScheduleDay>> Function(int call) respond, {
  bool settle = true,
  bool live = false,
}) async {
  final fake = _FakeSchedule(respond);
  await pumpDollsApp(
    tester,
    initialLocation: CalendarRoutes.location(CalendarSection.schedule),
    extraOverrides: [
      scheduleRepositoryProvider.overrideWithValue(fake),
      if (live) catalogAutoRefreshProvider.overrideWithValue(true),
    ],
    settle: settle,
  );
  return fake;
}

Finder _tile(String id) => find.byKey(ValueKey('calendar-schedule-$id'));

int _count(WidgetTester tester) => tester
    .widget<SliverGrid>(find.byKey(const ValueKey('manhwa-grid')))
    .delegate
    .estimatedChildCount!;

void main() {
  testWidgets('an open LAN schedule refreshes published and removed releases', (
    tester,
  ) async {
    var schedule = _week();
    final fake = await _open(tester, (_) async => schedule, live: true);
    expect(fake.requested, everyElement(30));
    expect(_tile('upcoming'), findsNothing);

    schedule = _week({
      0: [_item('upcoming', description: 'Next chapter')],
    });
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(_tile('upcoming'), findsOneWidget);
    expect(find.text('Next chapter'), findsOneWidget);

    schedule = _week();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(_tile('upcoming'), findsNothing);
  });

  testWidgets('shows the API days as weekday and MM-DD, in server order', (
    tester,
  ) async {
    final fake = await _open(
      tester,
      (_) async => _week({
        0: [
          _item('row-b', title: 'Бета', description: '3-р бүлэг'),
          _item('row-a', title: 'Альфа', description: '15–17-р бүлэг'),
        ],
      }),
    );
    expect(fake.requested, [7]);
    for (final label in [
      'Ням 10-25',
      'Даваа 10-26',
      'Мягмар 10-27',
      'Лхагва 10-28',
      'Пүрэв 10-29',
      'Баасан 10-30',
      'Бямба 10-31',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(_count(tester), 2);
    // The response has no sortOrder to sort by, so the order must survive.
    expect(
      tester.getTopLeft(_tile('row-b')).dx,
      lessThan(tester.getTopLeft(_tile('row-a')).dx),
    );
    expect(
      find.descendant(of: _tile('row-a'), matching: find.text('15–17-р бүлэг')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('another date shows its rows, or says the day is empty', (
    tester,
  ) async {
    await _open(
      tester,
      (_) async => _week({
        0: [_item('today')],
        2: [_item('later', title: 'Хоёр хоногийн дараа')],
      }),
    );
    expect(find.text('Хоёр хоногийн дараа'), findsNothing);
    await tester.tap(find.text('Мягмар 10-27'));
    await tester.pumpAndSettle();
    expect(find.text('Хоёр хоногийн дараа'), findsOneWidget);
    expect(_tile('today'), findsNothing);
    await tester.tap(find.text('Даваа 10-26'));
    await tester.pumpAndSettle();
    expect(find.text('Даваа гарагт хуваарь алга'), findsOneWidget);
    expect(find.text('Өөр өдрийг сонгоно уу.'), findsOneWidget);
    expect(find.byKey(const ValueKey('manhwa-grid')), findsNothing);
  });

  testWidgets('an announced series is marked and cannot be opened', (
    tester,
  ) async {
    await _open(
      tester,
      (_) async => _week({
        0: [
          _item('soon', series: _seriesB, title: 'Удахгүй', available: false),
          _item('open', series: _seriesA, title: 'Нээлттэй'),
          _item('adult', series: _seriesC, title: 'Насанд хүрэгч', adult: true),
        ],
      }),
    );
    expect(
      find.descendant(of: _tile('soon'), matching: find.text('Тун удахгүй')),
      findsOneWidget,
    );
    expect(find.text('Тун удахгүй'), findsOneWidget);
    expect(
      find.descendant(of: _tile('adult'), matching: find.text('18+')),
      findsOneWidget,
    );
    expect(find.text('18+'), findsOneWidget);

    await tester.tap(_tile('soon'));
    await tester.pumpAndSettle();
    expect(find.byType(MangaDetailScreen), findsNothing);

    await tester.tap(_tile('open'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MangaDetailScreen>(find.byType(MangaDetailScreen)).id,
      _seriesA,
    );
  });

  testWidgets('a series can be on the schedule twice in one day', (
    tester,
  ) async {
    await _open(
      tester,
      (_) async => _week({
        0: [
          _item('first', description: '1-р бүлэг'),
          _item('second', description: '2-р бүлэг'),
        ],
      }),
    );
    expect(_count(tester), 2);
    expect(_tile('first'), findsOneWidget);
    expect(_tile('second'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('waits with a spinner, then shows the schedule', (tester) async {
    final pending = Completer<List<ScheduleDay>>();
    await _open(tester, (_) => pending.future, settle: false);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Ням 10-25'), findsNothing);
    pending.complete(
      _week({
        0: [_item('row')],
      }),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(_tile('row'), findsOneWidget);
  });

  testWidgets('a failure shows the server text and retry loads again', (
    tester,
  ) async {
    final retry = Completer<List<ScheduleDay>>();
    final fake = await _open(
      tester,
      (call) => call == 1
          ? Future.error(
              const ApiFailure('Сервер түр ажиллахгүй.', statusCode: 503),
            )
          : retry.future,
    );
    expect(find.text('Хуваарь ачаалж чадсангүй'), findsOneWidget);
    expect(find.text('Сервер түр ажиллахгүй.'), findsOneWidget);
    // Nothing to pick from while there is no schedule.
    expect(find.text('Ням 10-25'), findsNothing);

    await tester.tap(find.text('Дахин оролдох'));
    await tester.pump();
    // The old error must not stay up while the retry is in flight.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Хуваарь ачаалж чадсангүй'), findsNothing);

    retry.complete(
      _week({
        0: [_item('row')],
      }),
    );
    await tester.pumpAndSettle();
    expect(fake.calls, 2);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(_tile('row'), findsOneWidget);
  });

  testWidgets('Riverpod does not retry a failure on its own', (tester) async {
    final fake = await _open(
      tester,
      (_) => Future.error(const ApiFailure('Хэт олон хүсэлт', statusCode: 429)),
    );
    await tester.pump(const Duration(minutes: 1));
    expect(fake.calls, 1);
  });

  testWidgets('pull to refresh asks the server again', (tester) async {
    final fake = await _open(
      tester,
      (call) async => _week({
        0: [_item(call == 1 ? 'old' : 'new')],
      }),
    );
    expect(_tile('old'), findsOneWidget);
    await tester.fling(
      find.byKey(const PageStorageKey('calendar-scroll')),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(fake.calls, 2);
    expect(_tile('old'), findsNothing);
    expect(_tile('new'), findsOneWidget);
  });

  testWidgets('coming back to the schedule loads it again', (tester) async {
    final fake = await _open(tester, (_) async => _week());
    expect(fake.calls, 1);
    await tester.tap(find.text('Бүгд'));
    await tester.pumpAndSettle();
    expect(fake.calls, 1);
    await tester.tap(find.text('Хувиарь'));
    await tester.pumpAndSettle();
    expect(fake.calls, 2);
  });

  testWidgets('a shorter schedule after a reload keeps a valid chip', (
    tester,
  ) async {
    await _open(
      tester,
      (call) async => call == 1 ? _week() : _week().take(3).toList(),
    );
    await tester.ensureVisible(find.text('Бямба 10-31'));
    await tester.tap(find.text('Бямба 10-31'));
    await tester.pumpAndSettle();
    expect(find.text('Бямба гарагт хуваарь алга'), findsOneWidget);
    await tester.fling(
      find.byKey(const PageStorageKey('calendar-scroll')),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    // Three days are left, so the chosen seventh chip becomes the third.
    expect(find.text('Бямба 10-31'), findsNothing);
    expect(find.text('Мягмар 10-27'), findsOneWidget);
    expect(find.text('Мягмар гарагт хуваарь алга'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 768.0]) {
    testWidgets('long schedule text fits at $width with text 2.0', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(
        tester,
        (_) async => _week({
          0: [
            _item(
              'long',
              title: 'Маш урт нэртэй манга бөгөөд хоёр мөрөнд багтахгүй',
              description: '15–17-р бүлэг нэгэн зэрэг шинээр нийтлэгдэнэ',
              adult: true,
              available: false,
            ),
          ],
        }),
      );
      final tile = _tile('long');
      final bounds = tester.getRect(tile);
      for (final text
          in find
              .descendant(of: tile, matching: find.byType(Text))
              .evaluate()) {
        expect(
          tester
              .getRect(find.byElementPredicate((element) => element == text))
              .bottom,
          lessThanOrEqualTo(bounds.bottom + .01),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
