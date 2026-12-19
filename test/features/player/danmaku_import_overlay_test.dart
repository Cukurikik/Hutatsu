// Wiring overlay danmaku impor lokal: komentar impor tampil di
// player hanya saat gate fail-closed utuh terbuka; gate tertutup,
// ganti episode/pemilik, atau persetujuan hilang membuang impor.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_import_overlay.dart';
import 'package:hutatsu/features/player/danmaku_import_picker.dart';
import 'package:hutatsu/features/player/danmaku_local_import.dart';

const String owner = 'owner-a:default';
const String episode = 'src:show:ep1';

DanmakuImportGateContext gate({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool optInEnabled = true,
  bool rightsAcknowledged = true,
  bool adultToggleEnabled = true,
}) => DanmakuImportGateContext(
  identityLoaded: identityLoaded,
  isKidsProfile: isKidsProfile,
  incognito: incognito,
  optInEnabled: optInEnabled,
  rightsAcknowledged: rightsAcknowledged,
  adultToggleEnabled: adultToggleEnabled,
);

/// Sesi dengan impor nyata lewat parser (bukan item karangan bebas:
/// byte JSON yang sama seperti berkas user).
DanmakuImportSession importedSession() {
  final session = DanmakuImportSession();
  final g = gate();
  session.bind(ownerKey: owner, gate: g);
  session.store.importBytes(
    episodeKey: episode,
    bytes: utf8.encode(
      jsonEncode(<Map<String, Object>>[
        <String, Object>{'time': 1, 'mode': 1, 'text': 'scroll hello'},
        <String, Object>{'time': 1, 'mode': 1, 'text': 'scroll twin'},
        <String, Object>{'time': 2, 'mode': 5, 'text': 'top hello'},
        <String, Object>{'time': 3, 'mode': 4, 'text': 'bottom hello'},
        <String, Object>{'time': 30, 'mode': 1, 'text': 'late hello'},
      ]),
    ),
    gate: g,
  );
  final recorded = session.recordImport(
    ownerKey: owner,
    episodeKey: episode,
    gate: g,
  );
  assert(recorded);
  return session;
}

Widget overlayHost({
  required DanmakuImportSession session,
  required Stream<Duration> positions,
  DanmakuImportGateContext Function()? gateProvider,
  String Function()? episodeKeyProvider,
  String Function()? ownerKeyProvider,
  Listenable? gateListenable,
  Duration initialPosition = const Duration(seconds: 2),
}) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 800,
      height: 450,
      child: DanmakuImportOverlay(
        session: session,
        episodeKeyProvider: episodeKeyProvider ?? () => episode,
        ownerKeyProvider: ownerKeyProvider ?? () => owner,
        // Snapshot segar tanpa opt-in/hak: persetujuan dari sesi.
        gateProvider:
            gateProvider ??
            () => gate(optInEnabled: false, rightsAcknowledged: false),
        gateListenable: gateListenable,
        positionStream: positions,
        initialPosition: initialPosition,
      ),
    ),
  ),
);

void main() {
  test('normalisasi overlay: cap payload/teks, sanitasi, sort', () {
    final items = <DanmakuLocalItem>[
      const DanmakuLocalItem(
        offset: Duration(seconds: 5),
        text: 'late\u202Eevil\u200B',
      ),
      const DanmakuLocalItem(offset: Duration(seconds: -1), text: 'neg'),
      DanmakuLocalItem(
        offset: const Duration(seconds: 1),
        text: 'a' * 150,
      ),
      const DanmakuLocalItem(offset: Duration(seconds: 2), text: '  '),
      for (var i = 0; i < danmakuOverlayMaxItems + 10; i++)
        DanmakuLocalItem(
          offset: Duration(seconds: 10 + i),
          text: 'item $i',
        ),
    ];
    final normalized = normalizeDanmakuOverlayItems(items);
    expect(normalized.length, danmakuOverlayMaxItems);
    expect(normalized.first.offset, const Duration(seconds: 1));
    expect(
      normalized.first.text.runes.length,
      danmakuOverlayMaxTextRunes,
    );
    expect(
      normalized.any((item) => item.text.contains('\u202E')),
      isFalse,
    );
    expect(normalized.any((item) => item.text == 'neg'), isFalse);
  });

  test('penempatan: jendela scroll/statis, lane, cap aktif', () {
    final items = normalizeDanmakuOverlayItems(<DanmakuLocalItem>[
      const DanmakuLocalItem(offset: Duration(seconds: 1), text: 's'),
      const DanmakuLocalItem(
        offset: Duration(seconds: 1),
        text: 't',
        mode: DanmakuLocalMode.top,
      ),
      for (var i = 0; i < 100; i++)
        DanmakuLocalItem(offset: const Duration(seconds: 1), text: 'b$i'),
    ]);
    final at2 = danmakuOverlayPlacements(
      items,
      const Duration(seconds: 2),
    );
    expect(at2.length, danmakuOverlayMaxActive);
    expect(at2.first.progress, closeTo(1 / 8, 0.001));
    // Statis hilang sesudah 4 detik, scroll masih tampil.
    final at6 = danmakuOverlayPlacements(
      items,
      const Duration(seconds: 6),
    );
    expect(
      at6.any((p) => p.item.mode == DanmakuLocalMode.top),
      isFalse,
    );
    expect(at6, isNotEmpty);
    // Sesudah jendela scroll: kosong, tidak ada replay.
    expect(
      danmakuOverlayPlacements(items, const Duration(seconds: 20)),
      isEmpty,
    );
    // Sebelum item pertama: kosong.
    expect(
      danmakuOverlayPlacements(items, Duration.zero),
      isEmpty,
    );
  });

  testWidgets('gate terbuka: komentar impor tampil mengikuti posisi',
      (tester) async {
    final session = importedSession();
    final positions = StreamController<Duration>.broadcast();
    addTearDown(positions.close);
    await tester.pumpWidget(
      overlayHost(session: session, positions: positions.stream),
    );
    await tester.pump();
    expect(find.text('scroll hello'), findsOneWidget);
    // Offset sama tidak boleh tabrakan key di Stack overlay.
    expect(find.text('scroll twin'), findsOneWidget);
    expect(find.text('top hello'), findsOneWidget);
    expect(find.text('bottom hello'), findsNothing);
    expect(find.text('late hello'), findsNothing);
    // Posisi maju: bottom muncul, scroll/top sudah lewat jendela.
    positions.add(const Duration(seconds: 6));
    await tester.pump();
    await tester.pump();
    expect(find.text('bottom hello'), findsOneWidget);
    expect(find.text('top hello'), findsNothing);
    // Seek ke item akhir.
    positions.add(const Duration(seconds: 31));
    await tester.pump();
    await tester.pump();
    expect(find.text('late hello'), findsOneWidget);
    expect(session.hasImport, isTrue);
  });

  testWidgets('matriks gate tertutup: nol tampil + impor dibuang',
      (tester) async {
    final closedGates = <String, DanmakuImportGateContext>{
      'identitas belum termuat': gate(identityLoaded: false),
      'Anak': gate(isKidsProfile: true),
      'incognito': gate(incognito: true),
      'toggle 18+ mati': gate(adultToggleEnabled: false),
    };
    for (final entry in closedGates.entries) {
      final session = importedSession();
      final positions = StreamController<Duration>.broadcast();
      await tester.pumpWidget(
        overlayHost(
          session: session,
          positions: positions.stream,
          gateProvider: () => entry.value,
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('danmaku-import-overlay')),
        findsNothing,
        reason: entry.key,
      );
      expect(find.text('scroll hello'), findsNothing, reason: entry.key);
      expect(session.hasImport, isFalse, reason: entry.key);
      expect(session.optInEnabled, isFalse, reason: entry.key);
      await positions.close();
    }
  });

  testWidgets('tanpa persetujuan tercatat: impor tidak pernah tampil',
      (tester) async {
    // Impor masuk store tanpa recordImport (opt-in/hak tidak
    // tercatat): overlay harus menolak dan membuangnya.
    final session = DanmakuImportSession();
    final g = gate();
    session.bind(ownerKey: owner, gate: g);
    session.store.importBytes(
      episodeKey: episode,
      bytes: utf8.encode('[{"time":1,"text":"scroll hello"}]'),
      gate: g,
    );
    final positions = StreamController<Duration>.broadcast();
    addTearDown(positions.close);
    await tester.pumpWidget(
      overlayHost(session: session, positions: positions.stream),
    );
    await tester.pump();
    expect(find.text('scroll hello'), findsNothing);
    expect(session.hasImport, isFalse);
  });

  testWidgets('flip incognito saat tampil: clear langsung',
      (tester) async {
    final session = importedSession();
    final positions = StreamController<Duration>.broadcast();
    addTearDown(positions.close);
    final flip = ValueNotifier<int>(0);
    var incognito = false;
    await tester.pumpWidget(
      overlayHost(
        session: session,
        positions: positions.stream,
        gateListenable: flip,
        gateProvider: () => gate(
          incognito: incognito,
          optInEnabled: false,
          rightsAcknowledged: false,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('scroll hello'), findsOneWidget);
    incognito = true;
    flip.value++;
    await tester.pump();
    await tester.pump();
    expect(find.text('scroll hello'), findsNothing);
    expect(session.hasImport, isFalse);
  });

  testWidgets('ganti episode/pemilik membuang impor', (tester) async {
    for (final changeEpisode in <bool>[true, false]) {
      final session = importedSession();
      final positions = StreamController<Duration>.broadcast();
      var currentEpisode = episode;
      var currentOwner = owner;
      final flip = ValueNotifier<int>(0);
      await tester.pumpWidget(
        overlayHost(
          session: session,
          positions: positions.stream,
          gateListenable: flip,
          episodeKeyProvider: () => currentEpisode,
          ownerKeyProvider: () => currentOwner,
        ),
      );
      await tester.pump();
      expect(find.text('scroll hello'), findsOneWidget);
      if (changeEpisode) {
        currentEpisode = 'src:show:ep2';
      } else {
        currentOwner = 'owner-b:default';
      }
      flip.value++;
      await tester.pump();
      await tester.pump();
      expect(find.text('scroll hello'), findsNothing);
      expect(session.hasImport, isFalse);
      await positions.close();
    }
  });

  test('clearIfEpisode hanya membuang episode pemiliknya', () {
    final session = importedSession();
    session.clearIfEpisode('src:show:ep2');
    expect(session.hasImport, isTrue);
    session.clearIfEpisode(episode);
    expect(session.hasImport, isFalse);
    expect(session.optInEnabled, isFalse);
    expect(session.rightsAcknowledged, isFalse);
  });

  testWidgets('sheet: persetujuan tercatat + toggle mati membuang',
      (tester) async {
    final session = importedSession();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DanmakuImportPickerSheet(
            episodeKey: episode,
            ownerKey: owner,
            gateProvider: () =>
                gate(optInEnabled: false, rightsAcknowledged: false),
            session: session,
            filePicker: () async => null,
          ),
        ),
      ),
    );
    await tester.pump();
    // Toggle mencerminkan persetujuan yang sedang menampilkan overlay.
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('danmaku-import-opt-in')),
          )
          .value,
      isTrue,
    );
    await tester.tap(find.byKey(const Key('danmaku-import-opt-in')));
    await tester.pump();
    await tester.pump();
    expect(session.hasImport, isFalse);
  });

  test('modul overlay tanpa jaringan/persist/log/provider', () {
    final source = File(
      'lib/features/player/danmaku_import_overlay.dart',
    ).readAsStringSync();
    for (final banned in <String>[
      'http',
      'HttpClient',
      'Dio',
      'SharedPreferences',
      'Hive',
      'print(',
      'debugPrint',
      'registerProvider',
    ]) {
      expect(source.contains(banned), isFalse, reason: banned);
    }
    // Wiring player benar-benar memasang overlay di permukaan video.
    final watch = File(
      'lib/features/player/player_screen_watch.dart',
    ).readAsStringSync();
    expect(watch.contains('buildDanmakuImportOverlay()'), isTrue);
    expect(watch.contains('DanmakuImportOverlay('), isTrue);
  });
}
