import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_api.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_schedule_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

void main() {
  testWidgets('admin can add, edit and remove a release', (tester) async {
    Map<String, Object?>? release;
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        switch ((request.method, request.path)) {
          case ('GET', 'admin/schedule'):
            return authReply([?release]);
          case ('POST', 'admin/schedule'):
          case ('PUT', 'admin/schedule/release'):
            final body = request.data as Map<String, Object?>;
            expect(body['seriesId'], 'title');
            expect(body['date'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
            release = {
              ...body,
              'id': 'release',
              'seriesTitle': 'Example manhwa',
            };
            return authReply(release);
          case ('DELETE', 'admin/schedule/release'):
            release = null;
            return authReply(null, status: 204);
          default:
            throw StateError('Unexpected ${request.method} ${request.path}');
        }
      });
    addTearDown(dio.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminSchedulePage(
          api: AdminApi(dio),
          accountId: 'admin',
          manga: const [MangaDetailData(id: 'title', title: 'Example manhwa')],
        ),
      ),
    );

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Add release'));
    await tap(find.text('Manhwa'));
    await tap(find.text('Example manhwa').last);
    await tap(find.text('Choose release date'));
    await tap(find.text('OK'));
    await tester.enterText(find.byType(TextField), 'Chapter 12');
    await tap(find.text('Save'));
    expect(release?['description'], 'Chapter 12');

    await tap(find.text('Example manhwa'));
    await tester.enterText(find.byType(TextField), 'Chapter 13');
    await tap(find.text('Save'));
    expect(release?['description'], 'Chapter 13');

    await tap(find.byTooltip('Remove release'));
    await tap(find.text('Remove'));
    expect(release, isNull);
    expect(find.text('No scheduled releases'), findsOneWidget);
  });
}
