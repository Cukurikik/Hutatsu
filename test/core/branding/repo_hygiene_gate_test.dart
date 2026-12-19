import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Q12 repo hygiene gate: root stays clean, process docs live in docs/,
// every relative markdown link from root/docs/.github resolves, and a
// root CHANGELOG.md (when present, e.g. after merge) keeps the
// Keep a Changelog shape. History is never trimmed by this gate.
void main() {
  const rootMdAllowlist = {
    'README.md',
    'CONTRIBUTING.md',
    'SECURITY.md',
    'NOTICE.md',
    'CHANGELOG.md',
  };

  test('root has no conflict leftovers and only allowlisted markdown', () {
    final root = Directory('.');
    final offenders = <String>[];
    for (final e in root.listSync()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (name == 'theirs' ||
          name.endsWith('.orig') ||
          name.endsWith('.rej')) {
        offenders.add('conflict leftover: $name');
      }
      if (name.endsWith('.md') && !rootMdAllowlist.contains(name)) {
        offenders.add('process doc belongs in docs/: $name');
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('process docs live in docs/', () {
    expect(File('docs/CLA.md').existsSync(), isTrue);
    expect(File('docs/AI_POLICY.md').existsSync(), isTrue);
  });

  test('relative markdown links resolve', () {
    final files = <File>[
      ...Directory('.')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.md')),
      if (Directory('docs').existsSync())
        ...Directory('docs')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.md')),
      if (File('.github/pull_request_template.md').existsSync())
        File('.github/pull_request_template.md'),
    ];
    final linkRe = RegExp(r'\]\(([^)\s]+)\)');
    final broken = <String>[];
    for (final f in files) {
      final text = f.readAsStringSync();
      for (final m in linkRe.allMatches(text)) {
        var target = m.group(1)!;
        if (target.startsWith('http://') ||
            target.startsWith('https://') ||
            target.startsWith('mailto:') ||
            target.startsWith('#') ||
            target.startsWith('../../')) { // GitHub web-relative
          continue;
        }
        target = target.split('#').first;
        if (target.isEmpty) continue;
        final resolved = File('${f.parent.path}/$target');
        final resolvedDir = Directory('${f.parent.path}/$target');
        if (!resolved.existsSync() && !resolvedDir.existsSync()) {
          broken.add('${f.path} -> $target');
        }
      }
    }
    expect(broken, isEmpty, reason: broken.join('\n'));
  });

  test('CHANGELOG.md keeps Keep a Changelog shape when present', () {
    final changelog = File('CHANGELOG.md');
    if (!changelog.existsSync()) return; // arrives with merge; gate arms then
    final text = changelog.readAsStringSync();
    expect(text, contains('# Changelog'));
    expect(
      RegExp(r'^## \[(Unreleased|\d+\.\d+\.\d+)', multiLine: true)
          .hasMatch(text),
      isTrue,
      reason: 'CHANGELOG.md needs ## [Unreleased] or ## [x.y.z] headings',
    );
  });
}
