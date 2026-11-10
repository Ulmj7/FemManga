import 'package:flutter/material.dart';

import '../../../../core/widgets/user_avatar.dart';
import '../../domain/chat_user.dart';

/// Overlapping member avatars for group rows (max 3 + overflow count).
class AvatarStack extends StatelessWidget {
  const AvatarStack(this.members, {super.key});

  final List<ChatUser> members;

  @override
  Widget build(BuildContext context) {
    const size = 40.0;
    final shown = members.take(3).toList();
    final overflow = members.length - shown.length;
    return SizedBox(
      height: size,
      width: size + shown.length * 24.0,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * 24.0,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    width: 2,
                  ),
                ),
                child: UserAvatar(
                  shown[i].avatarPath,
                  size: size,
                  fallbackLabel: shown[i].name,
                ),
              ),
            ),
          if (overflow > 0)
            Positioned(
              left: shown.length * 24.0,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: Border.all(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    width: 2,
                  ),
                ),
                child: Center(
                  child: Text(
                    '+$overflow',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
