import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/local_library/local_book_validator.dart';
import 'package:hutatsu/core/local_library/local_library_store.dart';
import 'package:hutatsu/features/reader/local_cbz_reader_screen.dart';
import 'package:hutatsu/features/reader/local_library_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// ZIP stored-only minimal untuk fixture (pola test store C3).
int _crc32(List<int> data) {
  var crc = 0xffffffff;
  for (final byte in data) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}

Uint8List _storedZip(Map<String, List<int>> entries) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  void u16(BytesBuilder b, int v) => b.add([v & 0xff, (v >> 8) & 0xff]);
  void u32(BytesBuilder b, int v) => b.add([
    v & 0xff,
    (v >> 8) & 0xff,
    (v >> 16) & 0xff,
    (v >> 24) & 0xff,
  ]);
  entries.forEach((name, data) {
    final nameBytes = utf8.encode(name);
    final localOffset = out.length;
    u32(out, 0x04034b50);
    u16(out, 20);
    u16(out, 0);
    u16(out, 0);
    u16(out, 0);
    u16(out, 0x21);
    u32(out, _crc32(data));
    u32(out, data.length);
    u32(out, data.length);
    u16(out, nameBytes.length);
    u16(out, 0);
    out.add(nameBytes);
    out.add(data);
    u32(central, 0x02014b50);
    u16(central, (3 << 8) | 20);
    u16(central, 20);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0x21);
    u32(central, _crc32(data));
    u32(central, data.length);
    u32(central, data.length);
    u16(central, nameBytes.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0x81a4 << 16);
    u32(central, localOffset);
    central.add(nameBytes);
  });
  final cdOffset = out.length;
  final cd = central.takeBytes();
  out.add(cd);
  u32(out, 0x06054b50);
  u16(out, 0);
  u16(out, 0);
  u16(out, entries.length);
  u16(out, entries.length);
  u32(out, cd.length);
  u32(out, cdOffset);
  u16(out, 0);
  return out.takeBytes();
}

Uint8List _cbzBytes() => _storedZip({
  // ComicInfo.xml terurut sebelum halaman: indeks halaman harus
  // melewatinya, bukan menjadikannya halaman pertama.
  '000-info.xml': utf8.encode('<ComicInfo/>'),
  '001.jpg': List.filled(512, 0x11),
  '002.jpg': List.filled(512, 0x22),
});

Uint8List _epubBytes() => _storedZip({
  'mimetype': utf8.encode('application/epub+zip'),
  'META-INF/container.xml': utf8.encode('<container/>'),
  'OEBPS/content.opf': utf8.encode('<package/>'),
});

Uint8List _pdfBytes() => Uint8List.fromList(
  latin1.encode(
    '%PDF-1.7\n1 0 obj<</Type/Catalog>>endobj\n'
    'trailer<</Root 1 0 R>>\n%%EOF\n',
  ),
);

const _openGate = LocalLibraryGate(
  identityLoaded: true,
  ownerKey: 'akun-a',
  profileId: 'default',
  incognito: false,
);

void main() {
  late Directory tempDir;
  late LocalLibraryStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('local_library_ui_');
    store = LocalLibraryStore(
      rootResolver: () async => Directory('${tempDir.path}/library'),
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<void> importFixture(
    String name,
    Uint8List bytes, {
    LocalLibraryGate gate = _openGate,
  }) async {
    final file = File('${tempDir.path}/$name');
    await file.writeAsBytes(bytes);
    final result = await store.importFile(file.path, gate);
    expect(result.ok, isTrue, reason: '$name: ${result.reason}');
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    required LocalLibraryGate Function() gateProvider,
    ValueNotifier<int>? gateSignal,
    LocalBookImporter? importer,
    LocalCbzOpener? cbzOpener,
  }) async {
    // pumpWidget di zona nyata supaya IO reload awal benar-benar
    // selesai; zona fake-async menahan future berkas selamanya.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LocalLibraryScreen(
            store: store,
            gateProvider: gateProvider,
            gateListenable: gateSignal,
            importer: importer,
            cbzOpener: cbzOpener,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
  }

  /// IO nyata (store berkas) tidak jalan di zona fake-async widget
  /// test; beri waktu nyata lalu pump frame hasilnya.
  Future<void> settleIo(WidgetTester tester) async {
    // Rantai IO store (baca indeks -> tulis -> hapus -> muat ulang)
    // butuh beberapa siklus zona nyata + pump.
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump();
    }
  }

  /// Ketuk yang memicu IO store: jalankan di zona nyata.
  Future<void> tapIo(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
  }

  testWidgets('daftar tampil saat gate terbuka', (tester) async {
    await tester.runAsync(() => importFixture('Komik Rahasia.cbz', _cbzBytes()));
    await tester.runAsync(() => importFixture('Novel Rahasia.epub', _epubBytes()));
    await pumpScreen(tester, gateProvider: () => _openGate);
    expect(find.text('Komik Rahasia.cbz'), findsOneWidget);
    expect(find.text('Novel Rahasia.epub'), findsOneWidget);
    expect(find.textContaining('CBZ ·'), findsOneWidget);
    expect(find.textContaining('EPUB ·'), findsOneWidget);
  });

  testWidgets('kosong menampilkan ajakan impor', (tester) async {
    await pumpScreen(tester, gateProvider: () => _openGate);
    expect(
      find.text('No local books yet. Import an EPUB, CBZ or PDF file.'),
      findsOneWidget,
    );
  });

  testWidgets('tanpa gate umur: profil anak melihat daftarnya',
      (tester) async {
    await tester.runAsync(
      () => importFixture(
        'Komik Anak.cbz',
        _cbzBytes(),
        gate: const LocalLibraryGate(
          identityLoaded: true,
          ownerKey: 'akun-a',
          profileId: 'anak',
          incognito: false,
        ),
      ),
    );
    await pumpScreen(
      tester,
      gateProvider: () => const LocalLibraryGate(
        identityLoaded: true,
        ownerKey: 'akun-a',
        profileId: 'anak',
        incognito: false,
      ),
    );
    expect(find.text('Komik Anak.cbz'), findsOneWidget);
    expect(find.byTooltip('Import book'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/local_library_anak.png'),
    );
  });

  for (final (label, gate) in <(String, LocalLibraryGate)>[
    (
      'incognito',
      const LocalLibraryGate(
        identityLoaded: true,
        ownerKey: 'akun-a',
        profileId: 'default',
        incognito: true,
      ),
    ),
    ('identitas belum termuat', const LocalLibraryGate()),
  ]) {
    testWidgets('gate $label: judul tidak bocor', (tester) async {
      await tester.runAsync(() => importFixture('Judul Dewasa Rahasia.cbz', _cbzBytes()));
      await pumpScreen(tester, gateProvider: () => gate);
      expect(find.textContaining('Rahasia'), findsNothing);
      expect(
        find.text('Local library is unavailable for this profile right now.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Import book'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);
    });
  }

  testWidgets('gate menutup saat daftar tampil: judul hilang seketika', (
    tester,
  ) async {
    await tester.runAsync(() => importFixture('Komik Rahasia.cbz', _cbzBytes()));
    var gate = _openGate;
    final signal = ValueNotifier<int>(0);
    await pumpScreen(
      tester,
      gateProvider: () => gate,
      gateSignal: signal,
    );
    expect(find.text('Komik Rahasia.cbz'), findsOneWidget);
    gate = const LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-a',
      profileId: 'default',
      incognito: true,
    );
    signal.value++;
    await tester.pump();
    expect(find.textContaining('Rahasia'), findsNothing);
    expect(
      find.text('Local library is unavailable for this profile right now.'),
      findsOneWidget,
    );
  });

  testWidgets('identitas berganti: daftar profil lama tidak tampil', (
    tester,
  ) async {
    await tester.runAsync(() => importFixture('Komik Akun A.cbz', _cbzBytes()));
    var gate = _openGate;
    final signal = ValueNotifier<int>(0);
    await pumpScreen(
      tester,
      gateProvider: () => gate,
      gateSignal: signal,
    );
    expect(find.text('Komik Akun A.cbz'), findsOneWidget);
    gate = const LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-b',
      profileId: 'default',
      incognito: false,
    );
    signal.value++;
    await tester.pump();
    // Seketika sesudah sinyal, sebelum daftar akun B selesai dibaca.
    expect(find.textContaining('Akun A'), findsNothing);
    await settleIo(tester);
    expect(find.textContaining('Akun A'), findsNothing);
    expect(
      find.text('No local books yet. Import an EPUB, CBZ or PDF file.'),
      findsOneWidget,
    );
  });

  testWidgets('CBZ dibuka dengan indeks halaman gambar saja', (tester) async {
    await tester.runAsync(() => importFixture('Komik.cbz', _cbzBytes()));
    LocalBookEntry? openedEntry;
    List<int>? openedIndices;
    await pumpScreen(
      tester,
      gateProvider: () => _openGate,
      cbzOpener: (context, entry, path, indices) async {
        openedEntry = entry;
        openedIndices = indices;
      },
    );
    await tapIo(tester, find.text('Komik.cbz'));
    expect(openedEntry?.kind, LocalBookKind.cbz);
    // ComicInfo.xml indeks 0 dilewati; halaman di indeks 1 dan 2.
    expect(openedIndices, [1, 2]);
  });

  testWidgets('EPUB/PDF jujur belum ada pembaca', (tester) async {
    await tester.runAsync(() => importFixture('Novel.epub', _epubBytes()));
    await tester.runAsync(() => importFixture('Dokumen.pdf', _pdfBytes()));
    var cbzOpened = false;
    await pumpScreen(
      tester,
      gateProvider: () => _openGate,
      cbzOpener: (context, entry, path, indices) async {
        cbzOpened = true;
      },
    );
    await tester.tap(find.text('Novel.epub'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No reader for EPUB yet. The file stays in your local library.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dokumen.pdf'));
    await tester.pumpAndSettle();
    expect(
      find.text('No reader for PDF yet. The file stays in your local library.'),
      findsOneWidget,
    );
    expect(cbzOpened, isFalse);
  });

  testWidgets('hapus butuh konfirmasi dan mengosongkan daftar', (
    tester,
  ) async {
    await tester.runAsync(() => importFixture('Komik.cbz', _cbzBytes()));
    await pumpScreen(tester, gateProvider: () => _openGate);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this book?'), findsOneWidget);
    // Dialog generik: judul buku tidak ikut ke dialog.
    expect(find.text('Komik.cbz'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Komik.cbz'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tapIo(tester, find.text('Delete'));
    // Rantai IO hapus bisa lambat di CI terbebani: tunggu sampai
    // baris benar-benar hilang (batas 10 dtk), bukan settle tetap.
    for (var i = 0;
        i < 100 && find.text('Komik.cbz').evaluate().isNotEmpty;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(find.text('Komik.cbz'), findsNothing);
    expect(
      await tester.runAsync(() => store.listBooks(_openGate)),
      isEmpty,
    );
  });

  testWidgets('gate menutup selagi dialog hapus: tidak terhapus', (
    tester,
  ) async {
    await tester.runAsync(() => importFixture('Komik.cbz', _cbzBytes()));
    var gate = _openGate;
    await pumpScreen(tester, gateProvider: () => gate);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    gate = const LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-a',
      profileId: 'default',
      incognito: true,
    );
    await tapIo(tester, find.text('Delete'));
    expect(find.textContaining('Komik'), findsNothing);
    expect(
      await tester.runAsync(() => store.listBooks(_openGate)),
      hasLength(1),
    );
  });

  testWidgets('impor lewat seam menampilkan hasil dan memuat ulang', (
    tester,
  ) async {
    var imports = 0;
    await pumpScreen(
      tester,
      gateProvider: () => _openGate,
      importer: () async {
        imports++;
        final file = File('${tempDir.path}/Baru.cbz');
        await file.writeAsBytes(_cbzBytes());
        return store.importFile(file.path, _openGate);
      },
    );
    await tapIo(tester, find.text('Import book'));
    expect(imports, 1);
    // tapIo's fixed 300 ms is not the import+reload chain's bound
    // under suite load; drain real IO cycles until the reload lands.
    await settleIo(tester);
    expect(find.text('Baru.cbz'), findsOneWidget);
  });

  test('indeks halaman CBZ melewati metadata, arsip rusak kosong', () async {
    final file = File('${tempDir.path}/komik.cbz');
    await file.writeAsBytes(_cbzBytes());
    expect(await localCbzImagePageIndices(file.path), [1, 2]);
    final rusak = File('${tempDir.path}/rusak.cbz');
    await rusak.writeAsBytes([1, 2, 3]);
    expect(await localCbzImagePageIndices(rusak.path), isEmpty);
    expect(
      await localCbzImagePageIndices('${tempDir.path}/tidak-ada.cbz'),
      isEmpty,
    );
  });

  testWidgets('layar baca CBZ mengosongkan diri saat gate menutup', (
    tester,
  ) async {
    final file = File('${tempDir.path}/komik.cbz');
    await tester.runAsync(() => file.writeAsBytes(_cbzBytes()));
    var gate = _openGate;
    final signal = ValueNotifier<int>(0);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: LocalCbzReaderScreen(
          title: 'Komik Rahasia.cbz',
          archivePath: file.path,
          pageIndices: const [1, 2],
          gateProvider: () => gate,
          expectedGate: _openGate,
          gateListenable: signal,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Komik Rahasia.cbz'), findsOneWidget);
    expect(find.text('1/2 pages'), findsOneWidget);
    gate = const LocalLibraryGate(
      identityLoaded: true,
      ownerKey: 'akun-a',
      profileId: 'anak',
      incognito: false,
    );
    signal.value++;
    await tester.pump();
    // Identitas berganti ke profil lain: layar baca mengosongkan
    // diri (bukan gate umur), judul profil lama tidak bocor.
    expect(find.textContaining('Rahasia'), findsNothing);
    expect(
      find.text('Local library is unavailable for this profile right now.'),
      findsOneWidget,
    );
  });

  test('kunci l10n baru ada di 12 bahasa, tidak di untranslated', () {
    const keys = [
      'localLibraryTitle',
      'localLibrarySubtitle',
      'localLibraryImport',
      'localLibraryEmpty',
      'localLibraryGateClosed',
      'localLibraryNoReader',
      'localLibraryDeleteTitle',
      'localLibraryDeleteBody',
      'localLibraryDeleteFailed',
      'localLibraryImportFailed',
      'localLibraryImported',
      'localLibraryAlreadyPresent',
      'localLibraryOpenFailed',
    ];
    const locales = [
      'en', 'id', 'ar', 'de', 'es', 'fr',
      'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
    ];
    for (final locale in locales) {
      final arb = jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final key in keys) {
        expect(arb[key], isA<String>(), reason: '$locale/$key');
        expect((arb[key] as String).isNotEmpty, isTrue, reason: '$locale/$key');
      }
    }
    final untranslated = File('lib/l10n/untranslated.txt').readAsStringSync();
    for (final key in keys) {
      expect(untranslated, isNot(contains(key)), reason: key);
    }
  });
}
