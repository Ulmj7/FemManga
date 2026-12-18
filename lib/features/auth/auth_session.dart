import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_state.dart';
import 'application/mobile_auth_controller.dart';
import 'domain/auth_failure.dart';
import 'domain/mobile_auth.dart';

/// Production bootstrap supplies mobileAuth. The store-only form remains an
/// explicit in-memory/demo seam for the existing isolated widget fixtures.
class AuthSession {
  AuthSession(this._store, {this.mobileAuth});

  static const _key = 'auth.session.v1';
  final LocalState _store;
  final MobileAuthController? mobileAuth;

  Listenable get changes => mobileAuth ?? _store;
  AuthUser? get user => mobileAuth?.user;
  bool get loggingOut => mobileAuth?.loggingOut ?? false;
  bool get isAdmin => !signedOut && user?.role == 'ADMIN';
  bool get signedOut => mobileAuth == null
      ? _store.feature(_key)['signedOut'] == true
      : !mobileAuth!.authenticated;

  Future<void> signOut() {
    final mobile = mobileAuth;
    if (mobile != null) return mobile.logout();
    _store.setFeature(_key, {'signedOut': true});
    return Future<void>.value();
  }

  void signIn() {
    if (mobileAuth != null) {
      if (!mobileAuth!.authenticated) throw AuthFailure.expired;
      return;
    }
    _store.setFeature(_key, {'signedOut': false});
  }
}

final authSessionProvider = Provider<AuthSession>(
  (ref) => AuthSession(ref.read(localStateProvider)),
);
