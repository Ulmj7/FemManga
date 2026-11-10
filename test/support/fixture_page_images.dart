import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// A valid 1x1 PNG.
final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGPQ0ND4DwACbAF4'
  'RS6SMAAAAABJRU5ErkJggg==',
);

/// Serves a decodable image for the `missing-*` names that page fixtures use.
///
/// The reader only hands off from the inline preview once a page's artwork has
/// produced a frame, so a fixture pointing at a file that does not exist can
/// never trigger it. Every other asset still comes from the real bundle.
class FixturePageImageBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => key.startsWith('missing-')
      ? Future.value(ByteData.sublistView(Uint8List.fromList(_pixel)))
      : rootBundle.load(key);
}

/// Lets queued image decodes finish, then pumps so pages report ready.
///
/// Decoding runs on real threads, so pumping fake async alone never finishes it.
Future<void> settlePageImages(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
}

final _bundle = FixturePageImageBundle();

/// Pass as `MaterialApp(builder: fixturePageImageBuilder)`.
Widget fixturePageImageBuilder(BuildContext context, Widget? child) =>
    DefaultAssetBundle(bundle: _bundle, child: child ?? const SizedBox());
