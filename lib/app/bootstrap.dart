import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import '../core/catalog.dart';
import '../core/catalog_loader.dart';
import '../core/entitlements.dart';
import '../core/network/api_client.dart';
import '../core/network/api_failure.dart';
import '../core/network/profile_cosmetic_prices.dart';
import '../features/profile/application/account_controller.dart';
import '../features/profile/application/bookmarks_controller.dart';
import '../features/profile/data/api_account_repository.dart';
import '../features/profile/data/bundled_cosmetics_repository.dart';
import '../features/profile/data/local_account_repository.dart';
import '../features/profile/data/reading_access_api.dart';
import '../features/premium/data/premium_api.dart';
import '../features/premium/premium_routes.dart';
import '../features/profile/domain/account_profile.dart';
import '../features/profile/domain/account_repository.dart';
import '../features/rank/domain/rank_user.dart';
import '../features/auth/application/mobile_auth_controller.dart';
import '../features/admin/admin_api.dart';
import '../features/auth/auth_module.dart';
import '../features/auth/auth_session.dart';
import '../features/auth/data/mobile_auth_api.dart';
import '../features/auth/data/mobile_auth_store.dart';
import '../features/auth/domain/mobile_auth.dart';
import '../features/chat/domain/chat_user.dart';
import '../features/profile/application/profile_controller.dart';
import '../features/calendar/application/schedule_providers.dart';
import '../features/calendar/data/api_schedule_repository.dart';
import '../features/home/application/trending_provider.dart';
import '../features/home/application/home_reading_progress.dart';
import '../features/home/data/api_trending_repository.dart';
import '../features/home/application/home_comments_controller.dart';
import '../features/home/data/api_home_comments_repository.dart';
import '../features/rank/application/rank_providers.dart';
import '../features/rank/data/api_rank_repository.dart';
import '../core/local_state.dart';
import '../features/chat/application/chat_controller.dart';
import '../features/chat/data/empty_chat_repository.dart';
import '../features/chat/domain/chat_repository.dart';
import '../features/manga/data/api_manga_repository.dart';
import '../features/manga/manga_module.dart';
import '../firebase_options.dart';
import 'app_config.dart';
import 'app_modules.dart';
import 'community_services.dart';
import 'dolls_app.dart';

/// Restores device state, loads the catalog and starts the app.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppConfig.validate();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (!kIsWeb) {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);

    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);

      return true;
    };
  }

  final storageNamespace = AppConfig.usesNovelleBackend
      ? '${AppConfig.environment}:${AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '')}'
      : null;
  final state = LocalState(DeviceStorage(namespace: storageNamespace));
  await state.restore();

  final auth = MobileAuthController(
    api: MobileAuthApi(createApiDio(AppConfig.apiBaseUrl)),
    store: MobileAuthStore(
      const SecureAuthKeyValueStorage(),
      namespace: storageNamespace,
    ),
    client: createApiDio(AppConfig.apiBaseUrl),
    platform: MobilePlatform.current,
  );
  await auth.restore();
  if (AppConfig.usesNovelleBackend) {
    state.addCheckpointListener((checkpoint) {
      if (auth.user?.id case final account?) {
        recordHomeProgress(state, account, checkpoint);
      }
    });
  }
  final authSession = AuthSession(state, mobileAuth: auth);

  final contentClient = createApiDio(AppConfig.apiBaseUrl);
  authenticateApiDio(contentClient, auth, optional: true);
  final liveCatalog = ApiMangaRepository(
    client: contentClient,
    authenticatedClient: auth.client,
    publicClient: createApiDio(AppConfig.apiBaseUrl),
    liveRefresh: AppConfig.usesNovelleBackend,
  );
  final services = CommunityServices.connect(
    optional: contentClient,
    authenticated: auth.client,
    public: createApiDio(AppConfig.apiBaseUrl),
    local: state,
    currentUserId: () => auth.user?.id,
    content: true,
    chat: !AppConfig.usesNovelleBackend,
    webOrigin: AppConfig.webOrigin,
  );
  final AccountRepository accountRepository = AppConfig.usesNovelleBackend
      ? LocalAccountRepository(
          local: state,
          readingAccess: () => fetchReadingAccess(auth.client),
          submitAdultVerification: () => submitAdultVerification(auth.client),
          identity: () {
            final user = auth.user;
            if (user == null) {
              throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
            }
            return AccountIdentity(id: user.id, name: user.name);
          },
        )
      : ApiAccountRepository(
          client: auth.client,
          uploadClient: createAvatarUploadClient(),
          currentUserId: () => auth.user?.id,
        );
  final account = AccountController(
    accountRepository,
    // The titles and chapter locks the server sends depend on this access,
    // including whether Admin approved the reader for 18+ manhwa.
    onAccessChanged: () {
      liveCatalog.resetForSession();
      unawaited(liveCatalog.refresh());
    },
  );
  final bookmarks = BookmarksController(accountRepository, state);
  void bindAccount() {
    final userId = auth.user?.id;
    account.bind(userId);
    bookmarks.bind(userId);
    services.bindUser(userId);
    if (userId != null) {
      unawaited(account.load());
      unawaited(bookmarks.synchronize().catchError((Object _) {}));
    }
  }

  bindAccount();
  // Admin can approve a pass or 18+ access at any time; check again whenever
  // the reader comes back to the app, so they need not sign in again.
  AppLifecycleListener(
    onResume: () {
      if (auth.user != null) unawaited(account.load());
    },
  );
  var authVersion = auth.sessionVersion;
  auth.addListener(() {
    if (authVersion != auth.sessionVersion) {
      authVersion = auth.sessionVersion;
      bindAccount();
      liveCatalog.resetForSession();
      unawaited(liveCatalog.refresh());
    }
  });

  final modules = AppModules(
    auth: AuthModule.connected(auth),
    manga: MangaModule(repository: liveCatalog),
  );

  unawaited(liveCatalog.refresh());
  final ChatRepository chatRepository =
      services.chat ?? const EmptyChatRepository();

  final chatController = ChatController(chatRepository, localState: state);

  runApp(
    ProviderScope(
      overrides: [
        localStateProvider.overrideWithValue(state),
        ...services.overrides,
        authSessionProvider.overrideWithValue(authSession),
        accountControllerProvider.overrideWithValue(account),
        bookmarksControllerProvider.overrideWithValue(bookmarks),
        apiDioProvider.overrideWithValue(auth.client),
        if (AppConfig.usesNovelleBackend)
          adminApiProvider.overrideWithValue(AdminApi(auth.client)),
        if (AppConfig.usesNovelleBackend)
          lockedChapterHintProvider.overrideWithValue(
            'Манхва бүрийн эхний 3 бүлэг үнэгүй. Бусад бүлгийг Premium '
            'эрхээр уншина.',
          ),
        if (AppConfig.usesNovelleBackend)
          lockedChapterActionProvider.overrideWithValue(PremiumRoutes.plans),
        if (AppConfig.usesNovelleBackend)
          premiumApiProvider.overrideWithValue(
            PremiumApi(
              signedIn: auth.client,
              public: createApiDio(AppConfig.apiBaseUrl),
            ),
          ),
        if (AppConfig.usesNovelleBackend)
          profileCosmeticClientProvider.overrideWithValue(
            createApiDio(AppConfig.apiBaseUrl),
          ),
        if (AppConfig.usesNovelleBackend)
          profileCosmeticLiveUpdatesProvider.overrideWithValue(true),
        currentAccountChatUserProvider.overrideWith((ref) {
          void changed() => ref.invalidateSelf();
          auth.addListener(changed);
          account.addListener(changed);
          ref.onDispose(() {
            auth.removeListener(changed);
            account.removeListener(changed);
          });
          final user = auth.user;
          final identity = account.data?.identity;
          final profile = identity?.id == user?.id ? identity : null;
          return user == null
              ? null
              : ChatUser(
                  id: user.id,
                  name: profile?.name ?? user.name,
                  avatarPath: profile?.avatar ?? '',
                  isOnline: true,
                  memberSince: user.createdAt,
                );
        }),
        currentProfileUserIdProvider.overrideWith(
          (ref) => ref.watch(currentAccountChatUserProvider)?.id ?? 'you',
        ),
        catalogProvider.overrideWith((ref) {
          void changed() => ref.invalidateSelf();
          liveCatalog.addListener(changed);
          ref.onDispose(() => liveCatalog.removeListener(changed));
          return liveCatalog.snapshot;
        }),
        rankRepositoryProvider.overrideWithValue(
          ApiRankRepository(createApiDio(AppConfig.apiBaseUrl)),
        ),
        // The Novelle server ranks manhwa, which Admin chooses, not readers.
        rankShowsManhwaProvider.overrideWithValue(AppConfig.usesNovelleBackend),
        scheduleRepositoryProvider.overrideWithValue(
          ApiScheduleRepository(createApiDio(AppConfig.apiBaseUrl)),
        ),
        trendingRepositoryProvider.overrideWithValue(
          ApiTrendingRepository(createApiDio(AppConfig.apiBaseUrl)),
        ),
        homeCommentsRepositoryProvider.overrideWithValue(
          ApiHomeCommentsRepository(createApiDio(AppConfig.apiBaseUrl)),
        ),
        profileRepositoryProvider.overrideWithValue(
          const BundledCosmeticsRepository(),
        ),
        rankOwnAccountProvider.overrideWith((ref) {
          final data = ref.watch(accountSnapshotProvider);
          if (data == null || data.points == null || data.level == null) {
            return null;
          }
          return RankUser(
            id: data.identity.id,
            name: data.identity.name,
            avatarAsset: data.identity.avatar ?? '',
            points: data.points!.toDouble(),
            level: data.level!,
            rank: data.rank,
          );
        }),
        rankAccountIdProvider.overrideWith(
          (ref) => ref.watch(currentAccountChatUserProvider)?.id,
        ),
        catalogLoaderProvider.overrideWithValue(liveCatalog),
        catalogAutoRefreshProvider.overrideWithValue(
          AppConfig.usesNovelleBackend,
        ),
        catalogScopeProvider.overrideWith((ref) {
          void changed() => ref.invalidateSelf();
          liveCatalog.addListener(changed);
          ref.onDispose(() => liveCatalog.removeListener(changed));
          return liveCatalog.scope;
        }),
        chatRepositoryProvider.overrideWithValue(chatRepository),
        chatControllerProvider.overrideWithValue(chatController),
      ],
      child: DollsApp(modules: modules),
    ),
  );
}
