import 'dart:async';
import 'dart:io';

import 'package:dart_cast/dart_cast.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/dart_cast_adapter.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/features/player/player_dart_cast_panel.dart';
import 'package:hutatsu/l10n/l10n.dart';

const adult = DartCastGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);

dc.CastDevice device(String id, {String name = 'Living Room TV'}) =>
    dc.CastDevice(
      id: id,
      name: name,
      protocol: dc.CastProtocol.dlna,
      address: InternetAddress('192.168.1.50'),
      port: 8009,
    );

class FakeSession extends dc.CastSession {
  FakeSession(super.device);
  final loaded = <dc.CastMedia>[];
  final calls = <String>[];
  Object? pauseError;

  @override
  Future<void> loadMedia(dc.CastMedia media) async {
    calls.add('load');
    loaded.add(media);
  }

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async {
    if (pauseError != null) throw pauseError!;
    calls.add('pause');
  }
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> seek(Duration position) async =>
      calls.add('seek:${position.inSeconds}');
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setSubtitle(dc.CastSubtitle? subtitle) async {}
  @override
  Future<void> disconnect() async => calls.add('disconnect');
}

class FakeEngine implements DartCastEngine {
  List<dc.CastDevice> devices = [device('tv-1')];
  Object? discoveryError;
  bool discoverySilent = false;
  int discoverCalls = 0;
  int connectCalls = 0;
  final sessions = <FakeSession>[];

  @override
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  ) {
    discoverCalls++;
    if (discoveryError != null) {
      return Stream<List<dc.CastDevice>>.error(discoveryError!);
    }
    if (discoverySilent) return const Stream<List<dc.CastDevice>>.empty();
    return Stream<List<dc.CastDevice>>.value(devices);
  }

  @override
  void stopDiscovery() {}

  @override
  Future<dc.CastSession> connect(dc.CastDevice target) async {
    connectCalls++;
    final session = FakeSession(target);
    sessions.add(session);
    return session;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late FakeEngine engine;
  late DartCastGateContext gate;
  late bool nsfw;
  late bool nativeActive;
  late int mediaCalls;
  late DartCastPanelController panel;
  var now = DateTime(2026, 12, 19, 5);

  DartCastMediaRequest media({bool isNsfw = false}) => DartCastMediaRequest(
    url: 'https://cdn.example.com/movie.mp4',
    container: SourceContainer.mp4,
    startAt: const Duration(seconds: 100),
    duration: const Duration(minutes: 20),
    isNsfw: isNsfw,
  );

  setUp(() {
    engine = FakeEngine();
    gate = adult;
    nsfw = false;
    nativeActive = false;
    mediaCalls = 0;
    now = DateTime(2026, 12, 19, 5);
    panel = DartCastPanelController(
      adapter: DartCastAdapter(engine: engine),
      gateProvider: () => gate,
      mediaIsNsfw: () => nsfw,
      mediaProvider: () async {
        mediaCalls++;
        return media(isNsfw: nsfw);
      },
      nativeCastActive: () => nativeActive,
      clock: () => now,
    );
  });

  tearDown(() => panel.dispose());

  test('opening state never discovers or connects', () {
    expect(panel.phase, DartCastPanelPhase.idle);
    expect(engine.discoverCalls, 0);
    expect(engine.connectCalls, 0);
  });

  test('explicit discovery finds targets without connecting', () async {
    await panel.discover();
    expect(panel.phase, DartCastPanelPhase.found);
    expect(panel.targets.single.label, 'Living Room TV');
    expect(engine.connectCalls, 0);
    expect(mediaCalls, 0);
  });

  test('noneFound and unknown are reported honestly', () async {
    engine.devices = const [];
    await panel.discover();
    expect(panel.phase, DartCastPanelPhase.noneFound);
    expect(panel.targets, isEmpty);

    engine.discoverySilent = true;
    await panel.discover();
    expect(panel.phase, DartCastPanelPhase.unknown);
    expect(panel.targets, isEmpty);
  });

  test('gate blocks discovery before the engine is touched', () async {
    for (final blocked in [
      const DartCastGateContext(
        identityLoaded: false,
        isKids: false,
        isIncognito: false,
        adultToggle18: true,
      ),
      const DartCastGateContext(
        identityLoaded: true,
        isKids: true,
        isIncognito: false,
        adultToggle18: true,
      ),
      const DartCastGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: true,
        adultToggle18: true,
      ),
    ]) {
      gate = blocked;
      await panel.discover();
      expect(panel.phase, DartCastPanelPhase.blocked);
    }
    expect(engine.discoverCalls, 0);
  });

  test('NSFW media without the 18+ toggle blocks discovery', () async {
    nsfw = true;
    gate = const DartCastGateContext(
      identityLoaded: true,
      isKids: false,
      isIncognito: false,
      adultToggle18: false,
    );
    await panel.discover();
    expect(panel.phase, DartCastPanelPhase.blocked);
    expect(panel.block, DartCastPanelBlock.nsfwNeedsAdultToggle);
    expect(engine.discoverCalls, 0);
  });

  test('native cast active blocks this path without discovery', () async {
    nativeActive = true;
    await panel.discover();
    expect(panel.phase, DartCastPanelPhase.blocked);
    expect(panel.block, DartCastPanelBlock.nativeCastActive);
    expect(engine.discoverCalls, 0);
  });

  test('explicit pick loads; unknown target is refused untouched', () async {
    await panel.discover();
    await panel.select(
      const DartCastTarget(
        id: 'not-discovered',
        label: 'Nope',
        protocol: DartCastProtocol.dlna,
      ),
    );
    expect(mediaCalls, 0);
    expect(engine.connectCalls, 0);

    await panel.select(panel.targets.single);
    expect(panel.phase, DartCastPanelPhase.active);
    expect(panel.activeTarget?.id, 'tv-1');
    expect(engine.sessions.single.loaded.single.title, isNull);
    expect(engine.sessions.single.loaded.single.imageUrl, isNull);
  });

  test('gate closing during media preparation stops the connect', () async {
    await panel.discover();
    final gated = DartCastPanelController(
      adapter: DartCastAdapter(engine: engine),
      gateProvider: () => gate,
      mediaIsNsfw: () => false,
      mediaProvider: () async {
        gate = const DartCastGateContext(
          identityLoaded: true,
          isKids: true,
          isIncognito: false,
          adultToggle18: true,
        );
        return media();
      },
    );
    addTearDown(gated.dispose);
    await gated.discover();
    await gated.select(gated.targets.single);
    expect(gated.phase, DartCastPanelPhase.blocked);
    expect(gated.block, DartCastPanelBlock.kidsProfile);
    expect(engine.connectCalls, 0);
  });

  test('transport play/pause/seek and disconnect', () async {
    await panel.discover();
    await panel.select(panel.targets.single);
    now = now.add(const Duration(seconds: 30));
    await panel.pause();
    expect(panel.isPlaying, isFalse);
    expect(panel.estimatedPosition, const Duration(seconds: 130));
    await panel.seekBy(const Duration(seconds: -10));
    await panel.play();
    expect(
      engine.sessions.single.calls,
      containsAllInOrder(['load', 'pause', 'seek:120', 'play']),
    );
    await panel.disconnect();
    expect(panel.phase, DartCastPanelPhase.found);
    expect(panel.activeTarget, isNull);
    expect(engine.sessions.single.calls.last, 'disconnect');
  });

  test('gate closing mid-session disconnects on transport', () async {
    await panel.discover();
    await panel.select(panel.targets.single);
    gate = const DartCastGateContext(
      identityLoaded: true,
      isKids: false,
      isIncognito: true,
      adultToggle18: true,
    );
    await panel.pause();
    expect(panel.phase, DartCastPanelPhase.blocked);
    expect(panel.block, DartCastPanelBlock.incognito);
    expect(panel.activeTarget, isNull);
    expect(engine.sessions.single.calls, contains('disconnect'));
    expect(engine.sessions.single.calls, isNot(contains('pause')));
  });

  test('adult toggle revoked mid-session disconnects on transport', () async {
    nsfw = true;
    await panel.discover();
    await panel.select(panel.targets.single);
    expect(panel.phase, DartCastPanelPhase.active);
    // Adult title/poster never reached the target even with toggle on.
    expect(engine.sessions.single.loaded.single.title, isNull);
    expect(engine.sessions.single.loaded.single.imageUrl, isNull);
    gate = const DartCastGateContext(
      identityLoaded: true,
      isKids: false,
      isIncognito: false,
      adultToggle18: false,
    );
    await panel.play();
    expect(panel.phase, DartCastPanelPhase.blocked);
    expect(panel.block, DartCastPanelBlock.nsfwNeedsAdultToggle);
    expect(engine.sessions.single.calls, contains('disconnect'));
  });

  test('transport failure keeps session disconnectable', () async {
    await panel.discover();
    await panel.select(panel.targets.single);
    engine.sessions.single.pauseError = StateError('boom');
    await panel.pause();
    expect(panel.phase, DartCastPanelPhase.active);
    expect(panel.activeTarget, isNotNull);
    await panel.disconnect();
    expect(panel.activeTarget, isNull);
    expect(engine.sessions.single.calls, contains('disconnect'));
  });

  test('disconnect is always allowed from a gated profile', () async {
    await panel.discover();
    await panel.select(panel.targets.single);
    gate = const DartCastGateContext(
      identityLoaded: false,
      isKids: true,
      isIncognito: true,
      adultToggle18: false,
    );
    await panel.disconnect();
    expect(panel.activeTarget, isNull);
    expect(engine.sessions.single.calls, contains('disconnect'));
  });

  test('media provider throw reports failure, not stuck loading',
      () async {
    final throwing = DartCastPanelController(
      adapter: DartCastAdapter(engine: engine),
      gateProvider: () => gate,
      mediaIsNsfw: () => false,
      mediaProvider: () async => throw StateError('proxy failed'),
      clock: () => now,
    );
    addTearDown(throwing.dispose);
    await throwing.discover();
    expect(throwing.phase, DartCastPanelPhase.found);
    await throwing.select(throwing.targets.single);
    expect(throwing.phase, DartCastPanelPhase.failed);
    expect(throwing.block, DartCastPanelBlock.loadFailed);
    expect(throwing.isBusy, isFalse);
    expect(throwing.activeTarget, isNull);
    // Targets stay listed so the user can pick again.
    expect(throwing.targets, hasLength(1));
  });

  test('discovery throw reports failure and search stays usable',
      () async {
    engine.discoveryError = StateError('scan failed');
    await panel.discover();
    expect(panel.phase, isNot(DartCastPanelPhase.discovering));
    expect(panel.isBusy, isFalse);
    engine.discoveryError = null;
    await panel.discover();
    expect(panel.phase, DartCastPanelPhase.found);
  });

  testWidgets('panel shows honest idle state and search is explicit', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: DartCastPanel(controller: panel)),
      ),
    );
    expect(find.text('Cast (AirPlay / DLNA / Chromecast)'), findsOneWidget);
    expect(
      find.text(
        'Devices have not been searched yet. Nothing connects automatically.',
      ),
      findsOneWidget,
    );
    expect(engine.discoverCalls, 0);

    expect(find.text('Search for devices'), findsOneWidget);
    // Discovery itself is covered by the controller tests above; run
    // it in real async here because the adapter's bounded timer +
    // stream-cancel does not settle inside the fake-async zone.
    await tester.runAsync(() => panel.discover());
    await tester.pump();
    expect(engine.discoverCalls, 1);
    expect(panel.phase, DartCastPanelPhase.found);
    expect(find.text('Living Room TV'), findsOneWidget);
    expect(engine.connectCalls, 0);

    await tester.tap(find.text('Living Room TV'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Casting to Living Room TV'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
  });

  testWidgets('panel buttons are D-pad focusable', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: DartCastPanel(controller: panel)),
      ),
    );
    await tester.pump();
    final search = find.widgetWithText(FilledButton, 'Search for devices');
    expect(search, findsOneWidget);
    // Autofocus puts initial focus on the primary action.
    expect(FocusManager.instance.primaryFocus?.context?.widget, isNotNull);
    final button = tester.widget<FilledButton>(search);
    expect(button.autofocus, isTrue);
  });
}
