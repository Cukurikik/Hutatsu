// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
// Echo gapless: opt-in preload of the next track on a
// second backend inside the preload window, swap with
// only a play press at completion, fail-closed abort.
// Fixtures only; no extension code runs, and only the
// bool is ever stored.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_crossfade.dart';
import 'package:hutatsu/core/echo/echo_gapless.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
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
  final Set<String> failResolveOnceIds = {};

  @override
  bool get nsfwAllowed => nsfw;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId,
      {String? viewerIdentity}) =>
      playable && (!track.isExplicit || nsfw);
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

class _FakeGaplessStore implements EchoGaplessPersistence {
  _FakeGaplessStore({this.identityValue});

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

class _FakeCrossfadeStore implements EchoCrossfadePersistence {
  _FakeCrossfadeStore({this.identityValue});

  String? identityValue;
  final Map<String, int> stored = {};

  @override
  String? get identity => identityValue;
  @override
  bool get incognitoOn => false;
  @override
  int read() => stored[identityValue] ?? 0;
  @override
  Future<bool> write(int seconds, {required String identity}) async {
    if (identity != identityValue) return false;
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
  group('echo gapless seam', () {
    test('sanitize only accepts exact true', () {
      expect(echoSanitizeGapless(true), isTrue);
      expect(echoSanitizeGapless(false), isFalse);
      expect(echoSanitizeGapless(1), isFalse);
      expect(echoSanitizeGapless('true'), isFalse);
      expect(echoSanitizeGapless(null), isFalse);
    });

    EchoGaplessPlan? plan({
      bool enabled = true,
      int crossfade = 0,
      bool playing = true,
      Duration position = const Duration(seconds: 45),
      Duration duration = const Duration(seconds: 60),
      double rate = 1.0,
      bool sleepEnd = false,
      EchoRepeatMode repeat = EchoRepeatMode.off,
      bool shuffle = false,
      int index = 0,
      int queueLength = 2,
      bool nextGated = false,
      bool nextPlayable = true,
    }) => echoGaplessPlan(
      enabled: enabled,
      crossfadeSeconds: crossfade,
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
      expect(plan(enabled: false), isNull);
      // An armed crossfade already preloads and overlaps.
      expect(plan(crossfade: 3), isNull);
      expect(plan(playing: false), isNull);
      expect(plan(sleepEnd: true), isNull);
      expect(plan(repeat: EchoRepeatMode.one), isNull);
      // Remaining 25s: outside the 20s window at 1x, inside
      // at 2x because position advances twice as fast.
      expect(
        plan(position: const Duration(seconds: 35)),
        isNull,
      );
      expect(
        plan(position: const Duration(seconds: 35), rate: 2.0),
        isNotNull,
      );
      expect(plan(duration: Duration.zero), isNull);
      expect(
        plan(position: const Duration(seconds: 60)),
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

  group('echo gapless store', () {
    test('hive store: identity, incognito, sanitize', () async {
      final dir = await Directory.systemTemp.createTemp('echo-gap');
      addTearDown(() async {
        await Hive.deleteFromDisk();
        await dir.delete(recursive: true);
      });
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
      var identity = 'owner:default';
      var incognito = false;
      final store = EchoGaplessStore(
        currentIdentity: () => identity,
        incognito: () => incognito,
      );
      expect(store.read(), isFalse);
      expect(await store.write(true, identity: identity), isTrue);
      expect(store.read(), isTrue);
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      expect(box.get('__echo_gapless__:owner:default'), isTrue);
      identity = 'owner:kids';
      expect(
        await store.write(false, identity: 'owner:default'),
        isFalse,
      );
      expect(store.read(), isFalse);
      await box.put('__echo_gapless__:owner:kids', 'yes');
      expect(store.read(), isFalse);
      await box.put('__echo_gapless__:owner:kids', 1);
      expect(store.read(), isFalse);
      identity = 'owner:default';
      incognito = true;
      expect(store.read(), isFalse);
      expect(await store.write(false, identity: identity), isFalse);
      incognito = false;
      expect(store.read(), isTrue);
    });
  });

  group('echo player gapless', () {
    late _FakeManager manager;
    late _FakeBackend primary;
    late List<_FakeBackend> secondaries;
    late List<String> started;
    late EchoPlayer player;

    EchoPlayer makePlayer({
      _FakeGaplessStore? store,
      _FakeCrossfadeStore? crossfadeStore,
    }) => EchoPlayer(
      manager: manager,
      backend: primary,
      gaplessStore: store,
      crossfadeStore: crossfadeStore,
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

    /// Plays a->b and ticks position into the preload
    /// window (duration 60s, position 45s, 15s left).
    Future<void> playIntoWindow() async {
      await player.playQueue([_track('a'), _track('b')], 0);
      primary.durationCtrl.add(const Duration(seconds: 60));
      await _settle(0);
      primary.positionCtrl.add(const Duration(seconds: 45));
      await _settle(0);
    }

    test('default off: no second backend, no preload', () async {
      expect(player.gapless, isFalse);
      await playIntoWindow();
      await _settle(300);
      expect(secondaries, isEmpty);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
    });

    test(
      'choice persists; incognito session-only; mutual exclusion',
      () async {
        final store = _FakeGaplessStore(
          identityValue: 'owner:default',
        );
        final xfStore = _FakeCrossfadeStore(
          identityValue: 'owner:default',
        );
        player.dispose();
        player = makePlayer(store: store, crossfadeStore: xfStore);
        await player.setCrossfadeSeconds(5);
        expect(player.crossfadeSeconds, 5);
        // Arming gapless disarms crossfade, persisted both.
        await player.setGapless(true);
        expect(player.gapless, isTrue);
        expect(player.crossfadeSeconds, 0);
        expect(store.stored['owner:default'], isTrue);
        expect(xfStore.stored['owner:default'], 0);
        // Arming crossfade disarms gapless, persisted both.
        await player.setCrossfadeSeconds(3);
        expect(player.crossfadeSeconds, 3);
        expect(player.gapless, isFalse);
        expect(store.stored['owner:default'], isFalse);
        store.incognito = true;
        await player.setGapless(true);
        expect(player.gapless, isTrue);
        expect(store.stored['owner:default'], isFalse);
      },
    );

    test(
      'preload arms paused, completion swaps with no re-resolve',
      () async {
        await player.setGapless(true);
        await playIntoWindow();
        await _waitFor(() => player.gaplessArmed, 'preload armed');
        final secondary = secondaries.single;
        expect(secondary.opened.single, contains('/b.mp3'));
        // Armed but silent: no play, no volume touched.
        expect(secondary.plays, 0);
        expect(secondary.volumes, isEmpty);
        expect(primary.volumes, isEmpty);
        expect(player.index, 0);
        // a resolved at play, b resolved at preload.
        expect(manager.resolveCalls, 2);
        secondary.durationCtrl.add(const Duration(seconds: 30));
        await _settle(0);
        primary.completedCtrl.add(true);
        await _waitFor(() => player.index == 1, 'swap to b');
        expect(player.current?.id, 'b');
        expect(player.isPlaying, isTrue);
        expect(started, ['a', 'b']);
        expect(secondary.plays, 1);
        // The transition itself resolved nothing.
        expect(manager.resolveCalls, 2);
        expect(player.duration, const Duration(seconds: 30));
        await _waitFor(() => primary.disposed, 'primary dispose');
        // A late completed from the old primary must not
        // advance the new track.
        primary.completedCtrl.add(true);
        await _settle(100);
        expect(player.index, 1);
      },
    );

    test('pause aborts the armed preload', () async {
      await player.setGapless(true);
      await playIntoWindow();
      await _waitFor(() => player.gaplessArmed, 'preload armed');
      await player.pause();
      await _settle(100);
      expect(player.index, 0);
      expect(player.state, EchoPlaybackState.paused);
      expect(secondaries.single.plays, 0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
      await _waitFor(
        () => secondaries.single.disposed,
        'secondary dispose',
      );
    });

    test('failed resolve falls back to normal advance', () async {
      manager.failResolveOnceIds.add('b');
      await player.setGapless(true);
      await playIntoWindow();
      await _settle(200);
      expect(secondaries, isEmpty);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
      primary.completedCtrl.add(true);
      await _waitFor(() => player.index == 1, 'advance to b');
      expect(player.isPlaying, isTrue);
      expect(started, ['a', 'b']);
    });

    test('sleep end-of-track and repeat-one never preload', () async {
      await player.setGapless(true);
      player.setSleepAtEndOfTrack();
      await playIntoWindow();
      await _settle(200);
      expect(secondaries, isEmpty);

      player.dispose();
      primary = _FakeBackend();
      secondaries = [];
      player = makePlayer();
      await player.setGapless(true);
      player.setRepeat(EchoRepeatMode.one);
      await playIntoWindow();
      await _settle(200);
      expect(secondaries, isEmpty);
    });

    test('manual next cancels preload and is instant', () async {
      await player.setGapless(true);
      await playIntoWindow();
      await _waitFor(() => player.gaplessArmed, 'preload armed');
      await player.next();
      expect(player.index, 1);
      expect(player.isPlaying, isTrue);
      expect(primary.opened.last, contains('/b.mp3'));
      expect(secondaries.single.plays, 0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });

    test('setting off mid-preload aborts safely', () async {
      await player.setGapless(true);
      await playIntoWindow();
      await _waitFor(() => player.gaplessArmed, 'preload armed');
      await player.setGapless(false);
      await _settle(100);
      expect(player.index, 0);
      expect(player.isPlaying, isTrue);
      expect(secondaries.single.plays, 0);
      expect(secondaries.single.stops, greaterThanOrEqualTo(1));
    });

    test('repeat-all wrap preloads the first track', () async {
      await player.setGapless(true);
      player.setRepeat(EchoRepeatMode.all);
      await player.playQueue([_track('a'), _track('b')], 1);
      primary.durationCtrl.add(const Duration(seconds: 60));
      await _settle(0);
      primary.positionCtrl.add(const Duration(seconds: 45));
      await _waitFor(() => player.gaplessArmed, 'wrap armed');
      expect(secondaries.single.opened.single, contains('/a.mp3'));
      primary.completedCtrl.add(true);
      await _waitFor(() => player.index == 0, 'wrap swap');
      expect(player.current?.id, 'a');
      expect(started, ['b', 'a']);
    });
  });
}
