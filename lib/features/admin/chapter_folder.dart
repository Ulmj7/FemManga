import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import 'chapter_images.dart';

class ChapterFolder {
  ChapterFolder._(this._directory, this.pages);

  static const _channel = MethodChannel('novelle/admin/chapter_folder');

  final Directory _directory;
  final List<PlatformFile> pages;

  static Future<ChapterFolder?> pick() async {
    final uri = await FilePicker.pickDirectory();
    if (uri == null) return null;
    final result = (await _channel.invokeMapMethod<String, Object?>(
      'copy',
      uri.toString(),
    ))!;
    return ChapterFolder._(Directory(result['path']! as String), [
      for (final entry in result['files']! as List)
        XFilePage(
          XFile(entry['path'] as String, name: entry['name'] as String),
        ),
    ]);
  }

  Future<void> discard() async {
    try {
      await _directory.delete(recursive: true);
    } on FileSystemException {
      // Android can reclaim the app's cache.
    }
  }
}
