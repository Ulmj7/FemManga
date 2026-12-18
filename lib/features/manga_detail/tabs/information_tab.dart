import 'package:flutter/material.dart';

import '../../../core/catalog.dart';
import '../../../core/theme/manga_detail_theme.dart';
import '../widgets/featured_video_card.dart';

/// "Мэдээлэл" tab: author, status, genres and other metadata.
class InformationTab extends StatelessWidget {
  const InformationTab({super.key, required this.manga, required this.palette});

  final MangaDetailData manga;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) {
    final team = <(String, String?)>[
      ('Зохиолч', manga.author),
      ('Зураг', manga.artist),
      ('Орчуулагч', manga.translator),
      ('Редактор', manga.editor),
      ('Өрөгч', manga.typesetter),
      ('Нийтлэгч', manga.publisher),
    ].where((entry) => entry.$2?.trim().isNotEmpty == true).toList();
    final facts = <(String, String?)>[
      ('Төлөв', manga.status),
      ('Унших эрх', manga.accessLabel),
      ('Гарах хуваарь', manga.releaseSchedule),
    ].where((entry) => entry.$2?.trim().isNotEmpty == true).toList();
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        label,
        style: TextStyle(
          color: palette.textOn(palette.background, opacity: .55),
          fontSize: 12,
          height: 1.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Divider(
        height: 1,
        color: palette.foreground.withValues(alpha: .1),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 32,
            runSpacing: 18,
            children: [
              for (final statistic in <(String, String)>[
                ('Бүлэг', '${manga.chapters.length}'),
                if (manga.views?.trim().isNotEmpty == true)
                  ('Үзэлт', manga.views!),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      statistic.$2,
                      style: TextStyle(
                        color: palette.foreground,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statistic.$1,
                      style: TextStyle(
                        color: palette.textOn(palette.background, opacity: .55),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          divider(),
          heading('Товч агуулга'),
          Text(
            manga.description?.trim().isNotEmpty == true
                ? manga.description!
                : 'Тайлбар оруулаагүй байна.',
            style: TextStyle(
              color: palette.textOn(palette.background, opacity: .82),
              fontSize: 14,
              height: 1.75,
            ),
          ),
          if (manga.genres.isNotEmpty) ...[
            divider(),
            heading('Жанр'),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final genre in manga.genres.toSet())
                  Text(
                    genre,
                    style: TextStyle(
                      color: palette.textOn(palette.background),
                      fontSize: 13,
                      height: 1.6,
                    ),
                  ),
              ],
            ),
          ],
          if (facts.isNotEmpty) ...[
            divider(),
            heading('Цувралын дэлгэрэнгүй'),
            for (final fact in facts) _InfoRow(fact.$1, fact.$2, palette),
          ],
          if (team.isNotEmpty) ...[
            divider(),
            heading('Бүтээлийн баг'),
            for (final member in team) _InfoRow(member.$1, member.$2, palette),
          ],
          if (manga.informationKeywords.isNotEmpty) ...[
            divider(),
            heading('Түлхүүр үг'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final keyword in manga.informationKeywords)
                  _InformationKeyword(keyword: keyword, palette: palette),
              ],
            ),
          ],
          if (manga.featuredVideo case final video?) ...[
            const SizedBox(height: 24),
            FeaturedVideoCard(video: video, palette: palette),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, this.palette);

  final String label;
  final String? value;
  final MangaDetailPalette palette;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              color: palette.textOn(palette.background, opacity: .48),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value ?? 'Мэдээлэл оруулаагүй',
            style: TextStyle(
              color: palette.foreground,
              fontSize: 13,
              height: 1.6,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _InformationKeyword extends StatelessWidget {
  const _InformationKeyword({required this.keyword, required this.palette});

  final String keyword;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: palette.foreground.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: palette.foreground.withValues(alpha: .06)),
    ),
    child: Text(
      '#$keyword',
      style: TextStyle(
        color: palette.textOn(palette.background, opacity: .82),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

// Kept for compact status labels used by the detail variants.
// ignore: unused_element
