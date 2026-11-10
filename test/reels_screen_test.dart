import 'package:dollsmanga_mobile_app/app/catalog/manga_catalog_bridge.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/media/media_player.dart';
import 'package:dollsmanga_mobile_app/core/router/active_tab.dart';
import 'package:dollsmanga_mobile_app/core/router/floating_tab_layout.dart';
import 'package:dollsmanga_mobile_app/core/widgets/app_svg_icon.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_screen.dart';
import 'package:dollsmanga_mobile_app/features/reels/presentation/reel_footer_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/fake_video_player_platform.dart';

class _MemoryStorage implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
}

void main() {
  test('media options preserve defaults for other screens', () {
    const preview = MediaPreview(media: MediaRef('test.mp4'));
    expect(preview.looping, isFalse);
    expect(preview.showMuteControl, isTrue);
    expect(preview.showPlaybackProgress, isFalse);
    expect(preview.playbackProgressOverlayBottom, isNull);
  });

  for (final size in [
    const Size(360, 568),
    const Size(360, 844),
    const Size(390, 844),
    const Size(768, 844),
    const Size(1024, 844),
  ]) {
    testWidgets(
      'full-canvas reel, borderless source and detail at $size with large text',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final previousTab = activeTabLocation.value;
        // Keep native playback inactive: these assertions cover UI and navigation.
        activeTabLocation.value = '/home';
        addTearDown(() => activeTabLocation.value = previousTab);
        final store = LocalState(_MemoryStorage());
        store.toggleSaved('time-whisper');
        final savedAt = store.saved['time-whisper'];
        final router = GoRouter(
          initialLocation: '/reels',
          routes: [
            GoRoute(
              path: '/reels',
              builder: (_, _) => const ReelsScreen(),
              routes: [
                GoRoute(
                  path: 'manga/:id',
                  builder: (_, state) => Scaffold(
                    body: Text('Detail ${state.pathParameters['id']}'),
                  ),
                ),
              ],
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              catalogProvider.overrideWithValue(
                catalogFromManga(MockMangaRepository.items),
              ),
              localStateProvider.overrideWithValue(store),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final heart = find.byKey(const ValueKey('reel-like-farewell-eri'));
        final sound = find.byKey(const ValueKey('reel-sound-farewell-eri'));
        final save = find.byKey(const ValueKey('reel-save-farewell-eri'));
        expect(save, findsNothing);
        if (size.height < 600) {
          expect(
            tester.getTopLeft(heart).dx,
            lessThan(tester.getTopLeft(sound).dx),
          );
          expect(tester.getTopLeft(heart).dy, tester.getTopLeft(sound).dy);
        } else {
          expect(tester.getRect(sound).top - tester.getRect(heart).bottom, 12);
          expect(tester.getTopLeft(heart).dx, tester.getTopLeft(sound).dx);
        }
        expect(
          find.byKey(const ValueKey('reel-share-farewell-eri')),
          findsNothing,
        );
        final heartButton = tester.widget<IconButton>(heart);
        expect(
          (heartButton.icon as AppSvgIcon).asset,
          AppIconAssets.heartOutline,
        );
        expect(
          (heartButton.selectedIcon as AppSvgIcon).asset,
          AppIconAssets.heartFilled,
        );
        expect(
          (heartButton.selectedIcon as AppSvgIcon).color,
          const Color(0xFFFB7185),
        );
        expect(find.byKey(const ValueKey('reel-muted-icon')), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is AppSvgIcon &&
                widget.asset == AppIconAssets.volumeHigh,
          ),
          findsOneWidget,
        );
        expect(tester.getSize(heart), const Size(48, 48));
        expect(tester.getSize(sound), const Size(48, 48));
        final title = find.byKey(const ValueKey('reel-title-farewell-eri'));
        expect(tester.widget<Text>(title).style?.fontSize, 18);
        expect(tester.widget<Text>(title).style?.fontWeight, FontWeight.w700);
        expect(tester.widget<Text>(title).maxLines, 2);
        expect(
          tester.widget<Text>(title).data,
          catalogFromManga(MockMangaRepository.items)
              .find('time-whisper')!
              .title,
        );
        final read = find.byKey(const ValueKey('reel-read-farewell-eri'));
        expect(tester.widget<InkWell>(read).onTap, isNotNull);
        expect(find.descendant(of: read, matching: title), findsOneWidget);
        final card = find.byKey(
          const ValueKey('reel-story-portal-farewell-eri'),
        );
        final viewport = find.byKey(
          const ValueKey('reel-video-viewport-farewell-eri'),
        );
        expect(
          tester.getSize(viewport),
          Size(size.width.clamp(0, 600).toDouble(), size.height),
        );
        expect(
          tester.getCenter(viewport),
          Offset(size.width / 2, size.height / 2),
        );
        final backdrop = find.byKey(
          const ValueKey('reel-cover-backdrop-farewell-eri'),
        );
        expect(
          tester.getSize(backdrop).height,
          closeTo((size.height * .42).clamp(0, 360), .01),
        );
        expect(tester.getRect(backdrop).top, 0);
        expect(
          find.descendant(of: backdrop, matching: find.byType(ImageFiltered)),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Opacity>(
                find.descendant(of: backdrop, matching: find.byType(Opacity)),
              )
              .opacity,
          .28,
        );
        final backgroundImage = tester.widget<Image>(
          find.descendant(of: backdrop, matching: find.byType(Image)),
        );
        final decodedImage = backgroundImage.image as ResizeImage;
        expect(decodedImage.width, 256);
        expect(decodedImage.height, 256);
        expect(decodedImage.policy, ResizeImagePolicy.fit);
        expect(
          find.descendant(
            of: backdrop,
            matching: find.byKey(const ValueKey('reel-backdrop-paint')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: viewport,
            matching: find.byKey(
              const ValueKey('reel-player-paint-farewell-eri'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(of: viewport, matching: find.byType(ImageFiltered)),
          findsNothing,
        );
        final sceneLayers = tester
            .widget<Stack>(
              find.ancestor(of: viewport, matching: find.byType(Stack)).first,
            )
            .children;
        final backdropIndex = sceneLayers.indexWhere(
          (widget) =>
              widget is Positioned &&
              widget.child.key ==
                  const ValueKey('reel-cover-backdrop-farewell-eri'),
        );
        final videoIndex = sceneLayers.indexWhere(
          (widget) =>
              widget is Positioned &&
              widget.child.key ==
                  const ValueKey('reel-video-viewport-farewell-eri'),
        );
        expect(backdropIndex, greaterThanOrEqualTo(0));
        expect(backdropIndex, lessThan(videoIndex));
        final header = find.byKey(const ValueKey('reel-header-farewell-eri'));
        final headerTitle = tester.widget<Text>(
          find.byKey(const ValueKey('reel-header-title-farewell-eri')),
        );
        expect(headerTitle.data, 'Танд зориулсан');
        expect(headerTitle.style?.fontSize, 16);
        expect(headerTitle.style?.fontWeight, FontWeight.w600);
        expect(headerTitle.maxLines, 1);
        expect(headerTitle.overflow, TextOverflow.ellipsis);
        expect(headerTitle.textAlign, TextAlign.center);
        expect(find.byIcon(Icons.play_circle_outline_rounded), findsNothing);
        expect(
          tester
              .getCenter(
                find.byKey(const ValueKey('reel-header-title-farewell-eri')),
              )
              .dx,
          closeTo(size.width / 2, .01),
        );
        expect(tester.getRect(header).top, 16);
        expect(tester.getSize(header).height, 48);
        expect(
          tester.getRect(header).bottom,
          lessThan(tester.getRect(card).top),
        );
        final sourceMaterial = tester.widget<Material>(
          find.ancestor(of: read, matching: find.byType(Material)).first,
        );
        expect(sourceMaterial.color, Colors.transparent);
        expect(sourceMaterial.elevation, 0);
        expect(tester.getSize(card).height, 185);
        expect(
          tester.getSize(find.byKey(const ValueKey('reel-cover-farewell-eri'))),
          const Size(64, 88),
        );
        final coverRect = tester.getRect(
          find.byKey(const ValueKey('reel-cover-farewell-eri')),
        );
        expect(
          coverRect.center.dy,
          closeTo(
            tester
                .getCenter(
                  find.byKey(const ValueKey('reel-story-copy-farewell-eri')),
                )
                .dy,
            .01,
          ),
        );
        final description = tester.widget<Text>(
          find.byKey(const ValueKey('reel-description-farewell-eri')),
        );
        expect(description.maxLines, 2);
        expect(description.overflow, TextOverflow.ellipsis);
        expect(description.style?.fontSize, 13);
        expect(description.style?.height, 1.4);
        expect(
          description.data,
          catalogFromManga(MockMangaRepository.items)
              .find('time-whisper')!
              .description!
              .trim()
              .replaceAll(RegExp(r'\s+'), ' '),
        );
        expect(
          find.byKey(const ValueKey('reel-metadata-farewell-eri')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: read,
            matching: find.byIcon(Icons.chevron_right_rounded),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: read, matching: find.byType(Divider)),
          findsNothing,
        );
        expect(find.text('ВИДЕОНЫ ЦААДАХ ТҮҮХ'), findsNothing);
        expect(find.text('Түүхийг нээх'), findsNothing);
        expect(find.text('Нэг мөчөөс бүтэн түүх рүү'), findsNothing);
        expect(find.text('Манга унших'), findsNothing);
        expect(
          find.byKey(const ValueKey('reel-caption-farewell-eri')),
          findsNothing,
        );
        final cardSemantics = tester
            .widget<Semantics>(
              find.ancestor(of: read, matching: find.byType(Semantics)).first,
            )
            .properties;
        expect(cardSemantics.button, isTrue);
        expect(cardSemantics.onTap, isNotNull);
        final cardTheme = Theme.of(tester.element(read));
        expect(cardTheme.colorScheme.primary, Colors.white);
        expect(cardTheme.colorScheme.secondary, Colors.white);
        for (final action in [heart, sound]) {
          expect(
            tester.getRect(action).overlaps(tester.getRect(card)),
            isFalse,
          );
        }
        final pageContext = tester.element(find.byType(ReelsScreen));
        expect(FloatingTabLayout.contentBottomInset(pageContext), 100);
        expect(tester.getRect(card).bottom, closeTo(size.height - 108, .01));
        final timeline = Rect.fromLTWH(
          tester.getRect(viewport).left,
          size.height - ReelFooterLayout.progressBottomInset(pageContext) - 24,
          tester.getSize(viewport).width,
          24,
        );
        expect(tester.getRect(card).bottom, closeTo(timeline.top, .01));
        for (final action in [heart, sound]) {
          expect(tester.getRect(action).overlaps(timeline), isFalse);
        }
        expect(tester.getSize(card).width, lessThanOrEqualTo(440));
        expect(tester.getCenter(card).dx, closeTo(size.width / 2, .01));
        expect(heartButton.style?.side?.resolve({}), BorderSide.none);
        expect(tester.getSize(find.byType(PageView)).width, size.width);
        final cinema = find.byWidgetPredicate(
          (widget) =>
              widget is ConstrainedBox && widget.constraints.maxWidth == 600,
        );
        expect(tester.getSize(cinema).width, size.width.clamp(0, 600));
        expect(find.byType(AppBar), findsNothing);
        expect(find.byTooltip('Дууг нээх'), findsOneWidget);
        await tester.tap(sound);
        await tester.pump();
        expect(find.byTooltip('Дууг хаах'), findsOneWidget);
        expect(find.byKey(const ValueKey('reel-audible-icon')), findsOneWidget);
        await tester.tap(heart);
        await tester.pump();
        expect(store.feature('reels.likes.v1')['farewell-eri'], isTrue);
        expect(tester.widget<IconButton>(heart).isSelected, isTrue);
        expect(store.saved['time-whisper'], savedAt);
        expect(store.saved.containsKey('farewell-eri'), isFalse);
        expect(find.byTooltip('Мангыг сангаас хасах'), findsNothing);
        await store.flush();
        final restored = LocalState(store.storage);
        await restored.restore();
        expect(restored.feature('reels.likes.v1')['farewell-eri'], isTrue);
        expect(restored.saved.containsKey('time-whisper'), isTrue);
        restored.dispose();
        await tester.tap(heart);
        await tester.pump();
        expect(store.feature('reels.likes.v1')['farewell-eri'], isNull);
        expect(store.saved['time-whisper'], savedAt);
        expect(find.byTooltip('Мангыг сандаа хадгалах'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(read);
        await tester.tap(read);
        await tester.pumpAndSettle();
        expect(find.text('Detail time-whisper'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(read.hitTestable(), findsOneWidget);
        expect(find.byTooltip('Дууг хаах'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        router.dispose();
        store.dispose();
      },
    );
  }

  testWidgets('only supplied reel captions are shown', (tester) async {
    final previousTab = activeTabLocation.value;
    activeTabLocation.value = '/home';
    addTearDown(() => activeTabLocation.value = previousTab);
    final store = LocalState(_MemoryStorage());
    final router = _reelsRouter();
    const manga = MangaDetailData(
      id: 'source',
      title: 'Source manga',
      summaryLead: 'This is the manga summary lead',
      description: 'This is the long manga description',
    );
    CatalogRepository catalog(String? caption) => LocalCatalog(
      manga: const [manga],
      reels: [
        ReelItem(
          id: 'clip',
          mangaId: manga.id,
          video: const MediaRef('clip.mp4'),
          caption: caption,
        ),
      ],
    );
    await tester.pumpWidget(
      _reelsApp(router, catalog(' A reel   moment '), store),
    );
    await tester.pumpAndSettle();
    final caption = find.byKey(const ValueKey('reel-caption-clip'));
    expect(tester.widget<Text>(caption).data, 'A reel moment');
    expect(tester.widget<Text>(caption).maxLines, 2);
    expect(find.text(manga.summaryLead!), findsNothing);
    expect(find.text(manga.description!), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('reel-description-clip')))
          .data,
      manga.description,
    );
    await tester.pumpWidget(_reelsApp(router, catalog('  '), store));
    await tester.pumpAndSettle();
    expect(caption, findsNothing);
    expect(find.text(manga.summaryLead!), findsNothing);
    expect(find.text(manga.description!), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    store.dispose();
  });

  final longDescription = List.filled(
    20,
    'Detail description sentence.',
  ).join(' ');
  for (final example
      in <({String name, String? raw, String expected, bool clipped})>[
        (
          name: 'missing',
          raw: null,
          expected: 'Мэдээлэл оруулаагүй.',
          clipped: false,
        ),
        (
          name: 'blank',
          raw: ' \n\t ',
          expected: 'Мэдээлэл оруулаагүй.',
          clipped: false,
        ),
        (
          name: 'paragraphs',
          raw: '  First paragraph.\n\n Second  paragraph.\t Ending. ',
          expected: 'First paragraph. Second paragraph. Ending.',
          clipped: false,
        ),
        (
          name: 'long',
          raw: longDescription,
          expected: longDescription,
          clipped: true,
        ),
      ]) {
    testWidgets(
      'source description uses detail data for ${example.name} copy',
      (tester) async {
        final previousTab = activeTabLocation.value;
        activeTabLocation.value = '/home';
        addTearDown(() => activeTabLocation.value = previousTab);
        final store = LocalState(_MemoryStorage());
        final router = _reelsRouter();
        final catalog = LocalCatalog(
          manga: [
            MangaDetailData(
              id: 'source',
              title: 'Source manga',
              description: example.raw,
              summaryLead: 'Summary lead must not replace description',
              genres: const ['Genre that must not be shown'],
            ),
          ],
          reels: const [
            ReelItem(
              id: 'clip',
              mangaId: 'source',
              video: MediaRef('clip.mp4'),
              caption: 'Independent reel caption',
            ),
          ],
        );
        await tester.pumpWidget(_reelsApp(router, catalog, store));
        await tester.pumpAndSettle();
        final description = find.byKey(const ValueKey('reel-description-clip'));
        final text = tester.widget<Text>(description);
        expect(text.data, example.expected);
        expect(text.maxLines, 2);
        expect(text.overflow, TextOverflow.ellipsis);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: description, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, example.clipped);
        expect(
          find.text('Summary lead must not replace description'),
          findsNothing,
        );
        expect(find.text('Genre that must not be shown'), findsNothing);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('reel-caption-clip')))
              .data,
          'Independent reel caption',
        );
        await tester.tap(description);
        await tester.pumpAndSettle();
        expect(find.text('Detail source'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        router.dispose();
        store.dispose();
      },
    );
  }

  testWidgets('catalog changes retain the visible reel identity', (
    tester,
  ) async {
    final previousTab = activeTabLocation.value;
    activeTabLocation.value = '/home';
    addTearDown(() => activeTabLocation.value = previousTab);
    final store = LocalState(_MemoryStorage());
    final router = _reelsRouter();
    CatalogRepository catalog(
      List<String> ids, {
      String title = 'Source manga',
    }) => LocalCatalog(
      manga: [MangaDetailData(id: 'source', title: title)],
      reels: [
        for (final id in ids)
          ReelItem(id: id, mangaId: 'source', video: MediaRef('$id.mp4')),
      ],
    );
    await tester.pumpWidget(_reelsApp(router, catalog(['a', 'b', 'c']), store));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3').hitTestable(), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(0, -600));
    await tester.pumpAndSettle();
    final selected = find.byKey(const ValueKey('reel-read-b'));
    expect(selected.hitTestable(), findsOneWidget);
    expect(find.text('2 / 3').hitTestable(), findsOneWidget);
    final sourceBounds = tester.getRect(selected);
    await tester.tap(find.byKey(const ValueKey('reel-sound-b')));
    await tester.pump();

    await tester.pumpWidget(
      _reelsApp(
        router,
        catalog(
          ['c', 'a', 'b'],
          title:
              'A much longer source manga title that occupies two full lines',
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    expect(selected.hitTestable(), findsOneWidget);
    expect(tester.getRect(selected), sourceBounds);
    expect(find.text('3 / 3').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Дууг хаах').hitTestable(), findsOneWidget);
    await tester.tap(selected);
    await tester.pumpAndSettle();
    expect(find.text('Detail source'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(selected.hitTestable(), findsOneWidget);
    expect(find.byTooltip('Дууг хаах').hitTestable(), findsOneWidget);

    await tester.pumpWidget(_reelsApp(router, catalog(['c', 'a']), store));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reel-read-a')).hitTestable(),
      findsOneWidget,
    );
    await tester.pumpWidget(_reelsApp(router, catalog([]), store));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    store.dispose();
  });

  for (final cover in <MediaRef?>[
    null,
    const MediaRef('missing-reel-backdrop.png'),
  ]) {
    testWidgets(
      'missing or failed cover keeps a black Reel backdrop: ${cover?.location}',
      (tester) async {
        final previousTab = activeTabLocation.value;
        activeTabLocation.value = '/home';
        addTearDown(() => activeTabLocation.value = previousTab);
        final store = LocalState(_MemoryStorage());
        final router = _reelsRouter();
        final catalog = LocalCatalog(
          manga: [
            MangaDetailData(id: 'source', title: 'Source manga', cover: cover),
          ],
          reels: const [
            ReelItem(
              id: 'clip',
              mangaId: 'source',
              video: MediaRef('clip.mp4'),
            ),
          ],
        );
        await tester.pumpWidget(_reelsApp(router, catalog, store));
        await tester.pumpAndSettle();
        final backdrop = find.byKey(const ValueKey('reel-cover-backdrop-clip'));
        expect(
          find.descendant(
            of: backdrop,
            matching: find.byKey(
              const ValueKey('reel-cover-backdrop-fallback'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<ColoredBox>(
                find
                    .descendant(of: backdrop, matching: find.byType(ColoredBox))
                    .first,
              )
              .color,
          AppColors.reelBackground,
        );
        expect(
          tester
              .widget<IgnorePointer>(
                find.descendant(
                  of: backdrop,
                  matching: find.byType(IgnorePointer),
                ),
              )
              .ignoring,
          isTrue,
        );
        expect(
          find.descendant(
            of: backdrop,
            matching: find.byType(ExcludeSemantics),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        router.dispose();
        store.dispose();
      },
    );
  }

  for (final videoSize in [
    const Size(1080, 1080),
    const Size(1080, 1920),
    const Size(1920, 1080),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets(
        'detail return retains playback and footer layout at $textScale text for $videoSize',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final previousPlatform = VideoPlayerPlatform.instance;
          VideoPlayerPlatform.instance = FakeVideoPlayerPlatform()
            ..videoSize = videoSize;
          addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
          final previousTab = activeTabLocation.value;
          activeTabLocation.value = '/reels';
          addTearDown(() => activeTabLocation.value = previousTab);
          final store = LocalState(_MemoryStorage());
          final router = _reelsRouter();
          const catalog = LocalCatalog(
            manga: [MangaDetailData(id: 'source', title: 'Source manga')],
            reels: [
              ReelItem(
                id: 'clip',
                mangaId: 'source',
                video: MediaRef('clip.mp4'),
              ),
            ],
          );
          await tester.pumpWidget(
            _reelsApp(router, catalog, store, textScale: textScale),
          );
          await tester.pumpAndSettle();
          var player = tester.state<MediaPreviewState>(
            find.byType(MediaPreview),
          );
          final originalController = player.controller;
          final picture = find.byKey(const ValueKey('video-picture'));
          Rect pictureBounds() => Rect.fromPoints(
            tester.getTopLeft(picture),
            tester.getBottomRight(picture),
          );
          final originalPicture = pictureBounds();
          expect(originalPicture.center.dx, closeTo(195, .01));
          expect(originalPicture.center.dy, closeTo(422, .01));
          expect(
            originalPicture.width,
            closeTo((844 * videoSize.aspectRatio).clamp(0.0, 390.0), .01),
          );
          expect(
            originalPicture.height,
            closeTo((390 / videoSize.aspectRatio).clamp(0.0, 844.0), .01),
          );
          expect(
            find.ancestor(of: picture, matching: find.byType(ImageFiltered)),
            findsNothing,
          );
          expect(
            find.ancestor(of: picture, matching: find.byType(ColorFiltered)),
            findsNothing,
          );
          expect(player.widget.showPlaybackProgress, isTrue);
          expect(player.widget.playbackProgressOverlayBottom, 84);
          expect(player.widget.playbackProgressOverlayHeight, 24);
          final source = find.byKey(const ValueKey('reel-story-portal-clip'));
          final progress = find.byKey(
            const ValueKey('video-playback-progress'),
          );
          expect(tester.getSize(source).height, textScale == 1 ? 104 : 185);
          expect(tester.getRect(source).bottom, tester.getRect(progress).top);
          expect(tester.getRect(progress).height, 24);
          expect(tester.getRect(progress).bottom, 760);
          expect(
            tester.getRect(progress).bottom - tester.getRect(source).bottom,
            24,
          );
          expect(
            tester.getCenter(find.byKey(const ValueKey('reel-cover-clip'))).dy,
            closeTo(
              tester
                  .getCenter(find.byKey(const ValueKey('reel-story-copy-clip')))
                  .dy,
              .01,
            ),
          );
          final navigationTop =
              844 -
              (FloatingTabLayout.contentBottomInset(tester.element(source)) -
                  FloatingTabLayout.contentGap);
          expect(tester.getRect(progress).bottom, navigationTop);
          for (final key in [
            'reel-source-backdrop-clip',
            'reel-navigation-backdrop-clip',
          ]) {
            expect(
              tester
                  .getRect(find.byKey(ValueKey(key)))
                  .overlaps(tester.getRect(progress)),
              isFalse,
            );
          }
          final heartRect = tester.getRect(
            find.byKey(const ValueKey('reel-like-clip')),
          );
          final soundRect = tester.getRect(
            find.byKey(const ValueKey('reel-sound-clip')),
          );
          expect(soundRect.top - heartRect.bottom, 12);
          expect(
            soundRect.bottom + 12,
            closeTo(tester.getRect(source).top, .01),
          );
          expect(player.controller!.value.isPlaying, isTrue);
          await player.controller!.seekTo(const Duration(seconds: 17));
          await tester.tap(find.byKey(const ValueKey('reel-sound-clip')));
          await tester.pump();
          final read = find.byKey(const ValueKey('reel-read-clip'));
          await tester.tap(read);
          await tester.pumpAndSettle();
          expect(find.text('Detail source'), findsOneWidget);
          expect(player.controller?.value.isPlaying ?? false, isFalse);
          router.pop();
          await tester.pumpAndSettle();
          player = tester.state<MediaPreviewState>(find.byType(MediaPreview));
          expect(
            player.controller!.value.position,
            const Duration(seconds: 17),
          );
          expect(player.controller, same(originalController));
          expect(player.controller!.value.volume, 1);
          expect(player.controller!.value.isPlaying, isTrue);
          expect(read.hitTestable(), findsOneWidget);
          expect(pictureBounds(), originalPicture);

          final pictureRect = pictureBounds();
          // Empty space beside the overlay rail must still reach the video tap target.
          await tester.tapAt(
            Offset(
              pictureRect.left + pictureRect.width * .25,
              pictureRect.center.dy + 40,
            ),
          );
          await tester.pump(const Duration(milliseconds: 350));
          expect(player.session.userPaused, isTrue);
          await tester.tap(read);
          await tester.pumpAndSettle();
          router.pop();
          await tester.pumpAndSettle();
          player = tester.state<MediaPreviewState>(find.byType(MediaPreview));
          expect(player.controller!.value.isPlaying, isFalse);
          expect(
            player.controller!.value.position,
            const Duration(seconds: 17),
          );
          expect(player.controller!.value.volume, 1);
          expect(pictureBounds(), originalPicture);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
          router.dispose();
          store.dispose();
        },
      );
    }
  }
}

GoRouter _reelsRouter() => GoRouter(
  initialLocation: '/reels',
  observers: [MediaNavigationObserver()],
  routes: [
    GoRoute(
      path: '/reels',
      builder: (_, _) => const ReelsScreen(),
      routes: [
        GoRoute(
          path: 'manga/:id',
          builder: (_, state) =>
              Scaffold(body: Text('Detail ${state.pathParameters['id']}')),
        ),
      ],
    ),
  ],
);

Widget _reelsApp(
  GoRouter router,
  CatalogRepository catalog,
  LocalState store, {
  double textScale = 1,
}) => ProviderScope(
  overrides: [
    catalogProvider.overrideWithValue(catalog),
    localStateProvider.overrideWithValue(store),
  ],
  child: MaterialApp.router(
    theme: AppTheme.dark,
    routerConfig: router,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
  ),
);
