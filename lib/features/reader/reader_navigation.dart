import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog.dart';
import '../../core/widgets.dart';
import 'reader_routes.dart';

/// Opens [chapter] in the Reader, or the access sheet when it is locked.
void openReader(
  BuildContext context,
  MangaDetailData manga,
  ChapterSummary chapter, {
  bool start = false,
  bool offline = false,
}) {
  if (!chapter.readable) {
    accessSheet(context);
    return;
  }
  context.push(
    ReaderRoutes.location(
      manga.id,
      chapter.id,
      start: start,
      offline: offline,
      returnTo: GoRouterState.of(context).uri.toString(),
    ),
  );
}
