// Gate backend dobel + hardening (audit 20 Des 2026).
//
// Pair-TV tampak ganda (Supabase 256 baris vs Vercel 386+5 endpoint)
// padahal hanya satu backend resmi: Edge Function Supabase `pair-tv`.
// Paket vercel/pair-tv adalah front-end web belum terintegrasi yang
// meneruskan info/approve ke fungsi itu. BetaSeries OAuth kini terikat
// nonce state di klien. CORS wildcard hanya boleh hidup di empat titik
// yang justifikasi tertulisnya ada di docs/BACKEND-DOBEL-HARDENING.md,
// dan tidak pernah bersama Allow-Credentials.
//
// Mengubah salah satu keputusan itu wajib memperbarui dokumen + gate
// ini dalam commit yang sama.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

Iterable<File> _backendSources() sync* {
  for (final root in ['supabase', 'cloudflare', 'vercel', 'site', 'server']) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final e in dir.listSync(recursive: true)) {
      if (e is! File) continue;
      final p = e.path.replaceAll('\\', '/');
      if (p.contains('/node_modules/') || p.contains('/__pycache__/')) {
        continue;
      }
      if (p.endsWith('.js') ||
          p.endsWith('.ts') ||
          p.endsWith('.mjs') ||
          p.endsWith('.dart')) {
        yield e;
      }
    }
  }
}

void main() {
  group('pair-tv satu jalur resmi', () {
    test('Edge Function Supabase ditandai resmi, klien memanggilnya', () {
      expect(_read('supabase/functions/pair-tv/index.ts'),
          contains('OFFICIAL pairing backend'));
      expect(_read('lib/features/auth/tv_pairing_service.dart'),
          contains("functions.invoke('pair-tv'"));
    });

    test('paket Vercel hanya meneruskan, tidak menyentuh tv_pairings', () {
      final lib = _read('vercel/pair-tv/api/pair/_lib.js');
      expect(lib, contains('/functions/v1/pair-tv'));
      for (final e in Directory('vercel/pair-tv')
          .listSync(recursive: true)
          .whereType<File>()) {
        final p = e.path.replaceAll('\\', '/');
        if (!p.endsWith('.js')) continue;
        expect(e.readAsStringSync(), isNot(contains('tv_pairings')),
            reason: '$p tidak boleh mengakses tabel pairing langsung');
      }
      final readme = _read('vercel/pair-tv/README.md');
      expect(readme, contains('bukan implementasi pairing kedua'));
      expect(readme, contains('belum'));
      expect(readme, isNot(contains('branch situs yang belum merge')),
          reason: 'klaim basi branch situs tidak boleh kembali');
    });
  });

  group('betaseries state + verifikasi pemanggil', () {
    test('klien mengirim dan memverifikasi nonce state', () {
      final svc = _read('lib/core/tracker/betaseries_service.dart');
      expect(svc, contains('Random' '.secure()'));
      expect(svc, contains("authorizeUrl(_apiKey, state: state)"));
      expect(svc, contains("uri.queryParameters['state'] == expectedState"));
      expect(svc, contains('connectState'));
    });

    test('fungsi menahan secret, memin redirect, jujur soal pemanggil', () {
      final fn = _read('supabase/functions/betaseries-oauth/index.ts');
      expect(fn, contains('Caller verification, honestly'));
      expect(fn, contains('BETASERIES_CLIENT_SECRET'));
      expect(_read('supabase/functions/betaseries-oauth/decide.ts'),
          contains('hutatsu://auth/betaseries'));
    });
  });

  group('CORS wildcard hanya yang terjustifikasi', () {
    const allowed = {
      'supabase/functions/pair-tv/index.ts',
      'supabase/functions/betaseries-oauth/index.ts',
      'cloudflare/r2-assets/src/index.js',
      'cloudflare/log-intake/src/index.js',
    };
    final wildcard = RegExp(
        r'''access-control-allow-origin['"]?\s*:\s*['"]\*['"]''',
        caseSensitive: false);

    test('wildcard hanya di empat titik, masing-masing berjustifikasi', () {
      final found = <String>{};
      for (final f in _backendSources()) {
        final p = f.path.replaceAll('\\', '/');
        if (p.contains('.test.') || p.contains('/tests/')) continue;
        if (wildcard.hasMatch(f.readAsStringSync())) found.add(p);
      }
      expect(found, allowed,
          reason: 'wildcard CORS baru wajib justifikasi tertulis + '
              'entri docs/BACKEND-DOBEL-HARDENING.md + gate ini');
      for (final p in allowed) {
        expect(_read(p), contains('CORS-JUSTIFIED'), reason: p);
      }
    });

    test('tidak ada header Allow-Credentials di permukaan backend', () {
      // Header sungguhan, bukan kata di komentar justifikasi.
      final header = RegExp(
          r'''access-control-allow-credentials['"]?\s*:\s*['"]?true''',
          caseSensitive: false);
      for (final f in _backendSources()) {
        final p = f.path.replaceAll('\\', '/');
        if (p.contains('.test.') || p.contains('/tests/')) continue;
        expect(header.hasMatch(f.readAsStringSync()), isFalse,
            reason: '$p: wildcard + credentials tidak pernah boleh');
      }
    });

    test('dokumen keputusan memuat keempat titik dan jalur resmi', () {
      final doc = _read('docs/BACKEND-DOBEL-HARDENING.md');
      for (final p in allowed) {
        expect(doc, contains(p), reason: p);
      }
      expect(doc, contains('Resmi: Edge Function Supabase `pair-tv`'));
    });
  });
}
