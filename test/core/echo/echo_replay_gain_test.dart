// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
// Echo replay gain: opt-in, downward-only loudness
// normalization from extension gain metadata. Fixtures
// only; no extension code runs, and only the bool choice
// is ever stored.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_replay_gain.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(String id, {double? gainDb}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  replayGainDb: gainDb,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager() : super(dio: Dio(), androidSupported: false);

  @override
  bool get nsfwAllowed => true;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId,
      {String? viewerIdentity}) => true;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
  }) async => [EchoStream(url: 'https://example.test/${track.id}.mp3')];
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  final List<double> volumes = [];
  var plays = 0;
  var stops = 0;
  var disposed = false;
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async => opened.add(stream.url);
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async => stops++;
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
    disposed = true;
  }
}

class _FakeReplayGainStore implements EchoReplayGainPersistence {
  _FakeReplayGainStore({this.identityValue});

  String? identityValue;
  bool incognito = false;
  final Map<String, bool> stored = {};

  @override
  String? get identity => identityValue;
  @override
  bool get incognitoOn => incognito;
  @override
  bool read() => incognito ? false : (stored[identityValue] ?? false);
  @override
  Future<bool> write(bool enabled, {required String identity}) async {
    if (incognito || identity != identityValue) return false;
    stored[identity] = enabled;
    return true;
  }
}

Future<void> _settle([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

Future<void> _waitFor(bool Function() condition, String what) async {
  for (var i = 0; i < 150; i++) {
    if (condition()) return;
    await _settle(20);
  }
  fail('timed out waiting for $what');
}

void main() {
  group('echo replay gain seam', () {
    test('sanitize accepts only finite in-range numbers', () {
      expect(echoSanitizeReplayGainDb(-6), -6.0);
      expect(echoSanitizeReplayGainDb(0), 0.0);
      expect(echoSanitizeReplayGainDb(-24), -24.0);
      expect(echoSanitizeReplayGainDb(12), 12.0);
      expect(echoSanitizeReplayGainDb(-24.1), isNull);
      expect(echoSanitizeReplayGainDb(12.1), isNull);
      expect(echoSanitizeReplayGainDb('-6'), isNull);
      expect(echoSanitizeReplayGainDb(true), isNull);
      expect(echoSanitizeReplayGainDb(null), isNull);
      expect(echoSanitizeReplayGainDb(double.nan), isNull);
      expect(echoSanitizeReplayGainDb(double.infinity), isNull);
      expect(
        echoSanitizeReplayGainDb(double.negativeInfinity),
        isNull,
      );
      expect(echoSanitizeReplayGain(true), isTrue);
      expect(echoSanitizeReplayGain(1), isFalse);
      expect(echoSanitizeReplayGain('true'), isFalse);
    });

    test('factor: downward only, clamped, absent is 1.0', () {
      expect(echoReplayGainFactor(null), 1.0);
      expect(echoReplayGainFactor(double.nan), 1.0);
      expect(echoReplayGainFactor(0), 1.0);
      // Positive gain never boosts above full volume.
      expect(echoReplayGainFactor(6), 1.0);
      expect(echoReplayGainFactor(12), 1.0);
      expect(echoReplayGainFactor(-6), closeTo(0.5012, 0.001));
      expect(echoReplayGainFactor(-12), closeTo(0.2512, 0.001));
      // -24 dB would be ~0.063; the floor is 0.1.
      expect(echoReplayGainFactor(-24), 0.1);
    });

    test('entry mapping and stored round-trip keep gain', () {
      final tracks = mapEchoTracks(
        [
          {
            'id': 'a',
            'title': 'A',
            'replayGainDb': -6,
            'track': {'id': 'a', 'replayGainDb': 99},
          },
          {'id': 'b', 'title': 'B', 'loudnessDb': -3.5, 'track': {}},
          {
            'id': 'c',
            'title': 'C',
            'replayGainDb': 'loud',
            'loudnessDb': -2,
            'track': {},
          },
          {'id': 'd', 'title': 'D', 'track': {}},
        ],
        extensionKey: 'repo@alpha',
      );
      expect(tracks.map((t) => t.replayGainDb), [-6.0, -3.5, -2.0, null]);
      // trackJson stays opaque and verbatim.
      expect(tracks.first.trackJson['replayGainDb'], 99);
      final restored = echoTrackFromStored(
        echoTrackToStored(tracks.first),
      );
      expect(restored?.replayGainDb, -6.0);
      final hostile = echoTrackFromStored({
        ...?echoTrackToStored(tracks.first),
        'replayGainDb': 'boom',
      });
      expect(hostile?.replayGainDb, isNull);
    });
  });

  group('echo replay gain store', () {
    test('hive store: identity, incognito, sanitize', () async {
      final dir = await Directory.systemTemp.createTemp('echo-rg');
      addTearDown(() async {
        await Hive.deleteFromDisk();
        await dir.delete(recursive: true);
      });
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
      var identity = 'owner:default';
      var incognito = false;
      final store = EchoReplayGainStore(
        currentIdentity: () => identity,
        incognito: () => incognito,
      );
      expect(store.read(), isFalse);
      expect(await store.write(true, identity: identity), isTrue);
      expect(store.read(), isTrue);
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      expect(box.get('__echo_replay_gain__:owner:default'), isTrue);
      identity = 'owner:kids';
      expect(
        await store.write(false, identity: 'owner:default'),
        isFalse,
      );
      expect(store.read(), isFalse);
      await box.put('__echo_replay_gain__:owner:kids', 'yes');
      expect(store.read(), isFalse);
      identity = 'owner:default';
      incognito = true;
      expect(store.read(), isFalse);
      expect(await store.write(false, identity: identity), isFalse);
      incognito = false;
      expect(store.read(), isTrue);
    });
  });

  group('echo player replay gain', () {
    late _FakeManager manager;
    late _FakeBackend primary;
    late List<_FakeBackend> secondaries;
    late EchoPlayer player;

    EchoPlayer makePlayer({_FakeReplayGainStore? store}) => EchoPlayer(
      manager: manager,
      backend: primary,
      replayGainStore: store,
      crossfadeBackendFactory: () {
        final backend = _FakeBackend();
        secondaries.add(backend);
        return backend;
      },
    );

    setUp(() {
      manager = _FakeManager();
      primary = _FakeBackend();
      secondaries = [];
      player = makePlayer();
    });
    tearDown(() => player.dispose());

    test('default off: gain metadata never touches volume', () async {
      expect(player.replayGain, isFalse);
      await player.playQueue([_track('a', gainDb: -12)], 0);
      await _settle();
      expect(player.isPlaying, isTrue);
      expect(primary.volumes, isEmpty);
    });

    test('on: factor at start, absent next restores 1.0', () async {
      await player.setReplayGain(true);
      await player.playQueue(
        [_track('a', gainDb: -6), _track('b'), _track('c', gainDb: 6)],
        0,
      );
      expect(primary.volumes, [closeTo(0.5012, 0.001)]);
      await player.next();
      expect(player.current?.id, 'b');
      expect(primary.volumes.last, 1.0);
      await player.next();
      // Positive gain is capped: no boost call above 1.0.
      expect(player.current?.id, 'c');
      expect(primary.volumes.every((v) => v <= 1.0), isTrue);
      expect(primary.volumes.last, 1.0);
    });

    test('toggle mid-track applies and restores live', () async {
      await player.playQueue([_track('a', gainDb: -12)], 0);
      expect(primary.volumes, isEmpty);
      await player.setReplayGain(true);
      expect(primary.volumes, [closeTo(0.2512, 0.001)]);
      await player.setReplayGain(false);
      expect(primary.volumes.last, 1.0);
    });

    test('choice persists; incognito session-only', () async {
      final store = _FakeReplayGainStore(
        identityValue: 'owner:default',
      );
      player.dispose();
      player = makePlayer(store: store);
      await player.setReplayGain(true);
      expect(store.stored['owner:default'], isTrue);
      store.incognito = true;
      await player.setReplayGain(false);
      expect(player.replayGain, isFalse);
      expect(store.stored['owner:default'], isTrue);
      // A fresh player under the stored identity loads it;
      // under another identity it stays off.
      player.dispose();
      primary = _FakeBackend();
      player = makePlayer(store: store);
      expect(player.replayGain, isFalse, reason: 'incognito reads none');
      store.incognito = false;
      await player.playQueue([_track('a', gainDb: -6)], 0);
      expect(player.replayGain, isTrue);
      expect(primary.volumes, [closeTo(0.5012, 0.001)]);
    });

    test('crossfade ramps between bases and lands on next base',
        () async {
      await player.setReplayGain(true);
      await player.setCrossfadeSeconds(3);
      await player.playQueue(
        [_track('a', gainDb: -6), _track('b', gainDb: -12)],
        0,
      );
      expect(primary.volumes, [closeTo(0.5012, 0.001)]);
      primary.durationCtrl.add(const Duration(seconds: 20));
      await _settle(0);
      primary.positionCtrl.add(const Duration(milliseconds: 19400));
      await _settle(0);
      await _waitFor(
        () => secondaries.isNotEmpty && secondaries.single.plays == 1,
        'secondary play',
      );
      final secondary = secondaries.single;
      await _waitFor(() => player.index == 1, 'swap to b');
      // Incoming lands on its own base, never 1.0; outgoing
      // ramp never exceeded its base.
      expect(secondary.volumes.last, closeTo(0.2512, 0.001));
      expect(
        primary.volumes.every((v) => v <= 0.5012 + 0.001),
        isTrue,
      );
      expect(
        secondary.volumes.every((v) => v <= 0.2512 + 0.001),
        isTrue,
      );
    });

    test('crossfade abort restores primary base, not 1.0', () async {
      await player.setReplayGain(true);
      await player.setCrossfadeSeconds(3);
      await player.playQueue(
        [_track('a', gainDb: -6), _track('b', gainDb: -12)],
        0,
      );
      primary.durationCtrl.add(const Duration(seconds: 20));
      await _settle(0);
      primary.positionCtrl.add(const Duration(milliseconds: 19400));
      await _settle(0);
      await _waitFor(
        () => primary.volumes.length > 1,
        'ramp start',
      );
      await player.pause();
      await _settle(100);
      expect(player.index, 0);
      expect(primary.volumes.last, closeTo(0.5012, 0.001));
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });

    test('gapless preload lands base before swap; next restores',
        () async {
      await player.setReplayGain(true);
      await player.setGapless(true);
      await player.playQueue(
        [_track('a'), _track('b', gainDb: -6), _track('c')],
        0,
      );
      expect(primary.volumes, isEmpty);
      primary.durationCtrl.add(const Duration(seconds: 60));
      await _settle(0);
      primary.positionCtrl.add(const Duration(seconds: 45));
      await _settle(0);
      await _waitFor(() => player.gaplessArmed, 'gapless armed');
      final secondary = secondaries.single;
      expect(secondary.volumes, [closeTo(0.5012, 0.001)]);
      expect(secondary.plays, 0);
      primary.completedCtrl.add(true);
      await _waitFor(() => player.index == 1, 'gapless swap');
      expect(player.current?.id, 'b');
      expect(secondary.volumes.last, closeTo(0.5012, 0.001));
      // Manual next onto a track without metadata restores
      // exactly 1.0 on the swapped-in backend.
      await player.next();
      expect(player.current?.id, 'c');
      expect(secondary.volumes.last, 1.0);
    });

    test('toggling during gapless preload aborts it safely',
        () async {
      await player.setGapless(true);
      await player.playQueue(
        [_track('a', gainDb: -6), _track('b', gainDb: -12)],
        0,
      );
      primary.durationCtrl.add(const Duration(seconds: 60));
      await _settle(0);
      primary.positionCtrl.add(const Duration(seconds: 45));
      await _settle(0);
      await _waitFor(() => player.gaplessArmed, 'gapless armed');
      await player.setReplayGain(true);
      await _settle(100);
      expect(player.gaplessArmed, isFalse);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
      expect(primary.volumes.last, closeTo(0.5012, 0.001));
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });
  });
}
