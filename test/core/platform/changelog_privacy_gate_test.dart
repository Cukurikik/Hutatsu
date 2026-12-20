// Gerbang dokumen publik: CHANGELOG.md + PRIVACY.md di repo harus
// jujur dan bebas jejak lama. Yang dijaga adalah klaimnya, bukan
// tampilannya: format Keep a Changelog + SemVer, Unreleased teratas,
// riwayat utuh, privacy menyebut Supabase/Firebase apa adanya, dan
// kontak owner yang belum ada ditandai placeholder, bukan dikarang.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String read(String path) => File(path).readAsStringSync();

// Pola nama lama dirakit dari potongan agar file gerbang ini sendiri
// tidak menambah hitungan jejak lama di permukaan test.
final RegExp legacyName = RegExp(
  'zang' 'etsu|sp' 'you|watch' '_app|krish' 'na',
  caseSensitive: false,
);

void main() {
  group('CHANGELOG.md di repo', () {
    test('ada, Keep a Changelog + SemVer, Unreleased teratas', () {
      final text = read('CHANGELOG.md');
      expect(text, startsWith('# Changelog'));
      expect(text, contains('keepachangelog.com'));
      expect(text, contains('semver.org'));
      final unreleased = text.indexOf('## [Unreleased]');
      final history = text.indexOf('## [2.3.7]');
      expect(unreleased, greaterThan(0));
      expect(history, greaterThan(unreleased),
          reason: 'riwayat versi lama harus utuh di bawah Unreleased');
      // Tag rilis belum ada: tautan compare/releases tidak diklaim.
      expect(text, isNot(contains('/releases/tag/')));
      expect(text, isNot(contains('/compare/v')));
    });

    test('kategori Unreleased lengkap dan berurutan', () {
      final text = read('CHANGELOG.md');
      final start = text.indexOf('## [Unreleased]');
      final end = text.indexOf('## [2.3.7]');
      final section = text.substring(start, end);
      var last = -1;
      for (final category in <String>[
        '### Added',
        '### Changed',
        '### Removed',
        '### Fixed',
        '### Security',
      ]) {
        final at = section.indexOf(category);
        expect(at, greaterThan(last), reason: category);
        last = at;
      }
      // Riwayat tidak boleh kosong: entri nyata di Added + Security.
      expect('- '.allMatches(section).length, greaterThan(50));
    });

    test('publik bersih: tanpa nama lama, catatan internal, nomor ronde',
        () {
      final text = read('CHANGELOG.md');
      expect(legacyName.hasMatch(text), isFalse);
      expect(text, isNot(contains('CATATAN INTERNAL')));
      expect(RegExp(r'\(P\d+\)').hasMatch(text), isFalse);
      expect(RegExp(r'ronde \d').hasMatch(text), isFalse);
      // Version code build internal basi tidak dikunci di changelog:
      // nomor final mengikuti urutan merge, bukan ditebak di sini.
      expect(RegExp(r'2\.3\.7\+23\d{3}').hasMatch(text), isFalse);
    });
  });

  group('docs/PRIVACY.md di repo', () {
    test('auth Supabase, Firebase bukan auth, layanan disebut semua', () {
      final text = read('docs/PRIVACY.md');
      expect(text, startsWith('# Kebijakan Privasi Hutatsu'));
      expect(text, contains('Login Hutatsu memakai Supabase'));
      expect(text, contains('Firebase **bukan** auth'));
      for (final service in <String>[
        'Analytics',
        'Crashlytics',
        'Remote Config',
        'Cloud Messaging',
        'App Check',
        'Performance Monitoring',
      ]) {
        expect(text, contains(service), reason: service);
      }
      expect(text, contains('Pengaturan → Privasi'));
      expect(text, contains('opt-out'));
    });

    test('jujur: kontak placeholder owner, tanpa email karangan', () {
      final text = read('docs/PRIVACY.md');
      expect(text, contains('[PERLU DIISI OWNER:'));
      expect(text, contains('belum dirilis'));
      // Tidak ada alamat email apa pun sampai owner mengisinya sendiri.
      expect(
        RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}')
            .hasMatch(text),
        isFalse,
      );
      expect(legacyName.hasMatch(text), isFalse);
      // Penghapusan akun belum ada di aplikasi: dinyatakan apa adanya,
      // tidak diklaim sebagai fitur yang sudah berjalan.
      expect(text, contains('belum\ntersedia sebagai tombol'));
    });
  });
}
