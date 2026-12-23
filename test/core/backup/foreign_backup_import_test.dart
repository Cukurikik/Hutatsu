import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/foreign_backup_import.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';

const adultGate = CatalogGateContext(
  identityLoaded: true,
  isIncognito: false,
);
const incognitoGate = CatalogGateContext(
  identityLoaded: true,
  isIncognito: true,
);

class FakeSink implements ForeignImportSink {
  final List<ForeignBackupEntry> added = [];
  final Set<String> existingKeys = {};

  @override
  Future<bool> add(ForeignBackupEntry entry) async {
    if (existingKeys.contains(entry.dedupeKey)) return false;
    if (added.any((e) => e.dedupeKey == entry.dedupeKey)) return false;
    added.add(entry);
    return true;
  }
}

void main() {
  const importer = ForeignBackupImporter();

  group('preview', () {
    test('daftar polos: entri bersih + hitungan jujur', () {
      final preview = importer.preview(
        [
          {
            'title': 'Contoh Anime',
            'malId': 10,
            'kitsuId': '99',
            'year': 2020,
            'type': 'anime',
            'adult': false,
            'status': 'watching',
            'progress': 3,
            'rating': 85,
          },
          {'title': 'Film Contoh', 'tmdb_id': 7, 'type': 'movie'},
          {'title': 'Duplikat', 'malId': 10, 'kitsuId': 99},
          {'title': 'Tanpa ID'},
          {'malId': 11},
          'bukan map',
        ],
        gate: adultGate,
      );
      expect(preview.totalSeen, 6);
      expect(preview.entries, hasLength(2));
      expect(preview.duplicates, 1);
      expect(preview.invalid, 3);
      final first = preview.entries.first;
      expect(first.refs.map((r) => r.key), containsAll(['mal:10', 'kitsu:99']));
      expect(first.rating, 8.5);
      expect(first.status, ForeignEntryStatus.watching);
      expect(first.progress, 3);
    });

    test('bentuk map dengan kunci daftar dikenal', () {
      final preview = importer.preview(
        {
          'entries': [
            {'name': 'Contoh', 'tmdbId': 1, 'adult': false},
          ],
        },
        gate: adultGate,
      );
      expect(preview.entries, hasLength(1));
    });

    test('bentuk tidak dikenal ditolak utuh', () {
      expect(
        () => importer.preview({'sesuatu': 1}, gate: adultGate),
        throwsFormatException,
      );
      expect(
        () => importer.preview('teks', gate: adultGate),
        throwsFormatException,
      );
      expect(
        () => importer.preview(null, gate: adultGate),
        throwsFormatException,
      );
    });

    test('melebihi batas entri ditolak utuh, bukan dipotong', () {
      final big = List.generate(
        ForeignBackupImporter.maxEntries + 1,
        (i) => {'title': 'Judul $i', 'tmdbId': i + 1},
      );
      expect(
        () => importer.preview(big, gate: adultGate),
        throwsFormatException,
      );
    });

    test('ID katalog tidak didukung dihitung, tidak ditebak', () {
      final preview = importer.preview(
        [
          {'title': 'Hanya Katalog Lain', 'anilistId': 123},
          {'title': 'Lain Lagi', 'mangabaka_id': 456},
          {'title': 'Campuran', 'anilistId': 1, 'malId': 2, 'adult': false},
        ],
        gate: adultGate,
      );
      expect(preview.unsupportedCatalog, 2);
      expect(preview.entries, hasLength(1));
      expect(preview.entries.single.refs.single.key, 'mal:2');
    });

    test('kredensial asing tidak pernah masuk pratinjau', () {
      final preview = importer.preview(
        [
          {
            'title': 'Contoh',
            'tmdbId': 1,
            'adult': false,
            'token': 'RAHASIA-TOKEN',
            'password': 'RAHASIA-SANDI',
            'cookie': 'RAHASIA-KUKI',
            'apiKey': 'RAHASIA-KUNCI',
          },
        ],
        gate: adultGate,
      );
      final serialized = jsonEncode([
        for (final e in preview.entries) e.toSanitizedJson(),
      ]);
      expect(serialized, isNot(contains('RAHASIA')));
    });

    test('judul dibersihkan dari karakter kontrol, judul raksasa invalid',
        () {
      final preview = importer.preview(
        [
          {'title': 'Contoh\u0000\u001f Anime', 'tmdbId': 1, 'adult': false},
          {'title': 'x' * 301, 'tmdbId': 2, 'adult': false},
        ],
        gate: adultGate,
      );
      expect(preview.entries.single.title, 'Contoh Anime');
      expect(preview.invalid, 1);
    });

    test('field rusak dibuang, bukan mengarang nilai', () {
      final preview = importer.preview(
        [
          {
            'title': 'Contoh',
            'tmdbId': 1,
            'adult': false,
            'year': 1200,
            'progress': -5,
            'rating': 9999,
            'status': 'status-aneh',
            'type': 'jenis-aneh',
          },
        ],
        gate: adultGate,
      );
      final e = preview.entries.single;
      expect(e.year, isNull);
      expect(e.progress, isNull);
      expect(e.rating, isNull);
      expect(e.status, isNull);
      expect(e.mediaType, CatalogMediaType.unknown);
    });

    test('dewasa dan tidak diketahui terbuka di pratinjau', () {
      final preview = importer.preview(
        [
          {'title': 'Aman', 'tmdbId': 1, 'adult': false},
          {'title': 'Dewasa', 'tmdbId': 2, 'adult': true},
          {'title': 'Tidak Jelas', 'tmdbId': 3},
        ],
        gate: adultGate,
      );
      expect(preview.entries.map((e) => e.title),
          ['Aman', 'Dewasa', 'Tidak Jelas']);
      expect(preview.blockedByGate, 0);
    });

    test('incognito: semua entri terblokir di pratinjau', () {
      final preview = importer.preview(
        [
          {'title': 'Aman', 'tmdbId': 1, 'adult': false},
          {'title': 'Dewasa', 'tmdbId': 2, 'adult': true},
        ],
        gate: incognitoGate,
      );
      expect(preview.entries, isEmpty);
      expect(preview.blockedByGate, 2);
    });

    test('sidik jari stabil untuk isi sama, beda untuk isi beda', () {
      final a = importer.preview(
        [
          {'title': 'Contoh', 'tmdbId': 1, 'adult': false},
        ],
        gate: adultGate,
      );
      final b = importer.preview(
        [
          {'title': 'Contoh', 'tmdbId': 1, 'adult': false},
        ],
        gate: adultGate,
      );
      final c = importer.preview(
        [
          {'title': 'Contoh Lain', 'tmdbId': 1, 'adult': false},
        ],
        gate: adultGate,
      );
      expect(a.fingerprint, b.fingerprint);
      expect(a.fingerprint, isNot(c.fingerprint));
    });
  });

  group('apply', () {
    test('sidik jari cocok + gate terbuka = terapkan tambah-saja', () async {
      final preview = importer.preview(
        [
          {'title': 'Satu', 'tmdbId': 1, 'adult': false},
          {'title': 'Dua', 'tmdbId': 2, 'adult': false},
        ],
        gate: adultGate,
      );
      final sink = FakeSink()
        ..existingKeys.add(preview.entries.first.dedupeKey);
      final report = await importer.apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: adultGate,
        sink: sink,
      );
      expect(report.rejected, isFalse);
      expect(report.added, 1);
      expect(report.alreadyPresent, 1);
      expect(sink.added.single.title, 'Dua');
    });

    test('sidik jari tidak cocok = tolak sebelum menulis', () async {
      final preview = importer.preview(
        [
          {'title': 'Satu', 'tmdbId': 1, 'adult': false},
        ],
        gate: adultGate,
      );
      final sink = FakeSink();
      final report = await importer.apply(
        preview,
        confirmedFingerprint: 'bukan-sidik-jari-ini',
        gate: adultGate,
        sink: sink,
      );
      expect(report.rejected, isTrue);
      expect(sink.added, isEmpty);
    });

    test('gate berubah ke incognito = tolak seluruhnya', () async {
      final preview = importer.preview(
        [
          {'title': 'Satu', 'tmdbId': 1, 'adult': false},
        ],
        gate: adultGate,
      );
      final sink = FakeSink();
      final report = await importer.apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: const CatalogGateContext(
          identityLoaded: true,
          isIncognito: true,
        ),
        sink: sink,
      );
      expect(report.rejected, isTrue);
      expect(sink.added, isEmpty);
    });

    test('identitas hilang saat terapkan = tolak seluruhnya', () async {
      final preview = importer.preview(
        [
          {'title': 'Satu', 'tmdbId': 1, 'adult': false},
        ],
        gate: adultGate,
      );
      final sink = FakeSink();
      final report = await importer.apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: const CatalogGateContext(isIncognito: false),
        sink: sink,
      );
      expect(report.rejected, isTrue);
      expect(sink.added, isEmpty);
    });

    test('gate tetap terbuka saat terapkan: semua entri masuk',
        () async {
      final preview = importer.preview(
        [
          {'title': 'Aman', 'tmdbId': 1, 'adult': false},
          {'title': 'Dewasa', 'tmdbId': 2, 'adult': true},
          {'title': 'Tidak Jelas', 'tmdbId': 3},
        ],
        gate: adultGate,
      );
      final sink = FakeSink();
      final report = await importer.apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: adultGate,
        sink: sink,
      );
      expect(report.rejected, isFalse);
      expect(report.added, 3);
      expect(report.refusedByGate, 0);
      expect(sink.added.map((e) => e.title),
          ['Aman', 'Dewasa', 'Tidak Jelas']);
    });
  });

  group('review adversarial', () {
    test('duplikat beda status dewasa: yang ketat menang, tetap masuk',
        () {
      final preview = importer.preview(
        [
          {'title': 'Contoh', 'tmdbId': 1, 'adult': false},
          {'title': 'Contoh', 'tmdbId': 1, 'adult': true},
        ],
        gate: adultGate,
      );
      expect(preview.entries.single.adultStatus, CatalogAdultStatus.adult);
      expect(preview.duplicates, 1);
      expect(preview.blockedByGate, 0);
    });

    test('tahun tanggal ISO diterima, tahun 5 digit ditolak', () {
      final preview = importer.preview(
        [
          {'title': 'Satu', 'tmdbId': 1, 'adult': false, 'year': '2020-01-31'},
          {'title': 'Dua', 'tmdbId': 2, 'adult': false, 'year': '20201'},
        ],
        gate: adultGate,
      );
      expect(preview.entries[0].year, 2020);
      expect(preview.entries[1].year, isNull);
    });
  });
}
