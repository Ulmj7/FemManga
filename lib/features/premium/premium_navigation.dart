import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/premium_api.dart';
import 'premium_routes.dart';

/// Whether this build talks to a server that sells Premium plans.
final premiumAvailableProvider = Provider<bool>(
  (ref) => ref.watch(premiumApiProvider) != null,
);

extension PremiumNavigation on BuildContext {
  void openPremiumPlans() => push(PremiumRoutes.plans);
}
