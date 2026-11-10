import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat_navigation.dart';

import 'presentation/profile_page.dart';
import 'profile_routes.dart';

abstract final class ProfileModule {
  /// Profile route mounted under a tab (`<tab>/user/:id`).
  ///
  /// Push glides in right-to-left (slide + fade); pop (X) reverses
  /// left-to-right with the same easing.
  static GoRoute route() => GoRoute(
    path: ProfileRoutes.segment,
    pageBuilder: (context, state) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      return CustomTransitionPage(
        key: state.pageKey,
        child: Consumer(
          builder: (context, ref, _) {
            final account = ref.watch(currentAccountChatUserProvider);
            final id = state.pathParameters['id']!;
            return ProfilePage(
              userId: id == 'you' && account != null ? account.id : id,
            );
          },
        ),
        transitionDuration: Duration(milliseconds: reduceMotion ? 0 : 380),
        reverseTransitionDuration: Duration(
          milliseconds: reduceMotion ? 0 : 320,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final slide = Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic));
          final fade = Tween(begin: 0.0, end: 1.0).chain(
            CurveTween(curve: const Interval(0, 1, curve: Curves.easeOut)),
          );
          return FadeTransition(
            opacity: animation.drive(fade),
            child: SlideTransition(
              position: animation.drive(slide),
              child: child,
            ),
          );
        },
      );
    },
  );
}
