import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Backend seam for paid access.
///
/// Subscription state is owned by the backend; the frontend only reads it.
/// Features gate on this interface so that no screen computes its own notion
/// of "paid", and so a real implementation can swap in at `bootstrap.dart`
/// with zero UI changes.
abstract interface class Entitlements {
  /// Whether the signed-in user has an active subscription.
  bool get isSubscriber;
}

/// Fixed answer used until the backend is wired in. Mirrors the
/// `EmptyChatRepository` / `LocalCatalog` stand-in pattern.
class StaticEntitlements implements Entitlements {
  const StaticEntitlements({this.isSubscriber = true});

  @override
  final bool isSubscriber;
}

/// Temporary test access until subscription state is supplied by the backend.
final entitlementsProvider = Provider<Entitlements>(
  (ref) => const StaticEntitlements(),
);

/// Where the locked-chapter sheet's "get access" button leads, if anywhere.
final lockedChapterActionProvider = Provider<String?>((ref) => null);

/// What the locked-chapter sheet tells readers about getting access.
final lockedChapterHintProvider = Provider<String>(
  (ref) => 'Худалдан авах үйлчилгээ энэ prototype-д холбогдоогүй. Унших эрх өөрчлөгдөхгүй.',
);
