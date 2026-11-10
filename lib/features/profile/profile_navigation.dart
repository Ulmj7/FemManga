import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../home/home_routes.dart';

import 'dart:async';

import '../../core/local_state.dart';
import '../../core/network/api_failure.dart';
import 'application/account_controller.dart';
import 'application/bookmarks_controller.dart';
import '../manga_detail/manga_detail_routes.dart';
import 'application/profile_controller.dart';
import 'domain/profile_cosmetic.dart';
import 'domain/profile_privacy.dart';
import 'profile_routes.dart';

export 'application/account_controller.dart';
export 'application/bookmarks_controller.dart';
export 'presentation/account_panels.dart';

/// Cross-feature navigation for profiles. Shelf items open manga detail
/// (hosted by the Home tab); messaging opens a chat thread.
extension ProfileNavigation on BuildContext {
  void openProfile(String tabPath, String userId) =>
      push(ProfileRoutes.location(tabPath, userId));

  void openShelfManga(String mangaId) =>
      push(MangaDetailRoutes.location(HomeRoutes.home, mangaId));
}

/// Fires when any profile changes (a status, a name…). Lists that show a
/// member's status listen to it so they follow what the member chose.
Listenable watchProfileChanges(WidgetRef ref) => Listenable.merge([
  ref.watch(profileControllerProvider),
  ?ref.watch(accountControllerProvider),
  ?ref.watch(bookmarksControllerProvider),
]);

/// The customized avatar exposed through the profile module's public seam.
String? readProfileAvatarPath(WidgetRef ref, String userId) {
  final account = ref.read(accountControllerProvider);
  if (account?.userId == userId) return account?.data?.identity.avatar;
  return ref.read(profileControllerProvider).stateFor(userId).avatarPath;
}

/// Whether [userId] shows as online to others: the status they chose wins
/// over [connected] (see [ProfilePrivacy.presence]). Uses [ref.read] so it
/// works in builds and callbacks, like `readChatUser`.
bool readShowsOnline(WidgetRef ref, String userId, {required bool connected}) =>
    ProfilePrivacy.presence(
      ref.read(profileControllerProvider).stateFor(userId).presence,
      isOnline: connected,
    ) ==
    ProfilePresence.active;

bool isAccountBookmarked(WidgetRef ref, String id) =>
    ref.read(bookmarksControllerProvider)?.contains(id) ??
    ref.read(localStateProvider).favourites.containsKey(id);

bool toggleAccountBookmark(BuildContext context, WidgetRef ref, String id) {
  final bookmarks = ref.read(bookmarksControllerProvider);
  if (bookmarks == null) {
    final store = ref.read(localStateProvider);
    store.toggleFavourite(id);
    return store.favourites.containsKey(id);
  }
  unawaited(
    bookmarks.setSaved(id, !bookmarks.contains(id)).catchError((Object error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    }),
  );
  return bookmarks.contains(id);
}
