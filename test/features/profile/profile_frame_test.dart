import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_frame.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/user_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame/profile_frame_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

/// Every user gets the same frame, as a backend would send it.
class _FramedProfiles implements ProfileRepository {
  const _FramedProfiles(this.frame);

  final ProfileFrame frame;

  @override
  UserProfile? findProfile(String userId) => UserProfile(
    userId: userId,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    frame: frame,
  );

  @override
  List<ProfileCosmetic> cosmetics() => const [];
}

void main() {
  test('frame JSON keeps order and settings, drops malformed sections', () {
    final frame = ProfileFrame.fromJson({
      'sections': [
        {'type': 'message'},
        {
          'type': 'shelf',
          'settings': {'limit': 6},
        },
        {'settings': <String, Object?>{}},
        'header',
      ],
    });

    expect([for (final s in frame.sections) s.type], ['message', 'shelf']);
    expect(frame.sections.last.settings, {'limit': 6});
    expect(ProfileFrame.fromJson(frame.toJson()).toJson(), frame.toJson());
  });

  test('a user frame is saved and survives a restart', () async {
    final disk = InMemoryStorage();
    final local = LocalState(disk);
    await local.restore();
    ProfileController(local).setFrame(
      userId: 'you',
      frame: const ProfileFrame([ProfileFrameSection('message')]),
    );
    await local.flush();

    final restarted = LocalState(disk);
    await restarted.restore();
    expect(ProfileController(restarted).stateFor('you').frame?.toJson(), {
      'sections': [
        {'type': 'message'},
      ],
    });
  });

  testWidgets('the page renders the user frame and skips unknown sections', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(MockChatRepository()),
        profileRepositoryProvider.overrideWithValue(
          const _FramedProfiles(
            ProfileFrame([
              ProfileFrameSection('hello'),
              ProfileFrameSection('from-a-newer-backend'),
              ProfileFrameSection(ProfileFrameSection.message),
            ]),
          ),
        ),
        profileSectionsProvider.overrideWithValue({
          ...profileSections,
          'hello': (context, profile) =>
              SliverToBoxAdapter(child: Text('hello ${profile.view.userId}')),
        }),
      ],
    );

    expect(find.text('hello sarnai'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-card')), findsNothing);
    expect(find.text('Мессеж бичих'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
