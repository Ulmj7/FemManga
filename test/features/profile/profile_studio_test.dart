import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/network/profile_cosmetic_prices.dart';
import 'package:dollsmanga_mobile_app/core/theme/app_theme.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_frame.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/user_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/effect_animations/effect_animations.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame/profile_frame_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../helpers/pump_dolls_app.dart';
import '../../helpers/mobile_auth_harness.dart';

const _preview = ValueKey('profile-studio-preview');
const _apply = ValueKey('profile-studio-apply');
const _capture = ValueKey('studio-capture');
const _avatar = 'assets/images/cover_moonlit_heir.png';
const _photo = 'assets/images/cover_exiled_queen.png';

Future<ProfileController> _open(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
  int coins = 2500,
  bool reduced = true,
  Future<String?> Function()? pickAvatar,
  Dio? priceClient,
  bool livePrices = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final local = LocalState(InMemoryStorage());
  await local.restore();
  final controller = ProfileController(local);
  addTearDown(controller.dispose);
  addTearDown(local.dispose);
  final profile = UserProfile(
    userId: 'alice',
    coins: coins,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    frame: const ProfileFrame([
      ProfileFrameSection('header'),
      ProfileFrameSection('studio-marker'),
    ]),
  );
  final view = ProfileView.resolve(
    userId: 'alice',
    isMe: true,
    accountName: 'Alice',
    accountBio: 'My profile',
    accountAvatarPath: _avatar,
    isOnline: true,
    profile: profile,
    state: controller.stateFor('alice', initialCoins: coins),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: _capture,
      child: ProviderScope(
        overrides: [
          if (priceClient != null)
            profileCosmeticClientProvider.overrideWithValue(priceClient),
          if (livePrices)
            profileCosmeticLiveUpdatesProvider.overrideWithValue(true),
          profileSectionsProvider.overrideWithValue({
            ...profileSections,
            'studio-marker': (_, context) =>
                SliverToBoxAdapter(child: Text('section ${context.view.name}')),
          }),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: reduced,
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showProfileStudio(
                  context,
                  controller: controller,
                  view: view,
                  onPickAvatar: pickAvatar ?? () async => _photo,
                  onPickCover: () async => _photo,
                ),
                child: const Text('Open studio'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open studio'));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _select(
  WidgetTester tester,
  ProfileCosmeticType type,
  String id,
) async {
  final category = find.byKey(ValueKey('cosmetic-category-${type.name}'));
  await tester.ensureVisible(category);
  await tester.tap(category);
  await tester.pump();
  final tile = find.byKey(ValueKey('cosmetic-$id'));
  if (tile.evaluate().isEmpty) {
    final list = find.byKey(ValueKey('cosmetic-strip-${type.name}'));
    await tester.drag(list, const Offset(-280, 0));
    await tester.pump();
  }
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pump();
}

ProfileView _view(WidgetTester tester) =>
    tester.widget<ProfileFrameView>(find.byKey(_preview)).view;

class _EffectPainter extends CustomPainter {
  _EffectPainter(Animation<double> animation) : super(repaint: animation);
  @override
  void paint(Canvas canvas, Size size) {}
  @override
  bool shouldRepaint(_EffectPainter oldDelegate) => false;
}

class _EmptyProfiles implements ProfileRepository {
  const _EmptyProfiles();
  @override
  UserProfile? findProfile(String userId) => null;
  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}

void main() {
  testWidgets(
    'a live background price becomes free and equips without charging',
    (tester) async {
      const id = 'background.cloud-guardian';
      var price = 100;
      List<Map<String, Object>> prices() => [
        {'id': id, 'name': 'Cloud Guardian', 'price': price},
      ];
      final events = StreamController<Uint8List>();
      final client = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
        ..httpClientAdapter = AuthAdapter((request) {
          if (request.path.endsWith('/stream')) {
            return ResponseBody(
              events.stream,
              200,
              headers: {
                Headers.contentTypeHeader: ['text/event-stream'],
              },
            );
          }
          return authReply(prices());
        });
      addTearDown(client.close);
      final controller = await _open(
        tester,
        priceClient: client,
        livePrices: true,
      );
      await _select(tester, ProfileCosmeticType.profileBackground, id);
      expect(find.text('Авах · 100 COIN'), findsOneWidget);

      price = 0;
      events.add(
        Uint8List.fromList(utf8.encode('data: ${jsonEncode(prices())}\n\n')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Авах · 100 COIN'), findsNothing);
      await tester.tap(find.byKey(_apply));
      await tester.pumpAndSettle();
      final saved = controller.stateFor('alice');
      expect(saved.coins, 2500);
      expect(saved.owns(id), isTrue);
      expect(saved.loadout.profileBackgroundId, id);
      expect(
        ProfileLoadout.fromJson(saved.loadout.toJson()).profileBackgroundId,
        id,
      );
      await tester.pumpWidget(const SizedBox());
      unawaited(events.close());
      await tester.pump();
    },
  );

  testWidgets('a changed server effect price is shown before charging coins', (
    tester,
  ) async {
    var price = 75;
    final client = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        expect(request.path, 'profile/cosmetic-prices');
        return authReply([
          {
            'id': 'effect.samurai-fight',
            'name': "Samurai's Fight",
            'price': price,
          },
        ]);
      });
    addTearDown(client.close);
    final controller = await _open(tester, priceClient: client);
    await _select(
      tester,
      ProfileCosmeticType.profileEffect,
      'effect.samurai-fight',
    );
    expect(find.text('Авах · 75 COIN'), findsOneWidget);

    price = 90;
    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();
    expect(find.text('Авах · 90 COIN'), findsOneWidget);
    expect(controller.stateFor('alice', initialCoins: 2500).coins, 2500);

    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();
    expect(controller.stateFor('alice').coins, 2410);
    expect(controller.stateFor('alice').owns('effect.samurai-fight'), isTrue);
  });

  testWidgets(
    'accounts without a profile record can try and save free frames',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpDollsApp(
        tester,
        initialLocation: '/home/user/you',
        extraOverrides: [
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          profileRepositoryProvider.overrideWithValue(const _EmptyProfiles()),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
      await tester.pumpAndSettle();
      await _select(tester, ProfileCosmeticType.profileFrame, 'frame.hologram');
      expect(_view(tester).profile, isNull);
      await tester.tap(find.byKey(_apply));
      await tester.pumpAndSettle();
      final saved = tester
          .widget<ProfileFrameView>(find.byType(ProfileFrameView))
          .view;
      expect(saved.userId, 'you');
      expect(saved.loadout.profileFrameId, 'frame.hologram');
      expect(saved.coins, 0);
    },
  );

  testWidgets(
    'preview combines slots without spending, reset and close discard it',
    (tester) async {
      final controller = await _open(tester);
      await _select(
        tester,
        ProfileCosmeticType.avatarDecoration,
        'avatar.solar-king',
      );
      await _select(tester, ProfileCosmeticType.profileFrame, 'frame.hologram');
      await _select(
        tester,
        ProfileCosmeticType.profileEffect,
        'effect.samurai-fight',
      );
      expect(_view(tester).loadout.avatarDecorationId, 'avatar.solar-king');
      expect(_view(tester).loadout.profileFrameId, 'frame.hologram');
      expect(_view(tester).loadout.profileEffectId, 'effect.samurai-fight');
      expect(_view(tester).frame.sections.last.type, 'studio-marker');
      expect(find.byKey(const ValueKey('profile-studio-button')), findsNothing);
      expect(controller.stateFor('alice', initialCoins: 2500).coins, 2500);
      expect(controller.stateFor('alice').loadout.profileFrameId, 'frame.none');
      expect(find.text('Авах · 620 COIN'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profile-studio-reset')));
      await tester.pump();
      expect(_view(tester).loadout.profileEffectId, 'effect.none');
      expect(tester.widget<FilledButton>(find.byKey(_apply)).onPressed, isNull);
      await _select(
        tester,
        ProfileCosmeticType.profileEffect,
        'effect.samurai-fight',
      );
      await tester.tap(
        find.byKey(const ValueKey('profile-sheet-close-button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open studio'), findsOneWidget);
      expect(
        controller.stateFor('alice').loadout.profileEffectId,
        'effect.none',
      );
      expect(controller.stateFor('alice', initialCoins: 2500).coins, 2500);
    },
  );

  testWidgets('Apply saves the combination and details together', (
    tester,
  ) async {
    final controller = await _open(tester);
    await _select(
      tester,
      ProfileCosmeticType.avatarDecoration,
      'avatar.solar-king',
    );
    await _select(
      tester,
      ProfileCosmeticType.profileEffect,
      'effect.samurai-fight',
    );
    await tester.tap(find.text('Мэдээлэл'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name')),
      'New Alice',
    );
    await tester.tap(find.byKey(const ValueKey('profile-avatar-upload')));
    await tester.pumpAndSettle();
    expect(controller.stateFor('alice').avatarPath, isNull);
    await tester.tap(find.text('Чимэглэл'));
    await tester.pump();
    expect(_view(tester).name, 'New Alice');
    expect(_view(tester).avatarPath, _photo);
    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();
    expect(controller.stateFor('alice').name, 'New Alice');
    expect(controller.stateFor('alice').avatarPath, _photo);
    expect(
      controller.stateFor('alice').loadout.profileEffectId,
      'effect.samurai-fight',
    );
    expect(controller.stateFor('alice').coins, 1880);
  });

  testWidgets('unaffordable items still preview, but cannot be bought', (
    tester,
  ) async {
    final controller = await _open(tester, coins: 10);
    await _select(
      tester,
      ProfileCosmeticType.profileEffect,
      'effect.samurai-fight',
    );
    expect(_view(tester).loadout.profileEffectId, 'effect.samurai-fight');
    expect(tester.widget<FilledButton>(find.byKey(_apply)).onPressed, isNull);
    expect(find.text('COIN хүрэлцэхгүй'), findsOneWidget);
    expect(controller.stateFor('alice', initialCoins: 10).coins, 10);
  });

  testWidgets('cancelled details and photo changes never reach saved state', (
    tester,
  ) async {
    final controller = await _open(tester);
    await tester.tap(find.text('Мэдээлэл'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name')),
      'Unsaved',
    );
    await tester.tap(find.byKey(const ValueKey('profile-cover-upload')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-sheet-close-button')));
    await tester.pumpAndSettle();
    expect(controller.stateFor('alice').name, isNull);
    expect(controller.stateFor('alice').coverPath, isNull);
  });

  testWidgets('the keyboard leaves Save reachable', (tester) async {
    final controller = await _open(tester);
    await tester.tap(find.text('Мэдээлэл'));
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    final name = find.byKey(const ValueKey('profile-edit-name'));
    await tester.ensureVisible(name);
    await tester.enterText(name, 'Keyboard edit');
    await tester.pump();
    expect(tester.getRect(find.byKey(_apply)).bottom, lessThanOrEqualTo(544));
    expect(find.byKey(_apply).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();
    expect(controller.stateFor('alice').name, 'Keyboard edit');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an image returning after Close cannot change the saved profile',
    (tester) async {
      final picked = Completer<String?>();
      final controller = await _open(tester, pickAvatar: () => picked.future);
      await tester.tap(find.text('Мэдээлэл'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('profile-avatar-upload')));
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byKey(_apply)).onPressed, isNull);
      await tester.tap(
        find.byKey(const ValueKey('profile-sheet-close-button')),
      );
      await tester.pumpAndSettle();
      picked.complete(_photo);
      await tester.pump();
      expect(controller.stateFor('alice').avatarPath, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty names are rejected and picker errors leave the editor usable',
    (tester) async {
      final controller = await _open(
        tester,
        pickAvatar: () async => throw StateError('picker failed'),
      );
      await tester.tap(find.text('Мэдээлэл'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('profile-avatar-upload')));
      await tester.pumpAndSettle();
      expect(find.text('Зураг сонгоход алдаа гарлаа.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('profile-edit-name')),
        ' ',
      );
      await tester.pump();
      await tester.tap(find.byKey(_apply));
      await tester.pumpAndSettle();
      expect(find.text('Нэрээ оруулна уу.'), findsOneWidget);
      expect(controller.stateFor('alice').name, isNull);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
    const Size(1024, 900),
  ]) {
    for (final scale in [1.0, 3.0]) {
      testWidgets('studio remains usable at $size and ${scale}x text', (
        tester,
      ) async {
        await _open(tester, size: size, scale: scale);
        expect(find.byKey(_apply), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Мэдээлэл'));
        await tester.pump();
        final form = find.byType(ListView);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('profile-edit-name')),
          120,
          scrollable: find
              .descendant(of: form, matching: find.byType(Scrollable))
              .first,
        );
        expect(find.byKey(const ValueKey('profile-edit-name')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('replay and closing the studio release every effect run', (
    tester,
  ) async {
    var started = 0;
    var disposed = 0;
    final previous = effectAnimations['effect.samurai-fight']!;
    effectAnimations['effect.samurai-fight'] = EffectAnimationSpec(
      duration: const Duration(seconds: 2),
      minScreenHeight: 0,
      start: (_, animation) async {
        started++;
        return EffectRun(_EffectPainter(animation), dispose: () => disposed++);
      },
    );
    addTearDown(() => effectAnimations['effect.samurai-fight'] = previous);
    await _open(tester, reduced: false);
    await _select(
      tester,
      ProfileCosmeticType.profileEffect,
      'effect.samurai-fight',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(started, 1);
    expect(disposed, 0);
    await tester.tap(find.byKey(const ValueKey('profile-preview-replay')));
    await tester.pump();
    expect(started, 2);
    expect(disposed, 1);
    await tester.tap(find.byKey(const ValueKey('profile-sheet-close-button')));
    await tester.pumpAndSettle();
    expect(disposed, started);
    expect(tester.binding.transientCallbackCount, 0);
  });

  if (const bool.fromEnvironment('PROFILE_STUDIO_PREVIEW')) {
    testWidgets('capture studio previews', (tester) async {
      await _open(tester);
      await tester.runAsync(() async {
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        await GoogleFonts.pendingFonts();
        await precacheImage(
          const AssetImage(_avatar),
          tester.element(find.byType(ProfileStudio)),
        );
      });
      await tester.pumpAndSettle();
      Future<void> capture(String name) async {
        void repaint(RenderObject node) {
          node.markNeedsPaint();
          node.visitChildren(repaint);
        }

        repaint(tester.renderObject(find.byKey(_capture)));
        await tester.pump();
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(_capture),
          );
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/profile-studio-preview/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('decorations');
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester);
      await _select(tester, ProfileCosmeticType.profileFrame, 'frame.hologram');
      await tester.pumpAndSettle();
      await capture('frame');
      await tester.tap(find.text('Мэдээлэл'));
      await tester.pumpAndSettle();
      await capture('details');
    });
  }
}
