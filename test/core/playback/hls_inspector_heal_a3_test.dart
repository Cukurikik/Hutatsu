import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/extension_health_heal_loop.dart';
import 'package:hutatsu/core/playback/hls_manifest_inspector.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _master = '''
#EXTM3U
#EXT-X-VERSION:6
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="Japanese",LANGUAGE="ja",DEFAULT=YES,CHANNELS="2",URI="audio/ja.m3u8?token=SECRET"
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="Indonesia",LANGUAGE="id",URI="sub/id.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=5000000,AVERAGE-BANDWIDTH=4200000,RESOLUTION=1920x1080,CODECS="avc1.640028,mp4a.40.2",FRAME-RATE=23.976,AUDIO="aud",SUBTITLES="sub"
v1080/index.m3u8?token=SECRET
#EXT-X-STREAM-INF:BANDWIDTH=1500000,RESOLUTION=854x480,CODECS="hev1.1.6.L120,mp4a.40.2",AUDIO="aud"
https://cdn.example.test/v480.m3u8?sig=SECRET
''';

const _media = '''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:6
#EXT-X-MEDIA-SEQUENCE:42
#EXT-X-KEY:METHOD=AES-128,URI="key.bin?token=SECRET"
#EXTINF:6.006,
seg42.ts
#EXT-X-DISCONTINUITY
#EXTINF:5.5,
seg43.ts
#EXT-X-ENDLIST
''';

void main() {
  group('inspectHlsManifest master', () {
    test('parses variants, codecs, renditions locally', () {
      final r = inspectHlsManifest(_master, baseScheme: 'https');
      expect(r.kind, HlsPlaylistKind.master);
      expect(r.verdict, HlsVerdict.playable);
      expect(r.version, 6);
      expect(r.variants, hasLength(2));
      final top = r.variants.first;
      expect(top.height, 1080);
      expect(top.bandwidth, 5000000);
      expect(top.averageBandwidth, 4200000);
      expect(top.videoCodec, 'H.264');
      expect(top.audioCodec, 'AAC');
      expect(top.frameRate, closeTo(23.976, 0.001));
      expect(top.audioGroup, 'aud');
      expect(r.variants.last.videoCodec, 'HEVC');
      expect(r.renditions.where((e) => e.type == 'AUDIO'), hasLength(1));
      expect(r.renditions.where((e) => e.type == 'SUBTITLES'), hasLength(1));
      expect(r.segmentCount, 0);
    });

    test('safeSummary never leaks url, host, query or token', () {
      final r = inspectHlsManifest(_master, baseScheme: 'https');
      expect(r.safeSummary, isNot(contains('SECRET')));
      expect(r.safeSummary, isNot(contains('cdn.example')));
      expect(r.safeSummary, isNot(contains('token')));
      expect(r.safeSummary, contains('variants=2'));
      for (final d in r.diagnostics) {
        expect(d.message, isNot(contains('SECRET')));
      }
    });

    test('quoted CODECS with commas parses as one attribute', () {
      final attrs = parseHlsAttributeList(
        'BANDWIDTH=100,CODECS="avc1.1,mp4a.2",AUDIO="a"',
      );
      expect(attrs['CODECS'], 'avc1.1,mp4a.2');
      expect(attrs['AUDIO'], 'a');
    });
  });

  group('inspectHlsManifest media', () {
    test('segments, duration, live/vod, encryption', () {
      final r = inspectHlsManifest(_media, baseScheme: 'https');
      expect(r.kind, HlsPlaylistKind.media);
      expect(r.segmentCount, 2);
      expect(r.totalDurationSeconds, closeTo(11.506, 0.001));
      expect(r.isLive, isFalse);
      expect(r.mediaSequence, 42);
      expect(r.encryptionMethod, 'AES-128');
      expect(r.discontinuityCount, 1);
      expect(r.safeSummary, isNot(contains('SECRET')));
    });

    test('no ENDLIST is live', () {
      final r = inspectHlsManifest(
        _media.replaceAll('#EXT-X-ENDLIST', ''),
      );
      expect(r.isLive, isTrue);
      expect(
        r.diagnostics.map((d) => d.code),
        contains('live'),
      );
    });
  });

  group('inspectHlsManifest failure reasons', () {
    test('empty, html and json get plain reasons', () {
      expect(
        inspectHlsManifest('').diagnostics.first.code,
        'empty',
      );
      final html = inspectHlsManifest('<!DOCTYPE html><html>blocked</html>');
      expect(html.verdict, HlsVerdict.broken);
      expect(html.primaryReason, contains('HTML'));
      final json = inspectHlsManifest('{"error":"gone"}');
      expect(json.diagnostics.first.code, 'json-not-playlist');
    });

    test('missing EXTM3U and variant without uri are errors', () {
      final r = inspectHlsManifest(
        '#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS="avc1.1"\n',
      );
      expect(r.verdict, HlsVerdict.broken);
      final codes = r.diagnostics.map((d) => d.code).toList();
      expect(codes, contains('missing-extm3u'));
      expect(codes, contains('variant-without-uri'));
    });

    test('mixed http, unknown codec, missing audio group warn', () {
      final r = inspectHlsManifest('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="x",URI="a.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS="zzzz.1",AUDIO="nope"
http://cdn.example.test/v.m3u8
''', baseScheme: 'https');
      final codes = r.diagnostics.map((d) => d.code).toList();
      expect(codes, contains('mixed-content'));
      expect(codes, contains('variant-unknown-codec'));
      expect(codes, contains('audio-group-missing'));
      expect(r.verdict, HlsVerdict.degraded);
    });

    test('encrypted without key uri is broken', () {
      final r = inspectHlsManifest('''
#EXTM3U
#EXT-X-TARGETDURATION:6
#EXT-X-KEY:METHOD=SAMPLE-AES
#EXTINF:6,
seg.ts
#EXT-X-ENDLIST
''');
      expect(r.verdict, HlsVerdict.broken);
      expect(
        r.diagnostics.map((d) => d.code),
        contains('key-uri-missing'),
      );
    });


    test('audio group missing even with zero renditions; discontinuity-sequence not counted', () {
      final r = inspectHlsManifest('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS="avc1.1,mp4a.40.2",AUDIO="aud"\nv.m3u8\n');
      expect(r.diagnostics.map((d) => d.code), contains('audio-group-missing'));
      final m = inspectHlsManifest('#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-DISCONTINUITY-SEQUENCE:3\n#EXTINF:6,\nseg.ts\n#EXT-X-ENDLIST\n');
      expect(m.discontinuityCount, 0);
    });

    test('codec families', () {
      expect(hlsCodecFamily('avc1.640028'), 'H.264');
      expect(hlsCodecFamily('hvc1.2.4'), 'HEVC');
      expect(hlsCodecFamily('av01.0.08M.10'), 'AV1');
      expect(hlsCodecFamily('mp4a.40.2'), 'AAC');
      expect(hlsCodecFamily('ec-3'), 'Dolby Digital Plus');
      expect(hlsCodecFamily('????'), 'unknown');
    });
  });

  group('ExtensionHealthHealLoop', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    SourceHealthRecord deadAgo(Duration age) => SourceHealthRecord(
      status: SourceHealth.dead,
      reason: 'error',
      checkedAtMs: now.subtract(age).millisecondsSinceEpoch,
    );

    test('healthy and unknown need nothing', () {
      final loop = ExtensionHealthHealLoop();
      expect(
        loop
            .decide(id: 'a', record: null, playbackFailures: 0, now: now)
            .action,
        HealAction.none,
      );
    });

    test('fresh dead waits, stale dead rechecks', () {
      final loop = ExtensionHealthHealLoop();
      expect(
        loop
            .decide(
              id: 'a',
              record: deadAgo(const Duration(minutes: 5)),
              playbackFailures: 0,
              now: now,
            )
            .action,
        HealAction.waitBackoff,
      );
      expect(
        loop
            .decide(
              id: 'a',
              record: deadAgo(const Duration(hours: 2)),
              playbackFailures: 0,
              now: now,
            )
            .action,
        HealAction.recheck,
      );
    });

    test('empty/blocked probe answers clear the dead mark', () {
      final loop = ExtensionHealthHealLoop();
      for (final o in [
        SourceOutcome.empty,
        SourceOutcome.blocked,
        SourceOutcome.slow,
        SourceOutcome.ok,
      ]) {
        expect(
          loop.recordProbeOutcome('a', o, now: now).action,
          HealAction.clearDeadMark,
        );
      }
      expect(loop.stateOf('a').consecutiveProbeFailures, 0);
    });

    test('failures back off exponentially then open the circuit', () {
      final loop = ExtensionHealthHealLoop(maxProbeFailures: 3);
      expect(loop.backoffFor(1), const Duration(minutes: 5));
      expect(loop.backoffFor(2), const Duration(minutes: 10));
      expect(loop.backoffFor(3), const Duration(minutes: 20));
      loop.recordProbeOutcome('a', SourceOutcome.error, now: now);
      loop.recordProbeOutcome('a', SourceOutcome.error, now: now);
      final third = loop.recordProbeOutcome(
        'a',
        SourceOutcome.error,
        now: now,
      );
      expect(third.action, HealAction.waitBackoff);
      expect(third.retryAfter, loop.circuitCooldown);
      // Even a very stale dead mark is parked while the circuit is open.
      expect(
        loop
            .decide(
              id: 'a',
              record: deadAgo(const Duration(days: 30)),
              playbackFailures: 0,
              now: now.add(const Duration(hours: 1)),
            )
            .action,
        HealAction.waitBackoff,
      );
      // After cooldown it earns a fresh recheck; manual reset also works.
      expect(
        loop
            .decide(
              id: 'a',
              record: deadAgo(const Duration(days: 30)),
              playbackFailures: 0,
              now: now.add(const Duration(hours: 13)),
            )
            .action,
        HealAction.recheck,
      );
    });

    test('playback-dead only suggests quarantine, never disables', () {
      final loop = ExtensionHealthHealLoop();
      final d = loop.decide(
        id: 'a',
        record: null,
        playbackFailures: SourceHealthStore.deadAfterTitles,
        now: now,
      );
      expect(d.action, HealAction.suggestQuarantine);
    });
  });

  group('runHealPass with real store', () {
    late Directory tmp;
    late SourceHealthStore store;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('heal_a3');
      Hive.init(tmp.path);
      await SourceHealthStore.init();
      store = SourceHealthStore();
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('probes only stale-dead, caps probes, clears healed', () async {
      final now = DateTime.now();
      // Seed stale dead records directly (record() would stamp fresh).
      final box = Hive.box(SourceHealthStore.boxName);
      for (final id in ['s1', 's2', 's3', 's4']) {
        await box.put(
          id,
          SourceHealthRecord(
            status: SourceHealth.dead,
            reason: 'error',
            checkedAtMs: now
                .subtract(const Duration(hours: 2))
                .millisecondsSinceEpoch,
          ).toMap(),
        );
      }
      var probes = 0;
      final out = await runHealPass(
        loop: ExtensionHealthHealLoop(),
        store: store,
        ids: ['s1', 's2', 's3', 's4', 'healthy'],
        probe: (id) async {
          probes++;
          return SourceOutcome.empty; // answered, just no results = alive
        },
        now: () => now,
        maxProbesPerPass: 2,
      );
      expect(probes, 2);
      expect(out['s1']!.action, HealAction.clearDeadMark);
      expect(out['s3']!.action, HealAction.waitBackoff);
      expect(out['healthy']!.action, HealAction.none);
      expect(store.statusOf(EntityId('s1')), SourceHealth.ok);
      expect(store.recordOf(EntityId('s3'))!.status, SourceHealth.dead);
    });

    test('throwing probe counts as one failure, not a crash', () async {
      final now = DateTime.now();
      final box = Hive.box(SourceHealthStore.boxName);
      await box.put(
        'x',
        SourceHealthRecord(
          status: SourceHealth.dead,
          reason: 'error',
          checkedAtMs: now
              .subtract(const Duration(hours: 2))
              .millisecondsSinceEpoch,
        ).toMap(),
      );
      final loop = ExtensionHealthHealLoop();
      final out = await runHealPass(
        loop: loop,
        store: store,
        ids: ['x'],
        probe: (id) async => throw StateError('boom'),
        now: () => now,
      );
      expect(out['x']!.action, HealAction.waitBackoff);
      expect(loop.stateOf('x').consecutiveProbeFailures, 1);
    });

    test('hanging probe times out as one failure', () async {
      final now = DateTime.now();
      final box = Hive.box(SourceHealthStore.boxName);
      await box.put('hang', SourceHealthRecord(status: SourceHealth.dead, reason: 'error', checkedAtMs: now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch).toMap());
      final loop = ExtensionHealthHealLoop();
      final out = await runHealPass(loop: loop, store: store, ids: ['hang'], probe: (id) => Future<SourceOutcome>.delayed(const Duration(seconds: 5), () => SourceOutcome.ok), now: () => now, probeTimeout: const Duration(milliseconds: 50));
      expect(out['hang']!.action, HealAction.waitBackoff);
      expect(loop.stateOf('hang').consecutiveProbeFailures, 1);
    });
  });
}
