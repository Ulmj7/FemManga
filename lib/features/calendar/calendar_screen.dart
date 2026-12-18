import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/network/api_failure.dart';
import '../../core/widgets.dart';
import '../../core/widgets/catalog_auto_refresh.dart';
import '../manga_detail/manga_detail_routes.dart';
import '../reader/reader_routes.dart';
import 'application/schedule_providers.dart';
import 'calendar_routes.dart';
import 'domain/schedule.dart';
import 'widgets/calendar_filter_bars.dart';
import 'widgets/manhwa_tile.dart';

export 'calendar_routes.dart' show CalendarSection;

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key, this.section = CalendarSection.all});

  final CalendarSection section;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  static const _weekdays = [
    'Даваа',
    'Мягмар',
    'Лхагва',
    'Пүрэв',
    'Баасан',
    'Бямба',
    'Ням',
  ];

  late CalendarSection _section = widget.section;
  final _scroll = ScrollController();

  /// The selected day chip, counted from 1: a weekday (Monday is 1) in the
  /// bundled demo, the n-th date of the schedule when it comes from the API.
  int _day = DateTime.monday;

  @override
  void didUpdateWidget(CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section && _section != widget.section) {
      _section = widget.section;
      _resetScroll();
    }
  }

  void _resetScroll() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _selectSection(CalendarSection value) {
    if (_section == value) return;
    setState(() => _section = value);
    _resetScroll();
    context.replace(CalendarRoutes.location(value));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<_Entry> _entries(CatalogRepository catalog) {
    if (_section == CalendarSection.latestChapters) {
      return [
        for (final row in catalog.home.latestChapters)
          if (catalog.find(row.id) case final manga?)
            _Entry(
              row.chapterId == null
                  ? 'calendar-manga-${row.id}'
                  : 'calendar-episode-${row.chapterId}',
              manga,
              caption: row.chapterLabel,
              chapterId: row.chapterId,
            ),
      ];
    }
    final manga = switch (_section) {
      CalendarSection.schedule => [
        for (final item in catalog.manga)
          if (item.nextRelease?.weekday == _day) item,
      ],
      CalendarSection.recommended => _resolve(
        catalog,
        catalog.home.recommendations.map((item) => item.id),
      ),
      CalendarSection.newReleases => _resolve(
        catalog,
        catalog.home.newReleases.map((item) => item.id),
      ),
      CalendarSection.completed => _resolve(
        catalog,
        catalog.home.completed.map((item) => item.id),
      ),
      _ => catalog.manga,
    };
    return [
      for (final item in manga) _Entry('calendar-manga-${item.id}', item),
    ];
  }

  /// Weekday and `MM-DD`; the date is the server's, never the device's.
  String _dayLabel(DateTime date) =>
      '${_weekdays[date.weekday - 1]} '
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _reload() async {
    if (!ref.read(scheduleProvider).isLoading) {
      ref.invalidate(scheduleProvider);
    }
    try {
      await ref.read(scheduleProvider.future);
    } catch (_) {
      // The error state below already shows it.
    }
  }

  Widget _scheduleStatus(AsyncValue<List<ScheduleDay>> remote) =>
      remote.isLoading
      ? Center(
          child: Semantics(
            liveRegion: true,
            label: 'Хуваарь ачаалж байна',
            child: const CircularProgressIndicator(),
          ),
        )
      : EmptyState(
          'Хуваарь ачаалж чадсангүй',
          ApiFailure.from(
            remote.error!,
            messages: ApiMessages.schedule,
          ).message,
          icon: Icons.cloud_off_rounded,
          action: OutlinedButton(
            onPressed: () => ref.invalidate(scheduleProvider),
            child: const Text('Дахин оролдох'),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    // The live API owns the schedule; without it (the bundled demo) the weekday
    // filter groups `Manga.nextRelease` instead.
    final remote =
        _section == CalendarSection.schedule &&
            ref.watch(scheduleRepositoryProvider) != null
        ? ref.watch(scheduleProvider)
        : null;
    // Data stays up while it reloads, and a failure replaces it.
    final days = remote == null || remote.hasError ? null : remote.value;
    // A reloaded schedule can be shorter than the chip chosen before it.
    final selected = days == null
        ? _day
        : math.max(1, math.min(_day, days.length));
    final scheduled = days == null || days.isEmpty ? null : days[selected - 1];
    final entries = days != null
        ? [
            for (final row in scheduled?.items ?? const <ScheduleItem>[])
              _Entry.scheduled(row),
          ]
        : remote == null
        ? _entries(catalog)
        : const <_Entry>[];
    final weekday = scheduled?.date.weekday ?? selected;
    final showCaption =
        _section == CalendarSection.schedule ||
        _section == CalendarSection.latestChapters;

    final view = Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          // Only the live schedule has something to reload.
          notificationPredicate: remote == null
              ? (_) => false
              : defaultScrollNotificationPredicate,
          onRefresh: _reload,
          child: CustomScrollView(
            key: const PageStorageKey('calendar-scroll'),
            controller: _scroll,
            physics: remote == null
                ? null
                : const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                // The button rows pad themselves, so they can scroll to the
                // screen's edge instead of being cut 16dp short of it.
                child: Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Манхва жагсаалт',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      CalendarSectionBar(
                        selected: _section,
                        onSelected: _selectSection,
                      ),
                      if (_section == CalendarSection.schedule &&
                          (remote == null || days != null)) ...[
                        const SizedBox(height: 12),
                        WeekdayBar(
                          selected: selected,
                          weekdays: days == null
                              ? _weekdays
                              : [for (final day in days) _dayLabel(day.date)],
                          onSelected: (value) {
                            setState(() => _day = value);
                            _resetScroll();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (remote != null && days == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _scheduleStatus(remote),
                )
              else if (entries.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    _section == CalendarSection.schedule
                        ? '${_weekdays[weekday - 1]} гарагт хуваарь алга'
                        : 'Манхва олдсонгүй',
                    _section == CalendarSection.schedule
                        ? 'Өөр ${days == null ? 'гарагийг' : 'өдрийг'} сонгоно уу.'
                        : 'Энэ хэсэгт манхва нэмэгдээгүй байна.',
                    icon: _section == CalendarSection.schedule
                        ? Icons.calendar_month_rounded
                        : Icons.auto_stories_outlined,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) => SliverGrid.builder(
                      key: const ValueKey('manhwa-grid'),
                      itemCount: entries.length,
                      gridDelegate: ManhwaTile.gridDelegate(
                        context,
                        constraints,
                        showRelease: showCaption,
                      ),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return GestureDetector(
                          key: ValueKey(entry.key),
                          // An announced series is not published: there is no
                          // detail to open.
                          onTap: entry.soon
                              ? null
                              : () => context.push(
                                  entry.chapterId != null
                                      ? ReaderRoutes.location(
                                          entry.manga.id,
                                          entry.chapterId!,
                                          returnTo: CalendarRoutes.location(
                                            _section,
                                          ),
                                        )
                                      : Uri.parse(
                                              MangaDetailRoutes.location(
                                                CalendarRoutes.calendar,
                                                entry.manga.id,
                                              ),
                                            )
                                            .replace(
                                              queryParameters: {
                                                'section': _section.name,
                                              },
                                            )
                                            .toString(),
                                ),
                          child: ManhwaTile(
                            entry.manga,
                            showRelease: showCaption,
                            caption: entry.caption,
                            adult: entry.adult,
                            soon: entry.soon,
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return remote != null && ref.watch(catalogAutoRefreshProvider)
        ? CatalogAutoRefresh(onRefresh: _reload, child: view)
        : view;
  }
}

/// One grid tile: a catalog manga, latest chapter or live schedule row.
class _Entry {
  const _Entry(
    this.key,
    this.manga, {
    this.caption,
    this.chapterId,
    this.adult = false,
    this.soon = false,
  });

  /// A schedule row becomes a tile of its series. The key is the row's, not the
  /// series', because one series can be scheduled more than once a day.
  factory _Entry.scheduled(ScheduleItem row) {
    final thumbnail = row.series.thumbnail;
    return _Entry(
      'calendar-schedule-${row.id}',
      MangaDetailData(
        id: row.series.id,
        title: row.series.title,
        cover: thumbnail == null ? null : MediaRef(thumbnail, asset: false),
      ),
      caption: row.description,
      adult: row.series.isAdult,
      soon: !row.series.isAvailable,
    );
  }

  final String key;
  final MangaDetailData manga;

  /// Replaces the release date under the title: the schedule's description.
  final String? caption;
  final String? chapterId;
  final bool adult, soon;
}

List<MangaDetailData> _resolve(
  CatalogRepository catalog,
  Iterable<String> ids,
) => ids.map(catalog.find).whereType<MangaDetailData>().toList(growable: false);
