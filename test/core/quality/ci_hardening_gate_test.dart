import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang CI hardening (20 Des 2026): pin SHA tetap, tidak ada action
/// v4/Node 20 yang deprecated, setiap workflow punya timeout, dan
/// temuan info analyzer dijaga ratchet — bukan bebas lewat
/// --no-fatal-infos.
void main() {
  final workflowDir = Directory('.github/workflows');
  final files = workflowDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.yml'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('ada workflow untuk diperiksa', () {
    expect(files, isNotEmpty);
  });

  test('semua uses dipin SHA penuh 40 hex + komentar versi', () {
    final uses = RegExp(r'uses:\s*(\S+)');
    final pinned = RegExp(r'^[\w.-]+/[\w.-]+@[0-9a-f]{40}$');
    for (final f in files) {
      for (final line in f.readAsLinesSync()) {
        final m = uses.firstMatch(line);
        if (m == null) continue;
        expect(pinned.hasMatch(m.group(1)!), isTrue,
            reason: '${f.path}: uses tidak dipin SHA: ${line.trim()}');
        expect(line, contains(RegExp(r'# v\d+\.\d+\.\d+')),
            reason: '${f.path}: pin tanpa komentar versi: ${line.trim()}');
      }
    }
  });

  test('tidak ada action deprecated Node 20 (v4 line)', () {
    // checkout/setup-java/setup-node: v5 = Node 24 pertama.
    // upload-artifact: v5 masih Node 20, v6 = Node 24 pertama.
    // softprops/action-gh-release: v2 Node 20, v3 Node 24.
    final minMajor = <String, int>{
      'actions/checkout': 5,
      'actions/setup-java': 5,
      'actions/setup-node': 5,
      'actions/upload-artifact': 6,
      'actions/download-artifact': 8,
      'softprops/action-gh-release': 3,
    };
    final uses = RegExp(r'uses:\s*([\w.-]+/[\w.-]+)@[0-9a-f]{40} # v(\d+)\.');
    for (final f in files) {
      for (final m in uses.allMatches(f.readAsStringSync())) {
        final min = minMajor[m.group(1)];
        if (min == null) continue;
        expect(int.parse(m.group(2)!), greaterThanOrEqualTo(min),
            reason: '${f.path}: ${m.group(1)} v${m.group(2)} di bawah '
                'minimum Node 24 v$min');
      }
    }
  });

  test('setiap workflow punya timeout-minutes job', () {
    for (final f in files) {
      final text = f.readAsStringSync();
      // Job-level timeout = indentasi 4 spasi di bawah runs-on.
      expect(text, contains(RegExp(r'\n    timeout-minutes: \d+')),
          reason: '${f.path}: job tanpa timeout-minutes');
    }
  });

  test('ci.yml: ratchet info + timeout suite >13k', () {
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(ci, contains('INFO_RATCHET_BASELINE: "0"'));
    expect(ci, contains('flutter analyze --no-fatal-infos'));
    expect(ci, contains(r'if [ "$infos" -gt "$INFO_RATCHET_BASELINE" ]'));
    // Rotasi RB4 vc23898: suite 16.340 test melewati hang guard
    // Test 45 menit di runner 2-vCPU (run 51224320657 timeout,
    // bukan gagal test), guard Test 60 dan job 105 menit.
    expect(ci, contains('timeout-minutes: 210')); // job
    expect(ci, contains('timeout-minutes: 150')); // test step
    expect(ci, contains('timeout-minutes: 40')); // build step
    expect(ci, isNot(contains('timeout-minutes: 25')));
    // vc23924: suite dipecah 16 shard paralel (8 shard tidak
    // seimbang 46-67m), build menunggu test.
    expect(ci, contains('--total-shards=16'));
    expect(ci, contains('--shard-index=\${{ matrix.shard }}'));
    expect(ci, contains('shard: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]'));
    expect(ci, contains('needs: test'));
  });

  test('semua flutter pub get workflow enforce-lockfile', () {
    var seen = 0;
    for (final f in files) {
      for (final line in f.readAsLinesSync()) {
        if (!line.contains('run: flutter pub get')) continue;
        seen++;
        expect(line, contains('--enforce-lockfile'),
            reason: '${f.path}: pub get tanpa --enforce-lockfile');
      }
    }
    expect(seen, greaterThanOrEqualTo(9),
        reason: 'workflow pub get menyusut tanpa alasan');
  });

  test('cancel-in-progress hanya pull_request di workflow push', () {
    // Workflow jadwal (nightly/patrol) boleh membatalkan run lama:
    // tidak ada verdict head di sana. Workflow yang terpicu push
    // tidak boleh: push berikutnya akan membatalkan verdict head
    // sebelumnya sebelum selesai.
    for (final f in files) {
      final text = f.readAsStringSync();
      if (!text.contains(RegExp(r'\n  push:'))) continue;
      expect(text, isNot(contains('cancel-in-progress: true')),
          reason: '${f.path}: push bisa membatalkan verdict head');
      final cancel = text
          .split('\n')
          .firstWhere((l) => l.trim().startsWith('cancel-in-progress:'),
              orElse: () => '');
      expect(cancel, contains('pull_request'),
          reason: '${f.path}: cancel harus khusus pull_request');
    }
  });

  test('artefak debug CI/nightly diverifikasi ABI-nya', () {
    for (final path in [
      '.github/workflows/ci.yml',
      '.github/workflows/nightly.yml',
    ]) {
      final text = File(path).readAsStringSync();
      expect(text, contains('Verify debug APKs per ABI'), reason: path);
      expect(text, contains('tool/verify_split_apk.py --mode debug'),
          reason: path);
      expect(text, contains('for abi in armeabi-v7a arm64-v8a x86_64'),
          reason: path);
      expect(text, contains('--split-per-abi'), reason: path);
      // Urutan: build -> verifikasi -> upload.
      expect(text.indexOf('Build debug APK'),
          lessThan(text.indexOf('Verify debug APKs per ABI')),
          reason: path);
      expect(text.indexOf('Verify debug APKs per ABI'),
          lessThan(text.indexOf('Upload APK')),
          reason: path);
    }
  });

  test('fallback QuickJS dipin sha256, bukan hanya ukuran', () {
    const sha =
        '38e8e9fd71bb040ef3bfb26b32b8866687be20492c1f03ed0c31578abeecf9da';
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(ci, contains('echo "$sha  \$SO" | sha256sum -c -'));
    expect(ci, isNot(contains('stat -c%s')));
    // Mirror lokal ci-server.sh memakai pin yang sama.
    final server = File('scripts/ci-server.sh').readAsStringSync();
    expect(server, contains('echo "$sha  \$SO" | sha256sum -c -'));
    expect(server, isNot(contains('stat -c%s')));
  });

  test('abiFilters hanya satu blok di build.gradle.kts', () {
    final gradle =
        File('android/app/build.gradle.kts').readAsStringSync();
    expect(RegExp(r"^\s+abiFilters", multiLine: true).allMatches(gradle).length, 1,
        reason: 'blok abiFilters ganda kembali');
    expect(
      gradle,
      contains(
          'abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a", "x86_64"))'),
    );
  });

  // ---- AY5 hardening workflow (22 Des 2026) ----

  test('AY5: persist-credentials false kecuali job commit push', () {
    // Job commit (official/goldens/icons) adalah satu-satunya
    // checkout yang mempersist token, karena ia git push; semua
    // checkout lain tidak boleh meninggalkan token di .git/config
    // untuk langkah berikutnya (pub get, generator, publish R2).
    const commitFiles = {
      'official-plugin-index-republish.yml',
      'regenerate-goldens.yml',
      'regenerate-launcher-icons.yml',
    };
    // Siklus44 warisan review39 #2: hitungan per-file meloloskan
    // checkout generate/commit yang tertukar. Per-job: slice
    // generate/publish SEMUA checkout persist-credentials: false,
    // slice commit tepat 1 checkout tanpa persist (yang push).
    const commitMarkers = {
      'official-plugin-index-republish.yml': '\n  commit-index:',
      'regenerate-goldens.yml': '\n  commit:',
      'regenerate-launcher-icons.yml': '\n  commit:',
    };
    int unpersistedIn(String slice) {
      final lines = slice.split('\n');
      var n = 0;
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('uses: actions/checkout@')) continue;
        // Siklus45 jarum review44 #2: komentar
        // persist-credentials: false di window tidak dihitung.
        final window = lines
            .skip(i)
            .take(3)
            .where((l) => !l.trimLeft().startsWith('#'))
            .join('\n');
        if (!RegExp(r'persist-credentials:\s*false\s*$',
                multiLine: true)
            .hasMatch(window)) {
          n++;
        }
      }
      return n;
    }

    for (final e in commitMarkers.entries) {
      final text =
          File('.github/workflows/${e.key}').readAsStringSync();
      final at = text.indexOf(e.value);
      expect(at, greaterThan(0), reason: e.key);
      expect(unpersistedIn(text.substring(0, at)), 0,
          reason: '${e.key}: checkout job generate/publish tanpa '
              'persist-credentials: false (token bocor ke '
              'generator/publish)');
      expect(unpersistedIn(text.substring(at)), 1,
          reason: '${e.key}: job commit harus tepat 1 checkout '
              'berpersist untuk git push');
    }
    for (final f in files) {
      final lines = f.readAsLinesSync();
      var unpersisted = 0;
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('uses: actions/checkout@')) continue;
        final window = lines
            .skip(i)
            .take(3)
            .where((l) => !l.trimLeft().startsWith('#'))
            .join('\n');
        if (!RegExp(r'persist-credentials:\s*false\s*$',
                multiLine: true)
            .hasMatch(window)) {
          unpersisted++;
        }
      }
      final name = f.path.split('/').last;
      expect(unpersisted, commitFiles.contains(name) ? 1 : 0,
          reason: '${f.path}: checkout tanpa persist-credentials: '
              'false = $unpersisted');
    }
  });

  test('AY5: runner + toolchain dipin, tidak mengambang latest/major', () {
    for (final f in files) {
      final text = f.readAsStringSync();
      expect(text, isNot(contains('runs-on: ubuntu-latest')),
          reason: f.path);
      expect(text, isNot(contains('runs-on: macos-latest')),
          reason: f.path);
      for (final m
          in RegExp(r'java-version: "([^"]+)"').allMatches(text)) {
        expect(m.group(1), matches(RegExp(r'^\d+\.\d+\.\d+$')),
            reason: '${f.path}: java ${m.group(1)} mengambang');
      }
      for (final m
          in RegExp(r'node-version: "([^"]+)"').allMatches(text)) {
        expect(m.group(1), matches(RegExp(r'^\d+\.\d+\.\d+$')),
            reason: '${f.path}: node ${m.group(1)} mengambang');
      }
      for (final m
          in RegExp(r'flutter-version: "([^"]+)"').allMatches(text)) {
        expect(m.group(1), matches(RegExp(r'^\d+\.\d+\.\d+$')),
            reason: '${f.path}: flutter ${m.group(1)} mengambang');
      }
    }
  });

  test('AY5: official republish write terpisah dari secret R2', () {
    final text = File('.github/workflows/'
            'official-plugin-index-republish.yml')
        .readAsStringSync();
    expect(text, contains('permissions:\n  contents: read'));
    final commitAt = text.indexOf('  commit-index:');
    expect(commitAt, greaterThan(0));
    final publish = text.substring(0, commitAt);
    final commit = text.substring(commitAt);
    expect(publish, contains('secrets.R2_'));
    expect(publish, isNot(contains('contents: write')));
    // Siklus45 jarum review44 #2 + siklus46 jarum review45 #1:
    // write-all / spasi ganda / kunci berkutip ("contents":
    // write sah di YAML) tidak boleh melewati larangan.
    final publishCode = publish
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('#'))
        .join('\n');
    expect(
        RegExp(r'''["']?contents["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
            .hasMatch(publishCode),
        isFalse,
        reason: 'contents write pola longgar di slice publish');
    expect(
        RegExp(r'''["']?permissions["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write-all|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write-all\b)''')
            .hasMatch(publishCode),
        isFalse,
        reason: 'permissions write-all di slice publish');
    // Siklus50 jarum review49 #4: nilai tag !!str write +
    // folded scalar '> write' baris berikut kini tertangkap
    // regex di atas (basis nol; parser GitHub belum
    // diverifikasi menerima tag/anchor — gate teks lebih
    // ketat, bukan klaim exploitable). Anchor
    // permissions: *alias di luar slice juga dilarang.
    // Siklus52 jarum review51 #5+#2: komentar ekor header
    // block (>- # c), kombinasi anchor+tag dua token
    // (&a !!str / !!str &a), dan anchor-def scope release
    // yang asimetri siklus51 kini tertangkap semua slice
    // (parser GitHub belum terverifikasi).
    // Siklus51 jarum review50 #3: folded chomping/indent
    // >-/ >2, literal block |, dan anchor-def &a write
    // kini tertangkap regex scope/contents/write-all di
    // semua slice (PyYAML reviewer men-decode jadi write;
    // parser GitHub belum terverifikasi — jangan klaim
    // exploitable). Escape kunci "\u0069d-token" sudah
    // tertangkap larangan escape slice di bawah.
    expect(
        RegExp(r'''["']?permissions["']?\s*:\s*\*''')
            .hasMatch(publishCode),
        isFalse,
        reason: 'permissions anchor alias di slice publish');
    // Siklus49 jarum review48 #1: scope write selain contents
    // di slice publish (job ber-secret R2 bisa mint OIDC
    // id-token) belum dilarang — hanya slice commit dipin
    // siklus48. Daftar scope GitHub lengkap (15), polos/berkutip.
    expect(
        RegExp(r'''["']?(id-token|actions|packages|pull-requests|'''
                r'''issues|checks|statuses|deployments|'''
                r'''security-events|attestations|workflows|'''
                r'''discussions|pages|repository-projects|models)["']?'''
                r'''\s*:\s*(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
            .hasMatch(publishCode),
        isFalse,
        reason: 'scope write selain contents di slice publish');
    // Siklus47 jarum review46 #5: kunci YAML escape ganda-kutip
    // ("cont\\u0065nts": write) di-decode parser GitHub tapi lolos
    // regex kunci. Slice publish tidak punya escape \\u/\\x sah.
    expect(
        RegExp(r'\\(u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|U[0-9a-fA-F]{8})')
            .hasMatch(publishCode),
        isFalse,
        reason: 'escape YAML \\u/\\x/\\U di slice publish');
    expect(publish, isNot(contains('git push')));
    expect(commit, contains('contents: write'));
    // Siklus48 jarum review47 #1: contains contents:write saja
    // meloloskan scope write lain (id-token/actions/packages)
    // polos maupun escape di slice commit. Blok permissions
    // commit dipin persis satu-satunya + escape dilarang di
    // slice commit (basis 92f8426e nol escape sah di sana).
    expect(
        'permissions:\n      contents: write\n    steps:'
            .allMatches(commit)
            .length,
        1,
        reason: 'blok permissions commit official berubah');
    final commitCode = commit
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('#'))
        .join('\n');
    expect(
        RegExp(r'\\(u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|U[0-9a-fA-F]{8})')
            .hasMatch(commitCode),
        isFalse,
        reason: 'escape YAML di slice commit official');
    expect(
        RegExp(r'''["']?(id-token|actions|packages|pull-requests|'''
                r'''issues|checks|statuses|deployments|'''
                r'''security-events|attestations|workflows|'''
                r'''discussions|pages|repository-projects|models)["']?'''
                r'''\s*:\s*(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
            .hasMatch(commitCode),
        isFalse,
        reason: 'scope write selain contents di commit official');
    // Siklus49 jarum review48 #1: kunci permissions kedua
    // write-all di slice commit lolos pin blok persis + regex
    // scope (write-all hanya dilarang publish/generate).
    expect(
        RegExp(r'''["']?permissions["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write-all|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write-all\b)''')
            .hasMatch(commitCode),
        isFalse,
        reason: 'permissions write-all di commit official');
    expect(
        RegExp(r'''["']?permissions["']?\s*:\s*\*''')
            .hasMatch(commitCode),
        isFalse,
        reason: 'permissions anchor alias di commit official');
    expect(commit, isNot(contains('secrets.R2_')));
    expect(commit, contains('actions/download-artifact@'));
  });

  test('AY5: regenerate generate read, commit write terpisah', () {
    const visualNames = {
      '.github/workflows/regenerate-goldens.yml':
          'name: regenerated-goldens-\${{ github.sha }}',
      '.github/workflows/regenerate-launcher-icons.yml':
          'name: regenerated-launcher-icons-\${{ github.sha }}',
    };
    const tarGuards = {
      '.github/workflows/regenerate-goldens.yml': [
        r"grep -vE '^(test/goldens(/ci)?|test/download/goldens|test/features/auth/goldens|test/features/backup/goldens|test/features/detail/goldens|test/features/onboarding/goldens|test/features/profiles/goldens|test/features/reader/goldens|test/features/settings/goldens|test/features/sources/goldens|test/golden/goldens|test/provider/goldens)(/[^/]+\.png|/)?$'",
      ],
      '.github/workflows/regenerate-launcher-icons.yml': [
        r"grep -vE '^(android/app/src/main/AndroidManifest\.xml|android/app/src/main/res/mipmap-[a-z0-9-]+(/ic_launcher(_fg|_foreground|_background)?\.(png|xml)|/)?|android/app/src/main/res/(drawable|values)/ic_launcher_background\.xml|ios/Runner/Assets\.xcassets/AppIcon\.appiconset(/[^/]+\.(png|json)|/)?)$'",
        r'''sed -E 's/android:(roundIcon|icon)="@[A-Za-z0-9_./-]*"//g' | grep -E '(=|<)' ''',
      ],
    };
    for (final path in visualNames.keys) {
      final text = File(path).readAsStringSync();
      final commitAt = text.indexOf('\n  commit:');
      expect(commitAt, greaterThan(0), reason: path);
      final generate = text.substring(0, commitAt);
      final commit = text.substring(commitAt);
      expect(generate, contains('contents: read'), reason: path);
      // Siklus44 warisan review39 #2: slice generate dilarang
      // contents: write sama sekali (beda dari test official).
      // Komentar header menyebut contents: write; yang dilarang
      // baris non-komentar (izin nyata) di slice generate.
      final generateCode = generate
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(generateCode, isNot(contains('contents: write')),
          reason: path);
      // Siklus45 jarum review44 #2 + siklus46 jarum review45
      // #1: write-all / spasi ganda / kunci berkutip melewati
      // substring persis di atas.
      expect(
          RegExp(r'''["']?contents["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
              .hasMatch(generateCode),
          isFalse,
          reason: '$path: contents write pola longgar di generate');
      expect(
          RegExp(r'''["']?permissions["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write-all|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write-all\b)''')
              .hasMatch(generateCode),
          isFalse,
          reason: '$path: permissions write-all di generate');
      expect(
          RegExp(r'''["']?permissions["']?\s*:\s*\*''')
              .hasMatch(generateCode),
          isFalse,
          reason: '$path: permissions anchor alias di generate');
      // Siklus49 jarum review48 #1: scope write selain
      // contents di slice generate belum dilarang.
      expect(
          RegExp(r'''["']?(id-token|actions|packages|'''
                  r'''pull-requests|issues|checks|statuses|'''
                  r'''deployments|security-events|attestations|'''
                  r'''workflows|discussions|pages|'''
                  r'''repository-projects|models)["']?'''
                  r'''\s*:\s*(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
              .hasMatch(generateCode),
          isFalse,
          reason: '$path: scope write selain contents di generate');
      // Siklus47 jarum review46 #5: escape kunci YAML ganda-kutip
      // lolos regex kunci; slice generate tanpa escape sah.
      expect(
          RegExp(r'\\(u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|U[0-9a-fA-F]{8})')
              .hasMatch(generateCode),
          isFalse,
          reason: '$path: escape YAML \\u/\\x/\\U di generate');
      expect(generate, isNot(contains('git push')), reason: path);
      // Warisan review39 #3 + siklus45 jarum review44 #1: nama
      // artefak VISUAL persis per workflow (substring SHA saja
      // lolos palsu karena nama tar sudah memuatnya).
      expect(generate, contains(visualNames[path]), reason: path);
      expect(commit, contains('contents: write'), reason: path);
      // Siklus48 jarum review47 #1: sama seperti official —
      // blok permissions commit regen dipin persis, escape
      // YAML + scope write selain contents dilarang di slice
      // commit (basis 92f8426e nol escape sah di sana).
      expect(
          'permissions:\n      contents: write\n    steps:'
              .allMatches(commit)
              .length,
          1,
          reason: '$path: blok permissions commit berubah');
      final commitCode = commit
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(
          RegExp(r'\\(u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|'
                  r'U[0-9a-fA-F]{8})')
              .hasMatch(commitCode),
          isFalse,
          reason: '$path: escape YAML di slice commit');
      expect(
          RegExp(r'''["']?(id-token|actions|packages|'''
                  r'''pull-requests|issues|checks|statuses|'''
                  r'''deployments|security-events|attestations|'''
                  r'''workflows|discussions|pages|'''
                  r'''repository-projects|models)["']?'''
                  r'''\s*:\s*(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
              .hasMatch(commitCode),
          isFalse,
          reason: '$path: scope write selain contents di commit');
      // Siklus49 jarum review48 #1: write-all kunci kedua
      // di slice commit regen juga dilarang.
      expect(
          RegExp(r'''["']?permissions["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write-all|[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write-all\b)''')
              .hasMatch(commitCode),
          isFalse,
          reason: '$path: permissions write-all di commit');
      expect(
          RegExp(r'''["']?permissions["']?\s*:\s*\*''')
              .hasMatch(commitCode),
          isFalse,
          reason: '$path: permissions anchor alias di commit');
      // Warisan review39 #1: job commit memvalidasi member tar
      // sebelum extract, rm tujuan lama, git add -A (deletion
      // ikut ter-stage, tidak basi tertinggal).
      expect(commit, contains(r'tar -tf "$RUNNER_TEMP/regenerated-'),
          reason: path);
      expect(commit.indexOf(r'tar -tf "$RUNNER_TEMP/regenerated-'),
          lessThan(commit.indexOf('tar -xf')),
          reason: '$path: validasi member tar harus sebelum '
              'extract');
      // Siklus45 jarum review44 #3+#4: pola allowlist tar +
      // penolakan ../absolut/symlink/hardlink persis di guard,
      // bukan hanya needle perintah tar -tf (regex BAD bisa
      // dilonggarkan tanpa gate merah sebelumnya).
      for (final guard in tarGuards[path]!) {
        expect(commit, contains(guard),
            reason: '$path: guard tar persis hilang/dilonggarkan');
      }
      expect(commit, contains(r"grep -E '(^/|(^|/)\.\.(/|$))'"),
          reason: '$path: guard member ../absolut hilang');
      expect(commit, contains(r"grep -E '^[lh]'"),
          reason: '$path: guard symlink/hardlink hilang');
      expect(commit, contains('exit 1'), reason: path);
      // Siklus46 jarum review45 #3: exit 1 di mana saja + string
      // guard persis tidak membuktikan kondisi guard tidak
      // diinversi/dineuter. Assert blok guard utuh (kondisi +
      // echo + exit + fi) per workflow + larang bentuk inversi.
      final guardBlocks = <String, List<String>>{
        '.github/workflows/regenerate-goldens.yml': [
          'if [ -n "\$BAD" ]; then\n'
              '            echo "::error::member tar goldens di luar '
              'allowlist"\n'
              '            echo "\$BAD"\n'
              '            exit 1\n'
              '          fi',
          'if [ -n "\$BAD\$LINK" ]; then\n'
              '            echo "::error::member tar goldens '
              '../absolut/symlink/hardlink ditolak"\n'
              '            echo "\$BAD\$LINK"\n'
              '            exit 1\n'
              '          fi',
          'if [ -n "\$OTHER" ]; then\n'
              '            echo "::error::unexpected tracked files '
              'in goldens artifact"\n'
              '            echo "\$OTHER"\n'
              '            exit 1\n'
              '          fi',
        ],
        '.github/workflows/regenerate-launcher-icons.yml': [
          'if [ -n "\$BAD" ]; then\n'
              '            echo "::error::member tar launcher-icons '
              'di luar allowlist"\n'
              '            echo "\$BAD"\n'
              '            exit 1\n'
              '          fi',
          'if [ -n "\$BAD\$LINK" ]; then\n'
              '            echo "::error::member tar launcher-icons '
              '../absolut/symlink/hardlink ditolak"\n'
              '            echo "\$BAD\$LINK"\n'
              '            exit 1\n'
              '          fi',
          'if [ -n "\$OTHER" ]; then\n'
              '            echo "::error::unexpected tracked files '
              'in launcher-icons artifact"\n'
              '            echo "\$OTHER"\n'
              '            exit 1\n'
              '          fi',
          'if [ -n "\$MBAD" ]; then\n'
              '            echo "::error::diff AndroidManifest regen '
              'ikon di luar baris icon"\n'
              '            echo "\$MBAD"\n'
              '            exit 1\n'
              '          fi',
        ],
      };
      for (final block in guardBlocks[path]!) {
        expect(commit, contains(block),
            reason: '$path: blok guard utuh hilang/diinversi');
      }
      for (final inverted in const [
        '[ -z "\$BAD',
        '[ -z "\$OTHER',
        '[ -z "\$MBAD',
        '! [ -n',
      ]) {
        expect(commit, isNot(contains(inverted)),
            reason: '$path: guard diinversi ($inverted)');
      }
      // Siklus47 jarum review46 #2: blok guard verbatim belum
      // membuktikan terjangkau — reset BAD="" sebelum blok atau
      // bungkus if false lolos assert contains + anti-inversi.
      // Assignment di slice commit dipin jumlahnya persis (reset/
      // assignment ulang = merah), append/unset/wrapper mati
      // dilarang. Basis 2f6b74a9: BAD 2 (allowlist + ../absolut),
      // LINK 1, OTHER 1, MBAD icons 1 / goldens 0.
      final assignCounts = <String, int>{
        'BAD': 2,
        'LINK': 1,
        'OTHER': 1,
        'MBAD':
            path == '.github/workflows/regenerate-launcher-icons.yml'
                ? 1
                : 0,
      };
      // Siklus48 jarum review47 #2: declare/local/eval/printf -v
      // assignment, unset spasi ganda / unset -v, wrapper
      // if ! true / while ! : lolos pin siklus47. Semua bentuk
      // assignment dihitung ke pin jumlah yang sama.
      assignCounts.forEach((name, count) {
        expect(
            // Siklus49 jarum review48 #2: BAD[0]="" (array,
            // $BAD jadi kosong), declare -g -r / declare --
            // (flag ganda/--) lolos pin 1 flag siklus48.
            // Siklus50 jarum review49 #2: assignment
            // non-awal-baris (true; BAD="", { BAD=""; },
            // true && BAD="") lolos jangkar ^ siklus49.
            // Siklus52 jarum review51 #3: case *) BAD="",
            // ! BAD="", time BAD="" juga mengosongkan guard;
            // jangkar ditambah )/!/time/coproc, printf -v
            // berkutip dilarang, deklarasi nameref apa pun
            // (declare -g -n, target terpisah) dilarang.
            // Siklus51 jarum review50 #1 (prioritas):
            // then/do/else BAD="" juga mengosongkan guard
            // (bash nyata reviewer) — jangkar ditambah
            // then|do|else; basis nol bentuk ini.
            RegExp('(?:^|[;{]|\\)|!|&&|\\|\\||\\b(?:then|do|else|time|coproc)\\b)\\s*'
                    '((export|declare|local|typeset|readonly)'
                    '\\s+((-[a-zA-Z]+|--)\\s+)*)?'
                    '$name(\\[[^\\]]*\\])?=',
                    multiLine: true)
                .allMatches(commit)
                .length,
            count,
            reason: '$path: assignment $name di slice commit '
                'berubah (reset/neuter guard?)');
        expect(
            RegExp('\\b$name(\\[[^\\]]*\\])?\\+=')
                .hasMatch(commit),
            isFalse,
            reason: '$path: append $name+= meneuter guard');
        expect(
            // Siklus49 jarum review48 #2: unset -- BAD /
            // unset 'BAD' / unset -v -f BAD (flag ganda).
            RegExp('\\bunset\\s+((-[a-zA-Z]+|--)\\s+)*'
                '["\']?$name["\']?\\b')
                .hasMatch(commit),
            isFalse,
            reason: '$path: unset $name meneuter guard');
        expect(
            RegExp('\\b(eval|printf)\\b[^\n]*\\b$name=')
                .hasMatch(commit),
            isFalse,
            reason: '$path: eval/printf assignment $name '
                'meneuter guard');
        expect(
            // Siklus49 jarum review48 #2: printf -vBAD ''
            // (tanpa spasi sesudah -v) sah di bash.
            RegExp('\\bprintf\\b[^\n]*-v\\s*["\\x27]?$name\\b')
                .hasMatch(commit),
            isFalse,
            reason: '$path: printf -v $name meneuter guard');
        // Siklus50 jarum review49 #2: for/select/read/
        // mapfile mengisi $name tanpa assignment '=' dan
        // nameref declare -n ref=$name; ref="" mengosongkan
        // guard. Basis nol bentuk ini di slice commit.
        // Siklus51 jarum review50 #1: local/typeset -n
        // sama-sama nameref (bash nyata reviewer).
        expect(
            RegExp('\\b(for|select)\\s+$name\\b')
                .hasMatch(commit),
            isFalse,
            reason: '$path: for/select $name meneuter guard');
        expect(
            RegExp('\\b(read|mapfile|readarray)\\b[^\\n]*'
                    '\\b$name\\b')
                .hasMatch(commit),
            isFalse,
            reason: '$path: read/mapfile $name meneuter guard');
        expect(
            RegExp('\\b(declare|local|typeset)\\s+'
                    '(-[a-zA-Z]+\\s+)*'
                    '-[a-zA-Z]*n[a-zA-Z]*\\b')
                .hasMatch(commit),
            isFalse,
            reason: '$path: nameref ke $name meneuter guard');
        // Gerbang RB2 jarum review52 #5 + audit53: printf -v
        // target konkatenasi/ANSI dan deklarasi polos
        // local/declare/typeset/readonly/export $name tanpa
        // assignment mengosongkan guard; basis nol.
        expect(
            RegExp(r"\bprintf\b[^\n]*-v\s*\S*[\x22\x27$]")
                .hasMatch(commit),
            isFalse,
            reason: '$path: printf -v konkatenasi/ANSI $name '
                'meneuter guard');
        expect(
            RegExp('\\b(local|declare|typeset|readonly|export)'
                    '\\s+((-[a-zA-Z]+|--)\\s+)*'
                    '["\x27]?$name\\b')
                .hasMatch(commit),
            isFalse,
            reason: '$path: deklarasi polos $name meneuter guard');
      });
      expect(
          // Siklus49 jarum review48 #2: until true/: dan
          // until ! false badan tak pernah jalan.
          RegExp(r'\b((if|while)\s+(!\s*(true|:)|(false|:))|'
                  r'until\s+(true|:|!\s*false)|'
                  r'(if|while)\s+true|until\s+false)(?=[\s;])')
              .hasMatch(commit),
          isFalse,
          reason: '$path: wrapper mati if/while false/!true '
              'atau until true di commit');
      // Siklus49 jarum review48 #2: kondisi konstan
      // [ 1 = 2 ] membungkus guard tanpa kata kunci mati;
      // basis nol perbandingan digit-digit di slice commit,
      // bentuk konstan apa pun dilarang (lebih ketat).
      // Siklus50 jarum review49 #3: bentuk konstan lain
      // [ 1 -eq 2 ], [[ 1 == 2 ]], test 1 = 2,
      // (( 1 == 2 )), string [ x = y ] juga badan mati.
      // Basis nol semua bentuk di slice commit.
      // Siklus52 jarum review51 #4: literal tunggal
      // [ 1 ] / [ "" ] / test x juga konstan; if false /
      // while false / until true / if ! true sudah tertutup
      // larangan wrapper mati di atas (mutasi pra-fix merah).
      // Siklus51 jarum review50 #2: negasi ! [ x = x ] /
      // [ ! x = x ], (( 0 )), -z/-n literal, dan literal
      // berkutip ["x" = "y"] juga badan mati (bash nyata
      // reviewer); basis nol, guard $BAD tak tertangkap
      // karena literal regex tak menerima $/kutip pembuka
      // variabel.
      expect(
          RegExp(r'\b(if|while|until)\s+!?\s*('
                  r'\[\[?\s*!?\s*'
                  r'(-[zn]\s+[\w.-]+|'
                  r'["\x27]?[\w.-]+["\x27]?\s*'
                  r'(!=|==|=|-eq|-ne|-lt|-le|-gt|-ge)\s*'
                  r'["\x27]?[\w.-]+["\x27]?|["\x27]{2}|'
                  r'["\x27]?[\w.-]+["\x27]?)\s*\]\]?|'
                  r'test\s+!?\s*'
                  r'(-[zn]\s+[\w.-]+|'
                  r'["\x27]?[\w.-]+["\x27]?\s*'
                  r'(!=|==|=|-eq|-ne|-lt|-le|-gt|-ge)\s*'
                  r'["\x27]?[\w.-]+["\x27]?|["\x27]{2}(?=[\s;])|'
                  r'["\x27]?[\w.][\w.-]*["\x27]?(?=[\s;]))|'
                  r'\(\(\s*(0|!\s*\d+|'
                  r'\d+\s*(!=|==|<=|>=|<|>)\s*\d+)\s*\)\))')
              .hasMatch(commit),
          isFalse,
          reason: '$path: wrapper kondisi konstan literal '
              'di commit');
      expect(commit, contains('rm -'), reason: path);
      expect(commit, contains('git add -A'), reason: path);
      expect(commit, contains('git push'), reason: path);
      expect(commit, contains('actions/download-artifact@'),
          reason: path);
      expect(commit, isNot(contains('flutter pub get')),
          reason: path);
    }
  });

  test('AY5: ext-index schedule tidak hijau-diam', () {
    final text =
        File('.github/workflows/ext-index-republish.yml')
            .readAsStringSync();
    expect(text, contains('github.event_name'));
    expect(text, contains('::error::ext-index republish terjadwal'));
    expect(text, contains('::warning::ext-index republish dilewati'));
    expect(text, isNot(contains('republish dilewati jujur')));
  });

  test('AY5: hash QuickJS ci dicek kedua jalur, bukan fallback saja',
      () {
    const sha =
        '38e8e9fd71bb040ef3bfb26b32b8866687be20492c1f03ed0c31578abeecf9da';
    for (final path in [
      '.github/workflows/ci.yml',
      '.github/workflows/release.yml',
    ]) {
      final text = File(path).readAsStringSync();
      final hashLine = 'echo "$sha  \$SO" | sha256sum -c -';
      expect(hashLine.allMatches(text).length, 1, reason: path);
      // Hash sesudah unduhan fallback DAN di luar blok if fallback:
      // baris hash tidak terindentasi sedalam curl di dalam if.
      final curlAt = text.indexOf('curl -fsSL -o "\$SO"');
      final hashAt = text.indexOf(hashLine);
      expect(hashAt, greaterThan(curlAt), reason: path);
      final hashIndent =
          text.substring(text.lastIndexOf('\n', hashAt) + 1, hashAt);
      expect(hashIndent.length, lessThan(12),
          reason: '$path: hash masih di dalam blok fallback');
      // Gerbang RB2: versi paket pub-cache dari pubspec.lock,
      // bukan wildcard; fallback curl ref dipin SHA-40.
      expect(text, contains('FLUTTER_JS_VERSION='),
          reason: '$path: versi flutter_js tidak dari lockfile');
      expect(text, contains(r'flutter_js-$FLUTTER_JS_VERSION'),
          reason: path);
      final codeLines = text
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(codeLines, isNot(contains('flutter_js-*')),
          reason: '$path: wildcard versi flutter_js kembali');
      expect(
          text,
          contains('raw.githubusercontent.com/abner/flutter_js/'
              'c3d4bba92278577c6cc73e7b10a69b358f23768b/'),
          reason: '$path: fallback curl ref tidak dipin SHA-40');
    }
  });

  test('AY5: artefak retensi konsisten + nama SHA + checksum APK', () {
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('uses: actions/upload-artifact@')) {
          continue;
        }
        // Siklus44 warisan review39 #2: retensi harus di step
        // upload yang sama, bukan jendela 14 baris yang bisa
        // meminjam retensi upload tetangga. Blok step berhenti
        // di step berikut (indent '      - ').
        final block = <String>[];
        for (var j = i + 1; j < lines.length; j++) {
          if (lines[j].startsWith('      - ')) break;
          block.add(lines[j]);
        }
        // Siklus45 jarum review44 #2: substring meloloskan
        // retention-days: 140 + baris komentar. Baris
        // non-komentar persis 14, dan tidak ada nilai lain.
        final blockCode = block
            .where((l) => !l.trimLeft().startsWith('#'))
            .join('\n');
        expect(
            RegExp(r'^\s*retention-days:\s*14\s*$',
                    multiLine: true)
                .hasMatch(blockCode),
            isTrue,
            reason: '${f.path}:${i + 1} upload tanpa retensi 14 '
                'persis di step-nya sendiri');
        expect(
            RegExp(r'retention-days:\s*(?!14\s*$)\S+', multiLine: true)
                .hasMatch(blockCode),
            isFalse,
            reason: '${f.path}:${i + 1} retensi bukan 14');
      }
    }
    for (final path in [
      '.github/workflows/ci.yml',
      '.github/workflows/nightly.yml',
    ]) {
      final text = File(path).readAsStringSync();
      expect(text, contains(r'sha256sum "app-$abi-debug.apk"'),
          reason: path);
      expect(text, contains(r'app-$abi-debug.apk.sha256'), reason: path);
      expect(text, contains(r'${{ github.sha }}'), reason: path);
    }
  });

  test('AY5: release write tunggal, environment release terikat', () {
    // Audit main aktual fb1ca022 (vc23885) + basis lokal:
    // release.yml hanya contents: write sekali (job release,
    // ber-secret signing), nol environment: di semua
    // workflow main — environment release reviewer ada di
    // repo (CI49) tapi job belum mengikatnya (jarum CI49
    // wilayah RB2, perubahan workflow = rotasi, bukan gate
    // ini). Gate memin write tunggal + blok persis + scope
    // lain/write-all/escape/anchor/tag-folded dilarang, dan
    // environment bila ditambah wajib persis release.
    final text =
        File('.github/workflows/release.yml').readAsStringSync();
    final code = text
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('#'))
        .join('\n');
    expect(
        'permissions:\n      contents: write\n    steps:'
            .allMatches(text)
            .length,
        1,
        reason: 'blok permissions job release berubah');
    expect(
        RegExp(r'''["']?contents["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|'''
                r'''[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
            .allMatches(code)
            .length,
        1,
        reason: 'contents write release bukan tunggal');
    expect(
        RegExp(r'''["']?(id-token|actions|packages|'''
                r'''pull-requests|issues|checks|statuses|'''
                r'''deployments|security-events|attestations|'''
                r'''workflows|discussions|pages|'''
                r'''repository-projects|models)["']?'''
                r'''\s*:\s*(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write|'''
                r'''[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write\b)''')
            .hasMatch(code),
        isFalse,
        reason: 'scope write selain contents di release');
    expect(
        RegExp(r'''["']?permissions["']?\s*:\s*'''
                r'''(?:(?:(?:!!\w+|![\w-]+|!<[^>]+>|&\S+)\s+){0,2}["']?write-all|'''
                r'''[>|](?:[+-]?\d*|\d*[+-])\s*(?:#.*)?\n\s*write-all\b|\*)''')
            .hasMatch(code),
        isFalse,
        reason: 'permissions write-all/anchor di release');
    // Escape sah ada di string Python run script
    // (\\u0020 baris 278) — yang dilarang escape di
    // posisi kunci YAML berkutip awal baris.
    expect(
        RegExp(r'''^\s*["'][^"'\n]*'''
                r'\\(u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|'
                r'''U[0-9a-fA-F]{8})[^"'\n]*["']\s*:''',
                multiLine: true)
            .hasMatch(code),
        isFalse,
        reason: 'escape kunci YAML di release');
    // Siklus52 jarum review51 #1: kunci berkutip/spasi
    // ("environment": / 'environment': / environment :)
    // dan name berkutip kini terparse + terhitung.
    // Siklus51 jarum review50 #4: pin siklus50 hanya
    // menangkap skalar polos — komentar ekor, bentuk
    // mapping name:, dan flow {name: ...} menghasilkan
    // envs kosong = hijau diam. Tangkap ketiga bentuk;
    // jumlah kunci environment: wajib sama dengan yang
    // terparse (bentuk tak dikenal = merah, bukan diam).
    final envs = <String>[
      ...RegExp(r'^\s*["\x27]?environment["\x27]?\s*:\s*["\x27]?([\w.-]+)["\x27]?'
              r'\s*(?:#.*)?$',
              multiLine: true)
          .allMatches(code)
          .map((m) => m.group(1)!),
      ...RegExp(r'^\s*["\x27]?environment["\x27]?\s*:\s*(?:#.*)?\n'
              r'\s+["\x27]?name["\x27]?\s*:\s*["\x27]?([\w.-]+)["\x27]?\s*(?:#.*)?$',
              multiLine: true)
          .allMatches(code)
          .map((m) => m.group(1)!),
      ...RegExp(r'^\s*["\x27]?environment["\x27]?\s*:\s*\{\s*["\x27]?name["\x27]?\s*:\s*'
              r'["\x27]?([\w.-]+)["\x27]?\s*(?:,[^}]*)?\}',
              multiLine: true)
          .allMatches(code)
          .map((m) => m.group(1)!),
    ];
    expect(
        RegExp(r'^\s*["\x27]?environment["\x27]?\s*:', multiLine: true)
            .allMatches(code)
            .length,
        envs.length,
        reason: 'environment release bentuk tak terparse: $envs');
    expect(envs.where((e) => e != 'release'), isEmpty,
        reason: 'environment release bukan release: $envs');
    expect(envs, ['release'],
        reason: 'environment release wajib terikat tepat satu: '
            '$envs');
  });
}
