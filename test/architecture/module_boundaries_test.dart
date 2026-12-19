import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the module rules in Process.md (section 5):
/// `core/` is feature-agnostic, features reach each other only through
/// `<feature>_routes.dart` / `<feature>_navigation.dart`, and only `app/`
/// composes features.
void main() {
  final imports = _libImports();

  test('core depends on neither app nor features', () {
    expect([
      for (final MapEntry(key: file, value: targets) in imports.entries)
        if (file.startsWith('core/'))
          for (final target in targets)
            if (target.startsWith('app/') || target.startsWith('features/'))
              '$file -> $target',
    ], isEmpty);
  });

  test('features never import the app layer', () {
    expect([
      for (final MapEntry(key: file, value: targets) in imports.entries)
        if (file.startsWith('features/'))
          for (final target in targets)
            if (target.startsWith('app/')) '$file -> $target',
    ], isEmpty);
  });

  test('features reach other features only through routes/navigation', () {
    expect([
      for (final MapEntry(key: file, value: targets) in imports.entries)
        if (_feature(file) case final owner?)
          for (final target in targets)
            if (_feature(target) case final other? when other != owner)
              if (target != 'features/$other/${other}_routes.dart' &&
                  target != 'features/$other/${other}_navigation.dart')
                '$file -> $target',
    ], isEmpty);
  });

  // A routes file is only needed once another feature links to it, so a
  // new bottom-bar icon can be a single `<name>_module.dart`.
  test('every feature folder is a module', () {
    final features = Directory('lib/features')
        .listSync()
        .whereType<Directory>()
        .map((dir) => dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty));
    expect([
      for (final name in features)
        if (!File('lib/features/$name/${name}_module.dart').existsSync())
          'features/$name/${name}_module.dart is missing',
    ], isEmpty);
  });
}

const _package = 'package:dollsmanga_mobile_app/';
final _directive = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

/// Maps every `lib/`-relative Dart file to the `lib/`-relative files it
/// imports or exports. SDK and third-party packages are ignored.
Map<String, List<String>> _libImports() => {
  for (final file in Directory('lib').listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      _relative(file.path): [
        for (final match in _directive.allMatches(file.readAsStringSync()))
          ?_resolve(_relative(file.path), match.group(1)!),
      ],
};

String _relative(String path) =>
    path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^lib/'), '');

String? _resolve(String from, String spec) {
  if (spec.startsWith(_package)) return spec.substring(_package.length);
  if (spec.contains(':')) return null;
  return Uri(path: '/$from').resolve(spec).path.substring(1);
}

String? _feature(String file) {
  final segments = file.split('/');
  return segments.length > 2 && segments.first == 'features'
      ? segments[1]
      : null;
}
