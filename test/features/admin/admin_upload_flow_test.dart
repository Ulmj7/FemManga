import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_api.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_editor.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_page.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/mobile_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart' show InMemoryStorage;

void main() {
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

    final state = LocalState(InMemoryStorage());
    addTearDown(state.dispose);
    final requests = <({String route, String series, List<String?> files})>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        if (request.data case final FormData form) {
          requests.add((
            route: request.path,
            series: Map.fromEntries(form.fields)['seriesId']!,
            files: [for (final file in form.files) file.value.filename],
          ));
          return authReply({'id': 'uploaded'}, status: 201);
        }
        return switch ((request.method, request.path)) {
          ('POST', 'admin/series') => authReply({
            'id': 'new-manhwa',
          }, status: 201),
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
                MangaDetailData(id: 'existing', title: 'Existing manhwa'),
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

    await tap('Add manhwa');
    await tester.enterText(
      find.widgetWithText(TextField, 'Manhwa title'),
      'New manhwa',
    );
    await tap('Create');
    expect(find.text('New manhwa'), findsOneWidget);
    expect(find.text('Upload reel'), findsNothing);

    await tap('Upload chapter');
    await tester.enterText(
      find.widgetWithText(TextField, 'Chapter number'),
      '1',
    );
    await tap('Choose page images');
    expect(find.text('2 pages selected'), findsOneWidget);
    await tap('Publish');
    expect(requests.single.route, 'admin/chapters');
    expect(requests.single.series, 'new-manhwa');
    expect(requests.single.files, ['001.png', '002.png']);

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

  @override
  Future<List<PlatformFile>> pickFiles({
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
    expect(allowedExtensions, ['jpg', 'jpeg', 'png', 'webp']);
    return [_TestFile('001.png'), _TestFile('002.png')];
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
