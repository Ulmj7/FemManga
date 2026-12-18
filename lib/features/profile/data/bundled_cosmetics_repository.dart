import '../domain/profile_cosmetic.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';
import 'profile_cosmetic_catalog.dart';

class BundledCosmeticsRepository implements ProfileRepository {
  const BundledCosmeticsRepository();

  @override
  UserProfile? findProfile(String userId) => null;

  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}
