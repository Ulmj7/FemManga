import 'package:dollsmanga_mobile_app/features/profile/domain/account_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// `GET /user/me` as the backend builds it (`UserProfileService.getProfile`),
/// not as the fixtures of the other tests imagine it.
Map<String, Object?> _profile({Object? rank = 0, Object? points = 0}) => {
  'id': '0d4cf054-ab58-4489-8328-27b8c667ec88',
  'name': 'Test',
  'email': 'test@example.com',
  'role': 'USER',
  'avatar': null,
  'premiumUntil': null,
  'points': points,
  'level': 1,
  'totalReads': 0,
  'rank': rank,
  'createdAt': '2026-10-12T15:00:00.000Z',
  'premiumDaysLeft': 0,
  'premiumSource': null,
  'packageName': null,
  'subscriptionStartDate': null,
  'subscriptionEndDate': null,
  'pendingSubscriptionId': null,
  'pendingSubscriptionCreatedAt': null,
  'pendingPackageName': null,
  'bookmarkCount': 1,
  'historyCount': 1,
  'ageConfirmedAt': null,
  'bookmarkPreview': [
    {
      'id': '5c77f359-7afa-411c-bdc3-f5ab99c861e7',
      'title': 'Манга',
      'thumbnail': 'https://img.example.com/t.webp',
      'banner': null,
      'status': {'id': 'status-ongoing', 'name': 'Үргэлжилж буй'},
      'episodeCount': 7,
      'bookmarkedAt': '2026-10-14T07:00:00.000Z',
    },
  ],
  'historyPreview': [
    {
      'seriesId': '5c77f359-7afa-411c-bdc3-f5ab99c861e7',
      'title': 'Манга',
      'thumbnail': null,
      'banner': null,
      'status': {'id': 'status-ongoing', 'name': 'Үргэлжилж буй'},
      'episodeNo': 12,
      'progress': 45,
      'lastReadAt': '2026-10-14T07:17:06.347Z',
    },
  ],
};

void main() {
  test('a new account has rank 0 and still loads, as unranked', () {
    final profile = AccountProfile.fromJson(_profile());

    expect(profile.rank, isNull);
    expect(profile.points, 0);
    expect(profile.premiumDaysLeft, 0);
    expect(profile.bookmarkPreview.single.title, 'Манга');
  });

  test('a ranked account keeps its rank, and points may be fractional', () {
    final profile = AccountProfile.fromJson(_profile(rank: 18, points: 13.5));

    expect(profile.rank, 18);
    expect(profile.points, 13.5);
  });

  test('a rank below 0 or a fraction is still refused', () {
    for (final rank in <Object>[-1, 1.5, '3']) {
      expect(
        () => AccountProfile.fromJson(_profile(rank: rank)),
        throwsFormatException,
        reason: '$rank',
      );
    }
  });

  test('the history preview reads the episode number from episodeNo', () {
    final preview = AccountProfile.fromJson(_profile()).historyPreview.single;

    expect(preview.number, 12);
    expect(preview.seriesId, '5c77f359-7afa-411c-bdc3-f5ab99c861e7');
  });
}
