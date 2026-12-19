import 'package:flutter_svg/flutter_svg.dart';

import '../../core/router/app_module.dart';
import '../manga/manga_routes.dart';
import '../profile/profile_routes.dart';
import 'home_routes.dart';
import 'presentation/home_page.dart';

/// The Home icon in the bottom bar and the screen it opens.
final homeModule = TabModule(
  label: 'Нүүр',
  icon: SvgPicture.asset('assets/icons/figma/home.svg'),
  selectedIcon: SvgPicture.asset('assets/icons/figma/home-active.svg'),
  path: HomeRoutes.home,
  screen: CatalogHome(
    searchLocation: MangaRoutes.catalog,
    profileLocation: ProfileRoutes.location(HomeRoutes.home, 'you'),
  ),
);
