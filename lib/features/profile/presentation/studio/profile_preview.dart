import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/profile_view.dart';
import '../frame/profile_frame_view.dart';
import '../frame/profile_section.dart';

/// Uses the production frame and section registry; no second profile layout.
class ProfilePreview extends StatelessWidget {
  const ProfilePreview({
    super.key,
    required this.view,
    required this.effectReplay,
    required this.onReplay,
    required this.onExpand,
  });

  final ProfileView view;
  final int effectReplay;
  final VoidCallback onReplay;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 20, right: 8),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Урьдчилан харах',
                style: TextStyle(fontSize: 12, color: AppColors.goldLight),
              ),
            ),
            IconButton(
              key: const ValueKey('profile-preview-replay'),
              tooltip: 'Эффект дахин тоглуулах',
              onPressed:
                  view.loadout.profileEffectId != 'effect.none' &&
                      !MediaQuery.disableAnimationsOf(context)
                  ? onReplay
                  : null,
              icon: const Icon(Icons.replay_rounded, size: 20),
            ),
            IconButton(
              key: const ValueKey('profile-preview-expand'),
              tooltip: 'Томруулах',
              onPressed: onExpand,
              icon: const Icon(Icons.open_in_full_rounded, size: 18),
            ),
          ],
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.fieldBorder),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: RepaintBoundary(
                  child: ProfileFrameView(
                    key: const ValueKey('profile-studio-preview'),
                    view: view,
                    effectReplay: effectReplay,
                    actions: const ProfileFrameActions(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
