import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_api.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_editor.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_page.dart';
import 'package:dollsmanga_mobile_app/features/admin/chapter_images.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/mobile_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart' show InMemoryStorage;

void main() {
  test('pages sort exactly as the server orders them', () {
    final names = [
      'page10.jpg',
      '10.png',
      'a1.png',
      '2.png',
      '1a.png',
      'Page2.jpg',
      '1.png',
      'cover.webp',
    ]..sort(comparePageNames);
    expect(names, [
      '1.png',
      '1a.png',
      '2.png',
      '10.png',
      'a1.png',
      'cover.webp',
      'Page2.jpg',
      'page10.jpg',
    ]);
  });

  testWidgets('choosing a chapter folder shows its page count', (tester) async {
    final directory = Directory.systemTemp.createTempSync(
      'chapter-folder-test',
    );
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final originalPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _UploadFiles();
    addTearDown(() => FilePickerPlatform.instance = originalPicker);
    const channel = MethodChannel('novelle/admin/chapter_folder');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      expect(call.method, 'copy');
      expect(call.arguments, 'content://novelle.test/tree/chapter');
      return {
        'path': directory.path,
        'files': [
          {'path': '${directory.path}/0', 'name': '0.jpg'},
          {'path': '${directory.path}/1', 'name': '1.webp'},
          {'path': '${directory.path}/2', 'name': '2.png'},
        ],
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final dio = Dio();
    addTearDown(dio.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AdminEditor(
          api: AdminApi(dio),
          seriesId: 'series',
          accountId: 'admin',
          chapter: true,
        ),
      ),
    );
    final folder = find.text('Choose chapter folder');
    await tester.ensureVisible(folder);
    await tester.tap(folder);
    await tester.pumpAndSettle();
    expect(find.text('3 pages selected'), findsOneWidget);
  });

  testWidgets('manhwa pages and reels use separate pickers and upload routes', (
    tester,
  ) async {
    final originalPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _UploadFiles();
    addTearDown(() => FilePickerPlatform.instance = originalPicker);
    final originalGallery = ChapterImages.gallery;
    addTearDown(() => ChapterImages.gallery = originalGallery);
    final picks = [
      ['002.png', '001.png'],
      ['010.png', 'cover.gif', '001.png'],
    ];
    ChapterImages.gallery = () async => [
      for (final name in picks.removeAt(0))
        // Native XFile names come from the path; sizes tell pages apart.
        XFile.fromData(
          Uint8List(int.tryParse(name.split('.').first) ?? 99),
          path: '/picked/$name',
        ),
    ];

    final state = LocalState(InMemoryStorage());
    addTearDown(state.dispose);
    final requests =
        <
          ({String route, String series, List<String?> files, List<int> sizes})
        >[];
    Object? created;
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        if (request.data case final FormData form) {
          requests.add((
            route: request.path,
            series: Map.fromEntries(form.fields)['seriesId']!,
            files: [for (final file in form.files) file.value.filename],
            sizes: [for (final file in form.files) file.value.length],
          ));
          return authReply({'id': 'uploaded'}, status: 201);
        }
        return switch ((request.method, request.path)) {
          ('POST', 'admin/series') => () {
            created = request.data;
            return authReply({'id': 'new-manhwa'}, status: 201);
          }(),
          ('GET', 'admin/series/new-manhwa') => authReply({
            'title': 'New manhwa',
            'chapters': [],
          }),
          ('GET', 'admin/reels') => authReply([]),
          _ => throw StateError('Unexpected ${request.method} ${request.path}'),
        };
      });
    addTearDown(dio.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWithValue(_AdminSession(state)),
          adminApiProvider.overrideWithValue(AdminApi(dio)),
          catalogProvider.overrideWithValue(
            const LocalCatalog(
              manga: [
                MangaDetailData(
                  id: 'existing',
                  title: 'Existing manhwa',
                  adult: true,
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: AdminPage()),
      ),
    );

    Future<void> tap(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    expect(find.text('18+ · Manage chapters'), findsOneWidget);
    await tap('Add manhwa');
    await tester.enterText(
      find.widgetWithText(TextField, 'Manhwa title'),
      'New manhwa',
    );
    final adult = find.byKey(const ValueKey('admin-series-adult'));
    await tester.ensureVisible(adult);
    await tester.tap(adult);
    await tester.pumpAndSettle();
    await tap('Create');
    expect(created, {'title': 'New manhwa', 'description': '', 'adult': true});
    expect(find.text('New manhwa'), findsOneWidget);
    expect(find.text('Upload reel'), findsNothing);

    await tap('Upload chapter');
    await tester.enterText(
      find.widgetWithText(TextField, 'Chapter number'),
      '1',
    );
    // The gallery picks several at once, and more can be added after.
    await tap('Choose page images');
    expect(find.text('2 pages selected'), findsOneWidget);
    await tap('Add more images');
    expect(find.text('3 pages selected'), findsOneWidget);
    expect(
      find.text(
        'Skipped 1 file that is not JPG, PNG or WebP. '
        'Skipped 1 already chosen image.',
      ),
      findsOneWidget,
    );
    final strip = find.byKey(const ValueKey('chapter-page-strip'));
    Finder page(String name) => find.byKey(ValueKey('page-name:$name'));
    List<String> order() => [
      for (final widget in tester.widgetList(
        find.descendant(
          of: strip,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'page-name:',
                ),
          ),
        ),
      ))
        (widget.key! as ValueKey<String>).value.substring('page-name:'.length),
    ];
    // Gallery names are opaque, so pages keep the order they were tapped.
    expect(order(), ['002.png', '001.png', '010.png']);
    await tester.tap(find.byKey(const ValueKey('remove-page-0')));
    await tester.pumpAndSettle();
    expect(order(), ['001.png', '010.png']);
    // Hold a page, then drag it in front of another.
    final drag = await tester.startGesture(tester.getCenter(page('010.png')));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await drag.moveBy(const Offset(-40, 0));
    await tester.pump();
    await drag.moveBy(const Offset(-60, 0));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(order(), ['010.png', '001.png']);
    await tap('Publish');
    expect(requests.single.route, 'admin/chapters');
    expect(requests.single.series, 'new-manhwa');
    // Numbered by position, so the server keeps the strip's order.
    expect(requests.single.files, ['0001.png', '0002.png']);
    expect(requests.single.sizes, [10, 1]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Manage Reels');
    await tap('Upload reel');
    await tap('Choose MP4');
    expect(find.text('reel.mp4'), findsOneWidget);
    await tap('Series');
    await tap('Existing manhwa');
    await tap('Publish');
    expect(requests.last.route, 'admin/reels');
    expect(requests.last.series, 'existing');
    expect(requests.last.files, ['reel.mp4']);
    expect(requests, hasLength(2));
  });
}

class _AdminSession extends AuthSession {
  _AdminSession(super.store);

  @override
  AuthUser get user => AuthUser(
    id: 'admin',
    email: 'admin@example.test',
    name: 'Admin',
    role: 'ADMIN',
    createdAt: DateTime.utc(2026),
  );
}

class _UploadFiles extends FilePickerPlatform {
  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => Uri.parse('content://novelle.test/tree/chapter');

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['mp4']);
    return _TestFile('reel.mp4');
  }
}

final class _TestFile extends PlatformFile {
  _TestFile(this.name);

  @override
  final String name;
  final _bytes = Uint8List.fromList([1, 2, 3]);

  @override
  Uri get uri => Uri.file(name);

  @override
  XFile get xFile => XFile.fromData(_bytes, name: name);

  @override
  int lengthSync() => _bytes.length;

  @override
  Future<int> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}
