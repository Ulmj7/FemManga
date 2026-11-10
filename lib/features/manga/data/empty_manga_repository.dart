import '../domain/manga.dart';
import '../domain/manga_repository.dart';

/// Used when mock data is switched off and no API repository exists yet.
class EmptyMangaRepository implements MangaRepository {
  const EmptyMangaRepository();

  @override
  Future<List<Manga>> fetchAll() async => const [];
}
