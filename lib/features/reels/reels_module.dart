import 'package:flutter_svg/flutter_svg.dart';

import '../../core/router/app_module.dart';
import 'reels_routes.dart';
import 'reels_screen.dart';

/// The Reels icon in the bottom bar and the screen it opens.
final reelsModule = TabModule(
  label: 'Reel',
  icon: SvgPicture.asset('assets/icons/figma/video-octagon.svg'),
  selectedIcon: SvgPicture.asset('assets/icons/figma/video-octagon-active.svg'),
  path: ReelsRoutes.reels,
  screen: const ReelsScreen(),
);
