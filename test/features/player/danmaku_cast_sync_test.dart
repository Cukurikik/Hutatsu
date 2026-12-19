// Sinkron danmaku↔Cast: jam overlay mengikuti receiver saat cast,
// beku saat pause/buffering/connecting, anti-burst sesudah seek dan
// disconnect, fail-closed saat gate/identitas/error, event basi
// ditolak. Registry provider produksi tetap kosong: yang diuji
// hanya komentar impor lokal user.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_cast_sync.dart';
import 'package:hutatsu/features/player/danmaku_import_overlay.dart';
import 'package:hutatsu/features/player/danmaku_import_picker.dart';
import 'package:hutatsu/features/player/danmaku_local_import.dart';

const String owner = 'owner-a:default';
const String episode = 'src:show:ep1';

DanmakuCastSnapshot snap({
  String episodeKey = episode,
  String ownerKey = owner,
  bool gateOpen = true,
  bool connected = true,
  bool connecting = false,
  int posSec = 10,
  int durSec = 1200,
  bool playing = true,
  int playerState = 2,
  int idleReason = 0,
  String? loadError,
  double rate = 1.0,
  int sequence = 0,
}) => DanmakuCastSnapshot(
  episodeKey: episodeKey,
  ownerKey: ownerKey,
  gateOpen: gateOpen,
  connected: connected,
  connecting: connecting,
  position: Duration(seconds: posSec),
  duration: Duration(seconds: durSec),
  playing: playing,
  playerState: playerState,
  idleReason: idleReason,
  loadError: loadError,
  playbackRate: rate,
  sequence: sequence,
);

Duration at(int sec) => Duration(seconds: sec);

void main() {
  group('DanmakuCastClock', () {
    test('casting: interpolasi antar-event, cap horizon basi', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      expect(clock.phase, DanmakuCastPhase.casting);
      expect(clock.drivesOverlay, isTrue);
      expect(clock.positionAt(at(3)), at(13));
      // Receiver diam total: jam berhenti di cap interpolasi.
      expect(clock.positionAt(at(120)), at(25));
    });

    test('snapshot duplikat persis tidak membekukan interpolasi', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      final accepted = clock.ingest(snap(posSec: 10), monotonicNow: at(5));
      expect(accepted, isFalse);
      expect(clock.positionAt(at(5)), at(15));
    });

    test('event bernomor basi/out-of-order ditolak', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10, sequence: 7), monotonicNow: at(0));
      expect(
        clock.ingest(snap(posSec: 99, sequence: 7), monotonicNow: at(1)),
        isFalse,
      );
      expect(
        clock.ingest(snap(posSec: 99, sequence: 3), monotonicNow: at(1)),
        isFalse,
      );
      expect(clock.positionAt(at(1)), at(11));
      expect(
        clock.ingest(snap(posSec: 12, sequence: 8), monotonicNow: at(2)),
        isTrue,
      );
    });

    test('pause + buffering + loading membekukan jam', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      clock.ingest(
        snap(posSec: 12, playing: false, playerState: 3),
        monotonicNow: at(2),
      );
      expect(clock.phase, DanmakuCastPhase.paused);
      expect(clock.positionAt(at(30)), at(12));
      clock.ingest(snap(posSec: 12, playerState: 4), monotonicNow: at(31));
      expect(clock.phase, DanmakuCastPhase.buffering);
      expect(clock.positionAt(at(60)), at(12));
    });

    test('connecting membekukan di posisi handoff lokal', () {
      final clock = DanmakuCastClock();
      clock.ingest(
        snap(connected: false, connecting: true, posSec: 0, playing: false,
            playerState: 0),
        monotonicNow: at(0),
        localPosition: at(42),
      );
      expect(clock.phase, DanmakuCastPhase.connecting);
      expect(clock.drivesOverlay, isTrue);
      expect(clock.positionAt(at(9)), at(42));
    });

    test('loading awal tidak menarik jam mundur dari handoff', () {
      final clock = DanmakuCastClock();
      clock.ingest(
        snap(connected: false, connecting: true, posSec: 0, playing: false,
            playerState: 0),
        monotonicNow: at(0),
        localPosition: at(42),
      );
      clock.ingest(
        snap(posSec: 0, playing: false, playerState: 5),
        monotonicNow: at(1),
        localPosition: at(42),
      );
      expect(clock.phase, DanmakuCastPhase.buffering);
      expect(clock.positionAt(at(3)), at(42));
      // Receiver mulai memutar dari handoff: jam jalan dari sana.
      clock.ingest(snap(posSec: 42), monotonicNow: at(4),
          localPosition: at(42));
      expect(clock.positionAt(at(6)), at(44));
      expect(clock.burstFloor, isNull);
    });

    test('seek maju di TV: anti-burst menekan item lama', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      clock.ingest(snap(posSec: 100), monotonicNow: at(1));
      expect(clock.positionAt(at(1)), at(100));
      expect(clock.allowsOffset(at(95)), isFalse);
      expect(clock.allowsOffset(at(99)), isFalse);
      expect(clock.allowsOffset(at(100)), isTrue);
      expect(clock.allowsOffset(at(101)), isTrue);
    });

    test('seek mundur di TV: item sesudah target tetap tampil', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 100), monotonicNow: at(0));
      clock.ingest(snap(posSec: 20), monotonicNow: at(1));
      expect(clock.allowsOffset(at(15)), isFalse);
      expect(clock.allowsOffset(at(20)), isTrue);
      expect(clock.positionAt(at(3)), at(22));
    });

    test('drift kecil di-slew separuh, bukan lompat', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      // Prediksi 11 dtk, receiver lapor 11,4: koreksi separuh drift.
      clock.ingest(
        const DanmakuCastSnapshot(
          episodeKey: episode,
          ownerKey: owner,
          gateOpen: true,
          connected: true,
          position: Duration(milliseconds: 11400),
          duration: Duration(seconds: 1200),
          playing: true,
          playerState: 2,
        ),
        monotonicNow: at(1),
      );
      expect(clock.positionAt(at(1)), const Duration(milliseconds: 11200));
      expect(clock.burstFloor, isNull);
    });

    test('disconnect: resume lokal + anti-burst, jam kembali lokal', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 50), monotonicNow: at(0));
      clock.ingest(
        snap(connected: false, posSec: 53, playing: false, playerState: 0),
        monotonicNow: at(3),
      );
      expect(clock.phase, DanmakuCastPhase.local);
      expect(clock.drivesOverlay, isFalse);
      expect(clock.resumePosition, at(53));
      expect(clock.allowsOffset(at(48)), isFalse);
      expect(clock.allowsOffset(at(53)), isTrue);
    });

    test('gate tertutup fail-closed lalu snapshot sehat menghidupkan', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      clock.ingest(snap(posSec: 11, gateOpen: false), monotonicNow: at(1));
      expect(clock.blocked, isTrue);
      expect(clock.allowsOffset(at(11)), isFalse);
      clock.ingest(snap(posSec: 12), monotonicNow: at(2));
      expect(clock.phase, DanmakuCastPhase.casting);
      expect(clock.positionAt(at(3)), at(13));
    });

    test('identitas kosong fail-closed', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(ownerKey: ''), monotonicNow: at(0));
      expect(clock.blocked, isTrue);
      expect(clock.allowsOffset(at(10)), isFalse);
    });

    test('episode berganti di tengah cast: reset + lantai baru', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 100), monotonicNow: at(0));
      final epochBefore = clock.epoch;
      clock.ingest(
        snap(episodeKey: 'src:show:ep2', posSec: 5),
        monotonicNow: at(1),
      );
      expect(clock.epoch, greaterThan(epochBefore));
      expect(clock.allowsOffset(at(2)), isFalse);
      expect(clock.allowsOffset(at(5)), isTrue);
      expect(clock.positionAt(at(2)), at(6));
    });

    test('pemilik berganti di tengah cast: reset', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 100), monotonicNow: at(0));
      clock.ingest(snap(ownerKey: 'owner-b:default', posSec: 100),
          monotonicNow: at(1));
      expect(clock.allowsOffset(at(90)), isFalse);
      expect(clock.allowsOffset(at(100)), isTrue);
    });

    test('receiver error fail-closed, selesai = ended nol komentar', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      clock.ingest(snap(posSec: 10, loadError: '2001'), monotonicNow: at(1));
      expect(clock.blocked, isTrue);
      expect(clock.allowsOffset(at(10)), isFalse);
      clock.ingest(
        snap(posSec: 1200, playing: false, playerState: 1, idleReason: 1),
        monotonicNow: at(2),
      );
      expect(clock.ended, isTrue);
      expect(clock.allowsOffset(at(1199)), isFalse);
      expect(clock.positionAt(at(9)), at(1200));
    });

    test('posisi negatif / lewat durasi di-clamp, rate di-clamp', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: -5, rate: 99), monotonicNow: at(0));
      expect(clock.positionAt(at(0)), Duration.zero);
      // Rate 99 di-clamp 4x.
      expect(clock.positionAt(at(2)), at(8));
      clock.ingest(snap(posSec: 99999), monotonicNow: at(3));
      expect(clock.positionAt(at(3)), at(1200));
    });

    test('seek mundur lokal membatalkan lantai anti-burst', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 50), monotonicNow: at(0));
      clock.ingest(
        snap(connected: false, posSec: 53, playing: false, playerState: 0),
        monotonicNow: at(3),
      );
      expect(clock.allowsOffset(at(10)), isFalse);
      clock.noteLocalPosition(at(52));
      expect(clock.allowsOffset(at(10)), isFalse);
      clock.noteLocalPosition(at(10));
      expect(clock.allowsOffset(at(10)), isTrue);
      expect(clock.burstFloor, isNull);
    });

    test('purge membuang semua dan kembali lokal', () {
      final clock = DanmakuCastClock();
      clock.ingest(snap(posSec: 10), monotonicNow: at(0));
      clock.purge();
      expect(clock.phase, DanmakuCastPhase.local);
      expect(clock.resumePosition, isNull);
      expect(clock.burstFloor, isNull);
      expect(clock.allowsOffset(at(10)), isTrue);
    });
  });

  group('overlay mengikuti Cast', () {
    DanmakuImportGateContext gate() => const DanmakuImportGateContext(
      identityLoaded: true,
      isKidsProfile: false,
      incognito: false,
      optInEnabled: true,
      rightsAcknowledged: true,
      adultToggleEnabled: true,
    );

    DanmakuImportSession importedSession() {
      final session = DanmakuImportSession();
      final g = gate();
      session.bind(ownerKey: owner, gate: g);
      session.store.importBytes(
        episodeKey: episode,
        bytes: utf8.encode(
          jsonEncode(<Map<String, Object>>[
            <String, Object>{'time': 1, 'mode': 1, 'text': 'local hello'},
            <String, Object>{'time': 30, 'mode': 1, 'text': 'cast hello'},
            <String, Object>{'time': 28, 'mode': 1, 'text': 'burst hello'},
          ]),
        ),
        gate: g,
      );
      assert(
        session.recordImport(ownerKey: owner, episodeKey: episode, gate: g),
      );
      return session;
    }

    Widget host({
      required DanmakuImportSession session,
      required ValueNotifier<DanmakuCastSnapshot?> castSnap,
    }) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 450,
          child: DanmakuImportOverlay(
            session: session,
            episodeKeyProvider: () => episode,
            ownerKeyProvider: () => owner,
            gateProvider: () => const DanmakuImportGateContext(
              identityLoaded: true,
              isKidsProfile: false,
              incognito: false,
              adultToggleEnabled: true,
            ),
            // Posisi lokal beku di 2 dtk (di-pause selama cast).
            positionStream: const Stream<Duration>.empty(),
            initialPosition: const Duration(seconds: 2),
            castListenable: castSnap,
            castSnapshotProvider: () => castSnap.value,
          ),
        ),
      ),
    );

    testWidgets('cast aktif: komentar ikut posisi TV, bukan lokal beku',
        (tester) async {
      final castSnap = ValueNotifier<DanmakuCastSnapshot?>(null);
      await tester.pumpWidget(
        host(session: importedSession(), castSnap: castSnap),
      );
      await tester.pump();
      expect(find.text('local hello'), findsOneWidget);
      expect(find.text('cast hello'), findsNothing);
      // TV di 30 dtk: komentar cast tampil, lokal hilang.
      castSnap.value = snap(posSec: 30, playing: false, playerState: 3);
      await tester.pump();
      expect(find.text('cast hello'), findsOneWidget);
      expect(find.text('local hello'), findsNothing);
      // Disconnect: kembali ke posisi lokal.
      castSnap.value = snap(
        connected: false,
        posSec: 30,
        playing: false,
        playerState: 0,
      );
      await tester.pump();
      // Jam kembali lokal di posisi lokal 2 dtk (jauh sebelum
      // lantai resume 30 dtk = seek mundur lokal): lantai
      // dibatalkan dan komentar lokal tampil lagi.
      expect(find.text('cast hello'), findsNothing);
      expect(find.text('local hello'), findsOneWidget);
    });

    testWidgets('seek TV menekan burst item setengah jalan',
        (tester) async {
      final castSnap = ValueNotifier<DanmakuCastSnapshot?>(
        snap(posSec: 10, playing: false, playerState: 3),
      );
      await tester.pumpWidget(
        host(session: importedSession(), castSnap: castSnap),
      );
      await tester.pump();
      // Seek ke 30: 'burst hello' (28 dtk) jendelanya masih terbuka
      // tapi mulai sebelum lantai seek -> ditekan.
      castSnap.value = snap(posSec: 30, playing: false, playerState: 3);
      await tester.pump();
      expect(find.text('cast hello'), findsOneWidget);
      expect(find.text('burst hello'), findsNothing);
    });

    testWidgets('gate cast tertutup: nol komentar walau impor ada',
        (tester) async {
      final castSnap = ValueNotifier<DanmakuCastSnapshot?>(
        snap(posSec: 30, playing: false, playerState: 3, gateOpen: false),
      );
      await tester.pumpWidget(
        host(session: importedSession(), castSnap: castSnap),
      );
      await tester.pump();
      expect(find.text('cast hello'), findsNothing);
      expect(find.text('local hello'), findsNothing);
    });
  });
}
