import 'dart:async';
import 'dart:io';

import 'package:dart_cast/dart_cast.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/dart_cast_adapter.dart';
import 'package:hutatsu/core/cast/dart_cast_plugin_planner.dart';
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

  @override
  Future<void> loadMedia(dc.CastMedia media) async {
    calls.add('load');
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
  int discoverCalls = 0;
  int connectCalls = 0;
  Completer<void>? connectGate;
  Set<dc.CastProtocol>? lastProtocols;
  final sessions = <FakeSession>[];

  @override
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  ) {
    discoverCalls++;
    lastProtocols = protocols;
    if (discoveryError != null) {
      return Stream<List<dc.CastDevice>>.error(discoveryError!);
    }
    if (discoverySilent) {
      return const Stream<List<dc.CastDevice>>.empty();
    }
    return Stream<List<dc.CastDevice>>.value(devices);
  }

  @override
  void stopDiscovery() {}

  @override
  Future<dc.CastSession> connect(dc.CastDevice target) async {
    connectCalls++;
    if (connectGate != null) await connectGate!.future;
    final session = FakeSession(target);
    sessions.add(session);
    return session;
  }

  @override
  Future<void> dispose() async {}
}

const dlnaProfile = CastPluginTargetProfile(
  id: 'living-room',
  protocol: DartCastProtocol.dlna,
  containers: {SourceContainer.hls, SourceContainer.mp4},
  maxWidth: 1920,
  maxHeight: 1080,
  maxFps: 60,
  maxBitrateKbps: 20000,
);

DartCastMediaRequest media({
  SourceContainer container = SourceContainer.hls,
  bool isNsfw = false,
  List<DartCastSubtitleRequest> subtitles = const [],
}) => DartCastMediaRequest(
  url: 'https://cdn.example.com/video.m3u8',
  container: container,
  title: 'Secret Show Title',
  posterUrl: 'https://cdn.example.com/poster.jpg',
  subtitles: subtitles,
  isNsfw: isNsfw,
);

void main() {
  late FakeEngine engine;
  late DartCastPluginPlanner planner;

  setUp(() {
    engine = FakeEngine();
    planner = DartCastPluginPlanner(
      adapter: DartCastAdapter(engine: engine),
    );
  });

  Future<CastPluginDiscoveryResult> discoverOk() =>
      planner.discover(adult, profiles: [dlnaProfile], consentApproved: true);

  group('gate fail-closed before discovery/session/metadata', () {
    test('kids/incognito/unloaded/consent/plugin-nsfw/media-nsfw '
        'never touch discovery', () async {
      final cases = <(DartCastGateContext, bool, bool, bool, CastPluginBlock)>[
        (kids, true, false, false, CastPluginBlock.kidsProfile),
        (incognito, true, false, false, CastPluginBlock.incognito),
        (unloaded, true, false, false, CastPluginBlock.identityNotLoaded),
        (adult, false, false, false, CastPluginBlock.consentMissing),
        (
          adultNoToggle,
          true,
          true,
          false,
          CastPluginBlock.pluginNsfwNeedsAdultToggle,
        ),
        (
          adultNoToggle,
          true,
          false,
          true,
          CastPluginBlock.nsfwNeedsAdultToggle,
        ),
      ];
      for (final (context, consent, pluginNsfw, mediaNsfw, block) in cases) {
        final result = await planner.discover(
          context,
          profiles: [dlnaProfile],
          consentApproved: consent,
          pluginIsNsfw: pluginNsfw,
          mediaIsNsfw: mediaNsfw,
        );
        expect(result.status, DartCastDiscoveryStatus.blocked);
        expect(result.block, block);
        expect(result.matched, isEmpty);
      }
      expect(engine.discoverCalls, 0);
      expect(engine.connectCalls, 0);
    });

    test('gate order: identity before kids before incognito '
        'before consent', () async {
      const all = DartCastGateContext(
        identityLoaded: false,
        isKids: true,
        isIncognito: true,
        adultToggle18: false,
      );
      final result = await planner.discover(
        all,
        profiles: [dlnaProfile],
        consentApproved: false,
        pluginIsNsfw: true,
        mediaIsNsfw: true,
      );
      expect(result.block, CastPluginBlock.identityNotLoaded);
    });

    test('invalid profiles never touch discovery', () async {
      final invalid = <List<CastPluginTargetProfile>>[
        const [],
        [
          for (var i = 0; i < 9; i++)
            CastPluginTargetProfile(
              id: 'p$i',
              protocol: DartCastProtocol.dlna,
              containers: const {SourceContainer.hls},
            ),
        ],
        const [dlnaProfile, dlnaProfile],
        const [
          CastPluginTargetProfile(
            id: 'Bad Id!',
            protocol: DartCastProtocol.dlna,
            containers: {SourceContainer.hls},
          ),
        ],
        const [
          CastPluginTargetProfile(
            id: 'torrent-ok',
            protocol: DartCastProtocol.dlna,
            containers: {SourceContainer.torrent},
          ),
        ],
        const [
          CastPluginTargetProfile(
            id: 'ass-ok',
            protocol: DartCastProtocol.dlna,
            containers: {SourceContainer.hls},
            subtitleFormats: {'ass'},
          ),
        ],
        const [
          CastPluginTargetProfile(
            id: 'cap-zero',
            protocol: DartCastProtocol.dlna,
            containers: {SourceContainer.hls},
            maxWidth: 0,
          ),
        ],
      ];
      for (final profiles in invalid) {
        final result = await planner.discover(
          adult,
          profiles: profiles,
          consentApproved: true,
        );
        expect(result.block, CastPluginBlock.profileInvalid);
      }
      expect(engine.discoverCalls, 0);
    });

    test('startSession gate blocks before connect', () async {
      await discoverOk();
      final result = await planner.startSession(
        kids,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(result.ok, isFalse);
      expect(result.block, CastPluginBlock.kidsProfile);
      expect(engine.connectCalls, 0);
    });
  });

  group('discovery wiring', () {
    test('matched only declared protocol, honest unmatched count, '
        'never auto-connects', () async {
      engine.devices = [
        device('tv-1'),
        device('cc-1', protocol: dc.CastProtocol.chromecast),
      ];
      final result = await discoverOk();
      expect(result.status, DartCastDiscoveryStatus.found);
      expect(result.matched, hasLength(1));
      expect(result.matched.single.target.id, 'tv-1');
      expect(result.matched.single.profileIds, ['living-room']);
      expect(result.unmatchedCount, 1);
      expect(engine.lastProtocols, {dc.CastProtocol.dlna});
      expect(engine.connectCalls, 0);
      expect(planner.status, CastPluginStatus.targetsFound);
    });

    test('unknown discovery is honest, never claimed available', () async {
      engine.discoveryError = StateError('scan failed');
      final result = await discoverOk();
      expect(result.status, DartCastDiscoveryStatus.unknown);
      expect(result.block, CastPluginBlock.discoveryUnknown);
      expect(result.matched, isEmpty);
      expect(result.statusLabel, contains('tidak diketahui'));
      expect(planner.status, CastPluginStatus.discoveryUnknown);
      expect(engine.connectCalls, 0);
    });

    test('noneFound is honest empty', () async {
      engine.devices = [];
      final result = await discoverOk();
      expect(result.status, DartCastDiscoveryStatus.noneFound);
      expect(result.block, CastPluginBlock.discoveryUnavailable);
      expect(planner.status, CastPluginStatus.noTargets);
    });

    test('blocked discovery forgets previously matched targets', () async {
      await discoverOk();
      final blocked = await planner.discover(
        kids,
        profiles: [dlnaProfile],
        consentApproved: true,
      );
      expect(blocked.block, CastPluginBlock.kidsProfile);
      final start = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(start.block, CastPluginBlock.targetNotDiscovered);
      expect(engine.connectCalls, 0);
    });
  });

  group('session wiring', () {
    test('explicit start loads through adapter, proven caps', () async {
      await discoverOk();
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
        facts: const CastPluginMediaFacts(
          width: 1280,
          height: 720,
          fps: 30,
          bitrateKbps: 8000,
          isHdr: false,
        ),
      );
      expect(result.ok, isTrue);
      expect(result.protocol, DartCastProtocol.dlna);
      expect(result.profileId, 'living-room');
      expect(result.capabilityProven, isTrue);
      expect(engine.connectCalls, 1);
      expect(engine.sessions.single.loaded.single.title, 'Secret Show Title');
      expect(planner.status, CastPluginStatus.sessionActive);
      expect(planner.activeProfileId, 'living-room');
    });

    test('unknown facts leave capabilityProven false, not claimed',
        () async {
      await discoverOk();
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(result.ok, isTrue);
      expect(result.capabilityProven, isFalse);
    });

    test('start without planner discovery never connects', () async {
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(result.block, CastPluginBlock.targetNotDiscovered);
      expect(engine.connectCalls, 0);
    });

    test('capability exceeded and HDR mismatch block before connect',
        () async {
      await discoverOk();
      final over = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
        facts: const CastPluginMediaFacts(width: 3840, height: 2160),
      );
      expect(over.block, CastPluginBlock.capabilityExceeded);
      final hdr = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
        facts: const CastPluginMediaFacts(isHdr: true),
      );
      expect(hdr.block, CastPluginBlock.capabilityExceeded);
      expect(engine.connectCalls, 0);
    });

    test('container outside profile blocks before connect', () async {
      const mp4Only = CastPluginTargetProfile(
        id: 'mp4-only',
        protocol: DartCastProtocol.dlna,
        containers: {SourceContainer.mp4},
      );
      await planner.discover(
        adult,
        profiles: [mp4Only],
        consentApproved: true,
      );
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(result.block, CastPluginBlock.containerUnsupported);
      expect(engine.connectCalls, 0);
    });

    test('adult title/poster never reach target, even with toggle',
        () async {
      await discoverOk();
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(isNsfw: true),
        consentApproved: true,
      );
      expect(result.ok, isTrue);
      final loaded = engine.sessions.single.loaded.single;
      expect(loaded.title, isNull);
      expect(loaded.imageUrl, isNull);
    });

    test('subtitles filtered to declared allowlist with honest count',
        () async {
      const vttOnly = CastPluginTargetProfile(
        id: 'vtt-only',
        protocol: DartCastProtocol.dlna,
        containers: {SourceContainer.hls},
        subtitleFormats: {'vtt'},
      );
      await planner.discover(
        adult,
        profiles: [vttOnly],
        consentApproved: true,
      );
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(
          subtitles: const [
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/en.vtt',
              lang: 'en',
            ),
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/id.srt',
              lang: 'id',
            ),
            DartCastSubtitleRequest(
              url: 'https://cdn.example.com/jp.ass',
              lang: 'ja',
            ),
          ],
        ),
        consentApproved: true,
      );
      expect(result.ok, isTrue);
      expect(result.droppedSubtitleCount, 2);
      expect(engine.sessions.single.loaded.single.subtitles, hasLength(1));
    });

    test('logSummary carries no title, url, label, or device id',
        () async {
      final discovery = await discoverOk();
      final session = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      for (final summary in [discovery.logSummary, session.logSummary]) {
        expect(summary, isNot(contains('Secret')));
        expect(summary, isNot(contains('cdn.example.com')));
        expect(summary, isNot(contains('Living Room')));
        expect(summary, isNot(contains('tv-1')));
      }
    });
  });

  group('transport wiring', () {
    test('play/pause/seek/stop go through the adapter session', () async {
      await discoverOk();
      await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(await planner.play(adult, consentApproved: true), isNull);
      expect(await planner.pause(adult, consentApproved: true), isNull);
      expect(
        await planner.seek(
          adult,
          const Duration(seconds: 42),
          consentApproved: true,
        ),
        isNull,
      );
      expect(await planner.stop(adult, consentApproved: true), isNull);
      expect(
        engine.sessions.single.calls,
        containsAllInOrder(['load', 'play', 'pause', 'seek:42', 'stop']),
      );
    });

    test('profile becoming kids mid-session tears the session down',
        () async {
      await discoverOk();
      await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      final block = await planner.play(kids, consentApproved: true);
      expect(block, CastPluginBlock.kidsProfile);
      expect(engine.sessions.single.calls, contains('disconnect'));
      expect(planner.status, CastPluginStatus.blocked);
      expect(planner.activeProfileId, isNull);
      // Matched targets were forgotten too: no stale reconnect.
      final start = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(start.block, CastPluginBlock.targetNotDiscovered);
      expect(engine.connectCalls, 1);
    });

    test('revoked consent tears the session down', () async {
      await discoverOk();
      await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      final block = await planner.pause(adult, consentApproved: false);
      expect(block, CastPluginBlock.consentMissing);
      expect(engine.sessions.single.calls, contains('disconnect'));
    });

    test('transport without a session is an honest adapter block',
        () async {
      expect(
        await planner.play(adult, consentApproved: true),
        CastPluginBlock.adapterBlocked,
      );
    });

    test('disconnect always allowed and keeps matched targets', () async {
      await discoverOk();
      await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      await planner.disconnect();
      expect(planner.status, CastPluginStatus.targetsFound);
      expect(planner.activeProfileId, isNull);
      final again = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(again.ok, isTrue);
      expect(engine.connectCalls, 2);
    });
  });

  group('adversarial probes', () {
    test('negative facts never prove a capability', () async {
      await discoverOk();
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
        facts: const CastPluginMediaFacts(
          width: -1280,
          height: 0,
          fps: -30,
          bitrateKbps: -1,
          isHdr: false,
        ),
      );
      expect(result.ok, isTrue);
      expect(result.capabilityProven, isFalse);
    });

    test('second same-protocol profile that fits is chosen', () async {
      const small = CastPluginTargetProfile(
        id: 'small-tv',
        protocol: DartCastProtocol.dlna,
        containers: {SourceContainer.hls},
        maxWidth: 854,
        maxHeight: 480,
      );
      await planner.discover(
        adult,
        profiles: [small, dlnaProfile],
        consentApproved: true,
      );
      final result = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
        facts: const CastPluginMediaFacts(
          width: 1280,
          height: 720,
          fps: 30,
          bitrateKbps: 8000,
          isHdr: false,
        ),
      );
      expect(result.ok, isTrue);
      expect(result.profileId, 'living-room');
      expect(result.capabilityProven, isTrue);
    });

    test('discovery during active session keeps honest session status',
        () async {
      await discoverOk();
      await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      engine.devices = [];
      final result = await discoverOk();
      expect(result.status, DartCastDiscoveryStatus.noneFound);
      expect(planner.status, CastPluginStatus.sessionActive);
      expect(await planner.play(adult, consentApproved: true), isNull);
    });

    test('concurrent start is busy, disconnect mid-start wins', () async {
      await discoverOk();
      engine.connectGate = Completer<void>();
      final first = planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      final second = await planner.startSession(
        adult,
        targetId: 'tv-1',
        media: media(),
        consentApproved: true,
      );
      expect(second.block, CastPluginBlock.busy);
      await planner.disconnect();
      engine.connectGate!.complete();
      final firstResult = await first;
      expect(firstResult.ok, isFalse);
      expect(firstResult.adapterBlock, DartCastBlock.disposed);
      expect(planner.activeProfileId, isNull);
      expect(planner.status, isNot(CastPluginStatus.sessionActive));
    });
  });
}
