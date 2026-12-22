import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/export/epub_writer.dart';
import 'package:hutatsu/core/local_library/epub_metadata.dart';
import 'package:hutatsu/core/opds/opds_client.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_page_translation_models.dart';
import 'package:hutatsu/core/reading/manga_translation/ocr_reading_order.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/core/translation/translator_chain.dart';

class _Kv implements ProfileKeyValueStore {
  final Map<String, String> data = {};
  int writes = 0;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async {
    writes++;
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _Secure implements OpdsSecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read({required String key}) async => data[key];
  @override
  Future<void> write({required String key, required String value}) async =>
      data[key] = value;
  @override
  Future<void> delete({required String key}) async => data.remove(key);
}

MangaOcrRegion _r(String t, double l, double top, double r, double b,
        {double? c}) =>
    MangaOcrRegion(
        text: t, normalizedBounds: Rect.fromLTRB(l, top, r, b), confidence: c);

void main() {
  group('AY20 satu pengaturan terjemahan + instance sendiri', () {
    test('instance URL: https/localhost lolos, junk ditolak', () {
      expect(
          TranslationSettings.normalizeInstanceBaseUrl(
              ' https://lingva.example.com/ '),
          'https://lingva.example.com');
      expect(
          TranslationSettings.normalizeInstanceBaseUrl(
              'http://localhost:5000'),
          'http://localhost:5000');
      for (final bad in [
        'http://lingva.example.com',
        'https://user:pass@lingva.example.com',
        'https://lingva.example.com/?token=x',
        'https://lingva.example.com/#frag',
        'ftp://lingva.example.com',
        'bukan url',
        '',
      ]) {
        expect(TranslationSettings.normalizeInstanceBaseUrl(bad), isNull,
            reason: bad);
      }
    });

    test('satu target menang untuk subtitle/manga/novel, legacy fallback',
        () {
      const s = TranslationSettings(targetLanguage: 'id');
      for (final surface in TranslationSurface.values) {
        expect(s.resolveTarget(surface, 'en'), 'id');
      }
      const off = TranslationSettings(
          targetLanguage: 'id', surfaces: {TranslationSurface.manga});
      expect(off.resolveTarget(TranslationSurface.subtitle, 'en'), 'en');
      expect(off.resolveTarget(TranslationSurface.manga, 'en'), 'id');
      const unset = TranslationSettings();
      expect(unset.resolveTarget(TranslationSurface.novel, 'ja'), 'ja');
    });

    test('buildChain fail-closed tanpa instance valid', () {
      expect(const TranslationSettings().buildChain(), isNull);
      expect(
          const TranslationSettings(instanceBaseUrl: 'http://evil.example')
              .buildChain(),
          isNull);
      final chain = const TranslationSettings(
        providerKind: TranslatorProviderKind.lingva,
        instanceBaseUrl: 'https://lingva.example.com',
      ).buildChain();
      expect(chain, isNotNull);
      expect(chain!.providerNames, ['lingva']);
    });

    test('fromMap junk aman, round-trip utuh', () {
      final s = TranslationSettings.fromMap({
        'sourceLanguage': 'JA',
        'targetLanguage': 'id',
        'providerKind': 'deepTranslator',
        'instanceBaseUrl': 'https://deep.example.com/',
        'historyEnabled': false,
        'surfaces': ['subtitle', 'novel', 'junk'],
      });
      expect(s.sourceLanguage, 'ja');
      expect(s.providerKind, TranslatorProviderKind.deepTranslator);
      expect(s.instanceBaseUrl, 'https://deep.example.com');
      expect(s.historyEnabled, isFalse);
      expect(s.surfaces,
          {TranslationSurface.subtitle, TranslationSurface.novel});
      final junk = TranslationSettings.fromMap(
          {'targetLanguage': 42, 'instanceBaseUrl': 'http://x.example'});
      expect(junk.targetLanguage, '');
      expect(junk.instanceBaseUrl, '');
      expect(TranslationSettings.fromMap(s.toMap()).toMap(), s.toMap());
    });
  });

  group('AY20 riwayat per profil, incognito tak menulis', () {
    TranslationHistoryEntry entry(String src, {int at = 1}) =>
        TranslationHistoryEntry(
          surface: TranslationSurface.novel,
          sourceLanguage: 'ja',
          targetLanguage: 'id',
          sourceText: src,
          translatedText: 'hasil $src',
          provider: 'lingva',
          atEpochMs: at,
        );

    test('incognito/history-off/profil kosong = nol tulis', () async {
      final kv = _Kv();
      final store = TranslationHistoryStore(kv);
      expect(
          await store.record(
              ownerKey: 'a',
              profileId: 'p1',
              incognito: true,
              settings: const TranslationSettings(),
              entry: entry('x')),
          isFalse);
      expect(
          await store.record(
              ownerKey: 'a',
              profileId: 'p1',
              incognito: false,
              settings: const TranslationSettings(historyEnabled: false),
              entry: entry('x')),
          isFalse);
      expect(
          await store.record(
              ownerKey: '',
              profileId: '',
              incognito: false,
              settings: const TranslationSettings(),
              entry: entry('x')),
          isFalse);
      expect(kv.writes, 0);
      expect(kv.data, isEmpty);
    });

    test('per profil terpisah, dedupe ke depan, cap', () async {
      final kv = _Kv();
      final store = TranslationHistoryStore(kv, maxEntries: 2);
      const s = TranslationSettings();
      await store.record(
          ownerKey: 'a', profileId: 'p1', incognito: false,
          settings: s, entry: entry('satu', at: 1));
      await store.record(
          ownerKey: 'a', profileId: 'p2', incognito: false,
          settings: s, entry: entry('lain', at: 2));
      await store.record(
          ownerKey: 'a', profileId: 'p1', incognito: false,
          settings: s, entry: entry('dua', at: 3));
      await store.record(
          ownerKey: 'a', profileId: 'p1', incognito: false,
          settings: s, entry: entry('satu', at: 4));
      final p1 = await store.list(ownerKey: 'a', profileId: 'p1');
      expect(p1.map((e) => e.sourceText), ['satu', 'dua']);
      expect(p1.first.atEpochMs, 4);
      final p2 = await store.list(ownerKey: 'a', profileId: 'p2');
      expect(p2.map((e) => e.sourceText), ['lain']);
      // Kunci tidak memuat id mentah.
      expect(kv.data.keys.any((k) => k.contains('p1')), isFalse);
    });
  });

  group('AY20 OCR confidence + urutan baca', () {
    test('confidence tervalidasi, absen = null jujur', () {
      expect(_r('a', 0, 0, .1, .1).confidence, isNull);
      expect(_r('a', 0, 0, .1, .1).isLowConfidence, isFalse);
      expect(_r('a', 0, 0, .1, .1, c: .3).isLowConfidence, isTrue);
      expect(_r('a', 0, 0, .1, .1, c: .9).isLowConfidence, isFalse);
      expect(() => _r('a', 0, 0, .1, .1, c: 1.5), throwsArgumentError);
      expect(() => _r('a', 0, 0, .1, .1, c: double.nan),
          throwsArgumentError);
    });

    test('vertikal RTL: kolom kanan dulu, atas ke bawah', () {
      final regions = [
        _r('kiri-atas', .1, .1, .2, .4),
        _r('kanan-bawah', .8, .5, .9, .8),
        _r('kanan-atas', .8, .1, .9, .4),
        _r('kiri-bawah', .1, .5, .2, .8),
      ];
      final sorted =
          sortOcrRegions(regions, OcrReadingDirection.verticalRtl);
      expect(sorted.map((e) => e.text),
          ['kanan-atas', 'kanan-bawah', 'kiri-atas', 'kiri-bawah']);
    });

    test('LTR: baris atas dulu, kiri ke kanan; RTL horizontal sebaliknya',
        () {
      final regions = [
        _r('bawah-kiri', .1, .6, .4, .7),
        _r('atas-kanan', .6, .1, .9, .2),
        _r('atas-kiri', .1, .12, .4, .22),
      ];
      expect(
          sortOcrRegions(regions, OcrReadingDirection.ltr)
              .map((e) => e.text),
          ['atas-kiri', 'atas-kanan', 'bawah-kiri']);
      expect(
          sortOcrRegions(regions, OcrReadingDirection.rtl)
              .map((e) => e.text),
          ['atas-kanan', 'atas-kiri', 'bawah-kiri']);
    });

    test('arah dari bahasa sumber', () {
      expect(ocrDirectionForSourceLanguage('ja'),
          OcrReadingDirection.verticalRtl);
      expect(ocrDirectionForSourceLanguage('zh-TW'),
          OcrReadingDirection.verticalRtl);
      expect(ocrDirectionForSourceLanguage('ar'), OcrReadingDirection.rtl);
      expect(ocrDirectionForSourceLanguage('en'), OcrReadingDirection.ltr);
      expect(ocrDirectionForSourceLanguage('auto'), OcrReadingDirection.ltr);
    });
  });

  group('AY20 ekspor EPUB author/cover/bahasa benar', () {
    test('normalizeLanguage: valid dipertahankan, junk = und bukan en', () {
      expect(EpubWriter.normalizeLanguage('id'), 'id');
      expect(EpubWriter.normalizeLanguage(' JA '), 'ja');
      expect(EpubWriter.normalizeLanguage('zh-TW'), 'zh-TW');
      expect(EpubWriter.normalizeLanguage(''), 'und');
      expect(EpubWriter.normalizeLanguage(null), 'und');
      expect(EpubWriter.normalizeLanguage('bukan bahasa!'), 'und');
    });

    Future<String> opfOf(Future<File> Function(String) write) async {
      final dir = await Directory.systemTemp.createTemp('ay20epub');
      addTearDown(() => dir.delete(recursive: true));
      final f = await write('${dir.path}/book.epub');
      final archive = ZipDecoder().decodeBytes(await f.readAsBytes());
      final opf = archive.files
          .firstWhere((e) => e.name == 'OEBPS/content.opf');
      return utf8.decode(opf.content as List<int>);
    }

    test('OPF: bahasa id, author trim, cover png benar', () async {
      final opf = await opfOf((path) => EpubWriter.write(
            outPath: path,
            title: 'Judul',
            author: '  Penulis Asli  ',
            language: 'id',
            coverBytes: const [1, 2, 3],
            coverExtension: '.png',
            chapters: const [EpubChapter(title: 'Bab 1', html: '<p>isi</p>')],
          ));
      expect(opf, contains('<dc:language>id</dc:language>'));
      expect(opf, contains('<dc:creator>Penulis Asli</dc:creator>'));
      expect(opf, contains('images/cover.png'));
      expect(opf, contains('media-type="image/png"'));
      expect(opf, contains('properties="cover-image"'));
    });

    test('OPF: author kosong absen, bahasa junk und, cover asing absen',
        () async {
      final opf = await opfOf((path) => EpubWriter.write(
            outPath: path,
            title: 'Judul',
            author: '   ',
            language: 'xxx yyy',
            coverBytes: const [1, 2, 3],
            coverExtension: '.txt',
            chapters: const [EpubChapter(title: 'Bab 1', html: '<p>isi</p>')],
          ));
      expect(opf, contains('<dc:language>und</dc:language>'));
      expect(opf, isNot(contains('<dc:creator>')));
      expect(opf, isNot(contains('cover-image')));
      expect(opf, isNot(contains('image/jpeg')));
    });
  });

  group('AY20 EPUB metadata OPF + progres per profil', () {
    List<int> epubBytes({String opfPath = 'OEBPS/content.opf'}) {
      final archive = Archive()
        ..addFile(ArchiveFile.string('mimetype', 'application/epub+zip'))
        ..addFile(ArchiveFile.string('META-INF/container.xml',
            '<?xml version="1.0"?><container version="1.0" '
            'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
            '<rootfiles><rootfile full-path="$opfPath" '
            'media-type="application/oebps-package+xml"/></rootfiles>'
            '</container>'))
        ..addFile(ArchiveFile.string(opfPath,
            '<?xml version="1.0"?><package '
            'xmlns="http://www.idpf.org/2007/opf" version="3.0">'
            '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
            '<dc:title>Buku Uji</dc:title>'
            '<dc:creator>Penulis Satu</dc:creator>'
            '<dc:creator>Penulis Dua</dc:creator>'
            '<dc:language>id</dc:language>'
            '<dc:identifier>urn:isbn:123</dc:identifier>'
            '<meta name="cover" content="cov"/></metadata>'
            '<manifest>'
            '<item id="cov" href="images/cover.jpg" '
            'media-type="image/jpeg"/>'
            '<item id="c1" href="c1.xhtml" '
            'media-type="application/xhtml+xml"/></manifest>'
            '<spine><itemref idref="c1"/></spine></package>'));
      return ZipEncoder().encode(archive);
    }

    test('parse OPF: judul/creator/bahasa/cover/spine', () {
      final meta = parseEpubMetadata(epubBytes());
      expect(meta, isNotNull);
      expect(meta!.title, 'Buku Uji');
      expect(meta.creators, ['Penulis Satu', 'Penulis Dua']);
      expect(meta.language, 'id');
      expect(meta.identifier, 'urn:isbn:123');
      expect(meta.coverHref, 'OEBPS/images/cover.jpg');
      expect(meta.spineCount, 1);
    });

    test('OPF path traversal / sampah = null', () {
      expect(parseEpubMetadata(epubBytes(opfPath: '../evil.opf')), isNull);
      expect(parseEpubMetadata(const [1, 2, 3]), isNull);
      expect(parseEpubMetadata(const []), isNull);
    });

    test('progres per profil, incognito tak menulis, clamp', () async {
      final kv = _Kv();
      final store = EpubProgressStore(kv);
      const progress = EpubProgress(
          bookId: 'buku1', spineIndex: 3, fraction: 1.7, updatedAtEpochMs: 9);
      expect(
          await store.save(
              ownerKey: 'a', profileId: 'p1', incognito: true,
              progress: progress),
          isFalse);
      expect(kv.writes, 0);
      expect(
          await store.save(
              ownerKey: 'a', profileId: 'p1', incognito: false,
              progress: progress),
          isTrue);
      final loaded =
          await store.load(ownerKey: 'a', profileId: 'p1', bookId: 'buku1');
      expect(loaded!.spineIndex, 3);
      expect(loaded.fraction, 1.0);
      expect(
          await store.load(ownerKey: 'a', profileId: 'p2', bookId: 'buku1'),
          isNull);
    });
  });

  group('AY20 OPDS baca-saja opt-in', () {
    const feed = '<?xml version="1.0" encoding="UTF-8"?>'
        '<feed xmlns="http://www.w3.org/2005/Atom" '
        'xmlns:dc="http://purl.org/dc/terms/">'
        '<title>Katalog Saya</title>'
        '<link rel="next" href="/opds?page=2" '
        'type="application/atom+xml"/>'
        '<link rel="search" href="/opds/search?q={searchTerms}" '
        'type="application/opensearchdescription+xml"/>'
        '<entry><id>urn:1</id><title>Buku Satu</title>'
        '<author><name>Penulis</name></author>'
        '<dc:language>id</dc:language><summary>Ringkasan</summary>'
        '<link rel="http://opds-spec.org/acquisition" '
        'href="books/1.epub" type="application/epub+zip"/>'
        '<link rel="http://opds-spec.org/image" '
        'href="https://cdn.example.com/1.jpg" type="image/jpeg"/>'
        '</entry>'
        '<entry><id>urn:2</id><title>Rak Fiksi</title>'
        '<link rel="subsection" href="/opds/fiksi" '
        'type="application/atom+xml;profile=opds-catalog"/></entry>'
        '</feed>';

    test('parser Atom: entry/link/next/search, URL relatif di-resolve', () {
      final catalog =
          parseOpdsCatalog(feed, Uri.parse('https://opds.example.com/opds'));
      expect(catalog.title, 'Katalog Saya');
      expect(catalog.nextUrl, 'https://opds.example.com/opds?page=2');
      expect(catalog.searchTemplate,
          'https://opds.example.com/opds/search?q={searchTerms}');
      final book = catalog.entries.first;
      expect(book.title, 'Buku Satu');
      expect(book.authors, ['Penulis']);
      expect(book.language, 'id');
      expect(book.acquisitionUrl, 'https://opds.example.com/books/1.epub');
      expect(book.imageUrl, 'https://cdn.example.com/1.jpg');
      expect(catalog.entries.last.navigationUrl,
          'https://opds.example.com/opds/fiksi');
    });

    test('opt-in mati = tolak sebelum jaringan', () async {
      var called = false;
      final client = OpdsClient(
        config: const OpdsConfig(baseUrl: 'https://opds.example.com/opds'),
        secureStorage: _Secure(),
        fetcher: (uri, headers) async {
          called = true;
          return const OpdsHttpResponse(statusCode: 200, body: feed);
        },
      );
      await expectLater(client.fetchCatalog(), throwsA(isA<OpdsDisabled>()));
      expect(called, isFalse);
    });

    test('kredensial secure storage jadi Basic header, tak di URL',
        () async {
      final secure = _Secure();
      Uri? seenUri;
      Map<String, String>? seenHeaders;
      final client = OpdsClient(
        config: const OpdsConfig(
            enabled: true,
            baseUrl: 'https://opds.example.com/opds',
            username: 'pembaca'),
        secureStorage: secure,
        fetcher: (uri, headers) async {
          seenUri = uri;
          seenHeaders = headers;
          return const OpdsHttpResponse(statusCode: 200, body: feed);
        },
      );
      await client.savePassword('rahasia-uji');
      final catalog = await client.fetchCatalog();
      expect(catalog.entries, hasLength(2));
      expect(seenUri.toString(), 'https://opds.example.com/opds');
      expect(seenUri.toString(), isNot(contains('rahasia-uji')));
      expect(seenHeaders!['Authorization'],
          'Basic ${base64Encode(utf8.encode('pembaca:rahasia-uji'))}');
      expect(secure.data.values, contains('rahasia-uji'));
      expect(secure.data.keys.any((k) => k.contains('rahasia')), isFalse);
    });

    test('kredensial tak terkirim ke host lain via URL navigasi', () async {
      final secure = _Secure();
      Map<String, String>? seenHeaders;
      final client = OpdsClient(
        config: const OpdsConfig(
            enabled: true,
            baseUrl: 'https://opds.example.com/opds',
            username: 'pembaca'),
        secureStorage: secure,
        fetcher: (uri, headers) async {
          seenHeaders = headers;
          return const OpdsHttpResponse(statusCode: 200, body: feed);
        },
      );
      await client.savePassword('rahasia-uji');
      await client.fetchCatalog('https://lain.example.com/opds');
      expect(seenHeaders!.containsKey('Authorization'), isFalse);
    });

    test('config URL berkredensial/http publik ditolak', () {
      expect(
          const OpdsConfig(
                  enabled: true, baseUrl: 'https://u:p@opds.example.com')
              .isUsable,
          isFalse);
      expect(
          const OpdsConfig(enabled: true, baseUrl: 'http://opds.example.com')
              .isUsable,
          isFalse);
      expect(
          const OpdsConfig(
                  enabled: true, baseUrl: 'http://localhost:8080/opds')
              .isUsable,
          isTrue);
    });
  });
}
