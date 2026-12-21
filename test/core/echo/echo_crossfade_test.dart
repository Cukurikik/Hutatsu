// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
// Echo crossfade: opt-in overlap of the outgoing and
// incoming track on a second backend, equal-power volume
// ramp, fail-closed abort. Fixtures only; no extension
// code runs, and only the seconds number is ever stored.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_crossfade.dart';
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
  final Set<String> failResolveOnceIds = {};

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
    if (failResolveOnceIds.remove(track.id)) {
      throw StateError('resolve failed');
    }
    return [EchoStream(url: 'https://example.test/${track.id}.mp3')];
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  final List<double> volumes = [];
  final List<double> rates = [];
  final List<String> eqChains = [];
  var plays = 0;
  var pauses = 0;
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
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async => rates.add(rate);
  @override
  Future<void> setEqChain(String chain) async => eqChains.add(chain);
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
    // Controllers stay open so a test can emit a late event
    // from a disposed backend and prove it is ignored.
    disposed = true;
  }
}

class _FakeCrossfadeStore implements EchoCrossfadePersistence {
  _FakeCrossfadeStore({this.identityValue});

  String? identityValue;
  bool incognito = false;
  final Map<String, int> stored = {};

  @override
  String? get identity => identityValue;
  @override
  bool get incognitoOn => incognito;
  @override
  int read() => incognito ? 0 : (stored[identityValue] ?? 0);
  @override
  Future<bool> write(int seconds, {required String identity}) async {
    if (incognito || identity != identityValue) return false;
    stored[identity] = seconds;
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
  group('echo crossfade seam', () {
    test('sanitize only accepts exact closed-set ints', () {
      expect(echoSanitizeCrossfadeSeconds(0), 0);
      expect(echoSanitizeCrossfadeSeconds(3), 3);
      expect(echoSanitizeCrossfadeSeconds(12), 12);
      expect(echoSanitizeCrossfadeSeconds(4), 0);
      expect(echoSanitizeCrossfadeSeconds(3.0), 0);
      expect(echoSanitizeCrossfadeSeconds('5'), 0);
      expect(echoSanitizeCrossfadeSeconds(-3), 0);
      expect(echoSanitizeCrossfadeSeconds(null), 0);
    });

    test('gains are equal-power with exact ends', () {
      final start = echoCrossfadeGains(0);
      expect(start.out, 1.0);
      expect(start.into, 0.0);
      final end = echoCrossfadeGains(1);
      expect(end.out, 0.0);
      expect(end.into, 1.0);
      final mid = echoCrossfadeGains(0.5);
      expect(mid.out, closeTo(sqrt(0.5), 1e-9));
      expect(mid.into, closeTo(sqrt(0.5), 1e-9));
      for (final p in [0.1, 0.25, 0.7, 0.9]) {
        final g = echoCrossfadeGains(p);
        expect(g.out * g.out + g.into * g.into, closeTo(1, 1e-9));
      }
      expect(echoCrossfadeGains(-1).out, 1.0);
      expect(echoCrossfadeGains(2).into, 1.0);
    });

    EchoCrossfadePlan? plan({
      int fade = 3,
      bool playing = true,
      Duration position = const Duration(seconds: 18),
      Duration duration = const Duration(seconds: 20),
      double rate = 1.0,
      bool sleepEnd = false,
      EchoRepeatMode repeat = EchoRepeatMode.off,
      bool shuffle = false,
      int index = 0,
      int queueLength = 2,
      bool nextGated = false,
      bool nextPlayable = true,
    }) => echoCrossfadePlan(
      fadeSeconds: fade,
      playing: playing,
      position: position,
      duration: duration,
      rate: rate,
      sleepAtEndOfTrack: sleepEnd,
      repeat: repeat,
      shuffle: shuffle,
      index: index,
      queueLength: queueLength,
      nextGated: nextGated,
      nextPlayable: nextPlayable,
    );

    test('plan eligibility: window, rate, wrap, gates', () {
      expect(plan()?.nextIndex, 1);
      expect(plan(fade: 0), isNull);
      expect(plan(playing: false), isNull);
      expect(plan(sleepEnd: true), isNull);
      expect(plan(repeat: EchoRepeatMode.one), isNull);
      // Remaining 5s: outside a 3s window at 1x, inside at
      // 2x because position advances twice as fast.
      expect(
        plan(position: const Duration(seconds: 15)),
        isNull,
      );
      expect(
        plan(position: const Duration(seconds: 15), rate: 2.0),
        isNotNull,
      );
      // Duration must exceed twice the fade.
      expect(
        plan(
          position: const Duration(seconds: 5),
          duration: const Duration(seconds: 6),
        ),
        isNull,
      );
      // Wrap only repeat-all without shuffle.
      expect(
        plan(index: 1, repeat: EchoRepeatMode.all)?.nextIndex,
        0,
      );
      expect(
        plan(index: 1, repeat: EchoRepeatMode.all, shuffle: true),
        isNull,
      );
      expect(plan(index: 1), isNull);
      expect(plan(nextGated: true), isNull);
      expect(plan(nextPlayable: false), isNull);
    });
  });

  group('echo crossfade store', () {
    test('hive store: identity, incognito, sanitize', () async {
      final dir = await Directory.systemTemp.createTemp('echo-xf');
      addTearDown(() async {
        await Hive.deleteFromDisk();
        await dir.delete(recursive: true);
      });
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
      var identity = 'owner:default';
      var incognito = false;
      final store = EchoCrossfadeStore(
        currentIdentity: () => identity,
        incognito: () => incognito,
      );
      expect(store.read(), 0);
      expect(await store.write(5, identity: identity), isTrue);
      expect(store.read(), 5);
      // Only the number is stored, under its own key.
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      expect(box.get('__echo_crossfade__:owner:default'), 5);
      // A write captured under the old identity is refused
      // after a switch; the new identity reads its own 0.
      identity = 'owner:kids';
      expect(
        await store.write(8, identity: 'owner:default'),
        isFalse,
      );
      expect(store.read(), 0);
      // Corrupt stored values sanitize to off.
      await box.put('__echo_crossfade__:owner:kids', 'loud');
      expect(store.read(), 0);
      await box.put('__echo_crossfade__:owner:kids', 8.0);
      expect(store.read(), 0);
      // Incognito neither reads nor writes.
      identity = 'owner:default';
      incognito = true;
      expect(store.read(), 0);
      expect(await store.write(3, identity: identity), isFalse);
      incognito = false;
      expect(store.read(), 5);
    });
  });

  group('echo player crossfade', () {
    late _FakeManager manager;
    late _FakeBackend primary;
    late List<_FakeBackend> secondaries;
    late List<String> started;
    late EchoPlayer player;

    EchoPlayer makePlayer({_FakeCrossfadeStore? store}) => EchoPlayer(
      manager: manager,
      backend: primary,
      crossfadeStore: store,
      crossfadeBackendFactory: () {
        final backend = _FakeBackend();
        secondaries.add(backend);
        return backend;
      },
      onTrackStarted: (track, _) => started.add(track.id),
    );

    setUp(() {
      manager = _FakeManager();
      primary = _FakeBackend();
      secondaries = [];
      started = [];
      player = makePlayer();
    });
    tearDown(() => player.dispose());

    /// Plays a->b and ticks position into the fade window
    /// with 0.6s of wall-clock ramp left (duration 20s,
    /// position 19.4s, fade 3s).
    Future<void> playIntoWindow() async {
      await player.playQueue([_track('a'), _track('b')], 0);
      primary.durationCtrl.add(const Duration(seconds: 20));
      await _settle(0);
      primary.positionCtrl.add(
        const Duration(milliseconds: 19400),
      );
      await _settle(0);
    }

    test('default off: no second backend, no volume calls',
        () async {
      expect(player.crossfadeSeconds, 0);
      await playIntoWindow();
      await _settle(300);
      expect(secondaries, isEmpty);
      expect(primary.volumes, isEmpty);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
    });

    test('choice persists per identity; incognito session-only',
        () async {
      final store = _FakeCrossfadeStore(
        identityValue: 'owner:default',
      );
      player.dispose();
      player = makePlayer(store: store);
      await player.setCrossfadeSeconds(5);
      expect(player.crossfadeSeconds, 5);
      expect(store.stored['owner:default'], 5);
      await player.setCrossfadeSeconds(4);
      expect(player.crossfadeSeconds, 0, reason: 'closed set');
      store.incognito = true;
      await player.setCrossfadeSeconds(8);
      expect(player.crossfadeSeconds, 8);
      expect(store.stored['owner:default'], 0);
    });

    test('overlap ramps both backends and swaps', () async {
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _waitFor(
        () => secondaries.isNotEmpty && secondaries.single.plays == 1,
        'secondary play',
      );
      final secondary = secondaries.single;
      expect(secondary.opened.single, contains('/b.mp3'));
      expect(secondary.volumes.first, 0.0);
      secondary.durationCtrl.add(const Duration(seconds: 30));
      secondary.positionCtrl.add(
        const Duration(milliseconds: 300),
      );
      await _waitFor(() => player.index == 1, 'swap to b');
      expect(player.current?.id, 'b');
      expect(player.isPlaying, isTrue);
      expect(started, ['a', 'b']);
      expect(secondary.volumes.last, 1.0);
      // Primary ramped down through equal-power values.
      expect(primary.volumes, isNotEmpty);
      expect(primary.volumes.last, lessThan(0.5));
      expect(
        primary.volumes.any((v) => v > 0.5 && v < 0.95),
        isTrue,
      );
      expect(
        secondary.volumes.any((v) => v > 0.05 && v < 0.95),
        isTrue,
      );
      await _waitFor(() => primary.disposed, 'primary dispose');
      expect(primary.stops, greaterThanOrEqualTo(1));
      // Position/duration now honestly report the new track.
      expect(player.duration, const Duration(seconds: 30));
      // A late completed from the old primary must not
      // advance the new track.
      primary.completedCtrl.add(true);
      await _settle(100);
      expect(player.index, 1);
    });

    test('pause aborts: volume restored, secondary stopped',
        () async {
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _waitFor(
        () => primary.volumes.isNotEmpty,
        'ramp start',
      );
      await player.pause();
      await _settle(100);
      expect(player.index, 0);
      expect(player.state, EchoPlaybackState.paused);
      expect(primary.volumes.last, 1.0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
      await _waitFor(
        () => secondaries.single.disposed,
        'secondary dispose',
      );
    });

    test('identity gate close aborts the overlap', () async {
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _waitFor(
        () => primary.volumes.isNotEmpty,
        'ramp start',
      );
      manager.identity = false;
      manager.handleNsfwGateClosed();
      await _settle(100);
      expect(player.index, 0);
      expect(primary.volumes.last, 1.0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });

    test('profile switch aborts the overlap', () async {
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _waitFor(
        () => primary.volumes.isNotEmpty,
        'ramp start',
      );
      manager.handleProfileContextChanged();
      await _settle(100);
      expect(primary.volumes.last, 1.0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
      expect(player.state, EchoPlaybackState.idle);
    });

    test('failed resolve falls back to normal advance', () async {
      manager.failResolveOnceIds.add('b');
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _settle(200);
      expect(secondaries, isEmpty);
      expect(primary.volumes, isEmpty);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
      primary.completedCtrl.add(true);
      await _waitFor(() => player.index == 1, 'advance to b');
      expect(player.isPlaying, isTrue);
      expect(started, ['a', 'b']);
    });

    test('sleep end-of-track and repeat-one never crossfade',
        () async {
      await player.setCrossfadeSeconds(3);
      player.setSleepAtEndOfTrack();
      await playIntoWindow();
      await _settle(200);
      expect(secondaries, isEmpty);
      expect(primary.volumes, isEmpty);

      player.dispose();
      primary = _FakeBackend();
      secondaries = [];
      player = makePlayer();
      await player.setCrossfadeSeconds(3);
      player.setRepeat(EchoRepeatMode.one);
      await playIntoWindow();
      await _settle(200);
      expect(secondaries, isEmpty);
      expect(primary.volumes, isEmpty);
    });

    test('manual next cancels overlap and is instant', () async {
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _waitFor(
        () => primary.volumes.isNotEmpty,
        'ramp start',
      );
      await player.next();
      expect(player.index, 1);
      expect(player.isPlaying, isTrue);
      expect(primary.volumes.last, 1.0);
      expect(primary.opened.last, contains('/b.mp3'));
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });

    test('setting changed mid-ramp aborts safely', () async {
      await player.setCrossfadeSeconds(3);
      await playIntoWindow();
      await _waitFor(
        () => primary.volumes.isNotEmpty,
        'ramp start',
      );
      await player.setCrossfadeSeconds(0);
      await _settle(100);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
      expect(primary.volumes.last, 1.0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });
  });
}
