// Impor berkas danmaku lokal: parser fail-closed, gate Anak/incognito/
// identitas/NSFW/pengakuan hak, store sesi saja, nol jaringan/persist.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_local_import.dart';
import 'package:hutatsu/features/player/danmaku_local_import_file.dart';

DanmakuImportGateContext openGate({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool optInEnabled = true,
  bool rightsAcknowledged = true,
  bool contentProvenSafe = true,
  bool adultToggleEnabled = false,
}) =>
    DanmakuImportGateContext(
      identityLoaded: identityLoaded,
      isKidsProfile: isKidsProfile,
      incognito: incognito,
      optInEnabled: optInEnabled,
      rightsAcknowledged: rightsAcknowledged,
      contentProvenSafe: contentProvenSafe,
      adultToggleEnabled: adultToggleEnabled,
    );

List<int> xmlBytes(String body) =>
    utf8.encode('<?xml version="1.0"?><i>$body</i>');

void main() {
  test('XML valid: parse, sort, mode, warna, entitas', () {
    final result = parseDanmakuLocalBytes(
      xmlBytes(
        '<d p="12.5,5,25,16711680,0,0,0,0">atas &amp; rapi</d>'
        '<d p="3,1,25,255,0,0,0,0">halo</d>'
        '<d p="7,4,25,0,0,0,0,0">bawah</d>',
      ),
    );
    expect(result.items, hasLength(3));
    expect(result.items[0].text, 'halo');
    expect(result.items[0].offset, const Duration(seconds: 3));
    expect(result.items[0].colorArgb, 0xFF0000FF);
    expect(result.items[1].mode, DanmakuLocalMode.bottom);
    expect(result.items[2].mode, DanmakuLocalMode.top);
    expect(result.items[2].text, 'atas & rapi');
    expect(result.skipped, 0);
  });

  test('JSON array + objek comments', () {
    final array = parseDanmakuLocalBytes(
      utf8.encode(
        '[{"time":2,"text":"dua","mode":"top","color":"#00ff00"},'
        '{"offsetSeconds":1,"content":"satu"}]',
      ),
    );
    expect(array.items.map((e) => e.text), <String>['satu', 'dua']);
    expect(array.items[1].colorArgb, 0xFF00FF00);
    final object = parseDanmakuLocalBytes(
      utf8.encode('{"comments":[{"time":0,"text":"nol"}]}'),
    );
    expect(object.items.single.text, 'nol');
    final alpha = parseDanmakuLocalBytes(
      utf8.encode('[{"time":0,"text":"a","color":"00112233"}]'),
    );
    expect(alpha.items.single.colorArgb, 0xFF112233);
  });

  test('DOCTYPE/ENTITY ditolak mentah (XXE)', () {
    expect(
      () => parseDanmakuLocalBytes(
        utf8.encode(
          '<!DOCTYPE i [<!ENTITY x "y">]><i>'
          '<d p="1,1,25,0,0,0,0,0">&x;</d></i>',
        ),
      ),
      throwsA(
        isA<DanmakuLocalImportException>().having(
          (e) => e.error,
          'error',
          DanmakuLocalImportError.unsafeXml,
        ),
      ),
    );
  });

  test('mode lanjutan/skrip dan offset rusak dilewati', () {
    final result = parseDanmakuLocalBytes(
      xmlBytes(
        '<d p="1,7,25,0,0,0,0,0">advanced</d>'
        '<d p="2,8,25,0,0,0,0,0">code</d>'
        '<d p="-1,1,25,0,0,0,0,0">negatif</d>'
        '<d p="999999,1,25,0,0,0,0,0">terlalu jauh</d>'
        '<d p="abc,1,25,0,0,0,0,0">rusak</d>'
        '<d p="4,1,25,0,0,0,0,0">aman</d>',
      ),
    );
    expect(result.items.single.text, 'aman');
    expect(result.skipped, 5);
  });

  test('sanitasi: kontrol/bidi/zero-width dibuang, teks di-cap', () {
    final dirty = 'a\u0000b\u202Ec\u200Bd   e';
    final result = parseDanmakuLocalBytes(
      utf8.encode(
        jsonEncode(<Map<String, Object>>[
          <String, Object>{'time': 1, 'text': dirty},
          <String, Object>{'time': 2, 'text': 'x' * 500},
        ]),
      ),
    );
    expect(result.items[0].text, 'a bcd e');
    expect(
      result.items[1].text.runes.length,
      danmakuLocalMaxTextRunes,
    );
  });

  test('dedupe + filter kata + kosong dilewati', () {
    final result = parseDanmakuLocalBytes(
      utf8.encode(
        jsonEncode(<Map<String, Object>>[
          <String, Object>{'time': 1, 'text': 'sama'},
          <String, Object>{'time': 1, 'text': 'sama'},
          <String, Object>{'time': 2, 'text': 'ada SPAM di sini'},
          <String, Object>{'time': 3, 'text': '   '},
        ]),
      ),
      keywordBlocklist: const <String>['spam'],
    );
    expect(result.items.single.text, 'sama');
    expect(result.skipped, 3);
  });

  test('cap item + truncated jujur', () {
    final many = <Map<String, Object>>[
      for (var i = 0; i < danmakuLocalMaxItems + 5; i++)
        <String, Object>{'time': i, 'text': 'item $i'},
    ];
    final result = parseDanmakuLocalBytes(utf8.encode(jsonEncode(many)));
    expect(result.items, hasLength(danmakuLocalMaxItems));
    expect(result.truncated, isTrue);
  });

  test('byte raksasa / bukan UTF-8 / format asing ditolak', () {
    expect(
      () => parseDanmakuLocalBytes(
        List<int>.filled(danmakuLocalMaxBytes + 1, 0x61),
      ),
      throwsA(isA<DanmakuLocalImportException>()),
    );
    expect(
      () => parseDanmakuLocalBytes(<int>[0xFF, 0xFE, 0x41]),
      throwsA(isA<DanmakuLocalImportException>()),
    );
    expect(
      () => parseDanmakuLocalBytes(utf8.encode('halo dunia')),
      throwsA(isA<DanmakuLocalImportException>()),
    );
  });

  test('gate default tertutup; tiap faktor memblokir sendiri', () {
    const closed = DanmakuImportGateContext();
    expect(closed.canImport, isFalse);
    expect(closed.canShow, isFalse);
    expect(openGate().canShow, isTrue);
    expect(openGate(identityLoaded: false).canImport, isFalse);
    expect(openGate(isKidsProfile: true).canImport, isFalse);
    expect(openGate(incognito: true).canImport, isFalse);
    expect(openGate(optInEnabled: false).canImport, isFalse);
    expect(openGate(rightsAcknowledged: false).canImport, isFalse);
    // Impor boleh, tampil tidak: belum terbukti aman + 18+ mati.
    final unproven = openGate(contentProvenSafe: false);
    expect(unproven.canImport, isTrue);
    expect(unproven.canShow, isFalse);
    expect(
      openGate(contentProvenSafe: false, adultToggleEnabled: true).canShow,
      isTrue,
    );
  });

  test('store: gate tertutup nol parse, gate menutup membuang impor', () {
    final store = DanmakuLocalImportStore();
    final bytes = xmlBytes('<d p="1,1,25,0,0,0,0,0">halo</d>');
    expect(
      () => store.importBytes(
        episodeKey: 'ep1',
        bytes: bytes,
        gate: const DanmakuImportGateContext(),
      ),
      throwsStateError,
    );
    expect(store.hasImport, isFalse);
    store.importBytes(episodeKey: 'ep1', bytes: bytes, gate: openGate());
    expect(
      store.itemsFor(episodeKey: 'ep1', gate: openGate()),
      hasLength(1),
    );
    expect(
      store.itemsFor(episodeKey: 'ep2', gate: openGate()),
      isEmpty,
    );
    expect(
      store.itemsFor(
        episodeKey: 'ep1',
        gate: openGate(isKidsProfile: true),
      ),
      isEmpty,
    );
    // Tidak hidup lagi saat gate membuka kembali.
    expect(store.hasImport, isFalse);
    expect(
      store.itemsFor(episodeKey: 'ep1', gate: openGate()),
      isEmpty,
    );
  });

  test('berkas disk: ekstensi + ukuran dicek, gate tertutup nol sentuh',
      () async {
    final dir = await Directory.systemTemp.createTemp('dm-import');
    addTearDown(() => dir.delete(recursive: true));
    final good = File('${dir.path}/komentar.xml');
    await good.writeAsBytes(
      xmlBytes('<d p="1,1,25,0,0,0,0,0">dari berkas</d>'),
    );
    final store = DanmakuLocalImportStore();
    final result = await importDanmakuLocalFile(
      path: good.path,
      episodeKey: 'ep1',
      gate: openGate(),
      store: store,
    );
    expect(result.items.single.text, 'dari berkas');
    await expectLater(
      importDanmakuLocalFile(
        path: '${dir.path}/jahat.exe',
        episodeKey: 'ep1',
        gate: openGate(),
        store: store,
      ),
      throwsA(isA<DanmakuLocalImportException>()),
    );
    await expectLater(
      importDanmakuLocalFile(
        path: '${dir.path}/tidak-ada.xml',
        episodeKey: 'ep1',
        gate: const DanmakuImportGateContext(),
        store: store,
      ),
      throwsStateError,
    );
  });

  test('modul tanpa jaringan/persist/log teks', () {
    final core = File(
      'lib/features/player/danmaku_local_import.dart',
    ).readAsStringSync();
    final filePart = File(
      'lib/features/player/danmaku_local_import_file.dart',
    ).readAsStringSync();
    for (final source in <String>[core, filePart]) {
      expect(source, isNot(contains('http')));
      expect(source, isNot(contains('HttpClient')));
      expect(source, isNot(contains('print(')));
      expect(source, isNot(contains('SharedPreferences')));
      expect(source, isNot(contains('writeAs')));
    }
  });
}
