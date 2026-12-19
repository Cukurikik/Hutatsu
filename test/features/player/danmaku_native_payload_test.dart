// Payload channel native danmaku impor lokal: itemsForOverlay hanya
// mencapai AVPlayer/nativeExo saat gate fail-closed utuh terbuka;
// gate tertutup/ganti episode/ganti pemilik = clear + impor dibuang.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_import_picker.dart';
import 'package:hutatsu/features/player/danmaku_local_import.dart';
import 'package:hutatsu/features/player/danmaku_native_payload.dart';

const String owner = 'owner-a:default';
const String episodeKey = 'src:show:ep1';

DanmakuImportGateContext gate({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool optInEnabled = true,
  bool rightsAcknowledged = true,
  bool contentProvenSafe = false,
  bool adultToggleEnabled = true,
}) => DanmakuImportGateContext(
  identityLoaded: identityLoaded,
  isKidsProfile: isKidsProfile,
  incognito: incognito,
  optInEnabled: optInEnabled,
  rightsAcknowledged: rightsAcknowledged,
  contentProvenSafe: contentProvenSafe,
  adultToggleEnabled: adultToggleEnabled,
);

/// Snapshot segar tanpa opt-in/hak: persetujuan dari sesi tercatat.
DanmakuImportGateContext freshGate({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool contentProvenSafe = false,
  bool adultToggleEnabled = true,
}) => gate(
  identityLoaded: identityLoaded,
  isKidsProfile: isKidsProfile,
  incognito: incognito,
  optInEnabled: false,
  rightsAcknowledged: false,
  contentProvenSafe: contentProvenSafe,
  adultToggleEnabled: adultToggleEnabled,
);

DanmakuImportSession importedSession({bool record = true}) {
  final session = DanmakuImportSession();
  final g = gate();
  session.bind(ownerKey: owner, gate: g);
  session.store.importBytes(
    episodeKey: episodeKey,
    bytes: utf8.encode(
      jsonEncode(<Map<String, Object>>[
        <String, Object>{'time': 2, 'mode': 5, 'text': 'top hello'},
        <String, Object>{'time': 1, 'mode': 1, 'text': 'scroll hello'},
        <String, Object>{'time': 3, 'mode': 4, 'text': 'bottom hello'},
      ]),
    ),
    gate: g,
  );
  if (record) {
    final recorded = session.recordImport(
      ownerKey: owner,
      episodeKey: episodeKey,
      gate: g,
    );
    assert(recorded);
  }
  return session;
}

class Harness {
  Harness({
    DanmakuImportSession? importSession,
    DanmakuImportGateContext Function()? gateProvider,
    String Function()? ownerKeyProvider,
    Listenable? gateListenable,
    DanmakuNativePush? push,
  }) : importSession = importSession ?? importedSession() {
    session = DanmakuNativePayloadSession(
      sourceId: 'src',
      showUrl: 'show',
      episodeIndex: 0,
      episodeId: 'ep1',
      importSession: this.importSession,
      gateProvider: gateProvider ?? freshGate,
      ownerKeyProvider: ownerKeyProvider ?? () => owner,
      gateListenable: gateListenable,
      push: push ?? (payload) async => pushes.add(payload),
    );
  }

  final DanmakuImportSession importSession;
  final List<Map<String, dynamic>> pushes = <Map<String, dynamic>>[];
  late final DanmakuNativePayloadSession session;

  Future<void> settle() => session.debugPushSettled;
}

List<dynamic> itemsOf(Map<String, dynamic> payload) =>
    payload['items'] as List<dynamic>;

void main() {
  test('encode: cap/sanitasi/sort/warna opak/mode di batas channel', () {
    final payload = encodeDanmakuNativePayload(
      episodeIndex: 4,
      items: <DanmakuLocalItem>[
        const DanmakuLocalItem(
          offset: Duration(seconds: 5),
          text: 'late\u202Eevil\u200B',
          colorArgb: 0x00112233,
        ),
        const DanmakuLocalItem(offset: Duration(seconds: -1), text: 'neg'),
        DanmakuLocalItem(
          offset: const Duration(seconds: 1),
          text: 'a' * 150,
          mode: DanmakuLocalMode.top,
        ),
        const DanmakuLocalItem(offset: Duration(seconds: 2), text: '  '),
      ],
    );
    expect(payload['episodeIndex'], 4);
    expect(payload['clear'], isFalse);
    final items = itemsOf(payload);
    expect(items.length, 2);
    final first = items[0] as Map<String, dynamic>;
    expect(first['offsetMs'], 1000);
    expect(first['mode'], 'top');
    expect((first['text'] as String).runes.length, 100);
    final second = items[1] as Map<String, dynamic>;
    expect(second['text'], 'lateevil');
    expect(second['colorArgb'], 0xFF112233);
  });

  test('gate terbuka: payload item terurut didorong sekali (dedupe)',
      () async {
    final h = Harness();
    h.session.start();
    h.session.refresh();
    await h.settle();
    expect(h.pushes.length, 1);
    final payload = h.pushes.single;
    expect(payload['clear'], isFalse);
    expect(payload['episodeIndex'], 0);
    final texts = <Object?>[
      for (final item in itemsOf(payload))
        (item as Map<String, dynamic>)['text'],
    ];
    expect(texts, <String>['scroll hello', 'top hello', 'bottom hello']);
    await h.session.stop();
  });

  test('matriks gate tertutup: clear + impor dibuang, tidak hidup lagi',
      () async {
    final closedGates = <String, DanmakuImportGateContext Function()>{
      'identitas belum termuat': () => freshGate(identityLoaded: false),
      'profil Anak': () => freshGate(isKidsProfile: true),
      'incognito': () => freshGate(incognito: true),
      // Klaim proven-safe pemanggil tidak menolong berkas user:
      // toggle 18+ tetap wajib.
      '18+ mati walau proven-safe diklaim': () =>
          freshGate(adultToggleEnabled: false, contentProvenSafe: true),
    };
    for (final entry in closedGates.entries) {
      final h = Harness(gateProvider: entry.value);
      h.session.start();
      await h.settle();
      expect(h.pushes.length, 1, reason: entry.key);
      expect(h.pushes.single['clear'], isTrue, reason: entry.key);
      expect(itemsOf(h.pushes.single), isEmpty, reason: entry.key);
      expect(h.importSession.hasImport, isFalse, reason: entry.key);
      await h.session.stop();
    }
  });

  test('tanpa persetujuan tercatat: nol item ke native', () async {
    final h = Harness(importSession: importedSession(record: false));
    h.session.start();
    await h.settle();
    expect(h.pushes.single['clear'], isTrue);
    expect(itemsOf(h.pushes.single), isEmpty);
    await h.session.stop();
  });

  test('flip incognito live: clear didorong + impor dibuang', () async {
    var incognito = false;
    final flip = ValueNotifier<int>(0);
    final h = Harness(
      gateProvider: () => freshGate(incognito: incognito),
      gateListenable: flip,
    );
    h.session.start();
    await h.settle();
    expect(h.pushes.last['clear'], isFalse);
    incognito = true;
    flip.value++;
    await h.settle();
    expect(h.pushes.last['clear'], isTrue);
    expect(h.importSession.hasImport, isFalse);
    // Gate membuka lagi tidak menghidupkan impor lama.
    incognito = false;
    flip.value++;
    await h.settle();
    expect(h.pushes.last['clear'], isTrue);
    await h.session.stop();
  });

  test('ganti episode: clear indeks baru + impor dibuang', () async {
    final h = Harness();
    h.session.start();
    await h.settle();
    expect(h.pushes.last['clear'], isFalse);
    h.session.updateEpisode(episodeIndex: 1, episodeId: 'ep2');
    await h.settle();
    expect(h.pushes.last['episodeIndex'], 1);
    expect(h.pushes.last['clear'], isTrue);
    expect(h.importSession.hasImport, isFalse);
    await h.session.stop();
  });

  test('ganti pemilik: clear + impor dibuang', () async {
    var currentOwner = owner;
    final flip = ValueNotifier<int>(0);
    final h = Harness(
      ownerKeyProvider: () => currentOwner,
      gateListenable: flip,
    );
    h.session.start();
    await h.settle();
    expect(h.pushes.last['clear'], isFalse);
    currentOwner = 'owner-b:default';
    flip.value++;
    await h.settle();
    expect(h.pushes.last['clear'], isTrue);
    expect(h.importSession.hasImport, isFalse);
    await h.session.stop();
  });

  test('pull native: gate dicek ulang segar, tertutup = clear', () async {
    var adult = true;
    final h = Harness(
      gateProvider: () => freshGate(adultToggleEnabled: adult),
    );
    h.session.start();
    await h.settle();
    final open = h.session.payloadForNativePull();
    expect(open['clear'], isFalse);
    expect(itemsOf(open).length, 3);
    adult = false;
    final closed = h.session.payloadForNativePull();
    expect(closed['clear'], isTrue);
    expect(itemsOf(closed), isEmpty);
    expect(h.importSession.hasImport, isFalse);
    await h.session.stop();
  });

  test('stop: clear terakhir, pull sesudah stop tetap clear', () async {
    final h = Harness();
    h.session.start();
    await h.settle();
    await h.session.stop();
    expect(h.pushes.last['clear'], isTrue);
    expect(h.session.payloadForNativePull()['clear'], isTrue);
  });

  test('push item basi tidak menimpa clear yang lebih baru', () async {
    final gateOpen = Completer<void>();
    final pushes = <Map<String, dynamic>>[];
    var incognito = false;
    final flip = ValueNotifier<int>(0);
    final h = Harness(
      gateProvider: () => freshGate(incognito: incognito),
      gateListenable: flip,
      push: (payload) async {
        if (payload['clear'] == false) await gateOpen.future;
        pushes.add(payload);
      },
    );
    h.session.start();
    // Push item tertahan menjadi basi saat clear antre: item basi
    // dibuang, hanya clear yang mendarat (fail-closed).
    incognito = true;
    flip.value++;
    gateOpen.complete();
    await h.settle();
    expect(pushes.length, 1);
    expect(pushes.single['clear'], isTrue);
    await h.session.stop();
  });


  test('snapshot gate melempar: clear + impor dibuang, tidak jatuh',
      () async {
    final h = Harness(gateProvider: () => throw StateError('di'));
    h.session.start();
    await h.settle();
    expect(h.pushes.single['clear'], isTrue);
    expect(h.importSession.hasImport, isFalse);
    await h.session.stop();
  });

  test('modul tanpa jaringan/unggahan/log teks/registry provider', () {
    final source = File(
      'lib/features/player/danmaku_native_payload.dart',
    ).readAsStringSync();
    for (final banned in <String>[
      'http',
      'HttpClient',
      'dio',
      'print(',
      'debugPrint',
      'ErrorReporting',
      'registerProvider',
      'DanmakuProviderRegistry',
    ]) {
      expect(source.contains(banned), isFalse, reason: banned);
    }
    // Wiring kedua player native memakai seam yang sama.
    for (final path in <String>[
      'lib/features/player/tv_native_play.dart',
      'lib/features/player/tv_av_native_play.dart',
    ]) {
      final wiring = File(path).readAsStringSync();
      expect(wiring.contains('startDanmakuNativePayload'), isTrue,
          reason: path);
      expect(wiring.contains('danmakuNativePullMethod'), isTrue,
          reason: path);
      expect(wiring.contains('updateEpisode'), isTrue, reason: path);
    }
  });
}
