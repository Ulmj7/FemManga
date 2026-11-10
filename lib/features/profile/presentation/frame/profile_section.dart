import 'package:flutter/material.dart';

import '../../application/profile_view.dart';
import '../../domain/profile_cosmetic.dart';
import '../../domain/profile_frame.dart';

/// What the page hosting a frame lets its sections do.
class ProfileFrameActions {
  const ProfileFrameActions({
    this.customize,
    this.changePresence,
    this.message,
  });

  final VoidCallback? customize;
  final ValueChanged<ProfilePresence>? changePresence;
  final VoidCallback? message;
}

/// What one frame section builds from.
class ProfileSectionContext {
  const ProfileSectionContext({
    required this.view,
    required this.actions,
    required this.section,
    this.avatarKey,
  });

  final ProfileView view;
  final ProfileFrameActions actions;

  /// This section's entry in the frame, with its own settings.
  final ProfileFrameSection section;

  /// Optional anchor for a header's decorated avatar and presence badge.
  final GlobalKey? avatarKey;
}

/// Builds one frame section as a sliver, or returns null to show nothing.
typedef ProfileSectionBuilder = Widget? Function(
  BuildContext context,
  ProfileSectionContext profile,
);
