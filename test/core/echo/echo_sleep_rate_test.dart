// Echo lanjutan: sleep timer (timed + end-of-track) and
// per-account+profile persisted playback rate. Fixtures
// only; no extension code runs, no stream URL/header/title
// is stored by either feature.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_rate_store.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track(
  String id, {
  bool explicit = false,
  bool unknown = false,
  String extensionKey = 'repo@alpha',
}) => EchoTrack(
  extensionKey: extensionKey,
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
  Completer<void>? resolveGate;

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
    await resolveGate?.future;
    return [EchoStream(url: 'https://example.test/${track.id}.mp3')];
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  final List<double> rates = [];
  final List<Duration> seeks = [];
  var plays = 0;
  var pauses = 0;
  var stops = 0;
  var failRate = false;
  final List<double> rateAttempts = [];
  final Set<double> failRateValues = {};
  var emitZeroOnStop = false;
  Completer<void>? playGate;
  final List<Completer<void>> rateGates = [];
  final List<Completer<void>> seekGates = [];
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async => opened.add(stream.url);
  @override
  Future<void> play() async {
    await playGate?.future;
    plays++;
  }

  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async {
    stops++;
    // A native stop resets the position stream to 0.
    if (emitZeroOnStop) positionCtrl.add(Duration.zero);
  }

  @override
  Future<void> seek(Duration position) async {
    if (seekGates.isNotEmpty) await seekGates.removeAt(0).future;
    seeks.add(position);
  }
  @override
  Future<void> setRate(double rate) async {
    rateAttempts.add(rate);
    if (failRate || failRateValues.contains(rate)) {
      throw StateError('rate failed');
    }
    if (rateGates.isNotEmpty) await rateGates.removeAt(0).future;
    rates.add(rate);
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

/// In-memory rate persistence with the same contract as the
/// Hive store: identity-scoped, incognito refuses both ways.
class _FakeRateStore implements EchoRatePersistence {
  _FakeRateStore({this.identityValue, this.incognito = false});

  String? identityValue;
  bool incognito;
  final Map<String, double> stored = {};
  final List<String> writes = [];

  @override
  String? get identity => identityValue;
  @override
  bool get incognitoOn => incognito;
  @override
  double? read() {
    if (incognito) return null;
    final current = identityValue;
    if (current == null) return null;
    return echoSanitizeRate(stored[current]);
  }

  @override
  Future<bool> write(double rate, {required String identity}) async {
    if (incognito || identity != identityValue) return false;
    final sanitized = echoSanitizeRate(rate);
    if (sanitized == null) return false;
    stored[identity] = sanitized;
    writes.add('$identity=$sanitized');
    return true;
  }
}

void main() {
  late _FakeManager manager;
  late _FakeBackend backend;
  late EchoPlayer player;

  EchoPlayer makePlayer({
    EchoRatePersistence? rateStore,
    Duration playTimeout = const Duration(seconds: 15),
    Duration Function()? monotonicElapsed,
  }) => EchoPlayer(
    manager: manager,
    backend: backend,
    rateStore: rateStore,
    playTimeout: playTimeout,
    monotonicElapsed: monotonicElapsed,
  );

  Future<void> settle([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  setUp(() {
    manager = _FakeManager();
    backend = _FakeBackend();
    player = makePlayer();
  });
  tearDown(() => player.dispose());

  group('sleep timer timed', () {
    test('expiry pauses clean: queue/index/position kept, '
        'resume re-resolves and seeks back', () async {
      await player.playQueue([_track('a'), _track('b')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 42));
      await settle(0);
      expect(player.setSleepTimer(const Duration(milliseconds: 60)), isTrue);
      expect(player.sleepTimerActive, isTrue);
      expect(player.sleepTimerTotal, const Duration(milliseconds: 60));
      await settle(140);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.sleepTimerActive, isFalse);
      expect([for (final t in player.queue) t.id], ['a', 'b']);
      expect(player.index, 0);
      expect(player.position, const Duration(seconds: 42));
      expect(player.needsResolve, isTrue);
      expect(backend.stops, greaterThan(0));
      final resolvesBefore = manager.resolveCalls;
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(manager.resolveCalls, resolvesBefore + 1);
      expect(backend.seeks, [const Duration(seconds: 42)]);
      expect(player.position, const Duration(seconds: 42));
    });

    test('expiry while paused loaded still lands needs-resolve',
        () async {
      await player.playQueue([_track('a')], 0);
      backend.positionCtrl.add(const Duration(seconds: 10));
      await settle(0);
      await player.pause();
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, [const Duration(seconds: 10)]);
    });

    test('expiry while resolving cancels the resolve', () async {
      manager.resolveGate = Completer<void>();
      final playing = player.playQueue([_track('a')], 0);
      await settle(0);
      expect(player.state, EchoPlaybackState.resolving);
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      manager.resolveGate!.complete();
      await playing;
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(backend.plays, 0);
      expect(backend.opened, isEmpty);
    });

    test('expiry on idle/error just disarms, no resurrect', () async {
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.idle);
      expect(player.sleepTimerActive, isFalse);
      expect(backend.plays, 0);
      expect(backend.stops, 0);
    });

    test('user off, re-arm replaces, invalid refused', () async {
      await player.playQueue([_track('a')], 0);
      expect(player.setSleepTimer(Duration.zero), isFalse);
      expect(
        player.setSleepTimer(const Duration(hours: 13)),
        isFalse,
      );
      expect(player.sleepTimerActive, isFalse);
      player.setSleepTimer(const Duration(milliseconds: 40));
      player.setSleepTimer(const Duration(minutes: 15));
      expect(player.sleepTimerTotal, const Duration(minutes: 15));
      expect(
        player.sleepTimerRemaining,
        greaterThan(const Duration(minutes: 14)),
      );
      await settle(110);
      expect(player.state, EchoPlaybackState.playing);
      player.cancelSleepTimer();
      expect(player.sleepTimerActive, isFalse);
      expect(player.sleepTimerRemaining, isNull);
    });

    test('remaining reads monotonic elapsed, never wall clock: '
        'exact countdown, clamped at both ends', () async {
      var elapsed = const Duration(hours: 1);
      final mono = makePlayer(monotonicElapsed: () => elapsed);
      addTearDown(mono.dispose);
      await mono.playQueue([_track('a')], 0);
      expect(mono.setSleepTimer(const Duration(minutes: 15)), isTrue);
      // Freshly armed reads the full total.
      expect(mono.sleepTimerRemaining, const Duration(minutes: 15));
      elapsed += const Duration(minutes: 5);
      expect(mono.sleepTimerRemaining, const Duration(minutes: 10));
      elapsed += const Duration(seconds: 61);
      expect(
        mono.sleepTimerRemaining,
        const Duration(minutes: 8, seconds: 59),
      );
      // Past the total the countdown floors at zero, never
      // negative, while the firing timer is still the one
      // that acts.
      elapsed += const Duration(hours: 2);
      expect(mono.sleepTimerRemaining, Duration.zero);
      expect(mono.sleepTimerActive, isTrue);
      // A source reading before the arm instant (a wall
      // clock jumping backwards, in the old design) can
      // never stretch the countdown past the armed total.
      elapsed = Duration.zero;
      expect(mono.sleepTimerRemaining, const Duration(minutes: 15));
      mono.cancelSleepTimer();
      expect(mono.sleepTimerRemaining, isNull);
    });

    test('re-arm resets the monotonic baseline', () async {
      var elapsed = Duration.zero;
      final mono = makePlayer(monotonicElapsed: () => elapsed);
      addTearDown(mono.dispose);
      await mono.playQueue([_track('a')], 0);
      mono.setSleepTimer(const Duration(minutes: 15));
      elapsed += const Duration(minutes: 14);
      expect(mono.sleepTimerRemaining, const Duration(minutes: 1));
      mono.setSleepTimer(const Duration(minutes: 15));
      expect(mono.sleepTimerRemaining, const Duration(minutes: 15));
      elapsed += const Duration(minutes: 1);
      expect(mono.sleepTimerRemaining, const Duration(minutes: 14));
      // A refused re-arm keeps the running timer and its
      // baseline untouched.
      expect(mono.setSleepTimer(Duration.zero), isFalse);
      expect(mono.sleepTimerRemaining, const Duration(minutes: 14));
      // Switching to end-of-track drops the timed countdown.
      mono.setSleepAtEndOfTrack();
      expect(mono.sleepTimerRemaining, isNull);
      expect(mono.sleepAtEndOfTrack, isTrue);
    });

    test('countdown keeps republishing while paused manually',
        () async {
      var elapsed = Duration.zero;
      final mono = makePlayer(monotonicElapsed: () => elapsed);
      addTearDown(mono.dispose);
      await mono.playQueue([_track('a')], 0);
      await mono.pause();
      mono.setSleepTimer(const Duration(minutes: 15));
      var notifications = 0;
      mono.addListener(() => notifications++);
      elapsed += const Duration(minutes: 3);
      // The 1-second ticker fires even though a paused queue
      // produces no position ticks, so the displayed
      // countdown never freezes while the timer runs.
      await settle(1400);
      expect(notifications, greaterThan(0));
      expect(mono.state, EchoPlaybackState.paused);
      expect(mono.sleepTimerRemaining, const Duration(minutes: 12));
      mono.cancelSleepTimer();
    });

    test('default monotonic source: fresh arm reads full total',
        () async {
      await player.playQueue([_track('a')], 0);
      player.setSleepTimer(const Duration(minutes: 15));
      expect(player.sleepTimerRemaining, const Duration(minutes: 15));
      player.cancelSleepTimer();
    });

    test('manual stop disarms', () async {
      await player.playQueue([_track('a')], 0);
      player.setSleepTimer(const Duration(milliseconds: 40));
      await player.stop();
      expect(player.sleepTimerActive, isFalse);
      await settle(110);
      expect(player.state, EchoPlaybackState.idle);
    });

    test('identity gate close disarms, clean playback kept',
        () async {
      await player.playQueue([_track('a')], 0);
      player.setSleepTimer(const Duration(minutes: 15));
      manager.identity = false;
      manager.handleNsfwGateClosed();
      expect(player.sleepTimerActive, isFalse);
      expect(player.state, EchoPlaybackState.playing);
    });

    test('identity gate close on unknown current disarms, hides',
        () async {
      await player.playQueue([_track('x', unknown: true), _track('a')], 0);
      player.setSleepTimer(const Duration(minutes: 15));
      manager.identity = false;
      manager.handleNsfwGateClosed();
      expect(player.sleepTimerActive, isFalse);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'a');
    });

    test('profile context change disarms even when idle-armed',
        () async {
      player.setSleepTimer(const Duration(minutes: 15));
      manager.handleProfileContextChanged();
      expect(player.sleepTimerActive, isFalse);
    });

    test('incognito flip disarms, playback untouched', () async {
      await player.playQueue([_track('a')], 0);
      player.setSleepTimer(const Duration(minutes: 15));
      manager.handleIncognitoGateClosed();
      expect(player.sleepTimerActive, isFalse);
      expect(player.state, EchoPlaybackState.playing);
    });

    test('dispose disarms', () async {
      final other = makePlayer();
      await other.playQueue([_track('a')], 0);
      other.setSleepTimer(const Duration(milliseconds: 40));
      final stopsBefore = backend.stops;
      other.dispose();
      await settle(110);
      expect(backend.stops, stopsBefore);
    });

    test('expiry races an in-flight resume: paused wins, '
        'manual resume still works', () async {
      await player.playQueue([_track('a')], 0);
      backend.positionCtrl.add(const Duration(seconds: 20));
      await settle(0);
      await player.pause();
      backend.playGate = Completer<void>();
      final resuming = player.resume();
      await settle(0);
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      backend.playGate!.complete();
      backend.playGate = null;
      await resuming;
      await settle(20);
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, contains(const Duration(seconds: 20)));
    });
  });

  group('sleep timer end of track', () {
    test('stops instead of advancing, queue whole', () async {
      await player.playQueue([_track('a'), _track('b')], 0);
      player.setSleepAtEndOfTrack();
      expect(player.sleepAtEndOfTrack, isTrue);
      expect(player.sleepTimerRemaining, isNull);
      backend.completedCtrl.add(true);
      await settle(20);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'a');
      expect(player.index, 0);
      expect(player.needsResolve, isTrue);
      expect(player.sleepTimerActive, isFalse);
      // Manual resume replays the same track from the start.
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'a');
      expect(backend.seeks, isEmpty);
    });

    test('wins over repeat-one', () async {
      await player.playQueue([_track('a')], 0);
      player.setRepeat(EchoRepeatMode.one);
      player.setSleepAtEndOfTrack();
      final resolvesBefore = manager.resolveCalls;
      backend.completedCtrl.add(true);
      await settle(20);
      expect(player.state, EchoPlaybackState.paused);
      expect(manager.resolveCalls, resolvesBefore);
    });

    test('manual next keeps it armed for the chosen track',
        () async {
      await player.playQueue([_track('a'), _track('b'), _track('c')], 0);
      player.setSleepAtEndOfTrack();
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.sleepAtEndOfTrack, isTrue);
      backend.completedCtrl.add(true);
      await settle(20);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'b');
    });

    test('timed arm replaces end-of-track and vice versa',
        () async {
      await player.playQueue([_track('a')], 0);
      player.setSleepAtEndOfTrack();
      player.setSleepTimer(const Duration(minutes: 30));
      expect(player.sleepAtEndOfTrack, isFalse);
      expect(player.sleepTimerTotal, const Duration(minutes: 30));
      player.setSleepAtEndOfTrack();
      expect(player.sleepTimerTotal, isNull);
      expect(player.sleepAtEndOfTrack, isTrue);
      player.cancelSleepTimer();
      expect(player.sleepTimerActive, isFalse);
    });
  });

  group('persisted rate', () {
    test('sanitize: corrupt/out-of-range falls back', () {
      expect(echoSanitizeRate(1.5), 1.5);
      expect(echoSanitizeRate(1), 1.0);
      expect(echoSanitizeRate(0.5), 0.5);
      expect(echoSanitizeRate(2.0), 2.0);
      expect(echoSanitizeRate(1.1), 1.1);
      for (final bad in [
        null,
        '1.5',
        true,
        0.49,
        2.01,
        0,
        -1,
        double.nan,
        double.infinity,
      ]) {
        expect(echoSanitizeRate(bad), isNull, reason: '$bad');
      }
    });

    test('fresh session restores rate, restore stays paused',
        () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.5;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 1.5);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b')],
          index: 1,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'b');
      expect(player.rate, 1.5);
      expect(backend.plays, 0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.rates, [1.5]);
    });

    test('chosen rate persists only once confirmed', () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default');
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(await player.setRate(1.25), isTrue);
      await settle(0);
      expect(store.stored['ownerA:default'], 1.25);
      backend.failRate = true;
      expect(await player.setRate(2.0), isFalse);
      await settle(0);
      expect(store.stored['ownerA:default'], 1.25);
      expect(player.rate, 1.25);
    });

    test('incognito: session only, neither read nor written',
        () async {
      final store = _FakeRateStore(
        identityValue: 'ownerA:default',
        incognito: true,
      )..stored['ownerA:default'] = 1.5;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 1.0);
      await player.playQueue([_track('a')], 0);
      expect(await player.setRate(2.0), isTrue);
      await settle(0);
      expect(player.rate, 2.0);
      expect(store.stored['ownerA:default'], 1.5);
      expect(store.writes, isEmpty);
      // Leaving incognito keeps the session choice until the
      // listener changes it; that change then persists.
      store.incognito = false;
      expect(await player.setRate(1.25), isTrue);
      await settle(0);
      expect(store.stored['ownerA:default'], 1.25);
    });

    test('profile switch loads the target profile rate',
        () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.5
        ..stored['ownerA:kids'] = 0.75
        ..stored['ownerB:default'] = 2.0;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.5);
      store.identityValue = 'ownerA:kids';
      manager.handleProfileContextChanged();
      await settle(0);
      expect(player.state, EchoPlaybackState.idle);
      expect(player.rate, 0.75);
      await player.playQueue([_track('b')], 0);
      expect(backend.rates.last, 0.75);
      // Account switch: same profile id, other owner.
      store.identityValue = 'ownerB:default';
      manager.handleProfileContextChanged();
      await settle(0);
      expect(player.rate, 2.0);
    });

    test('profile switch under incognito loads target rate '
        'after incognito ends', () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.5
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.5);
      store.incognito = true;
      store.identityValue = 'ownerA:kids';
      manager.handleProfileContextChanged();
      await settle(0);
      // Session rate kept while incognito, nothing read.
      expect(player.rate, 1.5);
      store.incognito = false;
      await player.playQueue([_track('b')], 0);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
    });

    test('unloaded identity is fail-closed, loads on play',
        () async {
      final store = _FakeRateStore()
        ..stored['ownerA:default'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 1.0);
      expect(await player.setRate(1.5), isTrue);
      await settle(0);
      expect(store.writes, isEmpty);
      store.identityValue = 'ownerA:default';
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 0.75);
      expect(backend.rates, [0.75]);
    });

    test('corrupt stored value falls back to 1x', () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 9.0;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 1.0);
    });

    test('cycle from a restored in-range rate steps up',
        () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.1;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 1.1);
      expect(await player.cycleRate(), isTrue);
      expect(player.rate, 1.25);
    });
  });


  group('review 21:04 regressions', () {
    // Rate 1.5x under ownerA:default, incognito on, profile
    // switched to kids (stored 0.75x) under incognito, queue
    // restored paused under incognito, then incognito off.
    // Nothing has played yet under the kids identity.
    Future<_FakeRateStore> incognitoSwitchedRestore({
      int index = 0,
    }) async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.5
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.5);
      store.incognito = true;
      store.identityValue = 'ownerA:kids';
      manager.handleProfileContextChanged();
      await settle(0);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b'), _track('c')],
          index: index,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      store.incognito = false;
      return store;
    }

    test('MEDIUM-1 resume after incognito profile switch '
        'plays the kids rate, not the inherited 1.5x', () async {
      final store = await incognitoSwitchedRestore();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    test('MEDIUM-1 next/previous/jump after incognito '
        'switch play the kids rate', () async {
      await incognitoSwitchedRestore(index: 1);
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);

      await incognitoSwitchedRestore(index: 1);
      await player.previous();
      expect(player.current!.id, 'a');
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);

      await incognitoSwitchedRestore(index: 0);
      await player.jumpTo(2);
      expect(player.current!.id, 'c');
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
    });

    test('MEDIUM-1 identity loaded after restore: resume '
        'and retry play its rate, not 1.0x', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a')],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.rate, 1.0);
      store.identityValue = 'ownerA:kids';
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);

      // Retry path: error under an unloaded identity, the
      // identity lands, Retry must adopt before playing.
      final store2 = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store2);
      manager.failResolves = 1;
      await player.playQueue([_track('a')], 0);
      expect(player.state, EchoPlaybackState.error);
      store2.identityValue = 'ownerA:kids';
      await player.retry();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
    });

    test('MEDIUM-1 bare-play resume after identity loads '
        'adopts before the play press', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.0);
      await player.pause();
      store.identityValue = 'ownerA:kids';
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    Future<void> expireAt(int seconds) async {
      await player.playQueue([_track('a'), _track('b')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(Duration(seconds: seconds));
      await settle(0);
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.position, Duration(seconds: seconds));
    }

    test('MEDIUM-2 P3 resume resolving, pause, resume '
        'keeps the sleep position', () async {
      await expireAt(42);
      manager.resolveGate = Completer<void>();
      final resuming = player.resume();
      await settle(0);
      expect(player.state, EchoPlaybackState.resolving);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      manager.resolveGate!.complete();
      await resuming;
      await settle(0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, [const Duration(seconds: 42)]);
      expect(player.position, const Duration(seconds: 42));
    });

    test('MEDIUM-2 P4 resume resolve fails, Retry keeps '
        'the sleep position', () async {
      await expireAt(42);
      manager.failResolves = 1;
      await player.resume();
      expect(player.state, EchoPlaybackState.error);
      expect(player.position, const Duration(seconds: 42));
      await player.retry();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, [const Duration(seconds: 42)]);
      expect(player.position, const Duration(seconds: 42));
    });

    test('MEDIUM-2 P5 seek in flight at expiry: intent '
        'survives the landing and resume seeks there',
        () async {
      await player.playQueue([_track('a')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      backend.positionCtrl.add(const Duration(seconds: 10));
      await settle(0);
      final seekGate = Completer<void>();
      backend.seekGates.add(seekGate);
      final seeking = player.seek(const Duration(seconds: 90));
      await settle(0);
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.position, const Duration(seconds: 90));
      seekGate.complete();
      await seeking;
      await settle(0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks.last, const Duration(seconds: 90));
      expect(player.position, const Duration(seconds: 90));
    });

    test('MEDIUM-2 P6 backend stop resets position stream, '
        're-arm expiry keeps the saved position', () async {
      backend.emitZeroOnStop = true;
      await expireAt(42);
      await settle(0);
      expect(player.position, const Duration(seconds: 42));
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.position, const Duration(seconds: 42));
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, [const Duration(seconds: 42)]);
    });

    test('MEDIUM-2 saved position belongs to its entry '
        'only: next discards, back does not resurrect',
        () async {
      await expireAt(42);
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.position, Duration.zero);
      await player.previous();
      expect(player.current!.id, 'a');
      expect(backend.seeks, isEmpty);
    });

    test('MEDIUM-3 stopForExtension on the current track '
        'disarms the sleep timer', () async {
      await player.playQueue(
        [
          _track('a'),
          _track('b', extensionKey: 'repo@beta'),
        ],
        0,
      );
      player.setSleepTimer(const Duration(milliseconds: 60));
      expect(player.sleepTimerActive, isTrue);
      player.stopForExtension('repo@alpha');
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'b');
      expect(player.sleepTimerActive, isFalse);
      // The inherited timer must not fire into the new
      // queue context.
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      await settle(140);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'b');
    });

    test('MEDIUM-3 stopForExtension on an upcoming track '
        'keeps the running timer', () async {
      await player.playQueue(
        [
          _track('a'),
          _track('b', extensionKey: 'repo@beta'),
        ],
        0,
      );
      player.setSleepTimer(const Duration(minutes: 15));
      player.stopForExtension('repo@beta');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'a');
      expect(player.sleepTimerActive, isTrue);
      player.cancelSleepTimer();
    });
  });


  group('review 21:15 adopt-pending regressions', () {
    // Default profile sounding at its stored 1.5x, incognito
    // on, profile switched to kids (stored 0.75x) under
    // incognito, queue restored paused, incognito off.
    // Nothing has sounded yet under the kids identity.
    Future<_FakeRateStore> switchedRestore({int index = 0}) async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.5
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      store.incognito = true;
      store.identityValue = 'ownerA:kids';
      manager.handleProfileContextChanged();
      await settle(0);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b'), _track('c')],
          index: index,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      store.incognito = false;
      return store;
    }

    test('R1 stale in-flight rate landing while resolving '
        'does not poke or win over the adopt-pending kids '
        'rate', () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 1.5
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.5);
      // A user rate call under the default profile hangs.
      final gate = Completer<void>();
      backend.rateGates.add(gate);
      final setting = player.setRate(2.0);
      await settle(0);
      expect(player.rate, 2.0);
      store.incognito = true;
      store.identityValue = 'ownerA:kids';
      manager.handleProfileContextChanged();
      await settle(0);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b')],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      store.incognito = false;
      // Resume adopts 0.75x pending the fresh open; hold the
      // resolve so the stale 2.0x lands while resolving, and
      // make any premature 0.75x poke at the stopped backend
      // refuse, exactly as the reviewer traced.
      manager.resolveGate = Completer<void>();
      backend.failRateValues.add(0.75);
      final resuming = player.resume();
      await settle(0);
      expect(player.state, EchoPlaybackState.resolving);
      expect(player.rate, 0.75);
      final attemptsBefore = [...backend.rateAttempts];
      gate.complete();
      await setting;
      await settle(0);
      // The stale landing must be held, not re-asserted into
      // a refusal that reverts the kids rate to 2.0x.
      expect(backend.rateAttempts, attemptsBefore);
      expect(player.rate, 0.75);
      backend.failRateValues.clear();
      manager.resolveGate!.complete();
      manager.resolveGate = null;
      await resuming;
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    test('R2 adopt apply refused after the open does not '
        'sound or swallow: paused pending, resume retries',
        () async {
      final store = await switchedRestore();
      final playsBefore = backend.plays;
      backend.failRate = true;
      await player.resume();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 0.75);
      expect(backend.plays, playsBefore);
      expect(backend.rates.last, 1.5);
      backend.failRate = false;
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    test('R2 adopt apply refused after the open: next '
        'retries the kids rate instead of inheriting 1.5x',
        () async {
      final store = await switchedRestore();
      backend.failRate = true;
      await player.resume();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.rate, 0.75);
      backend.failRate = false;
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    test('R3 bare-play resume: adopt refused on the loaded '
        'backend does not play at the old rate, retry '
        'confirms first', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      expect(player.rate, 1.0);
      await player.pause();
      store.identityValue = 'ownerA:kids';
      final playsBefore = backend.plays;
      backend.failRate = true;
      await player.resume();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.rate, 0.75);
      expect(backend.plays, playsBefore);
      expect(backend.rates, isNot(contains(0.75)));
      backend.failRate = false;
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    test('R3 previous-restart: adopt refused does not seek '
        'or sound at the old rate, retry confirms before '
        'the seek', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a'), _track('b')], 1);
      expect(player.rate, 1.0);
      await player.seek(const Duration(seconds: 42));
      backend.seeks.clear();
      await player.pause();
      store.identityValue = 'ownerA:kids';
      final playsBefore = backend.plays;
      backend.failRate = true;
      await player.previous();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.current!.id, 'b');
      expect(player.rate, 0.75);
      expect(backend.plays, playsBefore);
      expect(backend.seeks, isEmpty);
      expect(player.position, const Duration(seconds: 42));
      backend.failRate = false;
      await player.previous();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(backend.seeks, [Duration.zero]);
      expect(store.writes, isEmpty);
    });

    test('R1 stale rate landing after the open, re-assert '
        'refused while playing: pause honest pending, '
        'resume retries', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      await player.pause();
      // A hanging user rate on the loaded backend, then the
      // kids identity loads and its adopt confirm supersedes
      // it before the bare play press.
      final gate = Completer<void>();
      backend.rateGates.add(gate);
      final setting = player.setRate(2.0);
      await settle(0);
      store.identityValue = 'ownerA:kids';
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      final playsBefore = backend.plays;
      backend.failRateValues.add(0.75);
      gate.complete();
      await setting;
      await settle(0);
      // The stale 2.0x landed and its 0.75x re-assertion
      // was refused: not sounding at 2.0x under kids.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 0.75);
      backend.failRateValues.clear();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(backend.plays, greaterThan(playsBefore));
      expect(store.writes, isEmpty);
    });

    test('R2 sleep-kept position survives an adopt apply '
        'refused after the open and seeks back on retry',
        () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a')], 0);
      await player.seek(const Duration(seconds: 42));
      backend.seeks.clear();
      player.setSleepTimer(const Duration(milliseconds: 40));
      await settle(110);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.position, const Duration(seconds: 42));
      store.identityValue = 'ownerA:kids';
      final playsBefore = backend.plays;
      backend.failRate = true;
      await player.resume();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.position, const Duration(seconds: 42));
      expect(player.rate, 0.75);
      expect(backend.plays, playsBefore);
      expect(backend.seeks, isEmpty);
      backend.failRate = false;
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(backend.seeks, [const Duration(seconds: 42)]);
      expect(player.position, const Duration(seconds: 42));
      expect(store.writes, isEmpty);
    });

    test('R3 previous-restart while playing: adopt '
        'refused pauses in place without the seek',
        () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue([_track('a'), _track('b')], 1);
      await player.seek(const Duration(seconds: 42));
      backend.seeks.clear();
      store.identityValue = 'ownerA:kids';
      backend.failRate = true;
      await player.previous();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isFalse);
      expect(player.current!.id, 'b');
      expect(player.rate, 0.75);
      expect(backend.seeks, isEmpty);
      expect(player.position, const Duration(seconds: 42));
      backend.failRate = false;
      await player.previous();
      expect(player.state, EchoPlaybackState.paused);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(backend.seeks, [Duration.zero]);
      expect(store.writes, isEmpty);
    });
  });


  group('re-review 21:29 regressions', () {
    // Adopt-pending 0.75x for ownerA:default (loaded at
    // construction, never confirmed), incognito on, identity
    // switched under incognito, queue restored paused there,
    // incognito off. The old identity's unconfirmed rate must
    // not win over the switched-in identity's stored rate.
    Future<_FakeRateStore> adoptPendingSwitchedRestore({
      required String switchedIdentity,
      int index = 0,
    }) async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 0.75
        ..stored['ownerA:kids'] = 1.5
        ..stored['ownerB:default'] = 2.0;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 0.75);
      store.incognito = true;
      store.identityValue = switchedIdentity;
      manager.handleProfileContextChanged();
      await settle(0);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b'), _track('c')],
          index: index,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      // The unconfirmed old-identity rate is not the session
      // rate under incognito either.
      expect(player.rate, 1.0);
      store.incognito = false;
      return store;
    }

    test('adopt-pending old identity does not win a profile '
        'switch under incognito: resume plays kids 1.5x',
        () async {
      final store = await adoptPendingSwitchedRestore(
        switchedIdentity: 'ownerA:kids',
      );
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      expect(store.writes, isEmpty);
    });

    test('adopt-pending old identity does not win an account '
        'switch under incognito: next plays ownerB 2.0x',
        () async {
      final store = await adoptPendingSwitchedRestore(
        switchedIdentity: 'ownerB:default',
      );
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 2.0);
      expect(backend.rates.last, 2.0);
      expect(store.writes, isEmpty);
    });

    test('adopt-pending old identity does not win a profile '
        'switch under incognito: next plays kids 1.5x',
        () async {
      await adoptPendingSwitchedRestore(
        switchedIdentity: 'ownerA:kids',
      );
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
    });

    test('adopt-pending same identity survives incognito '
        'on/off: resume still confirms 0.75x', () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default')
        ..stored['ownerA:default'] = 0.75;
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(player.rate, 0.75);
      store.incognito = true;
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b')],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
      expect(player.rate, 0.75);
      store.incognito = false;
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
    });

    // Previous-restart with the adopt confirm hanging on the
    // loaded backend: whatever supersedes it during the
    // confirm owns the surface, and the stale restart must
    // neither seek nor pause the replacement.
    Future<({Completer<void> gate, Future<void> previous})>
    hangingPreviousRestart({int index = 1}) async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75
        ..stored['ownerA:default'] = 1.5;
      player.dispose();
      player = makePlayer(rateStore: store);
      await player.playQueue(
        [
          _track('a'),
          _track('b'),
          _track('c', extensionKey: 'repo@beta'),
        ],
        index,
      );
      if (index > 0) {
        await player.seek(const Duration(seconds: 42));
        backend.seeks.clear();
      }
      store.identityValue = 'ownerA:kids';
      final gate = Completer<void>();
      backend.rateGates.add(gate);
      final previous = player.previous();
      await settle(0);
      expect(backend.rateAttempts.last, 0.75);
      return (gate: gate, previous: previous);
    }

    test('previous-restart confirm superseded by next does '
        'not seek the replacement to zero', () async {
      final h = await hangingPreviousRestart();
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      h.gate.complete();
      await h.previous;
      await settle(0);
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, isEmpty);
    });

    test('previous-restart confirm superseded by '
        'pause-resume does not restart afterwards', () async {
      final h = await hangingPreviousRestart();
      await player.pause();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      h.gate.complete();
      await h.previous;
      await settle(0);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.position, const Duration(seconds: 42));
      expect(backend.seeks, isEmpty);
    });

    test('previous-restart confirm superseded by a profile '
        'switch does not seek the restored replacement',
        () async {
      final h = await hangingPreviousRestart();
      manager.handleProfileContextChanged();
      await settle(0);
      expect(player.state, EchoPlaybackState.idle);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('x'), _track('y')],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      await player.resume();
      expect(player.current!.id, 'x');
      expect(player.state, EchoPlaybackState.playing);
      h.gate.complete();
      await h.previous;
      await settle(0);
      expect(player.current!.id, 'x');
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, isEmpty);
    });

    test('previous-restart confirm superseded by '
        'stopForExtension does not seek the survivor',
        () async {
      final h = await hangingPreviousRestart();
      player.stopForExtension('repo@alpha');
      await settle(0);
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      h.gate.complete();
      await h.previous;
      await settle(0);
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, isEmpty);
    });

    test('previous-restart confirm failing after next does '
        'not pause the replacement', () async {
      final h = await hangingPreviousRestart();
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      final pausesBefore = backend.pauses;
      h.gate.completeError(StateError('rate refused late'));
      await h.previous;
      await settle(0);
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.pauses, pausesBefore);
      expect(backend.seeks, isEmpty);
    });

    test('previous at queue head: confirm superseded by '
        'next does not seek the replacement to zero',
        () async {
      final h = await hangingPreviousRestart(index: 0);
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      h.gate.complete();
      await h.previous;
      await settle(0);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.seeks, isEmpty);
    });

    // Stale 2.0x lands on the playing kids track; the 0.75x
    // re-assertion hangs past the bound. Sounding at 2.0x
    // under a 0.75x label must not outlive the bound.
    Future<Completer<void>> hangingReassert() async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(
        rateStore: store,
        playTimeout: const Duration(milliseconds: 60),
      );
      await player.playQueue([_track('a'), _track('b')], 0);
      await player.pause();
      final staleGate = Completer<void>();
      backend.rateGates.add(staleGate);
      final setting = player.setRate(2.0);
      await settle(0);
      store.identityValue = 'ownerA:kids';
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      await player.seek(const Duration(seconds: 42));
      final reassertGate = Completer<void>();
      backend.rateGates.add(reassertGate);
      staleGate.complete();
      await setting;
      await settle(0);
      // The stale 2.0x landed; its 0.75x re-assertion is
      // now hanging on the gate.
      expect(backend.rates.last, 2.0);
      expect(backend.rateAttempts.last, 0.75);
      expect(player.rate, 0.75);
      return reassertGate;
    }

    test('re-assert timeout while adopt-pending playing '
        'pauses honestly, position kept, late landing '
        'settles for the resume', () async {
      final gate = await hangingReassert();
      await settle(160);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 0.75);
      expect(player.position, const Duration(seconds: 42));
      gate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 0.75);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(backend.seeks.last, const Duration(seconds: 42));
    });

    test('re-assert timeout does not pause a replacement '
        'track that superseded it', () async {
      final gate = await hangingReassert();
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      await settle(160);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      gate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
    });

    test('a confirmed user rate is persisted once, not on '
        'every later settle', () async {
      final store = _FakeRateStore(identityValue: 'ownerA:default');
      player.dispose();
      player = makePlayer(rateStore: store);
      expect(await player.setRate(1.5), isTrue);
      await settle(0);
      expect(store.writes, ['ownerA:default=1.5']);
      await player.playQueue([_track('a')], 0);
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(store.writes, ['ownerA:default=1.5']);
    });
  });

  group('re-review-3 discard adopt-pending regressions', () {
    // Kids adopt-pending 0.75x confirm hanging on a
    // bare-play resume: the confirm call is still in
    // flight on the loaded backend, nothing has sounded
    // at the kids rate yet.
    Future<
      ({
        _FakeRateStore store,
        Completer<void> gate,
        Future<void> resuming,
      })
    >
    hangingKidsConfirm({
      Duration playTimeout = const Duration(seconds: 15),
    }) async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75
        ..stored['ownerB:default'] = 2.0;
      player.dispose();
      player = makePlayer(
        rateStore: store,
        playTimeout: playTimeout,
      );
      await player.playQueue(
        [_track('a'), _track('b'), _track('c')],
        0,
      );
      await player.pause();
      store.identityValue = 'ownerA:kids';
      final gate = Completer<void>();
      backend.rateGates.add(gate);
      final resuming = player.resume();
      await settle(0);
      expect(backend.rateAttempts.last, 0.75);
      expect(player.rate, 0.75);
      expect(player.state, EchoPlaybackState.paused);
      return (store: store, gate: gate, resuming: resuming);
    }

    // Incognito on, account switched to ownerB under it
    // (the adopt-pending discard runs here), queue
    // restored paused under incognito.
    Future<void> switchOwnerBIncognitoRestore(
      _FakeRateStore store,
    ) async {
      store.incognito = true;
      store.identityValue = 'ownerB:default';
      manager.handleProfileContextChanged();
      await settle(0);
      player.restoreQueue(
        EchoQueueSnapshot(
          tracks: [_track('a'), _track('b'), _track('c')],
          index: 0,
          shuffle: false,
          repeat: EchoRepeatMode.off,
        ),
      );
      expect(player.state, EchoPlaybackState.paused);
    }

    test('P6 stale adopt confirm landing after an incognito '
        'account switch does not overwrite the session 1.0x',
        () async {
      final h = await hangingKidsConfirm();
      await switchOwnerBIncognitoRestore(h.store);
      // Discard: the unconfirmed kids rate is not the
      // incognito session rate.
      expect(player.rate, 1.0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      // The old confirm finally lands: it is stale, so it
      // must re-assert the session rate instead of settling
      // as the newest intent over the sounding track.
      h.gate.complete();
      await h.resuming;
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'a');
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      expect(h.store.writes, isEmpty);
      // The session rate survives the next track under
      // incognito, and leaving incognito loads ownerB.
      await player.next();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      h.store.incognito = false;
      await player.next();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 2.0);
      expect(backend.rates.last, 2.0);
      expect(h.store.writes, isEmpty);
    });

    test('P21 confirmed listener override survives the '
        'incognito account-switch discard, persisted once',
        () async {
      final h = await hangingKidsConfirm();
      // The listener overrides the still-unconfirmed adopt;
      // 1.5x lands and persists once for the kids identity
      // while the stale adopt confirm is still in flight.
      expect(await player.setRate(1.5), isTrue);
      await settle(0);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      expect(h.store.writes, ['ownerA:kids=1.5']);
      await switchOwnerBIncognitoRestore(h.store);
      // A confirmed choice is the session rate: the discard
      // must not throw it away with the adopt-pending rate
      // it superseded.
      expect(player.rate, 1.5);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      h.gate.complete();
      await h.resuming;
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'a');
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      // Persisted exactly once, for the origin identity;
      // incognito wrote nothing new.
      expect(h.store.writes, ['ownerA:kids=1.5']);
      await player.next();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      h.store.incognito = false;
      await player.next();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 2.0);
      expect(backend.rates.last, 2.0);
      expect(h.store.writes, ['ownerA:kids=1.5']);
    });

    // Re-review-4: the discard's session rate is only a
    // desired rate until the stale landing's re-assertion
    // confirms it. A refused or timed-out re-assertion
    // must not adopt the stale backend rate as the label /
    // session rate (kids 0.75x leaking into incognito
    // ownerB), and next/resume must retry the desired rate.
    test('T discard session 1.0x: re-assert refused after '
        'the stale landing keeps 1.0x, next retries it',
        () async {
      final h = await hangingKidsConfirm();
      await switchOwnerBIncognitoRestore(h.store);
      expect(player.rate, 1.0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      await player.seek(const Duration(seconds: 42));
      backend.failRateValues.add(1.0);
      h.gate.complete();
      await h.resuming;
      await settle(0);
      // The stale kids 0.75x landed and the 1.0x
      // re-assertion was refused: pause honestly instead
      // of sounding/labeling the kids rate under incognito.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.0);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
      backend.failRateValues.clear();
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      expect(h.store.writes, isEmpty);
      h.store.incognito = false;
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 2.0);
      expect(backend.rates.last, 2.0);
      expect(h.store.writes, isEmpty);
    });

    test('U discard confirmed 1.5x: re-assert refused '
        'keeps 1.5x, resume retries it, persisted once',
        () async {
      final h = await hangingKidsConfirm();
      expect(await player.setRate(1.5), isTrue);
      await settle(0);
      expect(h.store.writes, ['ownerA:kids=1.5']);
      await switchOwnerBIncognitoRestore(h.store);
      expect(player.rate, 1.5);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      await player.seek(const Duration(seconds: 42));
      backend.seeks.clear();
      backend.failRateValues.add(1.5);
      h.gate.complete();
      await h.resuming;
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, ['ownerA:kids=1.5']);
      backend.failRateValues.clear();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(h.store.writes, ['ownerA:kids=1.5']);
      h.store.incognito = false;
      await player.next();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 2.0);
      expect(backend.rates.last, 2.0);
      expect(h.store.writes, ['ownerA:kids=1.5']);
    });

    // Stale kids 0.75x lands on the sounding incognito
    // track; the 1.0x re-assertion hangs past the bound.
    Future<
      ({
        _FakeRateStore store,
        Completer<void> reassertGate,
      })
    >
    hangingDiscardReassert() async {
      final h = await hangingKidsConfirm(
        playTimeout: const Duration(milliseconds: 60),
      );
      await switchOwnerBIncognitoRestore(h.store);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      await player.seek(const Duration(seconds: 42));
      final reassertGate = Completer<void>();
      backend.rateGates.add(reassertGate);
      h.gate.complete();
      await h.resuming;
      await settle(0);
      expect(backend.rates.last, 0.75);
      expect(backend.rateAttempts.last, 1.0);
      expect(player.rate, 1.0);
      expect(player.state, EchoPlaybackState.playing);
      return (store: h.store, reassertGate: reassertGate);
    }

    test('V discard session 1.0x: re-assert timeout while '
        'playing pauses honestly, late landing settles '
        'for the resume', () async {
      final h = await hangingDiscardReassert();
      await settle(160);
      // Sounding at the stale kids rate under a 1.0x label
      // must not outlive the bound.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.0);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
      h.reassertGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.0);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
    });

    test('W discard re-assert timeout does not pause a '
        'replacement track that superseded it', () async {
      final h = await hangingDiscardReassert();
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      await settle(160);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      h.reassertGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      expect(h.store.writes, isEmpty);
    });

    // Re-review-5: a listener rate call that supersedes a
    // hanging re-assertion inherits its honest-pause duty.
    // Its own timeout must not leave the track sounding at
    // the stale kids rate under the new pending label.
    test('P5 setRate timeout replacing a hanging discard '
        're-assert pauses honestly, late landing settles '
        'for the resume', () async {
      final h = await hangingDiscardReassert();
      final userGate = Completer<void>();
      backend.rateGates.add(userGate);
      final setting = player.setRate(1.25);
      await settle(0);
      expect(backend.rateAttempts.last, 1.25);
      expect(player.rate, 1.25);
      expect(player.state, EchoPlaybackState.playing);
      expect(await setting, isFalse);
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.25);
      expect(player.position, const Duration(seconds: 42));
      expect(backend.rates.last, 0.75);
      expect(h.store.writes, isEmpty);
      userGate.complete();
      h.reassertGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.25);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
    });

    test('P6 cycleRate timeout replacing a hanging discard '
        're-assert pauses honestly, late landing settles '
        'for the resume', () async {
      final h = await hangingDiscardReassert();
      final userGate = Completer<void>();
      backend.rateGates.add(userGate);
      final cycling = player.cycleRate();
      await settle(0);
      expect(backend.rateAttempts.last, 1.25);
      expect(player.rate, 1.25);
      expect(player.state, EchoPlaybackState.playing);
      expect(await cycling, isFalse);
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.25);
      expect(player.position, const Duration(seconds: 42));
      expect(backend.rates.last, 0.75);
      expect(h.store.writes, isEmpty);
      userGate.complete();
      h.reassertGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.25);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
    });

    // Re-review-5: an explicit pause then resume confirms
    // the desired rate on the loaded backend; the older
    // hanging re-assertion timing out afterwards must not
    // pause the track the listener just resumed.
    test('P7 discard re-assert timeout after pause and '
        'resume confirmed the desired rate does not pause '
        'the resumed track', () async {
      final h = await hangingDiscardReassert();
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      await settle(160);
      expect(player.current!.id, 'a');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.0);
      expect(player.position, const Duration(seconds: 42));
      h.reassertGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      expect(backend.rates.last, 1.0);
      expect(h.store.writes, isEmpty);
    });
  });


  group('re-review-6 late landing regressions', () {
    // MEDIUM-1: kids adopt 0.75x and the listener's 1.5x
    // override both hang while playing at 1.0x; the user
    // call times out into the honest pause. The user call
    // then lands first and confirms + persists 1.5x for
    // kids, and only afterwards does the stale adopt land.
    // The R1 hold on that stale landing must keep the
    // confirmed choice as the desired rate, not revert the
    // label (and the resume confirm) to the adopt 0.75x.
    test('X confirmed user landing before the stale adopt '
        'keeps the confirmed rate through the hold and '
        'resume, persisted once', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(
        rateStore: store,
        playTimeout: const Duration(milliseconds: 60),
      );
      await player.playQueue([_track('a'), _track('b')], 0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      await player.seek(const Duration(seconds: 42));
      store.identityValue = 'ownerA:kids';
      final adoptGate = Completer<void>();
      final userGate = Completer<void>();
      backend.rateGates.addAll([adoptGate, userGate]);
      final setting = player.setRate(1.5);
      await settle(0);
      expect(
        backend.rateAttempts.sublist(
          backend.rateAttempts.length - 2,
        ),
        [0.75, 1.5],
      );
      expect(player.rate, 1.5);
      expect(await setting, isFalse);
      await settle(0);
      // Timeout over the unconfirmed adopt: honest pause,
      // label is the listener's desired rate, position kept.
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(store.writes, isEmpty);
      // The listener's call lands first: confirmed and
      // persisted once for kids while the adopt still hangs.
      userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      expect(store.writes, ['ownerA:kids=1.5']);
      // The stale adopt lands last, held for the fresh open:
      // it must not revert the confirmed choice.
      adoptGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(store.writes, ['ownerA:kids=1.5']);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.5);
      expect(backend.rates.last, 1.5);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(store.writes, ['ownerA:kids=1.5']);
    });

    // MEDIUM-2: an old 1.5x call hangs, the kids identity
    // confirms its adopt 0.75x on the next track (adopt
    // still pending while the stale call is in flight), and
    // the listener's 1.25x hangs past its bound. At the
    // bound the backend already sounds the adopt-pending
    // rate, so no pause; but when the stale 1.5x then lands
    // over it, the newest intent has already timed out and
    // nothing is left to evaluate the landing. It must
    // re-assert (or pause honestly), not early-return and
    // sound 1.5x under a 1.25x label without a bound.
    test('Y stale landing after the newest intent timed '
        'out re-asserts the desired rate instead of '
        'sounding stale without a bound', () async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(
        rateStore: store,
        playTimeout: const Duration(milliseconds: 60),
      );
      await player.playQueue(
        [_track('a'), _track('b'), _track('c')],
        0,
      );
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.0);
      final staleGate = Completer<void>();
      backend.rateGates.add(staleGate);
      final staleSetting = player.setRate(1.5);
      await settle(0);
      expect(backend.rateAttempts.last, 1.5);
      store.identityValue = 'ownerA:kids';
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      await player.seek(const Duration(seconds: 42));
      // setRate re-checks the identity first, so its adopt
      // re-apply takes the first gate and lands 0.75x; the
      // listener's own 1.25x call takes the second and hangs.
      final readoptGate = Completer<void>();
      final userGate = Completer<void>();
      backend.rateGates.addAll([readoptGate, userGate]);
      final setting = player.setRate(1.25);
      await settle(0);
      expect(backend.rateAttempts.last, 1.25);
      expect(player.rate, 1.25);
      readoptGate.complete();
      await settle(0);
      expect(backend.rates.last, 0.75);
      expect(await setting, isFalse);
      await settle(0);
      // Bound reached sounding the adopt-pending rate: the
      // skip is right here, label is the desired 1.25x.
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 0.75);
      expect(player.position, const Duration(seconds: 42));
      expect(store.writes, isEmpty);
      // The stale 1.5x lands after that bound: re-evaluate
      // the landing and re-assert the desired rate.
      staleGate.complete();
      expect(await staleSetting, isFalse);
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current!.id, 'b');
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(player.position, const Duration(seconds: 42));
      expect(store.writes, ['ownerA:kids=1.25']);
      // The timed-out listener call landing last confirms
      // the same rate and persists nothing twice.
      userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(store.writes, ['ownerA:kids=1.25']);
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(store.writes, ['ownerA:kids=1.25']);
    });
  });


  group('re-review-7 duplicate settle-failure regressions', () {
    // Y up to the stale 1.5x landing: the desired 1.25x
    // re-assertion is gated, and the listener's own timed-out
    // 1.25x call is still draining. Two calls for the same
    // intent/desired rate are in flight at once.
    Future<
      ({
        _FakeRateStore store,
        Completer<void> userGate,
        Completer<void> reassertGate,
      })
    >
    duplicateDesiredCalls() async {
      final store = _FakeRateStore()
        ..stored['ownerA:kids'] = 0.75;
      player.dispose();
      player = makePlayer(
        rateStore: store,
        playTimeout: const Duration(milliseconds: 60),
      );
      await player.playQueue(
        [_track('a'), _track('b'), _track('c')],
        0,
      );
      final staleGate = Completer<void>();
      backend.rateGates.add(staleGate);
      final staleSetting = player.setRate(1.5);
      await settle(0);
      store.identityValue = 'ownerA:kids';
      await player.next();
      expect(player.current!.id, 'b');
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      await player.seek(const Duration(seconds: 42));
      final readoptGate = Completer<void>();
      final userGate = Completer<void>();
      backend.rateGates.addAll([readoptGate, userGate]);
      final setting = player.setRate(1.25);
      await settle(0);
      expect(backend.rateAttempts.last, 1.25);
      readoptGate.complete();
      await settle(0);
      expect(await setting, isFalse);
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 0.75);
      expect(store.writes, isEmpty);
      final reassertGate = Completer<void>();
      backend.rateGates.add(reassertGate);
      staleGate.complete();
      expect(await staleSetting, isFalse);
      await settle(0);
      expect(backend.rates.last, 1.5);
      expect(backend.rateAttempts.last, 1.25);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(player.position, const Duration(seconds: 42));
      return (
        store: store,
        userGate: userGate,
        reassertGate: reassertGate,
      );
    }

    // P3: the listener call lands first and confirms +
    // persists 1.25x; the duplicate re-assertion then being
    // refused changed nothing on the backend and must not
    // pause a track already sounding at the desired rate.
    test('P3 duplicate re-assert refused after the user '
        'call confirmed the desired rate does not pause',
        () async {
      final h = await duplicateDesiredCalls();
      h.userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, ['ownerA:kids=1.25']);
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
    });

    // P7: the re-assertion hangs across an explicit pause;
    // resume confirms 1.25x and plays. The hanging duplicate
    // then being refused must not pause the resumed track
    // that is already sounding at the desired rate.
    test('P7 hanging duplicate re-assert refused after '
        'pause and resume confirmed the desired rate does '
        'not pause again', () async {
      final h = await duplicateDesiredCalls();
      h.userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, ['ownerA:kids=1.25']);
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
    });

    // P8: the duplicate re-assertion is refused while the
    // listener call for the same intent is still draining.
    // That failure is not the last word: it must not fall
    // back to the adopt 0.75x, drop the pending desired
    // rate, or delete the persist identity / loaded flag.
    // The listener call landing afterwards confirms and
    // persists 1.25x once, and resume keeps it.
    test('P8 duplicate re-assert refused while the user '
        'call still drains keeps the pending desired rate '
        'and its persist, resume keeps 1.25x', () async {
      final h = await duplicateDesiredCalls();
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
      h.userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
      await player.pause();
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
    });

    // Guard: deferring a duplicate failure is not
    // swallowing it. When the last draining call for the
    // intent also fails, the honest fallback/pause runs:
    // label back to the adopt-pending rate, position kept,
    // nothing persisted, resume retries the adopt rate.
    test('P8 last drain also refused falls back and '
        'pauses honestly, resume retries the adopt rate',
        () async {
      final h = await duplicateDesiredCalls();
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      h.userGate.completeError(
        StateError('user call refused last'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 0.75);
      expect(backend.rates.last, 0.75);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
    });
    // E (re-review-8): same duplicate refusal, but the
    // listener call still draining hangs forever. Deferring
    // the failure must not sound the stale 1.5x under the
    // 1.25x label without a bound: a fresh playTimeout
    // bound from the deferred failure pauses honestly
    // (needs-resolve, position kept, nothing persisted),
    // the late landing then settles the desired rate and
    // persists it once, and resume seeks back at 1.25x.
    test('E duplicate re-assert refused and the user drain '
        'hangs past the new bound pauses honestly, late '
        'landing persists once and resume seeks back',
        () async {
      final h = await duplicateDesiredCalls();
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
      // Five times the 60ms bound: the drain never settles.
      await settle(300);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.5);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, isEmpty);
      // The hung listener call landing late settles the
      // desired rate for the resume and persists it once.
      h.userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.paused);
      expect(player.needsResolve, isTrue);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(player.position, const Duration(seconds: 42));
      expect(h.store.writes, ['ownerA:kids=1.25']);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(backend.seeks.last, const Duration(seconds: 42));
      expect(h.store.writes, ['ownerA:kids=1.25']);
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
    });

    // Guard: the deferred-failure bound owns only the
    // surface it was armed on. A next track confirming
    // the desired rate is not paused when it expires.
    test('E guard next confirming the desired rate is not '
        'paused by the deferred-failure bound', () async {
      final h = await duplicateDesiredCalls();
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.rates.last, 1.5);
      await player.next();
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      await settle(160);
      expect(player.current!.id, 'c');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      h.userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
    });

    // Guard: an explicit pause then resume confirms the
    // desired rate itself; the deferred-failure bound
    // armed before the pause must not pause the resumed
    // track when it expires.
    test('E guard pause and resume confirming the desired '
        'rate is not paused by the deferred-failure bound',
        () async {
      final h = await duplicateDesiredCalls();
      h.reassertGate.completeError(
        StateError('duplicate re-assert refused'),
      );
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(backend.rates.last, 1.5);
      await player.pause();
      expect(player.state, EchoPlaybackState.paused);
      await player.resume();
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      await settle(160);
      expect(player.current!.id, 'b');
      expect(player.state, EchoPlaybackState.playing);
      expect(player.needsResolve, isFalse);
      expect(player.rate, 1.25);
      expect(backend.rates.last, 1.25);
      expect(player.position, const Duration(seconds: 42));
      h.userGate.complete();
      await settle(0);
      expect(player.state, EchoPlaybackState.playing);
      expect(player.rate, 1.25);
      expect(h.store.writes, ['ownerA:kids=1.25']);
    });
  });

  group('EchoRateStore (Hive)', () {
    late Directory dir;
    String? identity;
    var incognito = false;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('echo_rate');
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
      identity = 'ownerA:default';
      incognito = false;
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    EchoRateStore store() => EchoRateStore(
      currentIdentity: () => identity,
      incognito: () => incognito,
    );

    test('write/read per identity, only the rate stored',
        () async {
      final s = store();
      expect(s.read(), isNull);
      expect(await s.write(1.5, identity: 'ownerA:default'), isTrue);
      expect(s.read(), 1.5);
      identity = 'ownerB:default';
      expect(s.read(), isNull);
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      expect(box.keys, [EchoRateStore.keyFor('ownerA:default')]);
      expect(box.get(EchoRateStore.keyFor('ownerA:default')), 1.5);
    });

    test('identity flip / incognito refuse the write', () async {
      final s = store();
      identity = 'ownerB:default';
      expect(await s.write(1.5, identity: 'ownerA:default'), isFalse);
      identity = 'ownerA:default';
      incognito = true;
      expect(await s.write(1.5, identity: 'ownerA:default'), isFalse);
      expect(s.read(), isNull);
      incognito = false;
      expect(s.read(), isNull);
    });

    test('corrupt stored values read as fallback', () async {
      final box = Hive.box<dynamic>(EchoLibraryStore.boxName);
      final s = store();
      for (final bad in ['fast', 3.0, 0.2, true]) {
        await box.put(EchoRateStore.keyFor('ownerA:default'), bad);
        expect(s.read(), isNull, reason: '$bad');
      }
    });

    test('forgetProfile purges only that identity', () async {
      final s = store();
      await s.write(1.5, identity: 'ownerA:default');
      identity = 'ownerA:kids';
      await s.write(0.75, identity: 'ownerA:kids');
      await s.forgetProfile('ownerA', 'default');
      identity = 'ownerA:default';
      expect(s.read(), isNull);
      identity = 'ownerA:kids';
      expect(s.read(), 0.75);
    });

    test('incognito flip before backend confirm refuses write',
        () async {
      final s = store();
      player.dispose();
      player = makePlayer(rateStore: s);
      await player.playQueue([_track('a')], 0);
      final gate = Completer<void>();
      backend.rateGates.add(gate);
      final setting = player.setRate(1.75);
      await settle(0);
      incognito = true;
      gate.complete();
      expect(await setting, isTrue);
      await settle(10);
      incognito = false;
      expect(s.read(), isNull);
    });
  });
}
