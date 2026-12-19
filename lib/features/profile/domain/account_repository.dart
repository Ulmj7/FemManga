import 'account_profile.dart';

abstract interface class AccountRepository {
  bool get isMock;
  Future<AccountProfile> fetchProfile();
  Future<AccountProfile> requestAdultVerification();
  Future<AccountIdentity> rename(String name);
  Future<AvatarTicket> presignAvatar(String fileName, String mimeType);
  Future<void> uploadAvatar(AvatarTicket ticket, AvatarFile file);
  Future<AccountIdentity> saveAvatar(String url);
  Future<DateTime?> confirmAge();
  Future<DateTime?> revokeAge();
  Future<List<AccountBookmark>> fetchBookmarks();
  Future<void> addBookmark(String seriesId);
  Future<void> removeBookmark(String seriesId);
  Future<void> syncBookmarks(List<String> seriesIds);
}
