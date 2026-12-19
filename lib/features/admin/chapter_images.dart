import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:path_provider/path_provider.dart';

/// Chapter pages chosen from the phone's gallery, many at a time.
abstract final class ChapterImages {
  /// The formats the server accepts as pages.
  static const extensions = {'jpg', 'jpeg', 'png', 'webp'};

  /// Opens the gallery with multi-select; tests stand in for it.
  @visibleForTesting
  static Future<List<XFile>> Function() gallery = () {
    // Android's older content picker can fall back to one photo at a time;
    // the system photo picker always lets Admin tick many.
    if (ImagePickerPlatform.instance case final ImagePickerAndroid android) {
      android.useAndroidPhotoPicker = true;
    }
    return ImagePicker().pickMultiImage(requestFullMetadata: false);
  };

  /// Chosen pages, plus how many files were not page images.
  static Future<({List<PlatformFile> pages, int skipped})> pick() async {
    final pages = <PlatformFile>[];
    var skipped = 0;
    for (final file in await gallery()) {
      final page = XFilePage(file);
      if (extensions.contains(page.extension?.toLowerCase())) {
        pages.add(page);
      } else {
        skipped++;
      }
    }
    return (pages: pages, skipped: skipped);
  }

  /// The gallery copies each pick into its own folder in the app cache;
  /// drop those copies once they are no longer needed.
  static Future<void> discard(Iterable<PlatformFile> pages) async {
    final picked = [
      for (final page in pages)
        if (page case XFilePage(:final path?)) path,
    ];
    if (picked.isEmpty) return;
    final String cache;
    try {
      cache = (await getTemporaryDirectory()).path;
    } on Object {
      return;
    }
    for (final path in picked) {
      if (!path.startsWith('$cache/')) continue;
      final file = File(path);
      try {
        // {cache}/{pick}/{name}: the pick folder holds only this copy.
        if (file.parent.parent.path == cache) {
          await file.parent.delete(recursive: true);
        } else {
          await file.delete();
        }
      } on FileSystemException {
        // Android can reclaim the app's cache first.
      }
    }
  }
}

/// The server's page order: text and numbers alternate, numbers by value.
int comparePageNames(String a, String b) {
  final left = _pageKey(a), right = _pageKey(b);
  for (var i = 0; i < left.length && i < right.length; i++) {
    final order = i.isEven
        ? (left[i] as String).compareTo(right[i] as String)
        : (left[i] as BigInt).compareTo(right[i] as BigInt);
    if (order != 0) return order;
  }
  return left.length.compareTo(right.length);
}

List<Object> _pageKey(String name) {
  final text = name.toLowerCase();
  final key = <Object>[];
  var last = 0;
  for (final digits in RegExp(r'\d+').allMatches(text)) {
    key
      ..add(text.substring(last, digits.start))
      ..add(BigInt.parse(digits[0]!));
    last = digits.end;
  }
  return key..add(text.substring(last));
}

/// Names [pages] 0001, 0002… so the server keeps them in this order.
List<PlatformFile> numberedPages(List<PlatformFile> pages) => [
  for (final (index, page) in pages.indexed)
    _NumberedPage(
      page,
      '${(index + 1).toString().padLeft(4, '0')}'
      '${page.extension == null ? '' : '.${page.extension!.toLowerCase()}'}',
    ),
];

final class _NumberedPage extends PlatformFile {
  _NumberedPage(this._page, this.name);

  final PlatformFile _page;
  @override
  final String name;
  @override
  Uri get uri => _page.uri;
  @override
  XFile get xFile => _page.xFile;
  @override
  int? lengthSync() => _page.lengthSync();
  @override
  Future<int?> length() => _page.length();
  @override
  Future<Uint8List> readAsBytes() => _page.readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() => _page.readAsByteStream();
}

/// A local image file presented as a picked page.
final class XFilePage extends PlatformFile {
  XFilePage(this.xFile);

  @override
  final XFile xFile;
  @override
  String get name => xFile.name;
  @override
  Uri get uri => Uri.file(xFile.path);
  @override
  int? lengthSync() => null;
  @override
  Future<int> length() => xFile.length();
  @override
  Future<Uint8List> readAsBytes() => xFile.readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() => xFile.openRead();
}
