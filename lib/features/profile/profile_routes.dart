abstract final class ProfileRoutes {
  /// Nested under a tab so profiles keep the tab's
  /// navigation stack, like manga detail.
  static const segment = 'user/:id';

  static String location(String tabPath, String userId) =>
      '$tabPath/user/${Uri.encodeComponent(userId)}';
}
