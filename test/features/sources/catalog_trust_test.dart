import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/catalog_trust.dart';

void main() {
  group('UR9 label kepercayaan katalog', () {
    test('resmi terbukti jadi chip RESMI tanpa peringatan', () {
      final trust = catalogTrustFor(official: true);
      expect(trust, CatalogTrust.official);
      expect(trust.chipLabel, 'RESMI');
      expect(trust.isWarning, isFalse);
      expect(trust.semanticLabel, contains('Resmi'));
    });

    test('komunitas chip BELUM TERVERIFIKASI + peringatan', () {
      final trust = catalogTrustFor(official: false);
      expect(trust, CatalogTrust.communityUnverified);
      expect(trust.chipLabel, 'BELUM TERVERIFIKASI');
      expect(trust.isWarning, isTrue);
      expect(
        trust.semanticLabel,
        contains('belum terverifikasi'),
      );
    });

    test('tidak diketahui fail-closed ke belum terverifikasi',
        () {
      final trust = catalogTrustFor(official: null);
      expect(trust, CatalogTrust.communityUnverified);
      expect(trust.chipLabel, isNot('RESMI'));
      expect(trust.isWarning, isTrue);
    });
  });

  group('UR9 progres pemasangan', () {
    test('memasang tampil bar tanpa persen karangan', () {
      final p = catalogInstallProgress(
        installing: true,
        installed: false,
      );
      expect(p.showBar, isTrue);
      expect(p.label, 'Memasang…');
      expect(p.label, isNot(contains('%')));
    });

    test('memasang menang atas terpasang lama', () {
      final p = catalogInstallProgress(
        installing: true,
        installed: true,
      );
      expect(p.showBar, isTrue);
    });

    test('selesai bar hilang, label terpasang/pasang', () {
      expect(
        catalogInstallProgress(
          installing: false,
          installed: true,
        ).label,
        'Terpasang',
      );
      final idle = catalogInstallProgress(
        installing: false,
        installed: false,
      );
      expect(idle.showBar, isFalse);
      expect(idle.label, 'Pasang');
    });
  });

  group('UR9 sheet changelog jujur', () {
    test('tanpa changelog menyatakan ketiadaan, nol karangan',
        () {
      final lines = catalogChangelogLines(
        version: '1.2.0',
        author: 'Seseorang',
        minAppVersion: '2.3.0',
        nsfw: false,
        capabilityLabels: const ['Menyediakan katalog'],
      );
      expect(lines.first, 'Versi 1.2.0 · Seseorang');
      expect(
        lines,
        contains('Butuh Hutatsu minimal 2.3.0'),
      );
      expect(
        lines.last,
        contains('tidak disediakan'),
      );
    });

    test('changelog kosong/spasi sama dengan tidak ada', () {
      final lines = catalogChangelogLines(
        version: '1.0.0',
        minAppVersion: '2.0.0',
        nsfw: true,
        capabilityLabels: const [],
        changelog: '  \n\n ',
      );
      expect(lines.first, contains('18+'));
      expect(lines.last, contains('tidak disediakan'));
      expect(
        lines.where((l) => l.startsWith('Kemampuan')),
        isEmpty,
      );
    });

    test('changelog nyata dirender baris non-kosong saja', () {
      final lines = catalogChangelogLines(
        version: '2.0.0',
        minAppVersion: '2.0.0',
        nsfw: false,
        capabilityLabels: const [],
        changelog: 'Perbaikan A\n\n- Perbaikan B\n',
      );
      expect(lines, contains('Catatan perubahan:'));
      expect(lines, contains('Perbaikan A'));
      expect(lines, contains('- Perbaikan B'));
    });

    test('changelog raksasa dipotong baris + panjang', () {
      final many = List.generate(50, (i) => 'baris $i').join('\n');
      final lines = catalogChangelogLines(
        version: '2.0.0',
        minAppVersion: '2.0.0',
        nsfw: false,
        capabilityLabels: const [],
        changelog: many,
      );
      expect(lines.last, contains('dipotong'));
      expect(
        lines.where((l) => l.startsWith('baris')).length,
        catalogChangelogMaxLines,
      );
      final long = catalogChangelogLines(
        version: '2.0.0',
        minAppVersion: '2.0.0',
        nsfw: false,
        capabilityLabels: const [],
        changelog: 'x' * 500,
      );
      expect(
        long.last.length,
        catalogChangelogMaxLineLength + 1,
      );
    });
  });
}
