import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets.dart';
import '../../application/profile_view.dart';
import '../../domain/profile_frame.dart';
import '../effect_animations/effect_animations.dart';
import '../frame_decorations/frame_decorations.dart';
import 'header_section.dart';
import '../account_panels.dart';
import 'message_section.dart';
import 'profile_section.dart';

/// The sections this feature ships, keyed by [ProfileFrameSection.type].
/// To add one: write a [ProfileSectionBuilder] in this folder and list it
/// here.
const profileSections = <String, ProfileSectionBuilder>{
  ProfileFrameSection.header: profileHeaderSection,
  ProfileFrameSection.message: profileMessageSection,
  'account': _accountSection,
  'bookmarks': _bookmarksSection,
  'history': _historySection,
};

// The panels pad themselves by 16; shift them so their text starts on the
// header's left edge instead of further left.
Widget _alignedWithHeader(Widget panel) => SliverPadding(
  padding: const EdgeInsets.only(left: ProfileHeader.contentLeft - 16),
  sliver: SliverToBoxAdapter(child: panel),
);

Widget? _accountSection(BuildContext context, ProfileSectionContext section) =>
    section.view.isMe
    ? _alignedWithHeader(AccountDetailsPanel(ownerId: section.view.userId))
    : null;
Widget? _bookmarksSection(
  BuildContext context,
  ProfileSectionContext section,
) => section.view.isMe
    ? _alignedWithHeader(AccountBookmarksPanel(ownerId: section.view.userId))
    : null;
Widget? _historySection(BuildContext context, ProfileSectionContext section) =>
    section.view.isMe
    ? _alignedWithHeader(AccountHistoryPanel(ownerId: section.view.userId))
    : null;

/// Every section type the app can render. `app/` overrides it to add
/// sections from other features: `{...profileSections, 'shelf': …}`.
final profileSectionsProvider = Provider<Map<String, ProfileSectionBuilder>>(
  (ref) => profileSections,
);

/// Renders a user's [ProfileFrame]: each section in order, skipping types
/// this build does not know (a newer backend may already send them), dressed
/// by the equipped frame decoration (artwork above and below, a post down each
/// side), with the equipped profile effect playing over the top.
class ProfileFrameView extends ConsumerStatefulWidget {
  const ProfileFrameView({
    super.key,
    required this.view,
    required this.actions,
    this.effectReplay = 0,
  });

  final ProfileView view;
  final ProfileFrameActions actions;
  final int effectReplay;

  @override
  ConsumerState<ProfileFrameView> createState() => _ProfileFrameViewState();
}

class _ProfileFrameViewState extends ConsumerState<ProfileFrameView> {
  final _avatarKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final builders = ref.watch(profileSectionsProvider);
    final view = widget.view;
    final decoration = frameDecorations[view.loadout.profileFrameId];
    var avatarAnchorUsed = false;
    Widget? sliverFor(ProfileFrameSection section) {
      final builder = builders[section.type];
      if (builder == null) return null;
      // Saved layouts may repeat a section; anchor only the first header.
      final anchor =
          section.type == ProfileFrameSection.header && !avatarAnchorUsed
          ? _avatarKey
          : null;
      if (anchor != null) avatarAnchorUsed = true;
      return builder(
        context,
        ProfileSectionContext(
          view: view,
          actions: widget.actions,
          section: section,
          avatarKey: anchor,
        ),
      );
    }

    final scroll = CustomScrollView(
      slivers: [
        ?decoration?.topSliver(context),
        for (final section in view.frame.sections) ?sliverFor(section),
        decoration?.bottomSliver(context) ??
            SliverToBoxAdapter(
              child: SizedBox(height: shellBarClearance(context)),
            ),
      ],
    );
    final posts = decoration?.postsOverlay();
    return ProfileEffectLayer(
      effectId: view.loadout.profileEffectId,
      replay: widget.effectReplay,
      avatarKey:
          avatarAnchorUsed &&
              (effectAnimations[view.loadout.profileEffectId]?.protectAvatar ??
                  false)
          ? _avatarKey
          : null,
      child: posts == null
          ? scroll
          : Stack(fit: StackFit.expand, children: [scroll, posts]),
    );
  }
}
