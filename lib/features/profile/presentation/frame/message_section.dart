import 'package:flutter/material.dart';

import 'profile_section.dart';

/// Lets visitors message the user; hidden on your own profile, and wherever
/// there is nothing to open (a chat without private conversations).
Widget? profileMessageSection(
  BuildContext context,
  ProfileSectionContext profile,
) {
  if (profile.view.isMe || profile.actions.message == null) return null;
  return SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: FilledButton.icon(
        icon: const Icon(Icons.chat_bubble_outline),
        label: const Text('Мессеж бичих'),
        onPressed: profile.actions.message,
      ),
    ),
  );
}
