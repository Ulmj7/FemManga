import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/local_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets.dart';
import '../../auth/auth_navigation.dart';
import '../../chat/chat_navigation.dart';
import '../../chat/chat_routes.dart';
import '../application/profile_controller.dart';
import '../application/account_controller.dart';
import '../application/bookmarks_controller.dart';
import '../data/avatar_file_reader.dart';
import '../application/profile_view.dart';
import '../domain/profile_cosmetic.dart';
import '../domain/user_profile.dart';
import 'frame/profile_frame_view.dart';
import 'frame/profile_section.dart';
import 'profile_studio.dart';

/// Hosts a user's profile frame: resolves what it shows, wires the actions
/// its sections offer, and leaves layout to [ProfileFrameView].
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({
    super.key,
    required this.userId,
    this.tabPath = ChatRoutes.chat,
  });

  final String userId;
  final String tabPath;

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  static const _pendingUploadKey = 'profile.pending-image-upload.v1';
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverLostImage());
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(accountSnapshotProvider);
    final account = ref.watch(accountControllerProvider);
    final user = readChatUser(ref, widget.userId);
    if (user == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          'Хэрэглэгч олдсонгүй',
          'Буруу холбоосоор орсон байж магадгүй.',
          icon: Icons.person_outline,
        ),
      );
    }
    final profile = ref
        .watch(profileRepositoryProvider)
        .findProfile(widget.userId);
    final isMe = widget.userId == readCurrentUserId(ref);
    final ownsAccount = isMe && account?.userId == widget.userId;
    final controller = ref.watch(profileControllerProvider);
    final session = ref.watch(authSessionProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        session.changes,
        ?account,
        ?ref.watch(bookmarksControllerProvider),
      ]),
      builder: (context, _) {
        final view = ProfileView.resolve(
          userId: widget.userId,
          isMe: isMe,
          accountName: ownsAccount && snapshot != null
              ? snapshot.identity.name
              : user.name,
          accountBio: user.bio,
          accountAvatarPath: ownsAccount && snapshot != null
              ? snapshot.identity.avatar ?? ''
              : user.avatarPath,
          authoritativeAccount: ownsAccount,
          includeAccountSections: ownsAccount,
          isOnline: user.isOnline,
          accountMemberSince: user.memberSince,
          profile: profile,
          state: controller.stateFor(
            widget.userId,
            initialCoins: profile?.coins ?? 0,
            initialLoadout: profile?.initialLoadout ?? const ProfileLoadout(),
          ),
        );
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              key: const ValueKey('profile-close-button'),
              tooltip: 'Хаах',
              icon: const Icon(Icons.close),
              onPressed: () => context.pop(),
            ),
            actions: [
              if (isMe)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton.icon(
                    key: const ValueKey('profile-sign-out'),
                    onPressed: session.loggingOut
                        ? null
                        : () => AuthNavigation.signOut(context, ref),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.formSecondary,
                      minimumSize: const Size(48, 48),
                      textStyle: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    icon: session.loggingOut
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.logout_rounded, size: 18),
                    label: Text(session.loggingOut ? 'Гарч байна…' : 'Гарах'),
                  ),
                ),
            ],
          ),
          body: ProfileFrameView(
            view: view,
            actions: ProfileFrameActions(
              changePresence: isMe
                  ? (presence) => controller.setPresence(
                      userId: widget.userId,
                      presence: presence,
                      initialCoins: profile?.coins ?? 0,
                      initialLoadout:
                          profile?.initialLoadout ?? const ProfileLoadout(),
                    )
                  : null,
              customize: isMe ? () => _openStudio(view) : null,
              message: readChatSupportsGroups(ref) ? _openChat : null,
            ),
          ),
        );
      },
    );
  }

  /// [ProfilePage.userId]'s profile record; null when they have none.
  UserProfile? get _profile =>
      ref.read(profileRepositoryProvider).findProfile(widget.userId);

  UserProfile get _editingProfile =>
      _profile ??
      UserProfile(
        userId: widget.userId,
        stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
      );

  Future<void> _openStudio(
    ProfileView view, {
    String? recoveredAvatarPath,
    String? recoveredCoverPath,
  }) async {
    final controller = ref.read(profileControllerProvider);
    final profile = _editingProfile;
    final images = <String>{?recoveredAvatarPath, ?recoveredCoverPath};
    final account = ref.read(accountControllerProvider);
    final ownerEpoch = account?.epoch;
    final uploaded = <String, String>{};
    var closed = false;
    Future<void> discardUnused(String path) async {
      if (kIsWeb) return;
      final saved = controller.stateFor(profile.userId);
      if (path == saved.avatarPath || path == saved.coverPath) return;
      try {
        // Only paths created for this edit session enter this set.
        await File(path).delete();
      } on FileSystemException {
        // A missing or locked draft image must not prevent closing the editor.
      }
    }

    Future<String?> pick({bool cover = false}) async {
      final path = await _pickImage(profile, cover: cover);
      if (path == null) return null;
      if (closed) {
        await discardUnused(path);
        return null;
      }
      images.add(path);
      return path;
    }

    try {
      await showProfileStudio(
        context,
        controller: controller,
        view: view,
        onPickAvatar: () => pick(),
        onPickCover: () => pick(cover: true),
        recoveredAvatarPath: recoveredAvatarPath,
        recoveredCoverPath: recoveredCoverPath,
        onCommitDraft: account == null
            ? null
            : (draft) async {
                void checkOwner() {
                  if (account.userId != widget.userId ||
                      account.epoch != ownerEpoch) {
                    throw StateError('Account changed');
                  }
                }

                checkOwner();
                final name = draft.name?.trim() ?? '';
                if (name != (account.data?.identity.name ?? view.name)) {
                  await account.rename(name);
                }
                checkOwner();
                var avatar = draft.avatarPath;
                if (avatar != null && avatar != view.avatarPath) {
                  final cached = uploaded[avatar];
                  if (cached != null) {
                    avatar = cached;
                  } else {
                    final file = await avatarFileFromPath(avatar);
                    checkOwner();
                    final url = await account.changeAvatar(file);
                    uploaded[avatar] = url;
                    avatar = url;
                  }
                }
                checkOwner();
                return draft.copyWith(
                  name: account.data?.identity.name ?? name,
                  avatarPath: avatar,
                );
              },
      );
    } finally {
      closed = true;
      await Future.wait(images.map(discardUnused));
    }
  }

  Future<String?> _pickImage(UserProfile profile, {bool cover = false}) async {
    final localState = ref.read(localStateProvider);
    try {
      localState.setFeature(_pendingUploadKey, {
        'cover': cover,
        'userId': profile.userId,
      });
      await localState.flush();
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: kIsWeb ? 1024 : 2048,
        imageQuality: kIsWeb ? 75 : 88,
        requestFullMetadata: false,
      );
      if (image != null && mounted) {
        return await _storeImage(profile, image, cover: cover);
      }
    } catch (_) {
      _showUploadError();
    } finally {
      localState.setFeature(_pendingUploadKey, {});
    }
    return null;
  }

  Future<void> _recoverLostImage() async {
    if (kIsWeb ||
        !Platform.isAndroid ||
        widget.userId != readCurrentUserId(ref)) {
      return;
    }
    final localState = ref.read(localStateProvider);
    final profile = _editingProfile;
    final pendingOwner = localState.feature(_pendingUploadKey)['userId'];
    if (ref.read(accountControllerProvider) != null &&
        pendingOwner != widget.userId) {
      return;
    }
    try {
      final response = await _picker.retrieveLostData();
      if (response.files?.isNotEmpty == true) {
        final cover = localState.feature(_pendingUploadKey)['cover'] == true;
        final path = await _storeImage(
          profile,
          response.files!.first,
          cover: cover,
        );
        if (!mounted) return;
        final user = readChatUser(ref, widget.userId);
        if (user == null) return;
        final view = ProfileView.resolve(
          userId: widget.userId,
          isMe: true,
          accountName: user.name,
          accountBio: user.bio,
          accountAvatarPath: user.avatarPath,
          accountMemberSince: user.memberSince,
          isOnline: user.isOnline,
          profile: profile,
          authoritativeAccount:
              ref.read(accountControllerProvider)?.userId == widget.userId,
          state: ref
              .read(profileControllerProvider)
              .stateFor(
                widget.userId,
                initialCoins: profile.coins,
                initialLoadout: profile.initialLoadout,
              ),
        );
        await _openStudio(
          view,
          recoveredAvatarPath: cover ? null : path,
          recoveredCoverPath: cover ? path : null,
        );
      }
    } catch (_) {
      _showUploadError();
    } finally {
      localState.setFeature(_pendingUploadKey, {});
    }
  }

  Future<String> _storeImage(
    UserProfile profile,
    XFile image, {
    required bool cover,
  }) async {
    late final String path;
    if (kIsWeb) {
      path =
          'data:${image.mimeType ?? 'image/jpeg'};base64,${base64Encode(await image.readAsBytes())}';
    } else {
      final directory = await getApplicationDocumentsDirectory();
      final extension =
          RegExp(r'\.[a-zA-Z0-9]{2,5}$')
              .firstMatch(image.name)
              ?.group(0)
              ?.toLowerCase() ??
          '.jpg';
      final safeId = profile.userId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final kind = cover ? 'cover' : 'avatar';
      // A draft must never overwrite the image used by the saved profile.
      path =
          '${directory.path}${Platform.pathSeparator}profile_${kind}_${safeId}_${DateTime.now().microsecondsSinceEpoch}$extension';
      await image.saveTo(path);
    }
    return path;
  }

  void _showUploadError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Зураг сонгоход алдаа гарлаа.')),
      );
  }

  Future<void> _openChat() async {
    final me = readCurrentUserId(ref);
    final group = await ensureGroupChat(
      ref,
      memberIds: [me, widget.userId],
      title: readChatUser(ref, widget.userId)?.name ?? 'Групп',
    );
    if (mounted) context.push(ChatRoutes.thread(widget.tabPath, group.id));
  }
}
