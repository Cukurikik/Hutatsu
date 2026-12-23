import 'dart:io';

import 'package:dart_cast/dart_cast.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/dart_cast_adapter.dart';
import 'package:hutatsu/core/cast/dart_cast_plugin_planner.dart';
import 'package:hutatsu/core/models/video_source.dart';

const _adult = DartCastGateContext(
  identityLoaded: true,
  isIncognito: false,
  adultToggle18: true,
);
const _closed = DartCastGateContext(
  identityLoaded: true,
  isIncognito: true,
  adultToggle18: true,
);

class _FakeSession extends dc.CastSession {
  _FakeSession(super.device);
  final calls = <String>[];
  @override
  Future<void> loadMedia(dc.CastMedia media) async => calls.add('load');
  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> seek(Duration position) async => calls.add('seek');
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setSubtitle(dc.CastSubtitle? subtitle) async {}
  @override
  Future<void> disconnect() async => calls.add('disconnect');
}

class _FakeEngine implements DartCastEngine {
  int discoverCalls = 0;
  int connectCalls = 0;
  final sessions = <_FakeSession>[];
  @override
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  ) {
    discoverCalls++;
    return Stream.value([
      dc.CastDevice(
        id: 'tv-1',
        name: 'Living Room TV',
        protocol: dc.CastProtocol.dlna,
        address: InternetAddress('192.168.1.50'),
        port: 8009,
      ),
    ]);
  }

  @override
  void stopDiscovery() {}
  @override
  Future<dc.CastSession> connect(dc.CastDevice target) async {
    connectCalls++;
    final session = _FakeSession(target);
    sessions.add(session);
    return session;
  }

  @override
  Future<void> dispose() async {}
}

const _profile = CastPluginTargetProfile(
  id: 'living-room',
  protocol: DartCastProtocol.dlna,
  containers: {SourceContainer.hls, SourceContainer.mp4},
);

void main() {
  test('pin114 cast plugin planner tanpa gate Kids seam, '
      'adapter fondasi + fail-closed lain utuh', () async {
    final plannerSource = File(
      'lib/core/cast/dart_cast_plugin_planner.dart',
    ).readAsStringSync();
    expect(plannerSource.contains('context.isKids'), isFalse);
    final adapterSource = File(
      'lib/core/cast/dart_cast_adapter.dart',
    ).readAsStringSync();
    expect(adapterSource.contains('context.isKids'), isFalse);

    final engine = _FakeEngine();
    final planner = DartCastPluginPlanner(
      adapter: DartCastAdapter(engine: engine),
    );

    // Incognito: seam planner + adapter menolak
    // sebelum discovery engine disentuh.
    final blocked = await planner.discover(
      _closed,
      profiles: [_profile],
      consentApproved: true,
    );
    expect(blocked.status, DartCastDiscoveryStatus.blocked);
    expect(blocked.block, CastPluginBlock.incognito);
    expect(blocked.adapterBlock, isNull);
    expect(blocked.matched, isEmpty);
    expect(engine.discoverCalls, 0);
    expect(engine.connectCalls, 0);

    // Identity/incognito/consent/adultToggle18 tetap
    // fail-closed di seam planner.
    final cases = <(DartCastGateContext, bool, bool, CastPluginBlock)>[
      (
        const DartCastGateContext(
          identityLoaded: false,
          isIncognito: true,
          adultToggle18: false,
        ),
        false,
        true,
        CastPluginBlock.identityNotLoaded,
      ),
      (
        const DartCastGateContext(
          identityLoaded: true,
          isIncognito: true,
          adultToggle18: true,
        ),
        true,
        false,
        CastPluginBlock.incognito,
      ),
      (_adult, false, false, CastPluginBlock.consentMissing),
      (
        const DartCastGateContext(
          identityLoaded: true,
          isIncognito: false,
          adultToggle18: false,
        ),
        true,
        true,
        CastPluginBlock.pluginNsfwNeedsAdultToggle,
      ),
    ];
    for (final (context, consent, pluginNsfw, block) in cases) {
      final result = await planner.discover(
        context,
        profiles: [_profile],
        consentApproved: consent,
        pluginIsNsfw: pluginNsfw,
      );
      expect(result.block, block);
    }
    expect(engine.discoverCalls, 0);

    // Sesi terbuka jalan, lalu konteks incognito: startSession
    // dan transport ditolak + teardown planner.
    final found = await planner.discover(
      _adult,
      profiles: [_profile],
      consentApproved: true,
    );
    expect(found.matched, hasLength(1));
    const media = DartCastMediaRequest(
      url: 'https://cdn.example.com/video.m3u8',
      container: SourceContainer.hls,
      title: 'Judul',
      posterUrl: null,
      subtitles: [],
      isNsfw: false,
    );
    final closedStart = await planner.startSession(
      _closed,
      targetId: 'tv-1',
      media: media,
      consentApproved: true,
    );
    expect(closedStart.ok, isFalse);
    expect(closedStart.block, CastPluginBlock.incognito);
    expect(closedStart.adapterBlock, isNull);
    expect(engine.connectCalls, 0);
    expect(planner.status, CastPluginStatus.blocked);

    await planner.discover(
      _adult,
      profiles: [_profile],
      consentApproved: true,
    );
    final started = await planner.startSession(
      _adult,
      targetId: 'tv-1',
      media: media,
      consentApproved: true,
    );
    expect(started.ok, isTrue);
    final playBlock = await planner.play(_closed, consentApproved: true);
    expect(playBlock, CastPluginBlock.incognito);
    expect(engine.sessions.single.calls, contains('disconnect'));
    expect(planner.status, CastPluginStatus.blocked);
    expect(planner.activeProfileId, isNull);
    final stale = await planner.startSession(
      _adult,
      targetId: 'tv-1',
      media: media,
      consentApproved: true,
    );
    expect(stale.block, CastPluginBlock.targetNotDiscovered);
  });
}
