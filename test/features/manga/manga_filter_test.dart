import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final manga = MockMangaRepository.items;

  test('status filters distinguish completed, incomplete, and ongoing', () {
    expect(
      manga
          .where(const MangaFilter(status: MangaStatusFilter.completed).matches)
          .length,
      4,
    );
    expect(
      manga
          .where(
            const MangaFilter(status: MangaStatusFilter.incomplete).matches,
          )
          .length,
      3,
    );
    expect(
      manga
          .where(const MangaFilter(status: MangaStatusFilter.ongoing).matches)
          .length,
      8,
    );
  });

  test('query and selected genres combine with status filters', () {
    const filter = MangaFilter(
      query: '  ГҮНТНИЙ  ',
      status: MangaStatusFilter.ongoing,
      genres: {MangaGenre.fantasy, MangaGenre.romance},
    );

    expect(manga.where(filter.matches).map((item) => item.id), [
      'moonlit-heir',
    ]);
  });

  test('multiple genres require every selected genre', () {
    const filter = MangaFilter(
      genres: {MangaGenre.fantasy, MangaGenre.romance},
    );

    expect(manga.where(filter.matches).length, 2);
  });
}
