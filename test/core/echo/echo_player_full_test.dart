// Ronde 79: full-player core — playback rate, clamped
// seek/seek-by, error retry with gates re-checked, and
// backend open/play timeouts. Fixtures only; no extension
// code runs and no stream URL is stored anywhere.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, {bool explicit = false, bool unknown = false})
    => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  isExplicit: explicit,
  explicitUnknown: unknown,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager() : super(dio: Dio(), androidSupported: false);

  bool playable = true;
  bool nsfw = true;
  bool identity = true;
  var resolveCalls = 0;
  var failResolves = 0;
  List<EchoStream>? streams;

  @override
  bool get nsfwAllowed => nsfw;
  @override
  bool get identityLoaded => identity;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId,
      {String? viewerIdentity}) =>
      playable && (!track.explicitUnknown || identity);
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
  }) async {
    resolveCalls++;
    if (failResolves > 0) {
      failResolves--;
      throw StateError('resolve failed');
    }
    return streams ??
        [EchoStream(url: 'https://example.test/${track.id}.mp3')];
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  final List<double> rates = [];
  final List<Duration> seeks = [];
  final List<String> events = [];
  var plays = 0;
  var pauses = 0;
  var stops = 0;
  var failRate = false;
  var failSeek = false;
  Completer<void>? openGate;
  Completer<void>? playGate;
  Completer<void>? stopGate;
  final Map<String, Completer<void>> openGates = {};
  final List<Completer<void>> rateGates = [];
  final List<Completer<void>> seekGates = [];
  final List<Completer<void>> pauseGates = [];
  final List<Completer<void>> playGates = [];
  final Set<String> hangOpenUrls = {};
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {
    opened.add(stream.url);
    events.add('open:${stream.url}');
    if (hangOpenUrls.contains(stream.url)) {
      await Completer<void>().future;
    }
    await openGates[stream.url]?.future;
    await openGate?.future;
  }

  @override
  Future<void> play() async {
    if (playGates.isNotEmpty) await playGates.removeAt(0).future;
    await playGate?.future;
    plays++;
    events.add('play');
  }

  @override
  Future<void> pause() async {
    if (pauseGates.isNotEmpty) await pauseGates.removeAt(0).future;
    pauses++;
    events.add('pause');
  }
  @override
  Future<void> stop() async {
    stops++;
    events.add('stop');
    await stopGate?.future;
  }

  @override
  Future<void> seek(Duration position) async {
    if (failSeek) throw StateError('seek failed');
    if (seekGates.isNotEmpty) await seekGates.removeAt(0).future;
    seeks.add(position);
    events.add('seek:${position.inSeconds}');
  }

  @override
  Future<void> setRate(double rate) async {
    if (failRate) throw StateError('rate failed');
    if (rateGates.isNotEmpty) await rateGates.removeAt(0).future;
    rates.add(rate);
    events.add('rate:$rate');
  }

  final List<String> eqChains = [];

  @override
  Future<void> setEqChain(String chain) async => eqChains.add(chain);
  @override
  Future<void> setVolume(double volume) async {}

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
  late _FakeManager manager;
  late _FakeBackend backend;
  late EchoPlayer player;

  EchoPlayer makePlayer({
    Duration openTimeout = const Duration(seconds: 30),
    Duration playTimeout = const Duration(seconds: 15),
    Duration stopTimeout = const Duration(seconds: 5),
  }) => EchoPlayer(
    manager: manager,
    backend: backend,
    openTimeout: openTimeout,
    playTimeout: playTimeout,
    stopTimeout: stopTimeout,
  );

  Future<void> untilOpened(String url) async {
    for (var i = 0; i < 50 && !backend.opened.contains(url); i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(backend.opened, contains(url));
  }

  setUp(() {
    manager = _FakeManager();
    backend = _FakeBackend();
    player = makePlayer();
  });
  tearDown(() => player.dispose());

  group('playback rate', () {
    test('only offered rates are accepted', () async {
      expect(await player.setRate(1.25), isTrue);
      expect(player.rate, 1.25);
      for (final bad in [0.0, -1.0, 1.1, 3.0, double.nan, double.infinity]) {
        expect(await player.setRate(bad), isFalse, reason: '$bad');
        expect(player.rate, 1.25);
      }
    });

    test('cycle wraps through the offered set', () async {
      final seen = <double>[];
      for (var i = 0; i < echoPlaybackRates.length; i++) {
        await player.cycleRate();
        seen.add(player.rate);
      }
      expect(seen, [1.25, 1.5, 1.75, 2.0, 0.5, 0.75, 1.0]);
    });

    test('rate is re-applied after every fresh open', () async {
      await player.setRate(1.5);
      await player.playQueue([_track('a'), _track('b')], 0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.rates, [1.5]);
      await player.next();
      expect(backend.rates, [1.5, 1.5]);
      expect(player.current!.id, 'b');
    });

    test('backend rate failure keeps the previous rate', () async {
      await player.playQueue([_track('a')], 0);
      backend.failRate = true;
      expect(await player.setRate(2.0), isFalse);
      expect(player.rate, 1.0);
      expect(player.state, EchoPlaybackState.playing);
    });

    test('rate set on a restored queue applies on resolve', () async {
      await player.playQueue([_track('a')], 0);
      await player.pause();
      // Simulate the restored/needs-resolve path via stop-free
      // pause-cancel is covered in R76; here a paused loaded
      // track takes the rate immediately.
      expect(await player.setRate(0.75), isTrue);
      expect(backend.rates, [0.75]);
    });
  });

  group('seek', () {
    test('seek clamps to the track and seekBy is relative', () async {
      await player.playQueue([_track('a')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      await Future<void>.delayed(Duration.zero);
      await player.seek(const Duration(minutes: 9));
      expect(player.position, const Duration(minutes: 3));
      await player.seek(const Duration(seconds: -30));
      expect(player.position, Duration.zero);
      backend.positionCtrl.add(const Duration(seconds: 60));
      await Future<void>.delayed(Duration.zero);
      await player.seekBy(const Duration(seconds: 10));
      expect(player.position, const Duration(seconds: 70));
      await player.seekBy(const Duration(seconds: -10));
      expect(player.position, const Duration(seconds: 60));
      expect(backend.seeks.last, const Duration(seconds: 60));
    });

    test('a failed seek is isolated: state and position kept', () async {
      await player.playQueue([_track('a')], 0);
      backend.positionCtrl.add(const Duration(seconds: 42));
      await Future<void>.delayed(Duration.zero);
      backend.failSeek = true;
      await player.seek(const Duration(seconds: 90));
      expect(player.position, const Duration(seconds: 42));
      expect(player.state, EchoPlaybackState.playing);
    });
  });

  group('retry', () {
    test('error retries with a fresh resolve', () async {
      manager.failResolves = 1;
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.error);
      await player.retry();
      expect(player.state, EchoPlaybackState.playing);
      expect(manager.resolveCalls, 2);
      expect(backend.opened, ['https://example.test/a.mp3']);
    });

    test('toggle in the error state retries', () async {
      manager.failResolves = 1;
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.error);
      await player.toggle();
      expect(player.state, EchoPlaybackState.playing);
    });

    test('retry refuses a track that is no longer playable', () async {
      manager.failResolves = 1;
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.error);
      manager.playable = false;
      await player.retry();
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
      expect(manager.resolveCalls, 1);
    });

    test('retry outside the error state is a no-op', () async {
      await player.playQueue([_track('a')], 0);
      final calls = manager.resolveCalls;
      await player.retry();
      expect(manager.resolveCalls, calls);
      expect(player.state, EchoPlaybackState.playing);
    });
  });

  group('timeouts', () {
    test('a hung open falls through to the next stream', () async {
      player.dispose();
      player = makePlayer(
        openTimeout: const Duration(milliseconds: 50),
      );
      manager.streams = const [
        EchoStream(url: 'https://example.test/hung.mp3'),
        EchoStream(url: 'https://example.test/good.mp3'),
      ];
      backend.hangOpenUrls.add('https://example.test/hung.mp3');
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.opened, [
        'https://example.test/hung.mp3',
        'https://example.test/good.mp3',
      ]);
      expect(backend.stops, greaterThanOrEqualTo(1));
    });

    test('a hung play lands in error with the backend stopped', () async {
      player.dispose();
      player = makePlayer(
        playTimeout: const Duration(milliseconds: 50),
      );
      backend.playGate = Completer<void>();
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.error);
      expect(backend.stops, greaterThanOrEqualTo(1));
      // The queue survives for retry/next; nothing was cleared.
      expect(player.current!.id, 'a');
    });
  });

  group('R79 review fixes', () {
    test('open loads paused; play is explicit and after open', () async {
      await player.playQueue([_track('a')], 0);
      expect(backend.events, [
        'open:https://example.test/a.mp3',
        'play',
      ]);
      expect(backend.plays, 1);
    });

    test('late open after stop never plays, never re-stops', () async {
      final gate = Completer<void>();
      backend.openGates['https://example.test/a.mp3'] = gate;
      final playing = player.playQueue([_track('a')], 0);
      await untilOpened('https://example.test/a.mp3');
      await player.stop();
      expect(player.state, EchoPlaybackState.idle);
      final stopsAfterStop = backend.stops;
      gate.complete();
      await playing;
      expect(backend.plays, 0);
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
      // The stale completion must not stop the backend again:
      // ownership moved to the stop generation.
      expect(backend.stops, stopsAfterStop);
    });

    test('late open after next does not stop the new track', () async {
      final gate = Completer<void>();
      backend.openGates['https://example.test/a.mp3'] = gate;
      final playing = player.playQueue([_track('a'), _track('b')], 0);
      await untilOpened('https://example.test/a.mp3');
      await player.next();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'b');
      final stopsBefore = backend.stops;
      gate.complete();
      await playing;
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'b');
      expect(backend.plays, 1);
      expect(backend.stops, stopsBefore);
    });

    test('identity closing during open refuses play press', () async {
      final gate = Completer<void>();
      backend.openGates['https://example.test/x.mp3'] = gate;
      final playing = player.playQueue([_track('x', unknown: true)], 0);
      await untilOpened('https://example.test/x.mp3');
      manager.identity = false;
      gate.complete();
      await playing;
      expect(backend.plays, 0);
      expect(player.current, isNull);
      expect(player.state, EchoPlaybackState.idle);
      expect(player.hiddenCount, 1);
    });

    test('unplayable flip during open refuses the play press', () async {
      final gate = Completer<void>();
      backend.openGates['https://example.test/a.mp3'] = gate;
      final playing = player.playQueue([_track('a')], 0);
      await untilOpened('https://example.test/a.mp3');
      // Profile switch / extension stop under the open.
      manager.playable = false;
      gate.complete();
      await playing;
      expect(backend.plays, 0);
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
    });

    test('pause-cancel during open, late land stays silent, '
        'resume resolves fresh', () async {
      final gate = Completer<void>();
      backend.openGates['https://example.test/a.mp3'] = gate;
      final playing = player.playQueue([_track('a')], 0);
      await untilOpened('https://example.test/a.mp3');
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      gate.complete();
      await playing;
      expect(backend.plays, 0);
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.plays, 1);
    });

    test('hung stop publishes idle at once and is bounded', () async {
      player.dispose();
      player = makePlayer(stopTimeout: const Duration(milliseconds: 50));
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.playing);
      final gate = Completer<void>();
      backend.stopGate = gate;
      final stopping = player.stop();
      // Clean state is synchronous: no old metadata waits on
      // the hung native stop.
      expect(player.state, EchoPlaybackState.idle);
      expect(player.current, isNull);
      await stopping;
      gate.complete();
    });

    test('a stale rate landing re-asserts the newest intent '
        'on the backend (reverse completion)', () async {
      await player.playQueue([_track('a')], 0);
      final g1 = Completer<void>();
      final g2 = Completer<void>();
      backend.rateGates.addAll([g1, g2]);
      final f1 = player.setRate(1.5);
      final f2 = player.setRate(2.0);
      // The pending intent is visible at once, before any
      // backend call settles.
      expect(player.rate, 2.0);
      g2.complete();
      expect(await f2, isTrue);
      expect(player.rate, 2.0);
      expect(backend.rates.last, 2.0);
      // The older call lands last on the backend: the
      // newest intent must be re-asserted after it, so the
      // backend's final rate is the intent, not the stale
      // landing.
      g1.complete();
      expect(await f1, isFalse);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(player.rate, 2.0);
      expect(backend.rates, [2.0, 1.5, 2.0]);
      expect(backend.rates.last, player.rate);
    });

    test('rapid cycleRate taps coalesce to the final rate', () async {
      await player.playQueue([_track('a')], 0);
      final results = await Future.wait([
        player.cycleRate(),
        player.cycleRate(),
        player.cycleRate(),
      ]);
      expect(results, [isTrue, isTrue, isTrue]);
      expect(player.rate, 1.75);
      expect(backend.rates, [1.75]);
    });

    test('a stale seek landing re-asserts the newest target '
        'on the backend (reverse completion)', () async {
      await player.playQueue([_track('a')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      await Future<void>.delayed(Duration.zero);
      final g1 = Completer<void>();
      final g2 = Completer<void>();
      backend.seekGates.addAll([g1, g2]);
      final s1 = player.seek(const Duration(seconds: 10));
      final s2 = player.seek(const Duration(seconds: 50));
      g2.complete();
      await s2;
      expect(player.position, const Duration(seconds: 50));
      expect(backend.seeks.last, const Duration(seconds: 50));
      // Older seek lands last on the backend: newest target
      // is re-asserted after it.
      g1.complete();
      await s1;
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(player.position, const Duration(seconds: 50));
      expect(backend.seeks, [
        const Duration(seconds: 50),
        const Duration(seconds: 10),
        const Duration(seconds: 50),
      ]);
      expect(backend.seeks.last, player.position);
    });

    test('quick seekBy presses accumulate', () async {
      await player.playQueue([_track('a')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      await Future<void>.delayed(Duration.zero);
      final g1 = Completer<void>();
      final g2 = Completer<void>();
      backend.seekGates.addAll([g1, g2]);
      final b1 = player.seekBy(const Duration(seconds: 10));
      final b2 = player.seekBy(const Duration(seconds: 10));
      g1.complete();
      g2.complete();
      await Future.wait([b1, b2]);
      expect(backend.seeks.last, const Duration(seconds: 20));
      expect(player.position, const Duration(seconds: 20));
    });

    test('jump from paused plays the chosen track (decided)',
        () async {
      await player.playQueue([_track('a'), _track('b')], 0);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      await player.jumpTo(1);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'b');
    });

    test('rate is a session preference: kept across in-session '
        'restore, 1x for a fresh player', () async {
      await player.setRate(1.5);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a')],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      expect(player.rate, 1.5);
      final fresh = makePlayer();
      expect(fresh.rate, 1.0);
      fresh.dispose();
    });

    test('hung resume play lands in error with backend stopped',
        () async {
      player.dispose();
      player = makePlayer(playTimeout: const Duration(milliseconds: 50));
      await player.playQueue([_track('a')], 0);
      await player.pause();
      backend.playGate = Completer<void>();
      await player.resume();
      expect(player.state, EchoPlaybackState.error);
      expect(backend.stops, greaterThanOrEqualTo(1));
    });
  });

  group('R79 re-review intent races', () {
    Future<void> flush() async {
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
    }

    test('slow cycleRate taps a frame apart accumulate from '
        'the pending intent', () async {
      await player.playQueue([_track('a')], 0);
      final g1 = Completer<void>();
      backend.rateGates.add(g1);
      final c1 = player.cycleRate();
      // Let the coalescing microtask fire and the backend
      // call go in flight: a realistic next tap arrives
      // after this, not inside the same microtask.
      await Future<void>.delayed(Duration.zero);
      expect(player.rate, 1.25);
      final c2 = player.cycleRate();
      await Future<void>.delayed(Duration.zero);
      // Accumulated from the pending 1.25, not re-read from
      // the confirmed 1.0.
      expect(player.rate, 1.5);
      expect(await c2, isTrue);
      expect(backend.rates.last, 1.5);
      // First tap's backend call lands last: re-assert.
      g1.complete();
      expect(await c1, isFalse);
      await flush();
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
    });

    test('seekBy accumulates while an older seek is still '
        'in flight after the newest settled', () async {
      await player.playQueue([_track('a')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      await Future<void>.delayed(Duration.zero);
      final g1 = Completer<void>();
      final g2 = Completer<void>();
      backend.seekGates.addAll([g1, g2]);
      final s1 = player.seek(const Duration(seconds: 10));
      final s2 = player.seek(const Duration(seconds: 50));
      g2.complete();
      await s2;
      expect(player.position, const Duration(seconds: 50));
      // Pending target stays alive (older seek in flight),
      // so +10 accumulates from 50, not from a cleared
      // pending or the stale position.
      await player.seekBy(const Duration(seconds: 10));
      expect(player.position, const Duration(seconds: 60));
      expect(backend.seeks.last, const Duration(seconds: 60));
      g1.complete();
      await s1;
      await flush();
      expect(player.position, const Duration(seconds: 60));
      expect(backend.seeks.last, const Duration(seconds: 60));
    });

    test('setRate while resolving is applied to the backend',
        () async {
      final gate = Completer<void>();
      backend.openGates['https://example.test/a.mp3'] = gate;
      final playing = player.playQueue([_track('a')], 0);
      await untilOpened('https://example.test/a.mp3');
      expect(player.state, EchoPlaybackState.resolving);
      expect(await player.setRate(1.5), isTrue);
      expect(backend.rates, contains(1.5));
      expect(player.rate, 1.5);
      gate.complete();
      await playing;
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
    });

    test('pause landing after resume re-asserts playing',
        () async {
      await player.playQueue([_track('a')], 0);
      final gate = Completer<void>();
      backend.pauseGates.add(gate);
      final pausing = player.pause();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.transportWantsPlaying, isFalse);
      // Resume while the pause is still in flight.
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.transportWantsPlaying, isTrue);
      final playsAfterResume = backend.plays;
      // Hung pause finally lands on the backend.
      gate.complete();
      await pausing;
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(backend.plays, greaterThan(playsAfterResume));
      expect(backend.events.last, 'play');
    });

    test('pause timeout after resume does not stop the '
        'resumed playback; its late landing re-asserts play',
        () async {
      player.dispose();
      player = makePlayer(playTimeout: const Duration(milliseconds: 50));
      await player.playQueue([_track('a')], 0);
      final gate = Completer<void>();
      backend.pauseGates.add(gate);
      final pausing = player.pause();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      final stopsAfterResume = backend.stops;
      // Pause caller times out: stale failure must not
      // stop, error or needs-resolve the newer intent.
      await pausing;
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(backend.stops, stopsAfterResume);
      // The raw pause lands after the timeout.
      gate.complete();
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.events.last, 'play');
      expect(backend.stops, stopsAfterResume);
    });

    test('pause failure after resume does not stop playback',
        () async {
      await player.playQueue([_track('a')], 0);
      final gate = Completer<void>();
      backend.pauseGates.add(gate);
      final pausing = player.pause();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      final stopsAfterResume = backend.stops;
      gate.completeError(StateError('pause failed'));
      await pausing;
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(backend.stops, stopsAfterResume);
      expect(backend.events.last, 'play');
    });

    test('pause during an in-flight resume is honoured',
        () async {
      await player.playQueue([_track('a')], 0);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      final gate = Completer<void>();
      backend.playGates.add(gate);
      final resuming = player.resume();
      await Future<void>.delayed(Duration.zero);
      // Published state is still paused, but the intent
      // wants playing — pause must not be lost.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.transportWantsPlaying, isTrue);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.transportWantsPlaying, isFalse);
      // Resume play lands after the pause.
      gate.complete();
      await resuming;
      await flush();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isFalse);
      expect(backend.events.last, 'pause');
    });

    // Drives a stale resume play landing while next() is
    // resolving: its settle issues the correction pause
    // that silences the old stream, gated by [pauseGate]
    // so the test decides how that correction ends.
    Future<({Completer<void> openGate, Future<void> nexting})>
    correctionPauseWhileResolving(Completer<void> pauseGate) async {
      await player.playQueue([_track('a'), _track('b')], 0);
      await player.pause();
      final resumeGate = Completer<void>();
      backend.playGates.add(resumeGate);
      final resuming = player.resume();
      await flush();
      expect(player.transportWantsPlaying, isTrue);
      backend.pauseGates.add(pauseGate);
      final openGate = Completer<void>();
      backend.openGates['https://example.test/b.mp3'] = openGate;
      final nexting = player.next();
      await untilOpened('https://example.test/b.mp3');
      expect(player.state, EchoPlaybackState.resolving);
      expect(player.current!.id, 'b');
      // The stale resume play lands over the resolving
      // track: the correction pause goes in flight.
      resumeGate.complete();
      await resuming;
      await flush();
      expect(player.state, EchoPlaybackState.resolving);
      expect(backend.events.last, 'play');
      return (openGate: openGate, nexting: nexting);
    }

    test('correction pause failure while resolving does not '
        'corrupt the resolving generation', () async {
      final pauseGate = Completer<void>();
      final drive = await correctionPauseWhileResolving(pauseGate);
      final stopsBefore = backend.stops;
      // The correction pause is refused while b resolves:
      // it is not the listener's pause intent, so it must
      // not pause, needs-resolve or stop this generation.
      pauseGate.completeError(StateError('pause failed'));
      await flush();
      expect(player.state, EchoPlaybackState.resolving);
      expect(player.transportWantsPlaying, isTrue);
      expect(player.needsResolve, isFalse);
      expect(backend.stops, stopsBefore);
      drive.openGate.complete();
      await drive.nexting;
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.transportWantsPlaying, isTrue);
      expect(player.needsResolve, isFalse);
      expect(backend.events.last, 'play');
      await player.seek(const Duration(seconds: 30));
      expect(player.position, const Duration(seconds: 30));
      expect(backend.seeks.last, const Duration(seconds: 30));
    });

    test('correction pause timeout while resolving does not '
        'corrupt the resolving generation; its late landing '
        're-asserts play', () async {
      player.dispose();
      player = makePlayer(playTimeout: const Duration(milliseconds: 50));
      final pauseGate = Completer<void>();
      final drive = await correctionPauseWhileResolving(pauseGate);
      final stopsBefore = backend.stops;
      // The correction pause caller times out while b is
      // still resolving: no pause-failure state may land
      // on this generation.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(player.state, EchoPlaybackState.resolving);
      expect(player.transportWantsPlaying, isTrue);
      expect(player.needsResolve, isFalse);
      expect(backend.stops, stopsBefore);
      drive.openGate.complete();
      await drive.nexting;
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.transportWantsPlaying, isTrue);
      expect(player.needsResolve, isFalse);
      expect(backend.events.last, 'play');
      // The raw correction pause lands after the fresh
      // play press: its settle re-asserts playing, so the
      // backend ends playing, never silently paused under
      // a playing surface.
      pauseGate.complete();
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.transportWantsPlaying, isTrue);
      expect(player.needsResolve, isFalse);
      expect(backend.events.last, 'play');
      await player.seek(const Duration(seconds: 30));
      expect(player.position, const Duration(seconds: 30));
      expect(backend.seeks.last, const Duration(seconds: 30));
    });

    test('toggle is consistent during in-flight transport',
        () async {
      await player.playQueue([_track('a')], 0);
      // Toggle during in-flight pause resumes.
      final pauseGate = Completer<void>();
      backend.pauseGates.add(pauseGate);
      final pausing = player.pause();
      expect(player.transportWantsPlaying, isFalse);
      await player.toggle();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.transportWantsPlaying, isTrue);
      pauseGate.complete();
      await pausing;
      await flush();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.events.last, 'play');
      // Toggle during in-flight resume pauses.
      await player.pause();
      final playGate = Completer<void>();
      backend.playGates.add(playGate);
      final resuming = player.resume();
      await Future<void>.delayed(Duration.zero);
      expect(player.transportWantsPlaying, isTrue);
      final toggling = player.toggle();
      expect(player.transportWantsPlaying, isFalse);
      playGate.complete();
      await Future.wait([resuming, toggling]);
      await flush();
      expect(player.state, EchoPlaybackState.paused);
      expect(backend.events.last, 'pause');
    });
  });
}
