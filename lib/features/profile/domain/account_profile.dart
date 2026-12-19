import 'dart:typed_data';

Map<String, dynamic> accountObject(Object? value) {
  if (value is! Map) throw const FormatException('Expected account object');
  return Map<String, dynamic>.from(value);
}

String accountText(Map<String, dynamic> value, String key) {
  final text = value[key];
  if (text is! String || text.trim().isEmpty) {
    throw const FormatException('Missing account field');
  }
  return text;
}

String? accountOptionalText(Object? value) =>
    value is String && value.isNotEmpty ? value : null;
DateTime? accountDate(Object? value) {
  if (value == null) return null;
  if (value is! String || DateTime.tryParse(value) == null) {
    throw const FormatException('Invalid account date');
  }
  return DateTime.parse(value).toUtc();
}

bool isSeriesUuid(String value) => RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
).hasMatch(value);

class AccountIdentity {
  const AccountIdentity({required this.id, required this.name, this.avatar});
  factory AccountIdentity.fromJson(Object? value) {
    final json = accountObject(value);
    return AccountIdentity(
      id: accountText(json, 'id'),
      name: accountText(json, 'name'),
      avatar: accountOptionalText(json['avatar']),
    );
  }
  final String id, name;
  final String? avatar;
}

class AccountBookmark {
  const AccountBookmark({required this.seriesId, this.title, this.thumbnail});
  factory AccountBookmark.fromJson(Object? value) {
    final json = accountObject(value);
    final nested = json['series'] is Map ? accountObject(json['series']) : null;
    final id =
        accountOptionalText(json['seriesId']) ??
        accountOptionalText(nested?['id']) ??
        (json['title'] is String ? accountOptionalText(json['id']) : null);
    if (id == null || !isSeriesUuid(id)) {
      throw const FormatException('Invalid bookmark series identity');
    }
    return AccountBookmark(
      seriesId: id,
      title: accountOptionalText(nested?['title'] ?? json['title']),
      thumbnail: accountOptionalText(nested?['thumbnail'] ?? json['thumbnail']),
    );
  }
  final String seriesId;
  final String? title, thumbnail;
  Map<String, Object?> toJson() => {
    'seriesId': seriesId,
    'series': {
      'id': seriesId,
      if (title != null) 'title': title,
      if (thumbnail != null) 'thumbnail': thumbnail,
    },
  };
}

class AccountHistoryPreview {
  const AccountHistoryPreview({
    required this.seriesId,
    this.title,
    this.thumbnail,
    this.episodeId,
    this.number,
  });
  factory AccountHistoryPreview.fromJson(Object? value) {
    final json = accountObject(value);
    final series = json['series'] is Map
        ? accountObject(json['series'])
        : const <String, dynamic>{};
    final episode = json['episode'] is Map
        ? accountObject(json['episode'])
        : const <String, dynamic>{};
    final id = accountOptionalText(json['seriesId'] ?? series['id']);
    if (id == null || !isSeriesUuid(id)) {
      throw const FormatException('Invalid history series identity');
    }
    final number = json['number'] ?? json['episodeNo'] ?? episode['number'];
    if (number != null && (number is! num || !number.isFinite || number < 0)) {
      throw const FormatException('Invalid history number');
    }
    return AccountHistoryPreview(
      seriesId: id,
      title: accountOptionalText(series['title'] ?? json['title']),
      thumbnail: accountOptionalText(series['thumbnail'] ?? json['thumbnail']),
      episodeId: accountOptionalText(json['episodeId'] ?? episode['id']),
      number: number as num?,
    );
  }
  final String seriesId;
  final String? title, thumbnail, episodeId;
  final num? number;
}

List<Object?> accountPreview(Object? value) {
  if (value == null) return const [];
  if (value is List) return value;
  if (value is Map && value['items'] is List) return value['items'] as List;
  throw const FormatException('Invalid account preview');
}

enum AdultVerification { none, pending, declined, approved }

class AccountProfile {
  const AccountProfile({
    required this.identity,
    this.email,
    this.points,
    this.level,
    this.rank,
    this.premiumUntil,
    this.premiumDaysLeft,
    this.ageConfirmedAt,
    this.adultApproved,
    this.adultVerification,
    this.bookmarkPreview = const [],
    this.historyPreview = const [],
  });
  factory AccountProfile.fromJson(Object? value) {
    final json = accountObject(value);
    int? integer(String key, {int min = 0}) {
      final value = json[key];
      if (value == null) return null;
      if (value is! int || value < min) {
        throw const FormatException('Invalid account integer');
      }
      return value;
    }

    final points = json['points'];
    if (points != null && (points is! num || !points.isFinite || points < 0)) {
      throw const FormatException('Invalid points');
    }
    return AccountProfile(
      identity: AccountIdentity.fromJson(json),
      email: accountOptionalText(json['email']),
      points: points as num?,
      level: integer('level'),
      // The server answers 0 for an account that has no rank yet: no points
      // so far, or a staff account.
      rank: json['rank'] == 0 ? null : integer('rank', min: 1),
      premiumUntil: accountDate(json['premiumUntil']),
      premiumDaysLeft: integer('premiumDaysLeft'),
      ageConfirmedAt: accountDate(json['ageConfirmedAt']),
      bookmarkPreview: accountPreview(json['bookmarkPreview'])
          .map(AccountBookmark.fromJson)
          .toList(),
      historyPreview: accountPreview(json['historyPreview'])
          .map(AccountHistoryPreview.fromJson)
          .toList(),
    );
  }
  final AccountIdentity identity;
  final String? email;
  final num? points;
  final int? level, rank, premiumDaysLeft;
  final DateTime? premiumUntil, ageConfirmedAt;

  /// Whether Admin approved this reader for 18+ manhwa, on servers where Admin
  /// decides. Null where readers confirm their own age instead.
  final bool? adultApproved;
  final AdultVerification? adultVerification;
  final List<AccountBookmark> bookmarkPreview;
  final List<AccountHistoryPreview> historyPreview;

  AccountProfile withIdentity(AccountIdentity value) => AccountProfile(
    identity: value,
    email: email,
    points: points,
    level: level,
    rank: rank,
    premiumUntil: premiumUntil,
    premiumDaysLeft: premiumDaysLeft,
    ageConfirmedAt: ageConfirmedAt,
    adultApproved: adultApproved,
    adultVerification: adultVerification,
    bookmarkPreview: bookmarkPreview,
    historyPreview: historyPreview,
  );
  AccountProfile withAge(DateTime? value) => AccountProfile(
    identity: identity,
    email: email,
    points: points,
    level: level,
    rank: rank,
    premiumUntil: premiumUntil,
    premiumDaysLeft: premiumDaysLeft,
    ageConfirmedAt: value,
    adultApproved: adultApproved,
    adultVerification: adultVerification,
    bookmarkPreview: bookmarkPreview,
    historyPreview: historyPreview,
  );
}

class AvatarFile {
  AvatarFile({
    required Uint8List bytes,
    required this.fileName,
    required this.mimeType,
    this.previewPath,
  }) : bytes = Uint8List.fromList(bytes);
  final Uint8List bytes;
  final String fileName, mimeType;
  final String? previewPath;
}

class AvatarTicket {
  const AvatarTicket({
    required this.uploadUrl,
    required this.url,
    required this.objectKey,
    required this.expiresAt,
  });
  final String uploadUrl, url, objectKey;
  final DateTime expiresAt;
  @override
  String toString() => 'AvatarTicket(redacted)';
}
