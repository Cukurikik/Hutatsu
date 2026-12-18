import 'dart:async';
import 'dart:io';

import 'package:dart_cast/dart_cast.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/dart_cast_adapter.dart';
import 'package:hutatsu/core/models/video_source.dart';

const adult = DartCastGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);
const adultNoToggle = DartCastGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: false,
);
const kids = DartCastGateContext(
  identityLoaded: true,
  isKids: true,
  isIncognito: false,
  adultToggle18: true,
);
const incognito = DartCastGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: true,
  adultToggle18: true,
);
const unloaded = DartCastGateContext(
  identityLoaded: false,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);

dc.CastDevice device(
  String id, {
  String name = 'Living Room TV',
  dc.CastProtocol protocol = dc.CastProtocol.dlna,
}) => dc.CastDevice(
  id: id,
  name: name,
  protocol: protocol,
  address: InternetAddress('192.168.1.50'),
  port: 8009,
);

class FakeSession extends dc.CastSession {
  FakeSession(super.device);
  final loaded = <dc.CastMedia>[];
  final calls = <String>[];
  Object? loadError;
  Completer<void>? loadGate;

  @override
  Future<void> loadMedia(dc.CastMedia media) async {
    calls.add('load');
    if (loadGate != null) await loadGate!.future;
    if (loadError != null) throw loadError!;
    loaded.add(media);
  }

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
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
  Object? connectError;
  Completer<void>? connectGate;
  int discoverCalls = 0;
  int connectCalls = 0;
  int stopDiscoveryCalls = 0;
  int disposeCalls = 0;
  Duration? lastTimeout;
  Set<dc.CastProtocol>? lastProtocols;
  final sessions = <FakeSession>[];

  @override
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  ) {
    discoverCalls++;
    lastProtocols = protocols;
    lastTimeout = timeout;
    if (discoveryError != null) {
      return Stream<List<dc.CastDevice>>.error(discoveryError!);
    }
    if (discoverySilent) return const Stream<List<dc.CastDevice>>.empty();
    return Stream<List<dc.CastDevice>>.value(devices);
  }

  @override
  void stopDiscovery() => stopDiscoveryCalls++;

  @override
  Future<dc.CastSession> connect(dc.CastDevice target) async {
    connectCalls++;
    if (connectGate != null) await connectGate!.future;
    if (connectError != null) throw connectError!;
    final session = FakeSession(target);
    sessions.add(session);
    return session;
  }

  @override
  Future<void> dispose() async => disposeCalls++;
}

DartCastMediaRequest media({
  String url = 'https://cdn.example.com/video.m3u8',
  SourceContainer container = SourceContainer.hls,
  String? title = 'Some Show',
  String? posterUrl = 'https://cdn.example.com/poster.jpg',
  List<DartCastSubtitleRequest> subtitles = const [],
  bool isNsfw = false,
}) => DartCastMediaRequest(
  url: url,
  container: container,
  title: title,
  posterUrl: posterUrl,
  subtitles: subtitles,
  isNsfw: isNsfw,
);

Future<DartCastAdapter> discovered(FakeEngine engine) async {
  final adapter = DartCastAdapter(engine: engine);
  final result = await adapter.discover(adult);
  expect(result.status, DartCastDiscoveryStatus.found);
  return adapter;
}

void main() {
  group('discovery gate (fail-closed, before any scan)', () {
    for (final (name, context, block) in [
      ('identity not loaded', unloaded, DartCastBlock.identityNotLoaded),
      ('kids', kids, DartCastBlock.kidsProfile),
      ('incognito', incognito, DartCastBlock.incognito),
    ]) {
      test('$name blocks discovery without touching the engine', () async {
        final engine = FakeEngine();
        final adapter = DartCastAdapter(engine: engine);
        final result = await adapter.discover(context);
        expect(result.status, DartCastDiscoveryStatus.blocked);
        expect(result.block, block);
        expect(engine.discoverCalls, 0);
      });
    }

    test('NSFW media without 18+ toggle blocks discovery', () async {
      final engine = FakeEngine();
      final adapter = DartCastAdapter(engine: engine);
      final result = await adapter.discover(adultNoToggle, mediaIsNsfw: true);
      expect(result.block, DartCastBlock.nsfwNeedsAdultToggle);
      expect(engine.discoverCalls, 0);
    });

    test('gate order: identity beats kids beats incognito', () async {
      final engine = FakeEngine();
      final adapter = DartCastAdapter(engine: engine);
      const all = DartCastGateContext(
        identityLoaded: false,
        isKids: true,
        isIncognito: true,
        adultToggle18: false,
      );
      expect(
        (await adapter.discover(all, mediaIsNsfw: true)).block,
        DartCastBlock.identityNotLoaded,
      );
      const kidsIncognito = DartCastGateContext(
        identityLoaded: true,
        isKids: true,
        isIncognito: true,
        adultToggle18: false,
      );
      expect(
        (await adapter.discover(kidsIncognito, mediaIsNsfw: true)).block,
        DartCastBlock.kidsProfile,
      );
    });
  });

  group('discovery honesty', () {
    test('found targets are sanitized, capped, deduped; no auto-connect',
        () async {
      final engine = FakeEngine()
        ..devices = [
          device('a', name: 'TV\u202Eevil\u0007  Room'),
          device('a', name: 'duplicate'),
          device('b', name: '\u200B', protocol: dc.CastProtocol.airplay),
          for (var i = 0; i < 40; i++) device('x$i'),
        ];
      final adapter = DartCastAdapter(engine: engine);
      final result = await adapter.discover(adult);
      expect(result.status, DartCastDiscoveryStatus.found);
      expect(result.targets, hasLength(DartCastAdapter.maxTargets));
      expect(result.targets.first.label, 'TV evil Room');
      expect(result.targets[1].label, 'Cast device');
      expect(result.targets[1].protocol, DartCastProtocol.airplay);
      expect(engine.connectCalls, 0, reason: 'discovery never auto-connects');
      expect(result.logSummary, isNot(contains('evil')));
      expect(result.logSummary, isNot(contains('192.168')));
    });

    test('empty report is noneFound, silence/error is unknown', () async {
      final empty = FakeEngine()..devices = [];
      expect(
        (await DartCastAdapter(engine: empty).discover(adult)).status,
        DartCastDiscoveryStatus.noneFound,
      );
      final silent = FakeEngine()..discoverySilent = true;
      final silentResult = await DartCastAdapter(
        engine: silent,
      ).discover(adult, timeout: const Duration(seconds: 1));
      expect(silentResult.status, DartCastDiscoveryStatus.unknown);
      expect(silentResult.targets, isEmpty);
      final failing = FakeEngine()..discoveryError = StateError('boom');
      final failResult = await DartCastAdapter(engine: failing).discover(adult);
      expect(failResult.status, DartCastDiscoveryStatus.unknown);
      expect(failResult.block, DartCastBlock.discoveryFailed);
    });

    test('timeout is clamped to the adapter bounds', () async {
      final engine = FakeEngine();
      final adapter = DartCastAdapter(engine: engine);
      await adapter.discover(adult, timeout: const Duration(minutes: 5));
      expect(engine.lastTimeout, DartCastAdapter.maxDiscoveryTimeout);
      await adapter.discover(adult, timeout: Duration.zero);
      expect(engine.lastTimeout, DartCastAdapter.minDiscoveryTimeout);
    });

    test('second discovery clears stale targets', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      engine.devices = [];
      await adapter.discover(adult);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(),
      );
      expect(result.block, DartCastBlock.unknownTarget);
      expect(engine.connectCalls, 0);
    });
  });

  group('load gate and metadata', () {
    test('kids/incognito/unloaded load never connects', () async {
      for (final context in [kids, incognito, unloaded]) {
        final engine = FakeEngine();
        final adapter = await discovered(engine);
        final result = await adapter.load(
          context,
          targetId: 'tv-1',
          media: media(),
        );
        expect(result.ok, isFalse);
        expect(engine.connectCalls, 0);
      }
    });

    test('NSFW without toggle blocked; with toggle title/poster still null',
        () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final blocked = await adapter.load(
        adultNoToggle,
        targetId: 'tv-1',
        media: media(isNsfw: true, title: 'Secret Adult Title'),
      );
      expect(blocked.block, DartCastBlock.nsfwNeedsAdultToggle);
      expect(engine.connectCalls, 0);

      final allowed = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(
          isNsfw: true,
          title: 'Secret Adult Title',
          posterUrl: 'https://cdn.example.com/adult.jpg',
        ),
      );
      expect(allowed.ok, isTrue);
      final sent = engine.sessions.single.loaded.single;
      expect(sent.title, isNull, reason: 'adult title never reaches target');
      expect(sent.imageUrl, isNull, reason: 'adult poster never reaches target');
      expect(allowed.logSummary, isNot(contains('Secret')));
      expect(allowed.logSummary, isNot(contains('adult.jpg')));
    });

    test('non-NSFW title is cleaned and poster validated', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(
          title: 'Show\u202E  Name\u0007',
          posterUrl: 'http://cdn.example.com/poster.jpg',
        ),
      );
      expect(result.ok, isTrue);
      final sent = engine.sessions.single.loaded.single;
      expect(sent.title, 'Show Name');
      expect(sent.imageUrl, isNull, reason: 'plain-HTTP poster dropped');
      expect(sent.httpHeaders, isEmpty);
    });

    test('unknown target and torrent container never connect', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      expect(
        (await adapter.load(adult, targetId: 'nope', media: media())).block,
        DartCastBlock.unknownTarget,
      );
      expect(
        (await adapter.load(
          adult,
          targetId: 'tv-1',
          media: media(container: SourceContainer.torrent),
        )).block,
        DartCastBlock.unsupportedContainer,
      );
      expect(engine.connectCalls, 0);
    });
  });

  group('media URL validation', () {
    Future<DartCastBlock?> blockFor(String url) async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(url: url, container: SourceContainer.mp4),
      );
      if (result.ok) {
        expect(engine.sessions.single.loaded.single.url, url);
      } else {
        expect(engine.connectCalls, 0, reason: 'refused URL: $url');
        expect(result.logSummary, isNot(contains('example')));
      }
      return result.block;
    }

    test('credential-bearing URLs are refused', () async {
      for (final url in [
        'https://user:pass@cdn.example.com/v.mp4',
        'https://cdn.example.com/v.mp4?token=abc',
        'https://cdn.example.com/v.mp4?api_key=abc',
        'https://cdn.example.com/v.mp4?X-Amz-Signature=abc',
        'https://cdn.example.com/v.mp4?auth_token=abc',
      ]) {
        expect(await blockFor(url), DartCastBlock.credentialMediaUrl);
      }
    });

    test('public HTTP, loopback, link-local, fragment refused', () async {
      for (final url in [
        'http://cdn.example.com/v.mp4',
        'http://127.0.0.1:8080/v.mp4',
        'https://localhost/v.mp4',
        'http://169.254.1.2/v.mp4',
        'https://cdn.example.com/v.mp4#frag',
        'not a url',
        'file:///etc/passwd',
      ]) {
        expect(await blockFor(url), DartCastBlock.invalidMediaUrl);
      }
    });

    test('clean HTTPS and private-LAN proxy HTTP are accepted', () async {
      expect(await blockFor('https://cdn.example.com/v.mp4?quality=hd'), isNull);
      expect(
        await blockFor('http://192.168.1.5:9000/p/abc123/stream.m3u8'),
        isNull,
      );
      expect(await blockFor('http://10.0.0.9:9000/v.mp4'), isNull);
      expect(await blockFor('http://172.16.0.9:9000/v.mp4'), isNull);
      expect(
        await blockFor('http://172.32.0.9:9000/v.mp4'),
        DartCastBlock.invalidMediaUrl,
        reason: '172.32 is public, not RFC1918',
      );
    });
  });

  group('subtitles', () {
    test('only clean vtt/srt kept, drops counted honestly', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(
          subtitles: const [
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/en.vtt',
              lang: 'en',
              label: 'English',
            ),
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/es.srt',
              lang: 'es',
            ),
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/ja.ass',
              lang: 'ja',
              format: 'ass',
            ),
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/fr.vtt?token=x',
              lang: 'fr',
            ),
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/de.vtt',
              lang: 'not a lang!',
            ),
          ],
        ),
      );
      expect(result.ok, isTrue);
      expect(result.droppedSubtitleCount, 3);
      final sent = engine.sessions.single.loaded.single;
      expect(sent.subtitles.map((s) => s.format), ['vtt', 'srt']);
    });
  });

  group('session lifecycle', () {
    test('same target reuses session; transport and disconnect work',
        () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      await adapter.load(adult, targetId: 'tv-1', media: media());
      await adapter.load(adult, targetId: 'tv-1', media: media());
      expect(engine.connectCalls, 1);
      expect(await adapter.pause(adult), isNull);
      expect(await adapter.seek(adult, const Duration(seconds: -5)), isNull);
      expect(engine.sessions.single.calls, contains('seek:0'));
      await adapter.disconnect();
      expect(engine.sessions.single.calls, contains('disconnect'));
      expect(await adapter.play(adult), DartCastBlock.noActiveSession);
      expect(adapter.activeTargetId, isNull);
    });

    test('connect failure is honest and leaves no session', () async {
      final engine = FakeEngine()..connectError = StateError('refused');
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(),
      );
      expect(result.block, DartCastBlock.connectFailed);
      expect(adapter.activeTargetId, isNull);
      expect(result.logSummary, isNot(contains('refused')));
    });

    test('load failure drops the session', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      await adapter.load(adult, targetId: 'tv-1', media: media());
      engine.sessions.single.loadError = StateError('bad media');
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(),
      );
      expect(result.block, DartCastBlock.loadFailed);
      expect(adapter.activeTargetId, isNull);
      expect(engine.sessions.single.calls, contains('disconnect'));
    });

    test('dispose during connect cannot resurrect a session', () async {
      final engine = FakeEngine()..connectGate = Completer<void>();
      final adapter = await discovered(engine);
      final pending = adapter.load(adult, targetId: 'tv-1', media: media());
      await Future<void>.delayed(Duration.zero);
      await adapter.dispose();
      engine.connectGate!.complete();
      final result = await pending;
      expect(result.block, DartCastBlock.disposed);
      expect(adapter.activeTargetId, isNull);
      expect(engine.sessions.single.calls, contains('disconnect'));
      expect(engine.disposeCalls, 1);
      final after = await adapter.discover(adult);
      expect(after.block, DartCastBlock.disposed);
      await adapter.dispose();
      expect(engine.disposeCalls, 1, reason: 'dispose is idempotent');
    });

    test('disconnect during load drops the session', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      await adapter.load(adult, targetId: 'tv-1', media: media());
      engine.sessions.single.loadGate = Completer<void>();
      final pending = adapter.load(adult, targetId: 'tv-1', media: media());
      await Future<void>.delayed(Duration.zero);
      await adapter.disconnect();
      engine.sessions.single.loadGate!.complete();
      final result = await pending;
      expect(result.block, DartCastBlock.disposed);
      expect(adapter.activeTargetId, isNull);
    });
  });

  group('package logger stays silent', () {
    test('real engine construction forces CastLogger callback to null', () {
      final seen = <String>[];
      dc.CastLogger.setCallback((level, message) => seen.add(message));
      final engine = DartCastRealEngine();
      dc.CastLogger.info('https://cdn.example.com/secret?token=x');
      expect(seen, isEmpty);
      engine.dispose();
    });
  });

  group('adversarial probes', () {
    test('public hostname starting with fc/fd is not private LAN', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      for (final url in [
        'http://fd.example.com/v.mp4',
        'http://fc-cdn.example.com/v.mp4',
        'http://192.168.999.1/v.mp4',
        'https://0x7f000001/v.mp4',
        'https://2130706433/v.mp4',
        'https://0177.0.0.1/v.mp4',
      ]) {
        final result = await adapter.load(
          adult,
          targetId: 'tv-1',
          media: media(url: url, container: SourceContainer.mp4),
        );
        expect(result.block, DartCastBlock.invalidMediaUrl, reason: url);
      }
      expect(engine.connectCalls, 0);
    });

    test('NSFW subtitle labels are scrubbed to language only', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(
          isNsfw: true,
          subtitles: const [
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/en.vtt',
              lang: 'en',
              label: 'Secret Adult Title',
            ),
          ],
        ),
      );
      expect(result.ok, isTrue);
      final sent = engine.sessions.single.loaded.single;
      expect(sent.subtitles.single.label, 'en');
    });

    test('poster with credential query is dropped, load proceeds', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(posterUrl: 'https://cdn.example.com/p.jpg?token=x'),
      );
      expect(result.ok, isTrue);
      expect(engine.sessions.single.loaded.single.imageUrl, isNull);
    });

    test('switching target disconnects the previous session', () async {
      final engine = FakeEngine()
        ..devices = [device('tv-1'), device('tv-2', name: 'Bedroom')];
      final adapter = await discovered(engine);
      await adapter.load(adult, targetId: 'tv-1', media: media());
      await adapter.load(adult, targetId: 'tv-2', media: media());
      expect(engine.connectCalls, 2);
      expect(engine.sessions.first.calls, contains('disconnect'));
      expect(adapter.activeTargetId, 'tv-2');
    });

    test('concurrent discovery is refused, first still completes', () async {
      final engine = FakeEngine();
      final adapter = DartCastAdapter(engine: engine);
      final first = adapter.discover(
        adult,
        timeout: const Duration(seconds: 1),
      );
      final second = await adapter.discover(adult);
      expect(second.block, DartCastBlock.discoveryInProgress);
      expect((await first).status, DartCastDiscoveryStatus.found);
    });

    test('connect timeout reads as connectFailed', () async {
      final engine = FakeEngine()..connectGate = Completer<void>();
      final adapter = DartCastAdapter(
        engine: engine,
        connectTimeout: const Duration(milliseconds: 50),
      );
      await adapter.discover(adult);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(),
      );
      expect(result.block, DartCastBlock.connectFailed);
      engine.connectGate!.complete();
    });

    test('profile turning Kids mid-session drops transport session',
        () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      await adapter.load(adult, targetId: 'tv-1', media: media());
      expect(await adapter.pause(kids), DartCastBlock.kidsProfile);
      expect(adapter.activeTargetId, isNull);
      expect(engine.sessions.single.calls, contains('disconnect'));
    });

    test('subtitle cap drops beyond eight', () async {
      final engine = FakeEngine();
      final adapter = await discovered(engine);
      final result = await adapter.load(
        adult,
        targetId: 'tv-1',
        media: media(
          subtitles: [
            for (var i = 0; i < 11; i++)
              DartCastSubtitleRequest(
                url: 'https://cdn.example.com/s$i.vtt',
                lang: 'en',
              ),
          ],
        ),
      );
      expect(result.droppedSubtitleCount, 3);
      expect(
        engine.sessions.single.loaded.single.subtitles,
        hasLength(DartCastAdapter.maxSubtitles),
      );
    });
  });

}
