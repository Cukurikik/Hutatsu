// Echo loudness metadata: descriptive integrated-loudness /
// true-peak / loudness-range figures from extension entries.
// Display-only, sanitized strictly, absent stays absent.
// Fixtures only; no extension code runs, nothing is logged.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_loudness_metadata.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/features/sources/echo_player_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

EchoTrack _track(
  String id, {
  bool explicit = false,
  double? integratedLufs,
  double? truePeakDbtp,
  double? loudnessRangeLu,
}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  isExplicit: explicit,
  integratedLufs: integratedLufs,
  truePeakDbtp: truePeakDbtp,
  loudnessRangeLu: loudnessRangeLu,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager()
    : super(dio: Dio(), androidSupported: false, nsfwAllowed: () => true);

  bool nsfw = true;

  @override
  bool get nsfwAllowed => nsfw;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId,
      {String? viewerIdentity}) =>
      !track.isExplicit || nsfw;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
  }) async => [EchoStream(url: 'https://example.test/${track.id}.mp3')];
}

class _FakeBackend implements EchoAudioBackend {
  final List<double> volumes = [];
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setEqChain(String chain) async {}
  @override
  Future<void> setVolume(double volume) async => volumes.add(volume);
  @override
  Stream<bool> get completed => completedCtrl.stream;
  @override
  Stream<Duration> get position => positionCtrl.stream;
  @override
  Stream<Duration> get duration => durationCtrl.stream;
  @override
  Future<void> dispose() async {
    await completedCtrl.close();
    await positionCtrl.close();
    await durationCtrl.close();
  }
}

void main() {
  group('echo loudness metadata seam', () {
    test('sanitize accepts only finite in-range numbers', () {
      expect(echoSanitizeIntegratedLufs(-14.2), -14.2);
      expect(echoSanitizeIntegratedLufs(-70), -70.0);
      expect(echoSanitizeIntegratedLufs(0), 0.0);
      expect(echoSanitizeIntegratedLufs(-70.1), isNull);
      expect(echoSanitizeIntegratedLufs(0.1), isNull);
      expect(echoSanitizeTruePeakDbtp(-1), -1.0);
      expect(echoSanitizeTruePeakDbtp(-30), -30.0);
      expect(echoSanitizeTruePeakDbtp(3), 3.0);
      expect(echoSanitizeTruePeakDbtp(-30.1), isNull);
      expect(echoSanitizeTruePeakDbtp(3.1), isNull);
      expect(echoSanitizeLoudnessRangeLu(6.5), 6.5);
      expect(echoSanitizeLoudnessRangeLu(0), 0.0);
      expect(echoSanitizeLoudnessRangeLu(50), 50.0);
      expect(echoSanitizeLoudnessRangeLu(-0.1), isNull);
      expect(echoSanitizeLoudnessRangeLu(50.1), isNull);
      for (final hostile in <Object?>[
        '-14',
        true,
        null,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(echoSanitizeIntegratedLufs(hostile), isNull);
        expect(echoSanitizeTruePeakDbtp(hostile), isNull);
        expect(echoSanitizeLoudnessRangeLu(hostile), isNull);
      }
    });

    test('entry mapping: aliases, invalid first falls through', () {
      final tracks = mapEchoTracks(
        [
          {
            'id': 'a',
            'title': 'A',
            'integratedLufs': -14.2,
            'truePeakDbtp': -1.0,
            'loudnessRangeLu': 6.5,
            'track': {'id': 'a', 'integratedLufs': 99},
          },
          {
            'id': 'b',
            'title': 'B',
            'loudnessLufs': -9,
            'truePeakDb': 0.4,
            'lraLu': 3,
            'track': {},
          },
          {
            'id': 'c',
            'title': 'C',
            'integratedLufs': 'loud',
            'loudnessLufs': -20,
            'truePeakDbtp': 99,
            'truePeakDb': -2,
            'loudnessRangeLu': -5,
            'lraLu': 12,
            'track': {},
          },
          {'id': 'd', 'title': 'D', 'track': {}},
        ],
        extensionKey: 'repo@alpha',
      );
      expect(tracks.map((t) => t.integratedLufs), [-14.2, -9.0, -20.0, null]);
      expect(tracks.map((t) => t.truePeakDbtp), [-1.0, 0.4, -2.0, null]);
      expect(tracks.map((t) => t.loudnessRangeLu), [6.5, 3.0, 12.0, null]);
      expect(tracks.map((t) => t.hasLoudnessMetadata), [
        true,
        true,
        true,
        false,
      ]);
      // trackJson stays opaque and verbatim; its figures are
      // never read as metadata.
      expect(tracks.first.trackJson['integratedLufs'], 99);
    });

    test('stored round-trip keeps figures, absent not written', () {
      final full = _track(
        'a',
        integratedLufs: -14.2,
        truePeakDbtp: -1.0,
        loudnessRangeLu: 6.5,
      );
      final stored = echoTrackToStored(full)!;
      expect(stored['integratedLufs'], -14.2);
      expect(stored['truePeakDbtp'], -1.0);
      expect(stored['loudnessRangeLu'], 6.5);
      final restored = echoTrackFromStored(stored);
      expect(restored?.integratedLufs, -14.2);
      expect(restored?.truePeakDbtp, -1.0);
      expect(restored?.loudnessRangeLu, 6.5);

      final bare = echoTrackToStored(_track('b'))!;
      expect(bare.containsKey('integratedLufs'), isFalse);
      expect(bare.containsKey('truePeakDbtp'), isFalse);
      expect(bare.containsKey('loudnessRangeLu'), isFalse);
      final bareRestored = echoTrackFromStored(bare);
      expect(bareRestored?.hasLoudnessMetadata, isFalse);
    });

    test('hostile stored or directly-built values read absent', () {
      final stored = echoTrackToStored(
        _track('a', integratedLufs: -14.2, truePeakDbtp: -1, loudnessRangeLu: 6),
      )!;
      final hostile = echoTrackFromStored({
        ...stored,
        'integratedLufs': 'boom',
        'truePeakDbtp': 99,
        'loudnessRangeLu': true,
      });
      expect(hostile?.integratedLufs, isNull);
      expect(hostile?.truePeakDbtp, isNull);
      expect(hostile?.loudnessRangeLu, isNull);
      // A track built outside the entry mapping cannot smuggle
      // implausible figures into persistence either.
      final smuggled = echoTrackToStored(
        _track('b', integratedLufs: 5, truePeakDbtp: double.nan, loudnessRangeLu: -1),
      )!;
      expect(smuggled.containsKey('integratedLufs'), isFalse);
      expect(smuggled.containsKey('truePeakDbtp'), isFalse);
      expect(smuggled.containsKey('loudnessRangeLu'), isFalse);
    });

    test('format: one decimal, never -0.0', () {
      expect(echoFormatLoudnessValue(-14.24), '-14.2');
      expect(echoFormatLoudnessValue(-1), '-1.0');
      expect(echoFormatLoudnessValue(6.56), '6.6');
      expect(echoFormatLoudnessValue(-0.04), '0.0');
      expect(echoFormatLoudnessValue(0), '0.0');
    });
  });

  group('echo loudness metadata dialog', () {
    late Directory dir;
    late EchoLibraryStore library;
    late EchoPlayer player;
    late _FakeManager manager;
    late _FakeBackend backend;
    var nsfwAllowed = true;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('echo_loudness');
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(EchoManager.boxName);
      await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
      nsfwAllowed = true;
      library = EchoLibraryStore(nsfwAllowed: () => nsfwAllowed);
      manager = _FakeManager();
      backend = _FakeBackend();
      player = EchoPlayer(manager: manager, backend: backend);
      await sl.reset();
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoLibraryStore>(library);
      sl.registerSingleton<EchoPlayer>(player);
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      player.dispose();
      await sl.reset();
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    Future<void> pumpFull(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const EchoPlayerScreen(),
        ),
      );
      await tester.pump();
    }

    Future<void> openReplayGainDialog(WidgetTester tester) async {
      await tester.tap(find.textContaining('Replay Gain'));
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('dialog shows only the figures that exist', (tester) async {
      await tester.runAsync(
        () => player.playQueue([
          _track('a', integratedLufs: -14.2, truePeakDbtp: -1.0),
        ], 0),
      );
      await pumpFull(tester);
      await openReplayGainDialog(tester);
      expect(find.text('Integrated loudness'), findsOneWidget);
      expect(find.text('-14.2 LUFS'), findsOneWidget);
      expect(find.text('True peak'), findsOneWidget);
      expect(find.text('-1.0 dBTP'), findsOneWidget);
      // No loudness range was supplied: no row, no invented 0.
      expect(find.text('Loudness range'), findsNothing);
      expect(find.textContaining(RegExp(r' LU$')), findsNothing);
      // Display-only: opening the dialog touched no volume.
      expect(backend.volumes, isEmpty);
    });

    testWidgets('absent metadata renders no loudness rows', (tester) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      await openReplayGainDialog(tester);
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('Integrated loudness'), findsNothing);
      expect(find.text('True peak'), findsNothing);
      expect(find.text('Loudness range'), findsNothing);
      expect(find.textContaining('LUFS'), findsNothing);
      expect(find.textContaining('dBTP'), findsNothing);
    });

    testWidgets('implausible directly-built figures never render', (
      tester,
    ) async {
      await tester.runAsync(
        () => player.playQueue([
          _track(
            'a',
            integratedLufs: 5,
            truePeakDbtp: 99,
            loudnessRangeLu: -3,
          ),
        ], 0),
      );
      await pumpFull(tester);
      await openReplayGainDialog(tester);
      expect(find.textContaining('LUFS'), findsNothing);
      expect(find.textContaining('dBTP'), findsNothing);
      expect(find.text('Loudness range'), findsNothing);
    });

    testWidgets('closed explicit gate renders no loudness metadata', (
      tester,
    ) async {
      await tester.runAsync(
        () => player.playQueue([
          _track('x', explicit: true, integratedLufs: -14.2),
        ], 0),
      );
      nsfwAllowed = false;
      manager.nsfw = false;
      await pumpFull(tester);
      expect(find.textContaining('Replay Gain'), findsNothing);
      expect(find.textContaining('LUFS'), findsNothing);
      expect(find.text('Integrated loudness'), findsNothing);
    });
  });
}
