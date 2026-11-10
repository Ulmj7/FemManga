import '../domain/profile_cosmetic.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';
import 'mock_profiles.dart';
import 'profile_cosmetic_catalog.dart';

/// Serves the bundled mock profiles and cosmetic catalog.
class MockProfileRepository implements ProfileRepository {
  const MockProfileRepository();

  @override
  UserProfile? findProfile(String userId) => MockProfiles.find(userId);

  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}
