abstract final class MangaDetailRoutes {
  /// Nested under every tab so Detail belongs to its originating branch.
  static const segment = 'manga/:id';

  static String location(
    String tabPath,
    String id, {
    String? heroTag,
    bool comments = false,
  }) {
    final path = '$tabPath/manga/${Uri.encodeComponent(id)}';
    final query = <String, String>{
      'hero': ?heroTag,
      if (comments) 'tab': 'comments',
    };
    return query.isEmpty
        ? path
        : Uri.parse(path).replace(queryParameters: query).toString();
  }
}
