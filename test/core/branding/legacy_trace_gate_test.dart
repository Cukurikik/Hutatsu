// Zero legacy-trace gate (owner order 2026-12-19): no legacy project
// name anywhere in the repo, in content or file names. Exemptions:
// the separate GPL/Apache attribution files listed in _gplExempt, and
// the server tree (server/ + test/server/) which the owner decided
// on 2026-12-19 keeps its old service names as-is. Banned literals
// are constructed, never written, so this
// file itself stays clean. Backend hosts of the old project are gone:
// sync/avatar/auth defaults point at .invalid (honestly disabled until
// Hutatsu hosts are provisioned) and the site base is the Hutatsu site.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/legacy_app/legacy_app_service.dart';

final _banned = RegExp('${'zan'}${'getsu'}|${'spy'}${'ou'}|${'watch'}_app',
    caseSensitive: false);

const _gplExempt = <String>{
  'LICENSE',
  'NOTICE.md',
  'LICENSE-Apache-2.0.txt',
};
const _gplExemptPrefixes = <String>[
  'assets/licenses/',
  'packages/hutatsu_source_bridge/LICENSES/',
  'packages/hutatsu_source_bridge/NOTICE.md',
];
const _serverExemptPrefixes = <String>[
  'server/',
  'test/server/',
];
const _skipDirs = <String>{'.git', 'build', '.dart_tool', 'Pods', '.gradle', 'node_modules'};

bool _exempt(String path) =>
    _gplExempt.contains(path) ||
    _gplExemptPrefixes.any(path.startsWith) ||
    _serverExemptPrefixes.any(path.startsWith);

void main() {
  test('zero legacy trace outside GPL attribution and server', () {
    final hits = <String>[];
    for (final entity in Directory('.').listSync(recursive: true)) {
      final path = entity.path.replaceFirst('./', '');
      if (path.split('/').any(_skipDirs.contains)) continue;
      if (_exempt(path)) continue;
      if (_banned.hasMatch(path)) hits.add('filename: $path');
      if (entity is! File) continue;
      String content;
      try {
        content = entity.readAsStringSync();
      } catch (_) {
        continue; // binary asset
      }
      for (final line in content.split('\n')) {
        if (_banned.hasMatch(line)) hits.add('$path: ${line.trim()}');
      }
    }
    expect(hits, isEmpty, reason: hits.take(40).join('\n'));
  });

  test('old backend honestly disabled, Hutatsu site and scheme', () {
    expect(Environment.vpsSyncUrl.value, contains('.invalid'));
    expect(Environment.siteBaseUrl.value, 'https://hutatsu.vercel.app');
    expect(Environment.trackerRedirectScheme, 'hutatsu');
    expect(LegacyAppService.legacyPackage, isEmpty);
    expect(LegacyAppService().supported, isFalse);
  });
}
