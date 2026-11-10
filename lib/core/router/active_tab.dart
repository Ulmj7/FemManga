import 'package:flutter/foundation.dart';

/// Root location of the bottom-navigation tab on screen, e.g. `/reels`.
///
/// The app shell writes it; a tab compares it with its own route constant,
/// so it does not depend on its position in the navigation bar.
final activeTabLocation = ValueNotifier<String?>(null);
