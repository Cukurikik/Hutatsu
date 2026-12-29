import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/repo_extractor.dart';

/// Owner 29 Dec 2026 (ext focus): kBundledExtractorHosts is a
/// hand-written list guarding bundled hosts from repo extractors.
/// This test locks it to the real extractors/*.js files: adding a
/// bundled extractor (or a host) without updating the list -- or
/// the reverse -- fails here, naming the host and its file.
void main() {
  String normalize(String host) {
    var h = host.trim().toLowerCase();
    if (h.startsWith('www.')) h = h.substring(4);
    return h;
  }

  /// Extracts the string literals of the `hosts: [...]` array in
  /// getInfo(). Bracket-matched scan, not a whole-file regex, so
  /// host-like strings elsewhere in the file are ignored.
  List<String> hostsOf(String source, String path) {
    final key = source.indexOf('hosts:');
    expect(key, greaterThanOrEqualTo(0),
        reason: '$path: no hosts: key in getInfo()');
    final open = source.indexOf('[', key);
    expect(open, greaterThan(key), reason: '$path: hosts is not an array');
    var depth = 0;
    var close = -1;
    for (var i = open; i < source.length; i++) {
      if (source[i] == '[') depth++;
      if (source[i] == ']') {
        depth--;
        if (depth == 0) {
          close = i;
          break;
        }
      }
    }
    expect(close, greaterThan(open), reason: '$path: hosts array unclosed');
    final body = source.substring(open + 1, close);
    return [
      for (final m in RegExp(r"""['"]([^'"]+)['"]""").allMatches(body))
        normalize(m.group(1)!),
    ];
  }

  test('kBundledExtractorHosts matches extractors/*.js exactly', () {
    final dir = Directory('extractors');
    expect(dir.existsSync(), isTrue,
        reason: 'extractors/ not found relative to project root');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.js'))
        .where((f) => !f.uri.pathSegments.last.startsWith('_'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(files, isNotEmpty);

    final origin = <String, String>{};
    for (final f in files) {
      final hosts = hostsOf(f.readAsStringSync(), f.path);
      expect(hosts, isNotEmpty, reason: '${f.path}: empty hosts');
      for (final h in hosts) {
        origin.putIfAbsent(h, () => f.path);
      }
    }

    final fromFiles = origin.keys.toSet();
    final missing = fromFiles.difference(kBundledExtractorHosts);
    final extra = kBundledExtractorHosts.difference(fromFiles);
    expect(
      missing,
      isEmpty,
      reason: 'hosts in extractors/*.js missing from '
          'kBundledExtractorHosts: '
          '${missing.map((h) => '$h (${origin[h]})').join(', ')}',
    );
    expect(
      extra,
      isEmpty,
      reason: 'hosts in kBundledExtractorHosts with no bundled '
          'extractor file: ${extra.join(', ')}',
    );
    expect(fromFiles, kBundledExtractorHosts);
  });
}
