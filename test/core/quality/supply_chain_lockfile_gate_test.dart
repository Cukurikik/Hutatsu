import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang AY9 lockfile npm + Python (22 Des 2026, diperketat siklus41
/// jarum review40 RB1->RB2 #1/#2/#4 + siklus42 jarum review41 #2/#3/#4
/// + siklus43 jarum review42 #1/#2/#3: workflow if:false/branches/
/// continue-on-error dilarang + assert indent, semver ^0.0.x eksak +
/// range transitif lock, Python multi-import/rekursif/dinamis): site/ punya package-lock.json
/// selaras package.json (versi entry = pin, integrity semua entry,
/// engines node eksak bukan mengambang), bundle lnreader dibangun
/// npm ci + esbuild lokal dari lockfile (tanpa npx yang bisa fetch
/// registry di luar lock) dan dicek rebuild-diff + porcelain di CI
/// dengan trigger/path yang ter-assert, dan SEMUA requirements*.txt
/// yang ditemukan di repo (bukan daftar hardcoded) terpin eksak +
/// hash sha256. Tanpa gerbang ini lockfile bisa hilang / pin
/// mengambang / cek CI diam-diam tidak pernah jalan lagi.
void main() {
  Map<String, dynamic> readJson(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  /// Baris perintah shell nyata: bukan komentar, bukan kosong.
  /// Substring di komentar tidak bisa memalsukan gerbang ini.
  List<String> commandLines(String path) => File(path)
      .readAsLinesSync()
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toList();

  /// Versi entry lock memenuhi range npm (eksak, ^, ~, >=/</<=/>/
  /// gabungan spasi, x-range). Siklus43 jarum review42 #3:
  /// ^0.0.x semver = eksak 0.0.x (sebelumnya 0.0.9 lolos ^0.0.3),
  /// dan range transitif antar-entry lock ikut dicek di bawah.
  bool satisfiesRange(String version, String range) {
    List<int>? parse(String v) {
      final parts = v.trim().split('.');
      if (parts.length != 3) return null;
      final nums = parts.map(int.tryParse).toList();
      return nums.contains(null) ? null : nums.cast<int>();
    }

    final v = parse(version);
    if (v == null) return false;
    int cmp(List<int> a, List<int> b) {
      for (var i = 0; i < 3; i++) {
        if (a[i] != b[i]) return a[i].compareTo(b[i]);
      }
      return 0;
    }

    bool one(String r) {
      r = r.trim();
      if (r.isEmpty || r == '*' || r == 'x' || r == 'latest') return true;
      for (final op in const ['>=', '<=', '>', '<', '=']) {
        if (r.startsWith(op)) {
          final base = parse(r.substring(op.length));
          if (base == null) return false;
          final c = cmp(v, base);
          return switch (op) {
            '>=' => c >= 0,
            '<=' => c <= 0,
            '>' => c > 0,
            '<' => c < 0,
            _ => c == 0,
          };
        }
      }
      if (r.startsWith('^')) {
        final base = parse(r.substring(1));
        if (base == null || cmp(v, base) < 0) return false;
        // ^x.y.z x>0 kunci major; ^0.y.z kunci minor;
        // ^0.0.z eksak (semver npm).
        if (base[0] > 0) return v[0] == base[0];
        if (base[1] > 0) return v[0] == 0 && v[1] == base[1];
        return v[0] == 0 && v[1] == 0 && v[2] == base[2];
      }
      if (r.startsWith('~')) {
        final base = parse(r.substring(1));
        return base != null &&
            cmp(v, base) >= 0 &&
            v[0] == base[0] &&
            v[1] == base[1];
      }
      // x-range: 1.x, 1.2.x.
      final parts = r.split('.');
      if (parts.any((p) => p == 'x' || p == '*')) {
        for (var i = 0; i < parts.length && i < 3; i++) {
          if (parts[i] == 'x' || parts[i] == '*') return true;
          if (int.tryParse(parts[i]) != v[i]) return false;
        }
        return true;
      }
      return version == r;
    }

    // Gabungan spasi = AND (mis. ">= 2.1.2 < 3.0.0"); "||" = OR.
    return range
        .split('||')
        .any((alt) => RegExp(r'(>=|<=|>|<|=|\^|~)?\s*[0-9xX*][^\s]*')
            .allMatches(alt.trim())
            .every((m) => one(m.group(0)!)));
  }

  /// Range transitif antar-entry lock wajib terpenuhi entry yang
  /// ter-resolve (nested node_modules menang atas root, persis
  /// resolusi Node). Pengecualian HANYA paket override package.json
  /// yang dinyatakan eksplisit pemanggil (css-what 8.1.0 sengaja
  /// melanggar ^6.1.0 demi tutup GHSA, siklus42).
  void expectTransitiveRangesSatisfy(String lockPath,
      {Set<String> overrideExempt = const {}}) {
    final packages =
        readJson(lockPath)['packages'] as Map<String, dynamic>;
    String? resolve(String fromPath, String dep) {
      var dir = fromPath;
      while (true) {
        final candidate =
            dir.isEmpty ? 'node_modules/$dep' : '$dir/node_modules/$dep';
        if (packages.containsKey(candidate)) return candidate;
        if (dir.isEmpty) return null;
        final idx = dir.lastIndexOf('/node_modules/');
        // node_modules/<pkg> di root: naik ke root lock.
        dir = idx < 0 ? '' : dir.substring(0, idx);
      }
    }

    for (final e in packages.entries) {
      if (e.key.isEmpty) continue;
      final entry = e.value as Map<String, dynamic>;
      final deps = <String, dynamic>{
        ...(entry['dependencies'] as Map<String, dynamic>? ?? {}),
        ...(entry['peerDependencies'] as Map<String, dynamic>? ?? {}),
      };
      for (final dep in deps.entries) {
        if (overrideExempt.contains(dep.key)) continue;
        final resolved = resolve(e.key, dep.key);
        expect(resolved, isNotNull,
            reason: '$lockPath ${e.key} dep ${dep.key} '
                'tidak ter-resolve di lock');
        final version =
            (packages[resolved] as Map<String, dynamic>)['version']
                as String;
        expect(satisfiesRange(version, dep.value as String), isTrue,
            reason: '$lockPath ${e.key} butuh ${dep.key} '
                '${dep.value} tapi lock resolve $resolved@$version');
      }
    }
  }

  void expectDirectEntriesSatisfy(
      Map<String, dynamic> packages, Map<dynamic, dynamic> deps,
      String label) {
    for (final dep in deps.entries) {
      final entry =
          packages['node_modules/${dep.key}'] as Map<String, dynamic>?;
      expect(entry, isNotNull, reason: '$label lock tanpa ${dep.key}');
      expect(satisfiesRange(entry!['version'] as String, dep.value as String),
          isTrue,
          reason: '$label lock ${dep.key} versi ${entry['version']} '
              'tidak memenuhi range ${dep.value}');
    }
  }

  void expectLockEntriesPinned(String lockPath) {
    final lock = readJson(lockPath);
    final packages = lock['packages'] as Map<String, dynamic>;
    expect(packages.length, greaterThan(1),
        reason: '$lockPath tanpa entry paket');
    for (final e in packages.entries) {
      if (e.key.isEmpty) continue;
      final entry = e.value as Map<String, dynamic>;
      expect(entry['version'], isA<String>(),
          reason: '$lockPath ${e.key} tanpa versi terpin');
      expect((entry['version'] as String).isNotEmpty, isTrue,
          reason: '$lockPath ${e.key} versi kosong');
      expect(entry['integrity'], startsWith('sha512-'),
          reason: '$lockPath ${e.key} tanpa integrity sha512 '
              '(transitif ikut wajib, bukan hanya dependensi langsung)');
    }
  }

  test('AY9: site lock selaras pin + integrity + engines node eksak', () {
    final pkg = readJson('site/package.json');
    final lockFile = File('site/package-lock.json');
    expect(lockFile.existsSync(), isTrue,
        reason: 'site/package-lock.json absen: transitif segar '
            'tiap deploy Vercel');
    final lock = readJson('site/package-lock.json');
    expect(lock['name'], pkg['name']);
    final packages = lock['packages'] as Map<String, dynamic>;
    final root = packages[''] as Map<String, dynamic>;
    expect(root['dependencies'], pkg['dependencies'],
        reason: 'lockfile site tidak selaras package.json');
    // Engines runtime deploy tidak boleh mengambang (22.x): versi
    // eksak yang sama dengan node workflow rebuild lnreader.
    final engines = (pkg['engines'] as Map<String, dynamic>)['node'];
    expect(engines, matches(RegExp(r'^\d+\.\d+\.\d+$')),
        reason: 'site engines node mengambang: $engines');
    expect(engines, '22.14.0',
        reason: 'site engines node harus eksak 22.14.0 selaras CI');
    expect((root['engines'] as Map<String, dynamic>)['node'], engines,
        reason: 'lockfile site engines tidak selaras package.json');
    // Versi entry lock wajib memenuhi pin/range package.json.
    expectDirectEntriesSatisfy(
        packages, pkg['dependencies'] as Map, 'site');
    expectTransitiveRangesSatisfy('site/package-lock.json');
    expectLockEntriesPinned('site/package-lock.json');
    expect(
        File('site/.gitignore').readAsStringSync(), contains('node_modules/'));
  });

  test('AY9: lnreader npm ci baris perintah + esbuild lokal tanpa npx', () {
    final lines = commandLines('tools/lnreader/build.sh');
    expect(lines, contains('npm ci'),
        reason: 'build.sh harus baris perintah npm ci dari lockfile '
            '(komentar npm ci tidak cukup)');
    expect(lines.any((l) => l.contains('npm install')), isFalse,
        reason: 'npm install bisa menggeser lockfile diam-diam');
    expect(lines.any((l) => l.startsWith('npx ') || l.contains(' npx ')),
        isFalse,
        reason: 'npx bisa fetch dari registry di luar lockfile bila '
            'devDep hilang; pakai ./node_modules/.bin/esbuild');
    expect(lines.any((l) => l.contains('./node_modules/.bin/esbuild')),
        isTrue,
        reason: 'esbuild harus biner lokal hasil npm ci (gagal keras '
            'bila devDep hilang dari lock)');
    expect(File('tools/lnreader/package-lock.json').existsSync(), isTrue);
    final pkg = readJson('tools/lnreader/package.json');
    final lock = readJson('tools/lnreader/package-lock.json');
    final packages = lock['packages'] as Map<String, dynamic>;
    final root = packages[''] as Map<String, dynamic>;
    expect(root['dependencies'], pkg['dependencies'],
        reason: 'lockfile lnreader dependencies tidak selaras');
    expect(root['devDependencies'], pkg['devDependencies'],
        reason: 'lockfile lnreader devDependencies tidak selaras');
    expect(packages['node_modules/esbuild'], isNotNull,
        reason: 'esbuild devDep absen dari lock lnreader');
    // Entry langsung wajib memenuhi range package.json (siklus42).
    expectDirectEntriesSatisfy(
        packages, pkg['dependencies'] as Map, 'lnreader');
    expectDirectEntriesSatisfy(
        packages, pkg['devDependencies'] as Map, 'lnreader dev');
    // AY7 siklus42: esbuild dev-server GHSA-67mh-4wv8-2f99 tertutup
    // pin eksak 0.28.2; css-what GHSA-4x64/2xp8/9j36 tertutup
    // override eksak 8.1.0 (css-select 7 terbukti gagal build:
    // cheerio-select butuh _compileToken/filters/pseudos/aliases).
    expect((pkg['devDependencies'] as Map)['esbuild'], '0.28.2',
        reason: 'esbuild harus pin eksak 0.28.2 (audit AY7)');
    final overrides = pkg['overrides'] as Map<String, dynamic>?;
    expect(overrides?['css-what'], '8.1.0',
        reason: 'override css-what eksak 8.1.0 wajib (audit AY7)');
    expect(
        (packages['node_modules/css-what']
            as Map<String, dynamic>)['version'],
        '8.1.0',
        reason: 'lock css-what harus 8.1.0 hasil override');
    // npm tidak mencatat overrides di root lock; bukti override
    // bekerja = versi entry css-what di atas + audit bersih.
    // Range transitif (siklus43): css-what dikecualikan eksplisit
    // karena override 8.1.0 sengaja di luar ^6.1.0 pemintanya.
    expectTransitiveRangesSatisfy('tools/lnreader/package-lock.json',
        overrideExempt: const {'css-what'});
    expectLockEntriesPinned('tools/lnreader/package-lock.json');
  });

  test('AY9: workflow rebuild trigger/path + diff + porcelain ter-assert',
      () {
    final wf = File('.github/workflows/lnreader-rebuild-check.yml');
    expect(wf.existsSync(), isTrue,
        reason: 'bundle QuickJS ter-commit tanpa cek rebuild-diff CI');
    // Siklus42 jarum review41 #2: komentar TIDAK bisa memenuhi
    // gerbang. Baris komentar dibuang, struktur on:/paths:/run:
    // diparse per indentasi, bukan substring mentah.
    final lines = wf
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('#'))
        .toList();
    int indentOf(String l) => l.length - l.trimLeft().length;
    // Blok on: di indent 0, trigger di indent 2, paths di indent 4,
    // item path di indent 6.
    final onIdx = lines.indexWhere((l) => l.trim() == 'on:');
    expect(onIdx, greaterThanOrEqualTo(0), reason: 'workflow tanpa on:');
    final triggerPaths = <String, Set<String>>{};
    String? trigger;
    var inPaths = false;
    for (var i = onIdx + 1; i < lines.length; i++) {
      final l = lines[i];
      if (l.trim().isEmpty) continue;
      final ind = indentOf(l);
      if (ind == 0) break;
      if (ind == 2 && l.trim().endsWith(':')) {
        trigger = l.trim().substring(0, l.trim().length - 1);
        triggerPaths[trigger] = <String>{};
        inPaths = false;
      } else if (ind == 4 && l.trim() == 'paths:') {
        inPaths = true;
      } else if (ind == 6 && inPaths && trigger != null) {
        triggerPaths[trigger]!
            .add(l.trim().replaceFirst('- ', '').replaceAll('"', ''));
      } else if (ind <= 4) {
        inPaths = false;
      }
    }
    const expectedPaths = {
      'tools/lnreader/**',
      'assets/js/lnreader_cheerio.js',
      '.github/workflows/lnreader-rebuild-check.yml',
    };
    for (final t in const ['push', 'pull_request']) {
      expect(triggerPaths[t], expectedPaths,
          reason: 'trigger $t paths harus persis 3 path rebuild '
              '(komentar tidak dihitung): ${triggerPaths[t]}');
    }
    // Langkah run: nyata, bukan komentar/teks bebas.
    final runs = lines
        .map((l) => l.trim())
        .where((l) => l.startsWith('run:'))
        .map((l) => l.substring(4).trim())
        .toList();
    expect(runs, contains('bash tools/lnreader/build.sh'),
        reason: 'step rebuild build.sh absen: $runs');
    expect(
        runs.any((r) =>
            r.startsWith('git diff --exit-code') &&
            r.contains('assets/js/lnreader_cheerio.js')),
        isTrue,
        reason: 'step diff bundle absen: $runs');
    expect(runs, contains('test -z "\$(git status --porcelain)"'),
        reason: 'drift file selain bundle sesudah build harus merah');
    // Siklus43 jarum review42 #1: job/step tidak boleh dimatikan
    // atau dipersempit diam-diam. Workflow rebuild ini tidak punya
    // alasan sah untuk if:/branches:/continue-on-error: — ketiganya
    // dilarang total di baris non-komentar (M4 if:false dulu lolos).
    for (final banned in const ['if:', 'branches:', 'continue-on-error:']) {
      expect(lines.any((l) => l.trim().startsWith(banned)), isFalse,
          reason: 'workflow rebuild mengandung $banned: cek rebuild '
              'bisa dimatikan/dipersempit diam-diam');
    }
    // Assert indent persis, bukan substring bebas: teks yang sama
    // di env:/echo/run: tidak bisa memalsukan (jarum review42 #1).
    // permissions: indent0 -> contents indent2; step with: indent8
    // -> persist-credentials/node-version indent10.
    List<String> atIndent(int indent, String text) => lines
        .where((l) => indentOf(l) == indent && l.trim() == text)
        .toList();
    expect(atIndent(10, 'persist-credentials: false'), hasLength(1),
        reason: 'persist-credentials: false harus persis 1 di '
            'with: checkout (indent10)');
    expect(atIndent(2, 'contents: read'), hasLength(1),
        reason: 'contents: read harus persis 1 di permissions: '
            '(indent2)');
    expect(lines.any((l) => l.trim() == 'contents: write'), isFalse);
    expect(atIndent(10, 'node-version: "22.14.0"'), hasLength(1),
        reason: 'node workflow harus eksak 22.14.0 selaras engines '
            'site, persis 1 di with: setup-node (indent10)');
  });

  test('AY9: semua requirements*.txt ditemukan pin eksak + hash sha256', () {
    // Discovery, bukan daftar hardcoded: file requirements baru di
    // masa depan ikut tergate otomatis. Prune direktori vendor/build.
    const prune = {'.git', 'node_modules', 'build', '.dart_tool', '.pub'};
    final found = <String>[];
    void walk(Directory dir) {
      for (final e in dir.listSync(followLinks: false)) {
        final name = e.path.split('/').last;
        if (e is Directory) {
          if (!prune.contains(name)) walk(e);
        } else if (e is File &&
            name.startsWith('requirements') &&
            name.endsWith('.txt')) {
          found.add(e.path.replaceFirst('./', ''));
        }
      }
    }

    walk(Directory('.'));
    found.sort();
    expect(
        found,
        containsAll(const [
          'server/sync/requirements-klipy.txt',
          'server/sync/requirements.txt',
          'tools/migration/requirements.txt',
        ]),
        reason: 'requirements yang diketahui hilang: $found');
    final pin = RegExp(r'^[A-Za-z0-9_.-]+(\[[^\]]+\])?==[^\s\\]+');
    final hash = RegExp(r'--hash=sha256:[0-9a-f]{64}');
    for (final path in found) {
      String? current;
      var currentHasHash = false;
      void flush() {
        if (current != null) {
          expect(currentHasHash, isTrue,
              reason: '$path: $current tanpa --hash=sha256');
        }
      }

      for (final raw in File(path).readAsLinesSync()) {
        final line = raw.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        if (line.startsWith('--hash=')) {
          expect(hash.hasMatch(line), isTrue,
              reason: '$path: hash rusak: $line');
          currentHasHash = true;
          continue;
        }
        flush();
        expect(pin.hasMatch(line), isTrue,
            reason: '$path: baris tidak terpin eksak: $line');
        current = line;
        currentHasHash = false;
      }
      flush();
      expect(current, isNotNull, reason: '$path kosong');
    }
  });

  test('AY9: psycopg2 terdeklarasi eksplisit untuk server/sync', () {
    final text = File('server/sync/requirements.txt').readAsStringSync();
    expect(RegExp(r'^psycopg2(-binary)?==', multiLine: true).hasMatch(text),
        isTrue,
        reason: 'psycopg2 diimpor 9 file server/sync + 8 test/server '
            'tapi tidak terdeklarasi');
  });

  test('AY9: import Python produksi terdeklarasi di requirements', () {
    // Siklus42 jarum review41 #4 (Python prod belum terverifikasi):
    // setiap import eksternal file produksi wajib terdeklarasi pin
    // di requirements wilayahnya. File/import baru tanpa deklarasi
    // = merah. Ini gate deklarasi; install nyata di server prod
    // (bridge /usr/bin/python3 sistem) tetap di luar bukti lime.
    // Stdlib Python 3.12 diperluas siklus43 (jarum review42 #2:
    // set sempit = merah palsu untuk import stdlib baru yang sah).
    const stdlib = {
      '__future__', 'abc', 'argparse', 'ast', 'asyncio', 'base64', 'binascii',
      'bisect', 'calendar', 'collections', 'concurrent', 'configparser',
      'contextlib', 'copy', 'csv', 'dataclasses', 'datetime', 'decimal',
      'difflib', 'email', 'enum', 'errno', 'filecmp', 'fnmatch',
      'fractions', 'functools', 'glob', 'gzip', 'hashlib', 'heapq',
      'hmac', 'html', 'http', 'inspect', 'io', 'ipaddress',
      'itertools', 'json', 'logging', 'math', 'mimetypes', 'multiprocessing',
      'operator', 'os', 'pathlib', 'pickle', 'platform', 'pprint',
      'queue', 'random', 're', 'secrets', 'shlex', 'shutil', 'signal',
      'socket', 'sqlite3', 'statistics', 'string', 'struct', 'subprocess',
      'sys', 'tarfile', 'tempfile', 'textwrap', 'threading', 'time',
      'traceback', 'typing', 'unicodedata', 'unittest', 'urllib',
      'uuid', 'warnings', 'weakref', 'xml', 'zipfile', 'zlib',
    };
    // Modul import -> nama paket requirements yang diterima.
    const packageFor = <String, Set<String>>{
      'jwt': {'pyjwt'},
      'psycopg2': {'psycopg2', 'psycopg2-binary'},
      'cryptography': {'cryptography'},
      'requests': {'requests'},
      'supabase': {'supabase'},
    };
    // File produksi -> requirements wilayahnya. Klipy/Stremio satu
    // venv requirements-klipy; bridge/parity requirements server;
    // migrasi requirements sendiri.
    const reqFor = <String, String>{
      'server/sync/klipy_proxy.py': 'server/sync/requirements-klipy.txt',
      'server/sync/stremio_proxy.py': 'server/sync/requirements-klipy.txt',
    };
    Set<String> declaredIn(String reqPath) => File(reqPath)
        .readAsLinesSync()
        .map((l) => RegExp(r'^([A-Za-z0-9_.-]+)==' ).firstMatch(l.trim()))
        .whereType<RegExpMatch>()
        .map((m) => m.group(1)!.toLowerCase())
        .toSet();
    // Siklus43 jarum review42 #2: SEMUA modul di baris import
    // (import jwt, requests), scan REKURSIF subdir, import dinamis
    // (__import__/importlib) merah — deklarasi statis tidak bisa
    // membuktikan modul dinamis, jadi wajib review sadar dulu.
    final fromRe =
        RegExp(r'^from\s+([A-Za-z0-9_]+)(?:\.[A-Za-z0-9_.]*)?\s+import\s');
    final dynamicRe = RegExp(r'(__import__\s*\(|importlib\b)');
    for (final dir in const ['server/sync', 'tools/migration']) {
      final allPy = Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.py'))
          .toList();
      final localModules = allPy
          .map((f) => f.path.split('/').last.replaceAll('.py', ''))
          .toSet();
      for (final f in allPy) {
        final name = f.path.split('/').last;
        if (name.startsWith('test_')) continue;
        final reqPath = reqFor[f.path] ??
            (dir == 'server/sync'
                ? 'server/sync/requirements.txt'
                : 'tools/migration/requirements.txt');
        final declared = declaredIn(reqPath);
        for (final rawLine in f.readAsLinesSync()) {
          final line = rawLine.trim();
          if (line.startsWith('#')) continue;
          expect(dynamicRe.hasMatch(line), isFalse,
              reason: '${f.path} import dinamis tidak terdeklarasi '
                  'statis AY9: $line');
          final mods = <String>[];
          if (line.startsWith('import ')) {
            // import a, b.c as d, e — semua modul pertama tiap item.
            for (final item in line.substring(7).split(',')) {
              final mod = item
                  .trim()
                  .split(RegExp(r'[\s.]'))
                  .first;
              if (mod.isNotEmpty) mods.add(mod);
            }
          } else {
            final m = fromRe.firstMatch(line);
            if (m != null) mods.add(m.group(1)!);
          }
          for (final mod in mods) {
            if (stdlib.contains(mod) || localModules.contains(mod)) {
              continue;
            }
            final accepted = packageFor[mod];
            expect(accepted, isNotNull,
                reason: '${f.path} import eksternal baru $mod belum '
                    'masuk peta paket AY9');
            expect(accepted!.any(declared.contains), isTrue,
                reason: '${f.path} import $mod tidak terdeklarasi di '
                    '$reqPath (terdeklarasi: $declared)');
          }
        }
      }
    }
    // Pin bersama antar-requirements tidak boleh divergen diam-diam
    // (cryptography klipy 50.0.2 vs migration 51.0.1 siklus41).
    // Siklus43: SEMUA paket yang muncul di >1 dari 3 requirements
    // (termasuk server/sync/requirements.txt), nama paket
    // case-insensitive (PyJWT kapital tidak lagi null==null lolos).
    final pinRe = RegExp(r'^([A-Za-z0-9_.-]+)==([^\s\\]+)',
        multiLine: true);
    final pinsByFile = <String, Map<String, String>>{};
    for (final path in const [
      'server/sync/requirements.txt',
      'server/sync/requirements-klipy.txt',
      'tools/migration/requirements.txt',
    ]) {
      pinsByFile[path] = {
        for (final m in pinRe.allMatches(File(path).readAsStringSync()))
          m.group(1)!.toLowerCase(): m.group(2)!,
      };
    }
    final allPkgs = pinsByFile.values.expand((m) => m.keys).toSet();
    for (final pkgName in allPkgs) {
      final versions = pinsByFile.entries
          .where((e) => e.value.containsKey(pkgName))
          .map((e) => '${e.key}=${e.value[pkgName]}')
          .toSet();
      final distinct = pinsByFile.values
          .where((m) => m.containsKey(pkgName))
          .map((m) => m[pkgName])
          .toSet();
      expect(distinct, hasLength(1),
          reason: 'pin $pkgName divergen antar-requirements: $versions');
    }
  });
}
