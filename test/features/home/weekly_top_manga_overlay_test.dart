import 'package:dollsmanga_mobile_app/features/home/data/mock_ranking.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/weekly_top_manga_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> mount(
    WidgetTester tester,
    ValueChanged<String?> selected,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final result = await showDialog<String>(
                    context: context,
                    builder: (_) => MediaQuery(
                      data: const MediaQueryData(
                        size: Size(390, 844),
                        disableAnimations: true,
                      ),
                      child: WeeklyTopMangaOverlay(
                        items: MockRanking.week.take(3).toList(),
                      ),
                    ),
                  );
                  selected(result);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weekly-top-next')), findsNothing);
    expect(find.byKey(const ValueKey('weekly-top-close')), findsOneWidget);
  }

  testWidgets('cover reports its own manga after advancing', (tester) async {
    String? selected;
    await mount(tester, (id) => selected = id);
    for (var i = 0; i < 2; i++) {
      await tester.drag(
        find.byKey(const ValueKey('weekly-top-front-card')),
        const Offset(-100, 0),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('weekly-top-front-card')));
    await tester.pumpAndSettle();
    expect(selected, MockRanking.week[2].id);
  });

  testWidgets('advancing past the third manga dismisses the popup', (
    tester,
  ) async {
    var dismissed = false;
    await mount(tester, (id) {
      dismissed = true;
      expect(id, isNull);
    });
    for (var i = 0; i < 3; i++) {
      await tester.drag(
        find.byKey(const ValueKey('weekly-top-front-card')),
        const Offset(100, 0),
      );
      await tester.pumpAndSettle();
    }
    expect(dismissed, isTrue);
    expect(find.byType(WeeklyTopMangaOverlay), findsNothing);
  });
}
