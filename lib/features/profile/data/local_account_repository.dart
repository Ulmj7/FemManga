import 'dart:convert';

import '../../../core/local_state.dart';
import '../../../core/network/api_failure.dart';
import '../domain/account_profile.dart';
import '../domain/account_repository.dart';
import 'reading_access_api.dart';

/// Stores per-account settings and bookmarks on the device.
class LocalAccountRepository implements AccountRepository {
  LocalAccountRepository({
    required this.identity,
    this.local,
    this.readingAccess,
    this.submitAdultVerification,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    final raw = local?.feature(_key)['users'];
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.key is String && entry.value is Map) {
          _rows[entry.key as String] = Map<String, dynamic>.from(
            entry.value as Map,
          );
        }
      }
    }
  }
  static const _key = 'account.backend.mock.v1';
  final AccountIdentity Function() identity;
  final LocalState? local;

  /// The server's answer for this reader, or null when it could not be read.
  final Future<ReadingAccess?> Function()? readingAccess;
  final Future<ReadingAccess> Function()? submitAdultVerification;
  final DateTime Function() _now;
  final Map<String, Map<String, dynamic>> _rows = {};

  /// The last answer per account, kept so a dropped connection does not look
  /// like a lost pass or a withdrawn 18+ approval.
  final Map<String, ReadingAccess> _access = {};
  final Map<String, String> _uploads = {};
  int _uploadNumber = 0;
  @override
  bool get isMock => false;
  Map<String, dynamic> _row(String id) => _rows.putIfAbsent(id, () => {});
  AccountProfile get _profile => _build();
  AccountProfile _build({ReadingAccess? access}) {
    final base = identity(), row = _row(base.id);
    final saved = _saved(base.id);
    if (access != null) _access[base.id] = access;
    access = _access[base.id];
    return AccountProfile(
      identity: AccountIdentity(
        id: base.id,
        name: accountOptionalText(row['name']) ?? base.name,
        avatar: accountOptionalText(row['avatar']) ?? base.avatar,
      ),
      points: isMock ? 120 : null,
      level: isMock ? 2 : null,
      rank: isMock ? 15 : null,
      premiumUntil: access?.until,
      premiumDaysLeft: access?.daysLeft ?? (isMock ? 0 : null),
      ageConfirmedAt: accountDate(row['ageConfirmedAt']),
      adultApproved: readingAccess == null ? null : access?.adult ?? false,
      adultVerification: access?.verification,
      bookmarkPreview: saved.values.take(3).toList(),
    );
  }

  Map<String, AccountBookmark> _saved(String owner) => {
    for (final item
        in _row(owner)['bookmarks'] is List
            ? _row(owner)['bookmarks'] as List
            : const [])
      if (item is Map)
        AccountBookmark.fromJson(item).seriesId: AccountBookmark.fromJson(item),
  };
  Future<void> _persist() async {
    final store = local;
    if (store == null) return;
    if (store.persistenceError != null) {
      throw const ApiFailure('Төхөөрөмжид хадгалах боломжгүй байна.');
    }
    store.setFeature(_key, {'users': _rows});
    await store.flush();
    if (store.persistenceError != null) {
      throw const ApiFailure('Өөрчлөлтийг төхөөрөмжид хадгалж чадсангүй.');
    }
  }

  @override
  Future<AccountProfile> fetchProfile() async {
    final owner = identity().id;
    final access = await readingAccess?.call();
    return _build(access: identity().id == owner ? access : null);
  }

  @override
  Future<AccountProfile> requestAdultVerification() async {
    final submit = submitAdultVerification;
    if (submit == null) {
      throw const ApiFailure('18+ эрх хүсэх боломжгүй байна.');
    }
    final owner = identity().id;
    final access = await submit();
    if (identity().id != owner) {
      throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
    }
    return _build(access: access);
  }

  @override
  Future<AccountIdentity> rename(String name) async {
    final clean = name.trim();
    if (clean.runes.length < 2 || clean.runes.length > 50) {
      throw const ApiFailure('Нэр 2–50 тэмдэгттэй байна.');
    }
    final before = _profile;
    _row(before.identity.id)['name'] = clean;
    await _persist();
    return AccountIdentity(
      id: before.identity.id,
      name: clean,
      avatar: before.identity.avatar,
    );
  }

  @override
  Future<AvatarTicket> presignAvatar(String fileName, String mimeType) async {
    final id = identity().id, n = ++_uploadNumber;
    return AvatarTicket(
      uploadUrl: 'local-avatar-upload:$id/$n',
      url: 'local-avatar:$id/$n',
      objectKey: 'avatars/$id/$n',
      expiresAt: _now().add(const Duration(minutes: 5)),
    );
  }

  @override
  Future<void> uploadAvatar(AvatarTicket ticket, AvatarFile file) async {
    _uploads[ticket.url] =
        file.previewPath ??
        'data:${file.mimeType};base64,${base64Encode(file.bytes)}';
  }

  @override
  Future<AccountIdentity> saveAvatar(String url) async {
    final avatar = _uploads[url], before = _profile;
    if (avatar == null) throw const ApiFailure('Зураг байршуулагдаагүй байна.');
    _row(before.identity.id)['avatar'] = avatar;
    await _persist();
    return AccountIdentity(
      id: before.identity.id,
      name: before.identity.name,
      avatar: avatar,
    );
  }

  @override
  Future<DateTime?> confirmAge() async {
    final date = _now().toUtc();
    _row(identity().id)['ageConfirmedAt'] = date.toIso8601String();
    await _persist();
    return date;
  }

  @override
  Future<DateTime?> revokeAge() async {
    _row(identity().id)['ageConfirmedAt'] = null;
    await _persist();
    return null;
  }

  @override
  Future<List<AccountBookmark>> fetchBookmarks() async =>
      _saved(identity().id).values.toList();
  @override
  Future<void> addBookmark(String seriesId) async {
    if (!isSeriesUuid(seriesId)) {
      throw const ApiFailure('Манганы ID буруу байна.');
    }
    final owner = identity().id, saved = _saved(identity().id);
    saved.putIfAbsent(seriesId, () => AccountBookmark(seriesId: seriesId));
    _row(owner)['bookmarks'] = saved.values.map((b) => b.toJson()).toList();
    await _persist();
  }

  @override
  Future<void> removeBookmark(String seriesId) async {
    final owner = identity().id,
        saved = _saved(identity().id)..remove(seriesId);
    _row(owner)['bookmarks'] = saved.values.map((b) => b.toJson()).toList();
    await _persist();
  }

  @override
  Future<void> syncBookmarks(List<String> seriesIds) async {
    if (seriesIds.isEmpty || seriesIds.length > 100) {
      throw const ApiFailure('Нэг удаад 1–100 манга синк хийнэ.');
    }
    final owner = identity().id, saved = _saved(identity().id);
    for (final id in seriesIds) {
      if (!isSeriesUuid(id)) throw const ApiFailure('Манганы ID буруу байна.');
      saved.putIfAbsent(id, () => AccountBookmark(seriesId: id));
    }
    _row(owner)['bookmarks'] = saved.values.map((b) => b.toJson()).toList();
    await _persist();
  }
}
