import '../domain/manga.dart';
import '../domain/manga_filter.dart';

extension MangaStatusLabel on MangaStatus {
  String get label => switch (this) {
    MangaStatus.completed => 'Дууссан',
    MangaStatus.incomplete => 'Дуусаагүй',
    MangaStatus.ongoing => 'Үргэлжилж буй',
    MangaStatus.hiatus => 'Түр зогссон',
  };
}

extension MangaStatusFilterLabel on MangaStatusFilter {
  String get label => switch (this) {
    MangaStatusFilter.all => 'Бүгд',
    MangaStatusFilter.completed => 'Дууссан',
    MangaStatusFilter.incomplete => 'Дуусаагүй',
    MangaStatusFilter.ongoing => 'Үргэлжилж буй',
  };
}

extension MangaGenreLabel on MangaGenre {
  String get label => switch (this) {
    MangaGenre.fantasy => 'Уран зөгнөлт',
    MangaGenre.romance => 'Хайр дурлал',
    MangaGenre.action => 'Тулаан',
    MangaGenre.drama => 'Драм',
    MangaGenre.adventure => 'Адал явдал',
    MangaGenre.mystery => 'Нууцлаг',
    MangaGenre.historical => 'Түүхэн',
    MangaGenre.comedy => 'Инээдмийн',
    MangaGenre.school => 'Сургуулийн',
  };
}
