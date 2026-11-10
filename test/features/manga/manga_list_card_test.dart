import 'package:dollsmanga_mobile_app/features/manga/domain/catalog_options.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/widgets/manga_list_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    int chapters = 0,
    double rating = 0,
    MangaStatus status = MangaStatus.ongoing,
    SeriesStatus? serverStatus,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MangaListCard(
            manga: Manga(
              id: 'id',
              title: 'Сарны манга',
              subtitle: 'Зохиогч',
              coverPath: '',
              status: status,
              serverStatus: serverStatus,
              genres: const {},
              chapterCount: chapters,
              rating: rating,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a card shows the chapter count and rating it really has', (
    tester,
  ) async {
    await pump(tester, chapters: 6, rating: 4.5);
    expect(find.text('6 бүлэг  ·  ★ 4.5'), findsOneWidget);
  });

  testWidgets('a card never prints a zero count or a zero rating', (
    tester,
  ) async {
    await pump(tester);
    expect(find.textContaining('бүлэг'), findsNothing);
    expect(find.textContaining('★'), findsNothing);
    await pump(tester, chapters: 3);
    expect(find.text('3 бүлэг'), findsOneWidget);
  });

  testWidgets('a backend status the enum cannot name keeps its own name', (
    tester,
  ) async {
    // From api-dev: four of its six statuses fall into the enum's "incomplete".
    await pump(
      tester,
      status: MangaStatus.incomplete,
      serverStatus: const SeriesStatus(
        id: 'status-dropped',
        name: 'Зогссон',
        color: '#555B5F',
        sortOrder: 4,
        isDefault: false,
        isCompleted: false,
      ),
    );
    expect(find.text('Зогссон'), findsOneWidget);
    expect(find.text('Дуусаагүй'), findsNothing);
    await pump(tester, status: MangaStatus.incomplete);
    expect(find.text('Дуусаагүй'), findsOneWidget);
  });
}
