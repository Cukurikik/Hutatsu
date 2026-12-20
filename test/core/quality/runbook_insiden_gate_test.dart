// Gate runbook insiden (D11, audit 20 Des 2026).
//
// Halaman status publik dan monitornya sudah ada (BE3), tetapi
// repo belum punya runbook insiden: saat monitor merah, tidak ada
// panduan tertulis memilah gangguan, mengomunikasikan dampak, dan
// memulihkan layanan tanpa tindakan panik yang merusak (proyek
// auth pengganti, DNS diubah tengah insiden, rahasia bocor ke
// pengumuman). Gate ini menjaga runbook tetap ada, URL statusnya
// cocok dengan site/README, daftar monitornya lengkap, dan aturan
// keselamatannya tidak hilang diam-diam.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _runbook() => File('docs/RUNBOOK-INSIDEN.md').readAsStringSync();

void main() {
  group('runbook insiden D11', () {
    test('URL status cocok dengan site/README', () {
      final site = File('site/README.md').readAsStringSync();
      final url = RegExp(r'https://[a-z0-9.-]*betteruptime\.com')
          .firstMatch(site)
          ?.group(0);
      expect(url, isNotNull, reason: 'site/README wajib memuat URL status');
      expect(_runbook(), contains(url));
    });

    test('semua monitor halaman status terdaftar', () {
      final runbook = _runbook();
      for (final monitor in const <String>[
        'Hutatsu Supabase Auth',
        'Hutatsu GitHub Repo',
        'Hutatsu Keep-Alive',
        'Hutatsu Sync Worker',
        'Hutatsu Extension Index R2',
        'Hutatsu Web',
        'Hutatsu Landing',
      ]) {
        expect(runbook, contains(monitor), reason: 'monitor $monitor hilang');
      }
    });

    test('bagian wajib dan tingkat keparahan lengkap', () {
      final runbook = _runbook();
      for (final section in const <String>[
        '## Deteksi',
        '## Triase per komponen',
        '## Komunikasi',
        '## Pemulihan',
        '## Postmortem',
        'SEV1',
        'SEV2',
        'SEV3',
      ]) {
        expect(runbook, contains(section), reason: 'bagian $section hilang');
      }
    });

    test('playbook komponen menyebut layanan nyata repo', () {
      final runbook = _runbook();
      for (final service in const <String>[
        'hutatsu-keepalive',
        'hutatsu-sync',
        'hutatsu-assets',
        'hutatsu-landing',
        'hutatsu.vercel.app',
      ]) {
        expect(runbook, contains(service), reason: 'layanan $service hilang');
      }
    });

    test('aturan keselamatan: auth tunggal, izin owner, nol rahasia', () {
      final runbook = _runbook();
      expect(runbook, contains('Auth hanya Supabase'));
      expect(runbook, contains('perintah owner'));
      final lower = runbook.toLowerCase();
      // Nama lama dan provider terlarang tidak boleh masuk runbook;
      // disusun dari potongan agar gate ini sendiri tidak memuatnya.
      expect(lower, isNot(contains('zange' 'tsu')));
      expect(lower, isNot(contains('spy' 'ou')));
      expect(lower, isNot(contains('goo' 'gle')));
      for (final secret in const <String>[
        'api_key=',
        'apikey=',
        'token=',
        'password=',
        'bearer ',
        'service_role',
      ]) {
        expect(lower, isNot(contains(secret)),
            reason: 'pola rahasia $secret di runbook');
      }
    });
  });
}
