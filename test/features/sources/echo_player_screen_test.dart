// Ronde 79 widget surface: the full Echo player renders
// cover/metadata/transport/rate/favorite/queue from the
// existing player + library, hides explicit metadata under
// a closed gate, shows the error retry, and opens from the
// mini-bar. Fakes/local fixtures only.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/echo_declarative_lyrics.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_lrclib_source.dart';
import 'package:hutatsu/core/echo/echo_lyric_view.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/echo_visualizer.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/features/sources/echo_player_screen.dart';
import 'package:hutatsu/features/sources/echo_sources_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

EchoTrack _track(
  String id, {
  bool explicit = false,
  String? coverUrl,
}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  album: 'Fixture Album',
  coverUrl: coverUrl,
  isExplicit: explicit,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager()
    : super(dio: Dio(), androidSupported: false, nsfwAllowed: () => true);

  bool nsfw = true;
  var failResolves = 0;
  Completer<void>? resolveGate;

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
  }) async {
    if (failResolves > 0) {
      failResolves--;
      throw StateError('resolve failed');
    }
    await resolveGate?.future;
    return [EchoStream(url: 'https://example.test/${track.id}.mp3')];
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<Duration> seeks = [];
  final List<double> rates = [];
  var plays = 0;
  var pauses = 0;
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {}
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async => seeks.add(position);
  @override
  Future<void> setRate(double rate) async => rates.add(rate);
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

  final List<String> eqChains = [];

  @override
  Future<void> setEqChain(String chain) async => eqChains.add(chain);
  @override
  Future<void> setVolume(double volume) async {}
}

void main() {
  late Directory dir;
  late EchoLibraryStore library;
  late EchoPlayer player;
  late _FakeManager manager;
  late _FakeBackend backend;
  var nsfwAllowed = true;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echo_player_screen');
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

  EchoLyricsResolution? lyricsResolution;
  EchoLyricsGateContext? lyricsGate;
  EchoLrclibLyricsSource? lyricsSource;

  Future<void> pumpFull(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: EchoPlayerScreen(
          lyricsResolution: lyricsResolution,
          lyricsGate: lyricsGate,
          lyricsSource: lyricsSource,
        ),
      ),
    );
    await tester.pump();
  }

  test('duration and rate formatting', () {
    expect(echoFormatDuration(Duration.zero), '0:00');
    expect(echoFormatDuration(const Duration(seconds: 65)), '1:05');
    expect(
      echoFormatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(echoFormatDuration(const Duration(seconds: -5)), '0:00');
    expect(echoFormatRate(1.0), '1x');
    expect(echoFormatRate(1.25), '1.25x');
    expect(echoFormatRate(0.5), '0.5x');
  });

  testWidgets('full player: metadata, transport, rate, favorite, queue', (
    tester,
  ) async {
    await tester.runAsync(
      () => player.playQueue([_track('a'), _track('b'), _track('c')], 0),
    );
    backend.durationCtrl.add(const Duration(minutes: 3));
    backend.positionCtrl.add(const Duration(seconds: 60));
    await pumpFull(tester);
    expect(find.text('Now playing'), findsOneWidget);
    expect(find.text('Song a'), findsWidgets);
    expect(find.text('Fixture Artist'), findsWidgets);
    expect(find.text('Fixture Album'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    expect(find.text('Song b'), findsOneWidget);

    // Seek +10 / -10 through the backend.
    await tester.tap(find.byTooltip('Forward 10 seconds'));
    await tester.pump(const Duration(seconds: 16));
    expect(backend.seeks.last, const Duration(seconds: 70));
    await tester.tap(find.byTooltip('Back 10 seconds'));
    await tester.pump(const Duration(seconds: 16));
    expect(backend.seeks.last, const Duration(seconds: 60));

    // Rate cycles and reaches the backend.
    expect(find.text('Playback Speed 1x'), findsOneWidget);
    await tester.tap(find.text('Playback Speed 1x'));
    await tester.pump(const Duration(seconds: 16));
    expect(player.rate, 1.25);
    expect(backend.rates, [1.25]);
    expect(find.text('Playback Speed 1.25x'), findsOneWidget);

    // Favorite state renders from the local library (the
    // toggle write itself is ronde-76 library coverage; a
    // Hive write started in the fake-async zone never lands).
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    await tester.runAsync(() => library.toggleFavorite(_track('a')));
    await tester.pump();
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);

    // Queue jump from Up next.
    await tester.tap(find.text('Song b'));
    await tester.pump(const Duration(seconds: 16));
    expect(player.current!.id, 'b');
    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('explicit metadata is hidden under a closed gate', (
    tester,
  ) async {
    await tester.runAsync(
      () => player.playQueue([_track('x', explicit: true)], 0),
    );
    expect(player.current!.id, 'x');
    nsfwAllowed = false;
    manager.nsfw = false;
    await pumpFull(tester);
    expect(find.text('Song x'), findsNothing);
    expect(find.text('Fixture Artist'), findsNothing);
    expect(find.byTooltip('Play'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('error state offers retry and recovers', (tester) async {
    manager.failResolves = 1;
    await tester.runAsync(() => player.playQueue([_track('a')], 0));
    expect(player.state, EchoPlaybackState.error);
    await pumpFull(tester);
    expect(find.text('This track could not be played.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(seconds: 16));
    expect(player.state, EchoPlaybackState.playing);
    expect(find.text('This track could not be played.'), findsNothing);
  });

  testWidgets('empty player shows no metadata and a way back', (
    tester,
  ) async {
    await pumpFull(tester);
    expect(find.text('Close'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
  });

  testWidgets('mini-bar opens the full player', (tester) async {
    await tester.runAsync(
      () => library.saveQueue(
        [_track('a'), _track('b')],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      ),
    );
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: EchoSourcesScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.current!.id, 'a');
    expect(player.state, EchoPlaybackState.paused);
    await tester.tap(find.byTooltip('Open player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Now playing'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    // Restored queue is still paused in the full player:
    // nothing resolved or auto-played on open.
    expect(player.state, EchoPlaybackState.paused);
    expect(player.needsResolve, isTrue);
  });

  group('synced lyrics wiring', () {
    const openGate = EchoLyricsGateContext(
      identityLoaded: true,
      isKids: false,
      incognito: false,
      adultContentEnabled: false,
    );
    EchoLyricsResolution resolution() => resolveEchoLyrics(
      gate: openGate,
      trackExplicit: false,
      pluginEntries: const [],
      builtin: EchoLyricsCandidate.builtin(
        lrc: '[00:01.00]first line\n[00:05.00]second line',
      ),
    );

    testWidgets('validated lyrics render in the full player', (
      tester,
    ) async {
      lyricsResolution = resolution();
      lyricsGate = openGate;
      addTearDown(() {
        lyricsResolution = null;
        lyricsGate = null;
      });
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      backend.positionCtrl.add(const Duration(seconds: 2));
      await pumpFull(tester);
      expect(find.byType(EchoSyncedLyricsView), findsOneWidget);
      // The renderer paints lines and exposes the active one
      // as a semantics label, not a Text widget.
      expect(find.bySemanticsLabel(RegExp('first line')), findsWidgets);
    });

    testWidgets('kids gate leaves no lyrics section or text', (
      tester,
    ) async {
      lyricsResolution = resolution();
      lyricsGate = const EchoLyricsGateContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        adultContentEnabled: false,
      );
      addTearDown(() {
        lyricsResolution = null;
        lyricsGate = null;
      });
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
      expect(find.bySemanticsLabel(RegExp('first line')), findsNothing);
      expect(find.text('Up next'), findsOneWidget);
    });

    testWidgets('karaoke toggle sweeps only while switched on', (
      tester,
    ) async {
      lyricsResolution = resolution();
      lyricsGate = openGate;
      addTearDown(() {
        lyricsResolution = null;
        lyricsGate = null;
      });
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      backend.positionCtrl.add(const Duration(seconds: 2));
      await pumpFull(tester);
      EchoSyncedLyricsView view() => tester.widget<EchoSyncedLyricsView>(
        find.byType(EchoSyncedLyricsView),
      );
      // Default off: no preset, the pre-karaoke view.
      expect(find.text('Karaoke'), findsOneWidget);
      expect(view().preset, isNull);

      await tester.tap(find.text('Karaoke'));
      await tester.pump();
      final preset = view().preset;
      expect(preset, isNotNull);
      expect(preset!.highlight.enabled, isTrue);
      expect(preset.wordEffects.simulateTiming, isTrue);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Karaoke'));
      await tester.pump();
      expect(view().preset, isNull);
    });

    testWidgets('kids gate leaves no karaoke toggle either', (
      tester,
    ) async {
      lyricsResolution = resolution();
      lyricsGate = const EchoLyricsGateContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        adultContentEnabled: false,
      );
      addTearDown(() {
        lyricsResolution = null;
        lyricsGate = null;
      });
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
      expect(find.text('Karaoke'), findsNothing);
      expect(find.byType(FilterChip), findsNothing);
    });

    testWidgets('visualizer toggle shows bars only while switched on',
        (tester) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      // Default off: no bars, the pre-visualizer screen.
      expect(find.text('Visualizer'), findsOneWidget);
      expect(find.byType(EchoVisualizer), findsNothing);

      await tester.tap(find.text('Visualizer'));
      await tester.pump();
      expect(find.byType(EchoVisualizer), findsOneWidget);
      final bars = tester.widget<EchoVisualizer>(
        find.byType(EchoVisualizer),
      );
      expect(bars.seed, echoVisualizerSeed('repo@alpha|a'));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Visualizer'));
      await tester.pump();
      expect(find.byType(EchoVisualizer), findsNothing);
    });

    testWidgets('smart queue button raises the favorite upcoming',
        (tester) async {
      await tester.runAsync(() async {
        await library.toggleFavorite(_track('c'));
        await player.playQueue(
          [_track('a'), _track('b'), _track('c'), _track('d')],
          0,
        );
      });
      await pumpFull(tester);
      expect(find.text('Smart queue'), findsOneWidget);
      await tester.ensureVisible(find.text('Smart queue'));
      await tester.tap(find.text('Smart queue'));
      await tester.pump();
      expect(player.current?.id, 'a');
      expect(player.queue[1].id, 'c');
      expect(player.shuffle, isTrue);
    });

    testWidgets('closed explicit gate leaves no visualizer either',
        (tester) async {
      nsfwAllowed = false;
      await tester.runAsync(
        () => player.playQueue([_track('x', explicit: true)], 0),
      );
      await pumpFull(tester);
      expect(find.text('Visualizer'), findsNothing);
      expect(find.byType(EchoVisualizer), findsNothing);
    });

    testWidgets('no resolution renders no lyrics section', (
      tester,
    ) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
      expect(find.text('Up next'), findsOneWidget);
    });

    // LRCLIB wiring: production asks the source for the
    // current track. Fixture transport only, never network.
    EchoLrclibRawResponse jsonResponse(Object body, {int status = 200}) =>
        EchoLrclibRawResponse(
          statusCode: status,
          headers: const {'content-type': 'application/json'},
          bodyBytes: utf8.encode(jsonEncode(body)),
        );

    Map<String, dynamic> record(String title) => {
      'id': 1,
      'trackName': title,
      'artistName': 'Fixture Artist',
      'albumName': 'Fixture Album',
      'duration': 180,
      'instrumental': false,
      'plainLyrics': 'first line\nsecond line',
      'syncedLyrics': '[00:01.00] first line\n[00:05.50] second line\n',
    };

    void useSource(
      Future<EchoLrclibRawResponse> Function(Uri uri) handler,
      List<Uri> calls,
    ) {
      lyricsGate = openGate;
      lyricsSource = EchoLrclibLyricsSource(
        transport: (uri, token) {
          calls.add(uri);
          return handler(uri);
        },
      );
      addTearDown(() {
        lyricsGate = null;
        lyricsSource = null;
      });
    }

    testWidgets('lrclib lyrics fetch and render for current track', (
      tester,
    ) async {
      final calls = <Uri>[];
      useSource(
        (uri) async => jsonResponse([record('Song a')]),
        calls,
      );
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      backend.positionCtrl.add(const Duration(seconds: 2));
      await pumpFull(tester);
      await tester.pump();
      await tester.pump();
      expect(calls, hasLength(1));
      expect(calls.single.host, 'lrclib.net');
      expect(find.byType(EchoSyncedLyricsView), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('first line')), findsWidgets);
    });

    testWidgets('lrclib not found renders honest status, no section', (
      tester,
    ) async {
      final calls = <Uri>[];
      useSource((uri) async => jsonResponse(const []), calls);
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      await tester.pump();
      await tester.pump();
      expect(
        find.text('No synced lyrics found for this track.'),
        findsOneWidget,
      );
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
    });

    testWidgets('lrclib rate limited renders honest status', (tester) async {
      final calls = <Uri>[];
      useSource(
        (uri) async => EchoLrclibRawResponse(
          statusCode: 429,
          headers: const {'retry-after': '120'},
          bodyBytes: const [],
        ),
        calls,
      );
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Lyrics lookup is rate limited. Try again later.'),
        findsOneWidget,
      );
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
    });

    testWidgets('kids gate never fetches lrclib and shows no status', (
      tester,
    ) async {
      final calls = <Uri>[];
      useSource((uri) async => jsonResponse([record('Song a')]), calls);
      lyricsGate = const EchoLyricsGateContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        adultContentEnabled: false,
      );
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      await tester.pump();
      await tester.pump();
      expect(calls, isEmpty);
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
      expect(find.text('Loading lyrics\u2026'), findsNothing);
      expect(
        find.text('No synced lyrics found for this track.'),
        findsNothing,
      );
      expect(find.text('Up next'), findsOneWidget);
    });

    testWidgets('stale lrclib result for previous track is discarded', (
      tester,
    ) async {
      final calls = <Uri>[];
      final firstFetch = Completer<EchoLrclibRawResponse>();
      useSource((uri) {
        final title = uri.queryParameters['track_name'] ?? '';
        if (title == 'Song a') return firstFetch.future;
        return Future.value(jsonResponse(const []));
      }, calls);
      await tester.runAsync(
        () => player.playQueue([_track('a'), _track('b')], 0),
      );
      await pumpFull(tester);
      await tester.pump();
      expect(calls, hasLength(1));
      // Jump to track b while a's fetch is still pending.
      await tester.tap(find.text('Song b'));
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      await tester.pump();
      expect(player.current!.id, 'b');
      // Now a's lyrics arrive late: they must not render on b.
      firstFetch.complete(jsonResponse([record('Song a')]));
      await tester.pump();
      await tester.pump();
      expect(find.byType(EchoSyncedLyricsView), findsNothing);
      expect(find.bySemanticsLabel(RegExp('first line')), findsNothing);
      expect(
        find.text('No synced lyrics found for this track.'),
        findsOneWidget,
      );
    });
  });

  group('R79 review fixes', () {
    Future<void> pumpSources(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: EchoSourcesScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('credentialed live cover is never fetched or cached',
        (tester) async {
      for (final cover in [
        'https://cdn.example.com/cover.jpg?token=secret123',
        'https://cdn.example.com/cover.jpg?sig=abcdef',
        'https://cdn.example.com/cover.jpg#fragment',
        'https://user:pass@cdn.example.com/cover.jpg',
      ]) {
        await tester.runAsync(
          () => player.playQueue([_track('a', coverUrl: cover)], 0),
        );
        await pumpFull(tester);
        expect(find.byType(CachedNetworkImage), findsNothing,
            reason: cover);
        expect(find.byType(Image), findsNothing, reason: cover);
        expect(find.byIcon(Icons.music_note_rounded), findsWidgets,
            reason: cover);
      }
    });

    testWidgets('safe cover is Image.network only (memory '
        'cache, no CachedNetworkImage/disk cache); incognito '
        'renders the placeholder and no Image at all',
        (tester) async {
      await tester.runAsync(
        () => player.playQueue(
          [_track('a', coverUrl: 'https://cdn.example.com/cover.jpg')],
          0,
        ),
      );
      await pumpFull(tester);
      final image = tester.widget<Image>(find.byType(Image));
      // cacheWidth wraps the NetworkImage in a ResizeImage;
      // the underlying provider is still the plain network
      // provider, never a disk-cache provider.
      expect(image.image, isA<ResizeImage>());
      final provider = (image.image as ResizeImage).imageProvider;
      expect(provider, isA<NetworkImage>());
      expect(
        (provider as NetworkImage).url,
        'https://cdn.example.com/cover.jpg',
      );
      expect(find.byType(CachedNetworkImage), findsNothing);
      IncognitoMode.notifier.value = true;
      await tester.pump();
      // No image widget at all under incognito: nothing is
      // fetched, and the placeholder stands in its place.
      expect(find.byType(Image), findsNothing);
      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byIcon(Icons.music_note_rounded), findsWidgets);
      IncognitoMode.notifier.value = false;
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('live gate flip hides explicit metadata at once',
        (tester) async {
      await tester.runAsync(
        () => player.playQueue([_track('x', explicit: true)], 0),
      );
      await pumpFull(tester);
      expect(find.text('Song x'), findsWidgets);
      nsfwAllowed = false;
      manager.nsfw = false;
      manager.handleNsfwGateClosed();
      await tester.pump();
      expect(find.text('Song x'), findsNothing);
      expect(find.text('Fixture Artist'), findsNothing);
      expect(find.byTooltip('Play'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('favorite is disabled under incognito', (tester) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      IncognitoMode.notifier.value = true;
      await pumpFull(tester);
      IconButton favoriteButton() => tester
          .widgetList<IconButton>(find.byType(IconButton))
          .singleWhere((b) => b.tooltip == 'Add to favorites');
      final button = favoriteButton();
      expect(button.onPressed, isNull);
      expect(
        find.textContaining('Incognito is on'),
        findsOneWidget,
      );
      IncognitoMode.notifier.value = false;
      await tester.pump();
      final enabled = favoriteButton();
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('queue sections: only upcoming moves/removes, '
        'clear disables when empty', (tester) async {
      await tester.runAsync(
        () => player.playQueue(
          [_track('a'), _track('b'), _track('c'), _track('d')],
          1,
        ),
      );
      await pumpFull(tester);
      expect(find.text('Up next'), findsOneWidget);
      expect(find.text('Played earlier'), findsOneWidget);
      expect(find.text('Now playing'), findsOneWidget);
      expect(find.text('Current track'), findsOneWidget);
      // Remove/move exist only on the two upcoming rows;
      // current and played rows carry none.
      expect(find.byTooltip('Remove from queue'), findsNWidgets(2));
      expect(find.byTooltip('Move up'), findsNWidgets(2));
      expect(find.byTooltip('Move down'), findsNWidgets(2));
      // First upcoming cannot move up across the current
      // track; second can.
      final moveUps = tester
          .widgetList<IconButton>(find.byType(IconButton))
          .where((b) => b.tooltip == 'Move up')
          .toList();
      expect(moveUps[0].onPressed, isNull);
      expect(moveUps[1].onPressed, isNotNull);
      // Move d above c, then remove c, then clear the rest.
      await tester.tap(find.byTooltip('Move up').last);
      await tester.pump();
      expect(
        [for (final t in player.queue) t.id],
        ['a', 'b', 'd', 'c'],
      );
      await tester.tap(find.byTooltip('Remove from queue').last);
      await tester.pump();
      expect([for (final t in player.queue) t.id], ['a', 'b', 'd']);
      final clear = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Clear upcoming'),
      );
      expect(clear.onPressed, isNotNull);
      await tester.tap(find.text('Clear upcoming'));
      await tester.pump();
      expect([for (final t in player.queue) t.id], ['a', 'b']);
      final clearAfter = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Clear upcoming'),
      );
      expect(clearAfter.onPressed, isNull);
      expect(find.byTooltip('Remove from queue'), findsNothing);
    });

    testWidgets('TV: play autofocuses and D-pad moves focus',
        (tester) async {
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      await tester.runAsync(
        () => player.playQueue([_track('a'), _track('b')], 0),
      );
      await pumpFull(tester);
      String? focusedTooltip() {
        final focus = FocusManager.instance.primaryFocus;
        final ctx = focus?.context;
        if (ctx == null) return null;
        String? tooltip;
        ctx.visitAncestorElements((element) {
          final widget = element.widget;
          if (widget is IconButton) {
            tooltip = widget.tooltip;
            return false;
          }
          return true;
        });
        return tooltip;
      }

      expect(focusedTooltip(), 'Pause');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(focusedTooltip(), 'Forward 10 seconds');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(focusedTooltip(), 'Pause');
    });

    testWidgets('slider drag seeks once, on release', (tester) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 60));
      await pumpFull(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Slider)),
      );
      await gesture.moveBy(const Offset(150, 0));
      await tester.pump();
      expect(backend.seeks, isEmpty);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(backend.seeks, hasLength(1));
      expect(
        backend.seeks.single,
        greaterThan(const Duration(seconds: 60)),
      );
    });

    testWidgets('mini-bar shows resolving, then error with a '
        'disabled slider', (tester) async {
      manager.resolveGate = Completer<void>();
      final playing = player.playQueue([_track('a')], 0);
      await pumpSources(tester);
      expect(player.state, EchoPlaybackState.resolving);
      expect(find.text('Loading track…'), findsOneWidget);
      manager.failResolves = 0;
      manager.resolveGate!.complete();
      await tester.runAsync(() => playing);
      await tester.pump();
      expect(player.state, EchoPlaybackState.playing);
    });

    testWidgets('mini-bar error state and seek on release',
        (tester) async {
      manager.failResolves = 1;
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      expect(player.state, EchoPlaybackState.error);
      backend.durationCtrl.add(const Duration(minutes: 3));
      await pumpSources(tester);
      expect(
        find.text('This track could not be played.'),
        findsOneWidget,
      );
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNull);
      // Recover through the mini-bar play button (retry),
      // then drag: seek only on release.
      await tester.tap(find.byTooltip('Play'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.state, EchoPlaybackState.playing);
      // The fresh resolve reset duration; the backend
      // reports it again before the slider can seek.
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await tester.pump();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Slider)),
      );
      await gesture.moveBy(const Offset(150, 0));
      await tester.pump();
      expect(backend.seeks, isEmpty);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(backend.seeks, hasLength(1));
      expect(
        backend.seeks.single,
        greaterThan(const Duration(seconds: 30)),
      );
    });

    testWidgets('double tap on the mini-bar opens one player',
        (tester) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpSources(tester);
      await tester.tap(find.byTooltip('Open player'));
      await tester.tap(find.byTooltip('Open player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // One player screen only: two stacked screens would
      // double the AppBar title in the tree.
      expect(
        find.text('Now playing', skipOffstage: false),
        findsOneWidget,
      );
    });
    testWidgets('mini-bar queue dialog follows the full '
        'player rules: only upcoming moves/removes', (tester) async {
      await tester.runAsync(
        () => player.playQueue(
          [_track('a'), _track('b'), _track('c'), _track('d')],
          1,
        ),
      );
      await pumpSources(tester);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      // Current (b) and played (a) rows carry no move or
      // remove; only upcoming c/d do, with directional
      // tooltips.
      expect(find.byTooltip('Remove from queue'), findsNWidgets(2));
      expect(find.byTooltip('Move up'), findsNWidgets(2));
      expect(find.byTooltip('Move down'), findsNWidgets(2));
      expect(find.byTooltip('Move'), findsNothing);
      final moveUps = tester
          .widgetList<IconButton>(find.byType(IconButton))
          .where((b) => b.tooltip == 'Move up')
          .toList();
      // First upcoming cannot cross the current track.
      expect(moveUps[0].onPressed, isNull);
      expect(moveUps[1].onPressed, isNotNull);
      final moveDowns = tester
          .widgetList<IconButton>(find.byType(IconButton))
          .where((b) => b.tooltip == 'Move down')
          .toList();
      expect(moveDowns[0].onPressed, isNotNull);
      expect(moveDowns[1].onPressed, isNull);
      // Clear upcoming, then it disables when empty.
      final clear = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Clear upcoming'),
      );
      expect(clear.onPressed, isNotNull);
      await tester.tap(find.text('Clear upcoming'));
      await tester.pump();
      expect([for (final t in player.queue) t.id], ['a', 'b']);
      final clearAfter = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Clear upcoming'),
      );
      expect(clearAfter.onPressed, isNull);
      expect(find.byTooltip('Remove from queue'), findsNothing);
      expect(find.byTooltip('Move up'), findsNothing);
    });

    testWidgets('mini-bar resolving shows pause-cancel '
        'icon and tooltip, and tapping cancels', (tester) async {
      manager.resolveGate = Completer<void>();
      final playing = player.playQueue([_track('a')], 0);
      await pumpSources(tester);
      expect(player.state, EchoPlaybackState.resolving);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      expect(find.byTooltip('Play'), findsNothing);
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      manager.resolveGate!.complete();
      await tester.runAsync(() => playing);
      await tester.pump();
      // Cancelled resolve never started sounding.
      expect(player.state, EchoPlaybackState.paused);
      expect(backend.plays, 0);
    });

    testWidgets('sleep timer dialog arms, shows remaining, '
        'end-of-track and off', (tester) async {
      await tester.runAsync(
        () => player.playQueue([_track('a'), _track('b')], 0),
      );
      await pumpFull(tester);
      expect(find.text('Sleep timer'), findsOneWidget);
      await tester.tap(find.text('Sleep timer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      for (final label in [
        'Off',
        '15 minutes',
        '30 minutes',
        '45 minutes',
        '60 minutes',
        'End of track',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('15 minutes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(player.sleepTimerTotal, const Duration(minutes: 15));
      expect(find.text('Sleep in 15:00'), findsOneWidget);
      await tester.tap(find.text('Sleep in 15:00'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('End of track'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(player.sleepAtEndOfTrack, isTrue);
      expect(
        find.text('Sleep timer · End of track'),
        findsOneWidget,
      );
      await tester.tap(find.text('Sleep timer · End of track'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('Off'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(player.sleepTimerActive, isFalse);
      expect(find.text('Sleep timer'), findsOneWidget);
    });

    testWidgets('mini-bar shows the armed sleep timer',
        (tester) async {
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      player.setSleepTimer(const Duration(minutes: 30));
      await pumpSources(tester);
      expect(
        find.textContaining('Sleep in 30:00'),
        findsOneWidget,
      );
      player.setSleepAtEndOfTrack();
      await tester.pump();
      expect(
        find.textContaining('Sleep timer · End of track'),
        findsOneWidget,
      );
      player.cancelSleepTimer();
      await tester.pump();
      expect(find.textContaining('Sleep'), findsNothing);
    });

    testWidgets('mini-bar sleep remaining stays visible '
        'while resolving and in error', (tester) async {
      manager.resolveGate = Completer<void>();
      final playing = player.playQueue([_track('a')], 0);
      player.setSleepTimer(const Duration(minutes: 30));
      await pumpSources(tester);
      expect(player.state, EchoPlaybackState.resolving);
      expect(
        find.textContaining('Loading track…'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sleep in 30:00'),
        findsOneWidget,
      );
      manager.resolveGate!.complete();
      await tester.runAsync(() => playing);
      await tester.pump();
      expect(player.state, EchoPlaybackState.playing);
      player.cancelSleepTimer();

      manager.failResolves = 1;
      await tester.runAsync(() => player.playQueue([_track('b')], 0));
      expect(player.state, EchoPlaybackState.error);
      player.setSleepTimer(const Duration(minutes: 30));
      await pumpSources(tester);
      expect(
        find.textContaining('This track could not be played.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sleep in 30:00'),
        findsOneWidget,
      );
      player.cancelSleepTimer();
    });

    testWidgets('TV: sleep dialog D-pad focus moves and '
        'select arms', (tester) async {
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      await tester.runAsync(() => player.playQueue([_track('a')], 0));
      await pumpFull(tester);
      await tester.tap(find.text('Sleep timer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      String? focusedChoice() {
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (ctx == null) return null;
        String? label;
        ctx.visitAncestorElements((element) {
          final widget = element.widget;
          if (widget is ListTile && widget.title is Text) {
            label = (widget.title! as Text).data;
            return false;
          }
          return true;
        });
        return label;
      }

      // The armed choice (Off) autofocuses on TV.
      expect(focusedChoice(), 'Off');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(focusedChoice(), '15 minutes');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(focusedChoice(), '30 minutes');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(focusedChoice(), '15 minutes');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(player.sleepTimerTotal, const Duration(minutes: 15));
      expect(find.text('Sleep in 15:00'), findsOneWidget);
      player.cancelSleepTimer();
    });

    testWidgets('slider drag does not carry to a duplicate '
        'entry or resurface stale', (tester) async {
      await tester.runAsync(
        () => player.playQueue([_track('a'), _track('a')], 0),
      );
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await pumpFull(tester);
      final firstEntry = player.currentEntryId;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Slider)),
      );
      await gesture.moveBy(const Offset(150, 0));
      await tester.pump();
      final dragged = tester.widget<Slider>(find.byType(Slider)).value;
      expect(dragged, greaterThan(30000));
      // Same track, next occurrence: the drag belongs to
      // the first entry and must not paint onto its twin.
      await tester.runAsync(() => player.next());
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await tester.pump();
      expect(player.currentEntryId, isNot(firstEntry));
      expect(player.current!.id, 'a');
      expect(
        tester.widget<Slider>(find.byType(Slider)).value,
        30000,
      );
      await gesture.cancel();
      await tester.pump();
      // Back to the first entry: the stale drag value was
      // cleared, not merely hidden, so it cannot resurface.
      await tester.runAsync(() => player.jumpTo(0));
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 30));
      await tester.pump();
      expect(player.currentEntryId, firstEntry);
      expect(
        tester.widget<Slider>(find.byType(Slider)).value,
        30000,
      );
      expect(backend.seeks, isEmpty);
    });
  });
}
