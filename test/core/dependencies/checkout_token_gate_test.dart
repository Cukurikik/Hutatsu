import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// AY66 RB6: token checkout tidak boleh persisten di job yang
/// menjalankan kode pihak ketiga. Workflow contents:read wajib
/// persist-credentials:false di SETIAP langkah actions/checkout;
/// workflow contents:write (push memang butuh token) allowlist
/// persis — workflow write baru wajib keputusan eksplisit di sini.
const _writeAllowlist = {
  'official-plugin-index-republish.yml',
  'regenerate-goldens.yml',
  'regenerate-launcher-icons.yml',
  'release.yml',
};

bool _isWriteWorkflow(String text) => text
    .split('\n')
    .map((l) => l.trim())
    .any((l) => l == 'contents: write');

void main() {
  test('checkout workflow read tidak persisten token', () {
    final dir = Directory('.github/workflows');
    expect(dir.existsSync(), isTrue);
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.yml'))
        .toList();
    expect(files.length, greaterThanOrEqualTo(12));

    var readCheckouts = 0;
    final writeSeen = <String>{};
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final text = file.readAsStringSync();
      expect(
        text.contains('persist-credentials: true'),
        isFalse,
        reason: '$name: persist-credentials true dilarang',
      );
      if (_isWriteWorkflow(text)) {
        writeSeen.add(name);
        continue;
      }
      final lines = text.split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('uses: actions/checkout@')) continue;
        readCheckouts++;
        final window = lines.skip(i + 1).take(3).join('\n');
        expect(
          window.contains('persist-credentials: false'),
          isTrue,
          reason:
              '$name:${i + 1} checkout tanpa persist-credentials:false '
              '— token persisten di .git/config selama job kode pihak ketiga',
        );
      }
    }
    expect(readCheckouts, greaterThanOrEqualTo(11));
    expect(writeSeen, _writeAllowlist,
        reason: 'workflow contents:write berubah — audit AY66 dulu');
  });
}
