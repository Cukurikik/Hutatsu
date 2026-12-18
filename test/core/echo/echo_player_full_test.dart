// Ronde 79: full-player core — playback rate, clamped
// seek/seek-by, error retry with gates re-checked, and
// backend open/play timeouts. Fixtures only; no extension
// code runs and no stream URL is stored anywhere.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, {bool explicit = false}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  isExplicit: explicit,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager() : super(dio: Dio(), androidSupported: false);

  bool playable = true;
  bool nsfw = true;
  var resolveCalls = 0;
  var failResolves = 0;
  List<EchoStream>? streams;

  @override
  bool get nsfwAllowed => nsfw;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId) =>
      playable && (!track.isExplicit || nsfw);
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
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
  var plays = 0;
  var stops = 0;
  var failRate = false;
  var failSeek = false;
  Completer<void>? openGate;
  Completer<void>? playGate;
  final Set<String> hangOpenUrls = {};
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {
    opened.add(stream.url);
    if (hangOpenUrls.contains(stream.url)) {
      await Completer<void>().future;
    }
    await openGate?.future;
  }

  @override
  Future<void> play() async {
    await playGate?.future;
    plays++;
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> seek(Duration position) async {
    if (failSeek) throw StateError('seek failed');
    seeks.add(position);
  }

  @override
  Future<void> setRate(double rate) async {
    if (failRate) throw StateError('rate failed');
    rates.add(rate);
  }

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
  }) => EchoPlayer(
    manager: manager,
    backend: backend,
    openTimeout: openTimeout,
    playTimeout: playTimeout,
  );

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
}
