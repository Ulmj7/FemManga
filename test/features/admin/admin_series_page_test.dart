import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_api.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_series_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

void main() {
  testWidgets(
    'a manhwa can edit details and confirm chapter and title deletion',
    (tester) async {
      var description = 'Original description';
      var chapters = [
        {'id': 'chapter-2', 'number': 2, 'title': 'Second'},
      ];
      final removed = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
        ..httpClientAdapter = AuthAdapter((request) {
          switch (request.method) {
            case 'GET':
              return authReply({
                'title': 'A manhwa',
                'description': description,
                'chapters': chapters,
              });
            case 'PATCH':
              final form = request.data as FormData;
              description = Map.fromEntries(form.fields)['description']!;
              return authReply(null, status: 204);
            case 'DELETE':
              removed.add(request.path);
              if (request.path == 'admin/chapters/chapter-2') chapters = [];
              return authReply(null, status: 204);
            default:
              throw StateError('Unexpected ${request.method}');
          }
        });
      addTearDown(dio.close);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdminSeriesPage(
                        api: AdminApi(dio),
                        accountId: 'admin',
                        seriesId: 'series',
                      ),
                    ),
                  ),
                  child: const Text('Open manhwa'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open manhwa'));
      await tester.pumpAndSettle();
      expect(find.text('Chapter 2'), findsOneWidget);
      expect(find.text('Original description'), findsOneWidget);
      expect(find.text('Upload chapter'), findsOneWidget);

      await tester.tap(find.text('Edit manhwa'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Updated description',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Updated description'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete chapter 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(removed, isEmpty);

      await tester.tap(find.byTooltip('Delete chapter 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(removed, ['admin/chapters/chapter-2']);
      expect(find.text('No chapters published'), findsOneWidget);

      await tester.tap(find.text('Delete manhwa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(removed, ['admin/chapters/chapter-2', 'admin/series/series']);
      expect(find.text('Open manhwa'), findsOneWidget);
    },
  );
}
