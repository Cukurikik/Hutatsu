import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_launch_outcome.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/zmode/playback_resolver.dart';
import 'package:hutatsu/features/player/tv_native_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/tv_playback_launch.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const channel = MethodChannel('zangetsu/tv_player');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('native TV opens before the first episode source lookup', () async {
    final directory = await Directory.systemTemp.createTemp('tv-opening-test');
    Hive.init(directory.path);
    await PlaybackPrefs.init();
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    final messenger = binding.defaultBinaryMessenger;
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await sl.reset();
      await Hive.close();
      await directory.delete(recursive: true);
    });

    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'launch');
      expect(call.arguments, containsPair('resolveOnOpen', true));
      expect(call.arguments, isNot(contains('url')));
      return {'launched': true};
    });

    expect(
      await TvNativePlayer.play(
        sourceId: SourceId('test'),
        episodes: const [Episode(id: EntityId('1'), title: 'Episode 1', url: WebUrl('ep1'))],
        startIndex: 0,
        resume: _UnusedResumeStore(),
        resolveSources: (_) => throw StateError('Look up sources after launch'),
      ),
      isTrue,
    );
  });

  group('native TV playback error recovery', () {
    late Directory directory;
    late _FakeResolver resolver;
    const channel = MethodChannel('zangetsu/tv_player');
    final episodes = [
      for (var i = 1; i <= 5; i++)
        Episode(id: EntityId('$i'), title: 'Episode $i', url: WebUrl('zm://anime/mal:1/ep/$i')),
    ];

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('tv-recovery-test');
      Hive.init(directory.path);
      await PlaybackPrefs.init();
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
      sl.registerSingleton<SourceRepository>(_FakeSources());
      resolver = _FakeResolver();
      sl.registerSingleton<PlaybackResolver>(resolver);
    });

    tearDown(() async {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      await sl.reset();
      await Hive.close();
      await directory.delete(recursive: true);
    });

    /// The first launch fails on [failAt]; later launches play.
    List<int> fakeNative({required int failAt}) {
      final launches = <int>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method != 'launch') return null;
        launches.add((call.arguments as Map)['startIndex'] as int);
        if (launches.length > 1) return {'launched': true};
        await TvNativePlayer.debugHandleNativeCall(
          MethodCall('playbackError', {
            'errorCode': 'ERROR_CODE_DECODING_FAILED',
            'index': failAt,
          }),
        );
        return {'launched': true, 'playbackError': true};
      });
      return launches;
    }

    Future<({Future<PlaybackLaunchOutcome> done})> start(
      WidgetTester tester, {
      int sourceHop = 0,
    }) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      final done = launchTvPlayback(
        context: context,
        sourceId: SourceId('zm'),
        episodes: episodes,
        startIndex: 0,
        resume: _UnusedResumeStore(),
        resolveSources: (_) async => const <VideoSource>[],
        showUrl: ShowUrl('zm://anime/mal:1'),
        sourceHop: sourceHop,
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      return (done: done);
    }

    testWidgets('auto-hop replays the episode that failed', (tester) async {
      final launches = fakeNative(failAt: 3);
      await (await start(tester)).done;
      expect(launches, [0, 3]);
      // Only the first, fresh play forgets what the resolver learned.
      expect(resolver.invalidated, ['zm://anime/mal:1/ep/1']);
      expect(resolver.unplayable, ['zm://anime/mal:1/ep/4']);
    });

    testWidgets('Try Next Source keeps the hop count and the failed episode', (
      tester,
    ) async {
      final launches = fakeNative(failAt: 2);
      final (:done) = await start(tester, sourceHop: kMaxTvSourceHops);
      expect(find.text('Try Next Source'), findsOneWidget);
      await tester.tap(find.text('Try Next Source'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await done;
      expect(launches, [0, 2]);
      // invalidateWinner would wipe the unplayable set and hand back the same
      // dead source.
      expect(resolver.invalidated, isEmpty);
    });
  });

  group('launch outcome (funnel settle point)', () {
    late Directory directory;
    const episodes = [
      Episode(id: EntityId('1'), title: 'Episode 1', url: WebUrl('ep1')),
    ];

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('tv-outcome-test');
      Hive.init(directory.path);
      await PlaybackPrefs.init();
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    });

    tearDown(() async {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      await sl.reset();
      await Hive.close();
      await directory.delete(recursive: true);
    });

    Future<BuildContext> pumpContext(WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      return context;
    }

    Future<void> pumpFrames(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets(
      'onLaunched fires at the opening handoff, before the session ends',
      (tester) async {
        sl.registerSingleton<SourceRepository>(_FakeSources());
        final sessionGate = Completer<void>();
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
          call,
        ) async {
          if (call.method != 'launch') return null;
          // Native opens the player and asks Dart to resolve the
          // opening episode; the payload return is the handoff.
          final payload = await TvNativePlayer.debugHandleNativeCall(
            MethodCall('resolveEpisode', {
              'index': 0,
              'category': 'sub',
              'opening': true,
            }),
          );
          if (payload == null) throw StateError('opening resolve failed');
          await sessionGate.future;
          return {'launched': true};
        });
        final context = await pumpContext(tester);
        var launchedCalls = 0;
        var doneCompleted = false;
        final done = launchTvPlayback(
          context: context,
          sourceId: SourceId('test'),
          episodes: episodes,
          startIndex: 0,
          resume: _UnusedResumeStore(),
          resolveSources: (_) async => const [
            VideoSource(url: WebUrl('https://example.com/ep1.mp4')),
          ],
          onLaunched: () => launchedCalls++,
        ).whenComplete(() => doneCompleted = true);
        await pumpFrames(tester);
        // Success settles at the handoff, while the session is
        // still open — not after the viewer finishes watching.
        expect(launchedCalls, 1);
        expect(doneCompleted, isFalse);
        sessionGate.complete();
        expect(await done, PlaybackLaunchOutcome.launched);
        expect(launchedCalls, 1);
      },
    );

    testWidgets('started == false returns failed and never fires onLaunched', (
      tester,
    ) async {
      sl.registerSingleton<SourceRepository>(_FakeSources());
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method != 'launch') return null;
        return {'launched': false, 'sourceLookupFailed': true};
      });
      final context = await pumpContext(tester);
      var launchedCalls = 0;
      final done = launchTvPlayback(
        context: context,
        sourceId: SourceId('test'),
        episodes: episodes,
        startIndex: 0,
        resume: _UnusedResumeStore(),
        resolveSources: (_) async => const <VideoSource>[],
        onLaunched: () => launchedCalls++,
      );
      await pumpFrames(tester);
      // The load-error dialog is up; dismiss it.
      expect(find.text('OK'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await pumpFrames(tester);
      expect(await done, PlaybackLaunchOutcome.failed);
      expect(launchedCalls, 0);
    });

    testWidgets('install-sources prompt dismissed returns cancelled', (
      tester,
    ) async {
      sl.registerSingleton<SourceRepository>(_NoSources());
      var launchCalls = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'launch') launchCalls++;
        return null;
      });
      final context = await pumpContext(tester);
      var launchedCalls = 0;
      final done = launchTvPlayback(
        context: context,
        sourceId: SourceId('test'),
        episodes: episodes,
        startIndex: 0,
        resume: _UnusedResumeStore(),
        resolveSources: (_) async => const <VideoSource>[],
        onLaunched: () => launchedCalls++,
      );
      await pumpFrames(tester);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await pumpFrames(tester);
      expect(await done, PlaybackLaunchOutcome.cancelled);
      expect(launchedCalls, 0);
      expect(launchCalls, 0);
    });
  });

  group('tvPlayerKind', () {
    test('Apple TV always uses system AVKit', () {
      expect(
        tvPlayerKind(appleTv: true, nativeTvPlayer: false),
        TvPlayerKind.avPlayerSystem,
      );
      expect(
        tvPlayerKind(appleTv: true, nativeTvPlayer: true),
        TvPlayerKind.avPlayerSystem,
      );
    });

    test('Android TV respects native Exo vs platform view', () {
      expect(
        tvPlayerKind(appleTv: false, nativeTvPlayer: true),
        TvPlayerKind.nativeExo,
      );
      expect(
        tvPlayerKind(appleTv: false, nativeTvPlayer: false),
        TvPlayerKind.exoView,
      );
    });
  });
}

class _UnusedResumeStore implements ResumeStore {
  @override
  ResumeMark? get(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSources implements SourceRepository {
  @override
  List<({EntityId id, String name})> get pickableSources => const [
    (id: EntityId('fourkhdhub'), name: '4KHDHub'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResolver implements PlaybackResolver {
  final invalidated = <String>[];
  final unplayable = <String>[];

  @override
  void invalidateWinner(EpisodeUrl zmEpisodeUrl) => invalidated.add(zmEpisodeUrl);

  @override
  SourceId? resolvedSourceId(EpisodeUrl zmEpisodeUrl, {String category = 'sub'}) =>
      SourceId('fourkhdhub');

  @override
  void markSourceUnplayable(
    EpisodeUrl zmEpisodeUrl,
    SourceId sourceId, {
    String category = 'sub',
  }) => unplayable.add(zmEpisodeUrl);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoSources implements SourceRepository {
  @override
  List<({EntityId id, String name})> get pickableSources => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
