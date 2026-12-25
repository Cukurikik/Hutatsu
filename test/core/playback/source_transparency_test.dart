import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/source_transparency.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

SourceTransparencyContext ctx({
  bool identityLoaded = true,
  bool isGuest = false,
  bool isIncognito = false,
  ProfileId? profileId = const ProfileId('default'),
  String identityKey = 'owner:default',
}) => SourceTransparencyContext(
  identityLoaded: identityLoaded,
  isGuest: isGuest,
  isIncognito: isIncognito,
  profileId: profileId,
  identityKey: identityKey,
);

VideoSource stream(String quality, {List<Subtitle> subs = const []}) =>
    VideoSource(
      url: WebUrl('https://cdn.example/v.m3u8?token=secret'),
      quality: quality,
      label: 'https://cdn.example/?signature=secret',
      subtitles: subs,
    );

SourceTransparencyRow row(String id) =>
    SourceTransparencyRow(sourceId: EntityId(id), name: id);

void main() {
  group('privacy gate is fail-closed', () {
    test('allowed identity context passes (no age gate)', () {
      expect(ctx().allowed, isTrue);
      expect(ctx().block, isNull);
    });

    test('unknown identity is refused, never guessed', () {
      expect(
        ctx(identityLoaded: false).block,
        SourceTransparencyBlock.unknownContext,
      );
      expect(
        ctx(profileId: null).block,
        SourceTransparencyBlock.unknownContext,
      );
      expect(
        ctx(identityKey: '').block,
        SourceTransparencyBlock.unknownContext,
      );
    });

    test('guest and incognito are refused', () {
      expect(ctx(isGuest: true).block, SourceTransparencyBlock.guest);
      expect(
        ctx(profileId: kGuestProfileId).block,
        SourceTransparencyBlock.guest,
      );
      expect(
        ctx(isIncognito: true).block,
        SourceTransparencyBlock.incognito,
      );
    });

  });

  group('sanitizing and summarizing', () {
    test('qualities dedupe, sort best first, drop junk', () {
      final out = summarizeQualities([
        stream('720p'),
        stream('1080p'),
        stream('1080P'),
        stream('https://x.example/2160p?token=abc'),
        stream('banana'),
        stream(''),
      ]);
      expect(out, ['1080p', '720p']);
    });

    test('no reported quality stays empty, never invented', () {
      expect(summarizeQualities([stream('')]), isEmpty);
      expect(sanitizeQualityLabel(null), isNull);
      expect(sanitizeQualityLabel('WEB-DL'), 'WEB-DL');
    });

    test('subtitle languages dedupe and drop URL-like labels', () {
      final out = summarizeSubtitleLanguages([
        stream(
          '720p',
          subs: [
            Subtitle(url: WebUrl('https://x/en.vtt'), lang: 'en', label: 'English'),
            Subtitle(url: WebUrl('https://x/id.vtt'), lang: 'id', label: 'Indonesian'),
            Subtitle(url: WebUrl('https://x/en2.vtt'), lang: 'en', label: 'english'),
            Subtitle(
              url: WebUrl('https://x/y.vtt'),
              lang: 'https://x/y.vtt?token=1',
            ),
          ],
        ),
      ]);
      expect(out, ['English', 'Indonesian']);
    });

    test('labels with secrets or bidi controls are refused/stripped', () {
      expect(sanitizeTransparencyLabel('a?token=1'), isNull);
      expect(sanitizeTransparencyLabel('https://x.example'), isNull);
      expect(sanitizeTransparencyLabel('Good\u202eName'), 'GoodName');
    });
  });

  group('probe gate', () {
    late FakeClock clock;
    late SourceProbeGate gate;

    setUp(() {
      clock = FakeClock(DateTime(2026, 12, 18, 12));
      gate = SourceProbeGate(clock: clock);
    });

    SourceTransparencySnapshot snap() => SourceTransparencySnapshot(
      rows: [row('a')],
      checkedAt: gate.now(),
      complete: true,
    );

    test('cache serves within TTL and expires after it', () {
      gate.tryBegin('k')!.finish(snap());
      expect(gate.cached('k'), isNotNull);
      expect(gate.tryBegin('k'), isNull, reason: 'fresh cache, no re-probe');
      expect(gate.tryBegin('k', force: true), isNotNull);
      gate.tryBegin('other')!.release();
      clock.advance(const Duration(minutes: 11));
      expect(gate.cached('k'), isNull);
    });

    test('single-flight and concurrency cap', () {
      final a = gate.tryBegin('a');
      expect(a, isNotNull);
      expect(gate.tryBegin('a', force: true), isNull);
      final b = gate.tryBegin('b');
      expect(b, isNotNull);
      expect(gate.tryBegin('c'), isNull, reason: 'cap is 2');
      a!.release();
      expect(gate.tryBegin('c'), isNotNull);
      b!.release();
    });

    test('failure backs off exponentially', () {
      gate.tryBegin('k')!.fail();
      expect(gate.backoffUntil('k'), isNotNull);
      expect(gate.tryBegin('k', force: true), isNull);
      clock.advance(const Duration(seconds: 31));
      expect(gate.tryBegin('k'), isNotNull);
    });

    test('429 cooldown honors retry-after with floor and cap', () {
      gate.noteRateLimited(EntityId('a'));
      expect(
        gate.cooldownUntil(EntityId('a')),
        DateTime(2026, 12, 18, 12, 15),
      );
      gate.noteRateLimited(
        EntityId('b'),
        retryAfter: const Duration(hours: 2),
      );
      expect(gate.cooldownUntil(EntityId('b')), DateTime(2026, 12, 18, 14));
      gate.noteRateLimited(
        EntityId('c'),
        retryAfter: const Duration(days: 7),
      );
      expect(gate.cooldownUntil(EntityId('c')), DateTime(2026, 12, 19, 12));
      clock.advance(const Duration(minutes: 16));
      expect(gate.isCoolingDown(EntityId('a')), isFalse);
    });

    test('rate-limit classification', () {
      expect(
        sourceProbeRateLimitRetryAfter('rate_limited:90'),
        const Duration(seconds: 90),
      );
      expect(
        sourceProbeRateLimitRetryAfter('DioException status code of 429'),
        Duration.zero,
      );
      expect(sourceProbeRateLimitRetryAfter('socket closed'), isNull);
    });
  });

  group('runner', () {
    late FakeClock clock;
    late SourceProbeGate gate;
    late SourceTransparencyRunner runner;

    setUp(() {
      clock = FakeClock(DateTime(2026, 12, 18, 12));
      gate = SourceProbeGate(clock: clock);
      runner = SourceTransparencyRunner(gate: gate);
    });

    test('full sweep: verdicts, resolve cap, success recorded once', () async {
      final resolved = <String>[];
      final successes = <String>[];
      final rows = [for (var i = 0; i < 6; i++) row('s$i')];
      final snap = await runner.run(
        key: 'k',
        initialRows: rows,
        full: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          for (var i = 0; i < 5; i++)
            (id: EntityId('s$i'), checking: false, skipped: false, hasEpisode: true, rateLimited: false, retryAfter: null),
          (id: EntityId('s5'), checking: false, skipped: true, hasEpisode: false, rateLimited: false, retryAfter: null),
        ]),
        resolveStreams: (id) async {
          resolved.add(id);
          return [stream('1080p')];
        },
        onSuccess: (r) => successes.add(r.sourceId),
      );
      expect(snap, isNotNull);
      expect(resolved, ['s0', 's1', 's2'], reason: 'cap is 3 resolves');
      expect(successes, ['s0']);
      expect(snap!.rows[0].health, SourceTransparencyHealth.available);
      expect(snap.rows[0].qualities, ['1080p']);
      // Available but never resolved: quality stays unknown.
      expect(snap.rows[3].health, SourceTransparencyHealth.available);
      expect(snap.rows[3].qualities, isNull);
      expect(snap.rows[5].health, SourceTransparencyHealth.skipped);
      expect(gate.cached('k'), isNotNull);
    });

    test('auto check resolves only the matched source', () async {
      final resolved = <String>[];
      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a'), row('b')],
        autoSourceId: EntityId('b'),
        cancelled: () => false,
        resolveStreams: (id) async {
          resolved.add(id);
          return [stream('720p')];
        },
      );
      expect(resolved, ['b']);
      expect(snap!.complete, isFalse);
      expect(snap.rows[0].health, SourceTransparencyHealth.unknown);
      expect(snap.rows[1].health, SourceTransparencyHealth.available);
    });

    test('checking without verdict reverts to unknown', () async {
      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a')],
        full: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          (id: EntityId('a'), checking: true, skipped: false, hasEpisode: false, rateLimited: false, retryAfter: null),
        ]),
        resolveStreams: (_) async => [stream('720p')],
      );
      expect(snap!.rows.single.health, SourceTransparencyHealth.unknown);
    });

    test('429 marks the source and cools it down', () async {
      var calls = 0;
      Future<List<VideoSource>> failing(EntityId id) async {
        calls++;
        throw Exception('429 too many requests, retry-after: 3600');
      }

      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a')],
        autoSourceId: EntityId('a'),
        cancelled: () => false,
        resolveStreams: failing,
      );
      expect(
        snap!.rows.single.health,
        SourceTransparencyHealth.rateLimited,
      );
      expect(gate.isCoolingDown(EntityId('a')), isTrue);
      // Next check (forced, past backoff) must not probe it again.
      clock.advance(const Duration(minutes: 11));
      final snap2 = await runner.run(
        key: 'k',
        initialRows: [row('a')],
        autoSourceId: EntityId('a'),
        force: true,
        cancelled: () => false,
        resolveStreams: failing,
      );
      expect(calls, 1);
      expect(
        snap2!.rows.single.health,
        SourceTransparencyHealth.rateLimited,
      );
    });

    test('cancelled check caches nothing and records nothing', () async {
      var successes = 0;
      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a')],
        autoSourceId: EntityId('a'),
        cancelled: () => true,
        resolveStreams: (_) async => [stream('720p')],
        onSuccess: (_) => successes++,
      );
      expect(snap, isNull);
      expect(successes, 0);
      expect(gate.cached('k'), isNull);
      // Lease was released: a later check can run.
      expect(gate.tryBegin('k'), isNotNull);
    });

    test('empty streams are unavailable with known-empty subtitles', () async {
      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a')],
        autoSourceId: EntityId('a'),
        cancelled: () => false,
        resolveStreams: (_) async => const [],
      );
      expect(snap!.rows.single.health, SourceTransparencyHealth.unavailable);
      expect(snap.rows.single.subtitleLanguages, isEmpty);
    });
  });

  group('last successful store', () {
    late Directory tmp;
    late LastSuccessfulSourceStore store;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('src_transparency');
      Hive.init(tmp.path);
      await LastSuccessfulSourceStore.init();
      store = LastSuccessfulSourceStore(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('per-profile isolation, guest refused, no URL persisted', () async {
      final titleKey = sourceTransparencyTitleKey(
        SourceId('src'),
        ShowUrl('https://x.example/show?token=secret'),
      );
      expect(titleKey.contains('secret'), isFalse);
      expect(titleKey.contains('x.example'), isFalse);
      await store.record(
        'ownerA:default',
        const ProfileId('default'),
        titleKey,
        LastSuccessfulSource(
          sourceId: EntityId('a'),
          name: 'Source A',
          quality: '1080p',
          at: DateTime(2026, 12, 18, 11),
        ),
      );
      final read = store.read('ownerA:default', const ProfileId('default'), titleKey);
      expect(read?.name, 'Source A');
      expect(read?.quality, '1080p');
      expect(store.read('ownerA:other', const ProfileId('other'), titleKey), isNull);
      // M2: same profile id, different account — no leak.
      expect(store.read('ownerB:default', const ProfileId('default'), titleKey), isNull);
      await store.record(
        'guest',
        kGuestProfileId,
        titleKey,
        LastSuccessfulSource(sourceId: EntityId('b'), name: 'B'),
      );
      expect(store.read('guest', kGuestProfileId, titleKey), isNull);
      final box = Hive.box(LastSuccessfulSourceStore.boxName);
      for (final v in box.values) {
        expect(v.toString().contains('secret'), isFalse);
        expect(v.toString().contains('http'), isFalse);
      }
    });
  });

  group('fixer regressions M3/M4 + LOW', () {
    test('M4: schemeless/encoded/host-path labels refused, legit pass', () {
      for (final bad in [
        'cdn.example.net/hls/9f3a/master.m3u8',
        'cdn.example.net',
        'ex.co/a9f3',
        '%3A%2F%2Fcdn.example.net%2Fhls',
        'example.com',
        'host:8080/path',
        'a@b.example',
      ]) {
        expect(sanitizeTransparencyLabel(bad), isNull, reason: bad);
      }
      for (final good in [
        'Source A',
        'English',
        'Bahasa Indonesia',
        'pt-BR',
        'Mr. Robot Fans',
        'A / B',
      ]) {
        expect(sanitizeTransparencyLabel(good), good, reason: good);
      }
      expect(sanitizeQualityLabel('1080p ex.co/a9f3'), isNull);
      expect(sanitizeQualityLabel('1080p cdn.example.net/hls'), isNull);
      expect(sanitizeQualityLabel('1080p'), '1080p');
      expect(sanitizeQualityLabel('720p/1080p'), '720p/1080p');
      expect(sanitizeQualityLabel('1080p WEB-DL'), '1080p WEB-DL');
      expect(sanitizeQualityLabel('4K HDR'), '4K HDR');
    });

    test('M3/LOW: 429 needs status context; huge retry-after capped', () {
      expect(sourceProbeRateLimitRetryAfter('episode 429 not found'), isNull);
      expect(sourceProbeRateLimitRetryAfter('id 429 missing'), isNull);
      expect(
        sourceProbeRateLimitRetryAfter('HTTP 429'),
        Duration.zero,
      );
      expect(
        sourceProbeRateLimitRetryAfter('429 Too Many Requests'),
        Duration.zero,
      );
      expect(
        sourceProbeRateLimitRetryAfter(
          'status code of 429 retry-after: 99999999999999999999',
        ),
        SourceProbeGate.maxRateLimitCooldown,
      );
      expect(
        sourceProbeRateLimitRetryAfter('rate_limited:99999999999999999999'),
        SourceProbeGate.maxRateLimitCooldown,
      );
    });

    test('LOW: gate cache evicts oldest past the bound', () {
      final clock = FakeClock(DateTime(2026, 12, 18, 12));
      final gate = SourceProbeGate(clock: clock, maxCacheEntries: 3);
      for (var i = 0; i < 5; i++) {
        gate.tryBegin('k$i')!.finish(
          SourceTransparencySnapshot(
            rows: [row('a')],
            checkedAt: gate.now(),
            complete: true,
          ),
        );
      }
      expect(gate.cached('k0'), isNull);
      expect(gate.cached('k1'), isNull);
      expect(gate.cached('k4'), isNotNull);
    });

    test('M3: forced sweep honors minimum interval', () {
      final clock = FakeClock(DateTime(2026, 12, 18, 12));
      final gate = SourceProbeGate(clock: clock);
      gate.tryBegin('k', force: true, sweep: true)!.release();
      expect(gate.tryBegin('k', force: true, sweep: true), isNull);
      expect(gate.nextSweepAt('k'), isNotNull);
      clock.advance(const Duration(seconds: 31));
      expect(gate.tryBegin('k', force: true, sweep: true), isNotNull);
    });

    test('M3: probe 429 recorded; cooling source verdict ignored; '
        'stale quality cleared', () async {
      final clock = FakeClock(DateTime(2026, 12, 18, 12));
      final gate = SourceProbeGate(clock: clock);
      final runner = SourceTransparencyRunner(gate: gate);
      SourceTransparencyRow stale(String id) => SourceTransparencyRow(
        sourceId: EntityId(id),
        name: id,
        health: SourceTransparencyHealth.available,
        qualities: const ['1080p'],
        subtitleLanguages: const ['English'],
      );
      final snap = await runner.run(
        key: 'k',
        initialRows: [stale('a'), stale('b')],
        full: true,
        force: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          (
            id: EntityId('a'),
            checking: false,
            skipped: false,
            hasEpisode: false,
            rateLimited: true,
            retryAfter: const Duration(hours: 1),
          ),
          (
            id: EntityId('b'),
            checking: false,
            skipped: false,
            hasEpisode: false,
            rateLimited: false,
            retryAfter: null,
          ),
        ]),
        resolveStreams: (_) async => [stream('720p')],
      );
      expect(gate.isCoolingDown(EntityId('a')), isTrue);
      expect(snap!.rows[0].health, SourceTransparencyHealth.rateLimited);
      expect(snap.rows[0].qualities, isNull);
      expect(snap.rows[0].subtitleLanguages, isNull);
      expect(snap.rows[1].health, SourceTransparencyHealth.unavailable);
      expect(snap.rows[1].qualities, isNull);

      // Second forced sweep inside the interval probes nothing,
      // and even past it the cooling source is not resolved.
      var resolves = 0;
      final snap2 = await runner.run(
        key: 'k',
        initialRows: [stale('a')],
        full: true,
        force: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          (
            id: EntityId('a'),
            checking: false,
            skipped: false,
            hasEpisode: true,
            rateLimited: false,
            retryAfter: null,
          ),
        ]),
        resolveStreams: (_) async {
          resolves++;
          return [stream('720p')];
        },
      );
      expect(snap2, isNull, reason: 'min sweep interval');
      clock.advance(const Duration(seconds: 31));
      final snap3 = await runner.run(
        key: 'k',
        initialRows: [stale('a')],
        full: true,
        force: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          (
            id: EntityId('a'),
            checking: false,
            skipped: false,
            hasEpisode: true,
            rateLimited: false,
            retryAfter: null,
          ),
        ]),
        resolveStreams: (_) async {
          resolves++;
          return [stream('720p')];
        },
      );
      expect(resolves, 0, reason: 'cooling source never resolved');
      expect(snap3!.rows.single.health, SourceTransparencyHealth.rateLimited);
      expect(snap3.rows.single.qualities, isNull);
    });

    test('LOW: copyWith can clear, omission keeps', () {
      final r = SourceTransparencyRow(
        sourceId: EntityId('a'),
        name: 'a',
        qualities: const ['1080p'],
      );
      expect(r.copyWith().qualities, ['1080p']);
      expect(r.copyWith(clearQualities: true).qualities, isNull);
    });
  });

  group('fixer regressions M2/M4 store', () {
    late Directory tmp;
    late LastSuccessfulSourceStore store;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('src_transparency2');
      Hive.init(tmp.path);
      await LastSuccessfulSourceStore.init();
      store = LastSuccessfulSourceStore(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('smuggled quality never persisted; corrupt casts safe; '
        'url-shaped id refused', () async {
      await store.record(
        'ownerA:default',
        const ProfileId('default'),
        'tk',
        LastSuccessfulSource(
          sourceId: EntityId('a'),
          name: 'Source A',
          quality: '1080p ex.co/a9f3',
          at: DateTime(2026, 12, 18, 11),
        ),
      );
      final read = store.read('ownerA:default', const ProfileId('default'), 'tk');
      expect(read, isNotNull);
      expect(read!.quality, isNull);
      await store.record(
        'ownerA:default',
        const ProfileId('default'),
        'tk2',
        LastSuccessfulSource(
          sourceId: EntityId('https://cdn.example/x?token=1'),
          name: 'Bad',
        ),
      );
      expect(store.read('ownerA:default', const ProfileId('default'), 'tk2'), isNull);
      // Corrupt record shapes must not throw.
      final box = Hive.box(LastSuccessfulSourceStore.boxName);
      final key = box.keys.first;
      await box.put(key, {'sourceId': 42, 'name': 7, 'quality': true, 'atMs': 'x'});
      expect(store.read('ownerA:default', const ProfileId('default'), 'tk'), isNull);
      await box.put(key, 'not-a-map');
      expect(store.read('ownerA:default', const ProfileId('default'), 'tk'), isNull);
      // Empty identity refused both ways.
      await store.record('', const ProfileId('default'), 'tk3',
          LastSuccessfulSource(sourceId: EntityId('a'), name: 'A'));
      expect(store.read('', const ProfileId('default'), 'tk3'), isNull);
    });
  });

  group('fixer-3 regressions', () {
    test('MED-2: spaced-dot/zero-width/homoglyph host-path labels '
        'refused, legit labels pass', () {
      for (final bad in [
        // Dot loosened with a space on both sides.
        'example . com',
        'ex . co',
        'example . Com',
        'my-host . net',
        // Zero-width/format characters hiding the host shape.
        'example.\u200Bcom',
        'exam\u200Bple.com',
        'example\u2060.com',
        'example.\u00ADcom',
        'cdn.example\u200B.net/watch',
        // Homoglyph TLD / label (Cyrillic \u043E, \u00E9).
        'example.c\u043Em',
        'example.\u0441om',
        'caf\u00E9.com',
        // Confusable dots/slashes outside the old class.
        'cdn\uFE52example\uFE52net',
        'example\u2044watch\u2044abc123',
        'watch\u2044abc123',
        'cdn\u30FBexample\u30FBnet',
        'cdn\u2022example\u2022net',
      ]) {
        expect(sanitizeTransparencyLabel(bad), isNull, reason: bad);
      }
      // A zero-width character in an otherwise clean label is
      // stripped from the result, not shown.
      expect(sanitizeTransparencyLabel('Good\u200BName'), 'GoodName');
      expect(sanitizeTransparencyLabel('Good\u2060 Name'), 'Good Name');
      for (final good in [
        'Dr. Stone',
        'Portugu\u00EAs (Brasil)',
        'Bahasa Indonesia',
        'A / B',
        'pt-BR',
        'A \u2022 B',
        '\u30A2\u30CB\u30E1\u30FB\u6620\u753B',
      ]) {
        expect(sanitizeTransparencyLabel(good), good, reason: good);
      }
      for (final good in [
        '2160p Dolby Vision',
        '1080p WEB-DL',
        '4K HDR',
        '720p/1080p',
        '720p',
        '1080p',
      ]) {
        expect(sanitizeQualityLabel(good), good, reason: good);
      }
    });

    test('MED-2: host-shaped source ids are not storable', () async {
      final tmp = await Directory.systemTemp.createTemp('src_transparency3');
      Hive.init(tmp.path);
      await LastSuccessfulSourceStore.init();
      final store = LastSuccessfulSourceStore(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
      try {
        for (final badId in [
          'cs:example . com',
          'cs:example.\u200Bcom',
          'cs:example.c\u043Em',
          'cs:cdn\uFE52example\uFE52net',
          'cs:example\u2044watch\u2044abc123',
          'cs:cdn\u30FBexample\u30FBnet',
          'cs:cdn\u2022example\u2022net',
          'cs:watch\u2044abc123',
        ]) {
          await store.record(
            'ownerA:default',
            const ProfileId('default'),
            'tk-$badId',
            LastSuccessfulSource(sourceId: EntityId(badId), name: 'Bad'),
          );
          expect(
            store.read('ownerA:default', const ProfileId('default'),
                'tk-$badId'),
            isNull,
            reason: badId,
          );
        }
        await store.record(
          'ownerA:default',
          const ProfileId('default'),
          'tk-good',
          LastSuccessfulSource(
            sourceId: EntityId('cs:CleanSource'),
            name: 'Clean Source',
          ),
        );
        expect(
          store
              .read('ownerA:default', const ProfileId('default'), 'tk-good')
              ?.sourceId,
          EntityId('cs:CleanSource'),
        );
      } finally {
        await Hive.deleteFromDisk();
        if (await tmp.exists()) await tmp.delete(recursive: true);
      }
    });
  });

  group('fixer-2 regressions', () {
    test('M-3: IP/homoglyph/spaced-domain/short-path labels refused, '
        'legit labels pass', () {
      for (final bad in [
        '192.168.1.1',
        '192.168.1.1/hls',
        'cdn\u2024example\u2024net',
        'example\uFF0Ecom\uFF0Fa9f3',
        'cdn\u00B7example\u00B7net',
        'ex .co',
        'ex. co',
        'watch/abc123',
        'embed/xyz',
        'foo/abc123',
      ]) {
        expect(sanitizeTransparencyLabel(bad), isNull, reason: bad);
      }
      for (final good in [
        'Bahasa Indonesia',
        'Dr. Stone',
        'Português (Brasil)',
        'pt-BR',
        'A / B',
      ]) {
        expect(sanitizeTransparencyLabel(good), good, reason: good);
      }
    });

    test('M-3: quality words must be quality vocabulary', () {
      for (final bad in [
        '1080p abc123',
        '1080p example-com',
        '1080p cdn1',
        '1080p 192.168.1.1',
      ]) {
        expect(sanitizeQualityLabel(bad), isNull, reason: bad);
      }
      for (final good in [
        '2160p Dolby Vision',
        '1080p WEB-DL',
        '720p/1080p',
        '4K HDR',
      ]) {
        expect(sanitizeQualityLabel(good), good, reason: good);
      }
    });

    test('M-4: status-line/JSON/header-only 429 recognized, '
        'slug/bare 429 not', () {
      expect(
        sourceProbeRateLimitRetryAfter('HTTP/1.1 429'),
        Duration.zero,
      );
      expect(
        sourceProbeRateLimitRetryAfter('HTTP/2 429 Too Many Requests'),
        Duration.zero,
      );
      expect(
        sourceProbeRateLimitRetryAfter('{"statusCode":429}'),
        Duration.zero,
      );
      expect(
        sourceProbeRateLimitRetryAfter('{"code":429}'),
        Duration.zero,
      );
      expect(
        sourceProbeRateLimitRetryAfter('retry-after: 60'),
        const Duration(seconds: 60),
      );
      expect(
        sourceProbeRateLimitRetryAfter('Retry-After: 999999999'),
        SourceProbeGate.maxRateLimitCooldown,
      );
      expect(sourceProbeRateLimitRetryAfter('http429'), isNull);
      expect(sourceProbeRateLimitRetryAfter('show http429 slug'), isNull);
      expect(sourceProbeRateLimitRetryAfter('episode 429'), isNull);
    });

    test('LOW: prune evicts expired/shortest cooldown first, '
        'bounds backoff map', () {
      final clock = FakeClock(DateTime(2026, 12, 18, 12));
      final gate = SourceProbeGate(clock: clock);
      // Longest cooldown inserted FIRST: insertion-order
      // eviction would drop it; expiry-order must keep it.
      gate.noteRateLimited(
        EntityId('long'),
        retryAfter: const Duration(hours: 24),
      );
      for (var i = 0; i < 300; i++) {
        gate.noteRateLimited(EntityId('s$i'));
      }
      expect(gate.isCoolingDown(EntityId('long')), isTrue);
      final cooling = [
        for (var i = 0; i < 300; i++)
          if (gate.isCoolingDown(EntityId('s$i'))) i,
      ];
      expect(cooling.length, lessThanOrEqualTo(255));
      // Backoff bookkeeping is bounded too.
      for (var i = 0; i < 300; i++) {
        gate.tryBegin('k$i', force: true)?.fail();
      }
      gate.cached('prune-trigger');
      final backingOff = [
        for (var i = 0; i < 300; i++)
          if (gate.backoffUntil('k$i') != null) i,
      ];
      expect(backingOff.length, lessThanOrEqualTo(256));
    });

    test('LOW: available past resolve cap and checking clear '
        'stale quality/subtitles', () async {
      final clock = FakeClock(DateTime(2026, 12, 18, 12));
      final gate = SourceProbeGate(clock: clock);
      final runner = SourceTransparencyRunner(gate: gate);
      SourceTransparencyRow stale(String id) => SourceTransparencyRow(
        sourceId: EntityId(id),
        name: id,
        health: SourceTransparencyHealth.available,
        qualities: const ['2160p'],
        subtitleLanguages: const ['English'],
        checkedAt: DateTime(2026, 12, 18, 11),
      );
      final snap = await runner.run(
        key: 'k',
        initialRows: [stale('a'), stale('b'), stale('c'), stale('d')],
        full: true,
        force: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          for (final id in ['a', 'b', 'c', 'd'])
            (
              id: EntityId(id),
              checking: false,
              skipped: false,
              hasEpisode: true,
              rateLimited: false,
              retryAfter: null,
            ),
        ]),
        resolveStreams: (_) async => [stream('720p')],
      );
      // d is available but past the 3-resolve cap: unknown
      // quality, not last check's 2160p under a fresh time.
      final d = snap!.rows[3];
      expect(d.health, SourceTransparencyHealth.available);
      expect(d.qualities, isNull);
      expect(d.subtitleLanguages, isNull);
      expect(d.checkedAt, DateTime(2026, 12, 18, 12));

      final clock2 = FakeClock(DateTime(2026, 12, 18, 12));
      final runner2 = SourceTransparencyRunner(
        gate: SourceProbeGate(clock: clock2),
      );
      final snap2 = await runner2.run(
        key: 'k',
        initialRows: [stale('a')],
        full: true,
        force: true,
        cancelled: () => false,
        probeStream: () => Stream.fromIterable([
          (
            id: EntityId('a'),
            checking: true,
            skipped: false,
            hasEpisode: false,
            rateLimited: false,
            retryAfter: null,
          ),
        ]),
        resolveStreams: (_) async => [stream('720p')],
      );
      expect(snap2!.rows.single.health, SourceTransparencyHealth.unknown);
      expect(snap2.rows.single.qualities, isNull);
      expect(snap2.rows.single.subtitleLanguages, isNull);
    });
  });

  group('fixer-2 store regressions', () {
    late Directory tmp;
    late LastSuccessfulSourceStore store;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('src_transparency3');
      Hive.init(tmp.path);
      await LastSuccessfulSourceStore.init();
      store = LastSuccessfulSourceStore(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('LOW: domain/path sourceId refused in record and read; '
        'ecosystem ids pass', () async {
      await store.record(
        'ownerA:default',
        const ProfileId('default'),
        'tk',
        LastSuccessfulSource(
          sourceId: EntityId('cdn.example.net/path'),
          name: 'Bad',
        ),
      );
      expect(
        store.read('ownerA:default', const ProfileId('default'), 'tk'),
        isNull,
      );
      await store.record(
        'ownerA:default',
        const ProfileId('default'),
        'tk',
        LastSuccessfulSource(
          sourceId: EntityId('cs:AdultSource'),
          name: 'Good',
          at: DateTime(2026, 12, 18, 11),
        ),
      );
      expect(
        store
            .read('ownerA:default', const ProfileId('default'), 'tk')
            ?.sourceId,
        EntityId('cs:AdultSource'),
      );
      // Pre-seeded corrupt record with a host-shaped id: read
      // applies the same validation as record.
      final box = Hive.box(LastSuccessfulSourceStore.boxName);
      final key = box.keys.first;
      await box.put(key, {
        'sourceId': 'cdn.example.net/path',
        'name': 'Bad',
        'quality': '1080p',
        'atMs': DateTime(2026, 12, 18, 11).millisecondsSinceEpoch,
      });
      expect(
        store.read('ownerA:default', const ProfileId('default'), 'tk'),
        isNull,
      );
    });

    test('LOW: non-finite/huge atMs reads back null, never throws',
        () async {
      await store.record(
        'ownerA:default',
        const ProfileId('default'),
        'tk',
        LastSuccessfulSource(
          sourceId: EntityId('a'),
          name: 'A',
          at: DateTime(2026, 12, 18, 11),
        ),
      );
      final box = Hive.box(LastSuccessfulSourceStore.boxName);
      final key = box.keys.first;
      for (final badAt in [double.nan, double.infinity, 1e30, -1e30]) {
        await box.put(key, {
          'sourceId': 'a',
          'name': 'A',
          'quality': '1080p',
          'atMs': badAt,
        });
        expect(
          store.read('ownerA:default', const ProfileId('default'), 'tk'),
          isNull,
          reason: '$badAt',
        );
      }
    });
  });
  group('fixer-4 regressions', () {
    test('M3: credential and host spellings refused, legit pass', () {
      for (final bad in [
        // Credential vocabulary, plain and leet-spelled.
        'password hunter2',
        'passw0rd',
        'my secret source',
        's3cret',
        'api-key abc',
        'apikey',
        'Bearer abc123',
        'cookie session',
        'session-id abc',
        'private key',
        'credential file',
        'pwd abc',
        'otp 123456',
        // Fullwidth credential punctuation.
        'example\uFF1A8080',
        'user\uFF20example',
        'a\uFF1Ftoken',
        // Host shapes: long loosened TLD, one-letter and
        // hyphenated TLD, underscore-joined, space-joined.
        'example. museum',
        'example. info',
        'example.c',
        'example.c-om',
        'my-host.x-yz',
        'cdn_example_net',
        'example_com',
        'example com',
        'example com.',
        'www example online',
        // IP spellings: loosened, hex, bare integer.
        '192 . 168 . 1 . 1',
        '0x7f000001',
        '2130706433',
      ]) {
        expect(sanitizeTransparencyLabel(bad), isNull, reason: bad);
      }
      for (final good in [
        'Dr. Stone',
        'U.S.A',
        'Anime Online',
        'Bahasa Indonesia',
        'Portugu\u00EAs (Brasil)',
        'Source A',
        'pt-BR',
      ]) {
        expect(sanitizeTransparencyLabel(good), good, reason: good);
      }
      expect(sanitizeQualityLabel('1080p'), '1080p');
      expect(sanitizeQualityLabel('1080p password'), isNull);
    });

    test('M2: cancelling a sweep cancels its subscription, '
        'probes nothing more, caches nothing', () async {
      final gate = SourceProbeGate(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
      final runner = SourceTransparencyRunner(gate: gate);
      var cancelled = false;
      var subscriptionCancelled = false;
      var resolves = 0;
      final controller = StreamController<SourceProbeEvent>(
        onCancel: () => subscriptionCancelled = true,
      );
      final run = runner.run(
        key: 'k',
        initialRows: [row('a'), row('b')],
        full: true,
        cancelled: () => cancelled,
        probeStream: () => controller.stream,
        resolveStreams: (id) async {
          resolves++;
          return [stream('720p')];
        },
      );
      controller.add(
        (id: EntityId('a'), checking: false, skipped: false, hasEpisode: true, rateLimited: false, retryAfter: null),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancelled = true;
      // The runner must notice, cancel the sweep subscription
      // (stopping the underlying probe walk) and return null
      // promptly — not wait out the 25s probe timeout.
      final snap = await run.timeout(const Duration(seconds: 5));
      expect(snap, isNull);
      expect(subscriptionCancelled, isTrue);
      expect(resolves, 0);
      expect(gate.cached('k'), isNull);
      // Lease released: a later check can begin.
      expect(gate.tryBegin('k'), isNotNull);
      await controller.close();
    });

    test('LOW: probe timeout snapshot is incomplete, not full',
        () async {
      final gate = SourceProbeGate(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
      final runner = SourceTransparencyRunner(
        gate: gate,
        probeTimeout: const Duration(milliseconds: 50),
      );
      final controller = StreamController<SourceProbeEvent>();
      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a'), row('b')],
        full: true,
        cancelled: () => false,
        probeStream: () => controller.stream,
        resolveStreams: (id) async => [stream('720p')],
      );
      expect(snap, isNotNull);
      expect(snap!.complete, isFalse);
      expect(
        snap.rows.every(
          (r) => r.health == SourceTransparencyHealth.unknown,
        ),
        isTrue,
      );
      await controller.close();
    });
  });

  group('fixer-5 regressions', () {
    test('sanitizer: defanged/short-IP/spaced-credential labels '
        'refused, legit pass', () {
      for (final bad in [
        // Defanged hosts/URLs.
        'hxxp://example.com/watch',
        'hxxps example com',
        'example[.]com',
        'cdn[.]example[.]net/hls',
        'example(dot)com',
        'example [dot] com',
        'example[/]watch',
        'example dot museum',
        // Short IPv4 spellings.
        '127.1',
        '10.1',
        '192.168',
        '172.16',
        '192.168.1',
        '127.0.1',
        '127.257',
        '0x7f01',
        // Credential vocabulary loosened with spaces or
        // punctuation between the letters.
        'pass word hunter2',
        't o k e n abc',
        's e c r e t',
        'auth key abc',
        'auth-key abc',
        'api key abc',
        'p w d abc',
        'o t p 123456',
      ]) {
        expect(sanitizeTransparencyLabel(bad), isNull, reason: bad);
      }
      for (final good in [
        'Dr. Stone',
        'Studio 5.1',
        'Version 1.2',
        'Anime Online',
        'Bahasa Indonesia',
        'Source A',
        'pt-BR',
      ]) {
        expect(sanitizeTransparencyLabel(good), good, reason: good);
      }
      expect(sanitizeQualityLabel('1080p'), '1080p');
      expect(sanitizeQualityLabel('1080p pass word'), isNull);
    });

    test('cancelWatch timer does not leak when probeStream '
        'throws synchronously', () async {
      final gate = SourceProbeGate(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
      final runner = SourceTransparencyRunner(gate: gate);
      var cancelledCalls = 0;
      final snap = await runner.run(
        key: 'k',
        initialRows: [row('a'), row('b')],
        full: true,
        cancelled: () {
          cancelledCalls++;
          return false;
        },
        probeStream: () => throw StateError('sweep blew up'),
        resolveStreams: (id) async => [stream('720p')],
      );
      expect(snap, isNull);
      expect(gate.cached('k'), isNull);
      // Lease released: a later check can begin.
      expect(gate.tryBegin('k'), isNotNull);
      final callsAtReturn = cancelledCalls;
      // A leaked periodic watch would keep polling cancelled()
      // every 50ms forever.
      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(cancelledCalls, callsAtReturn);
    });
  });

  group('pin216 last source box tipe asing fail-closed', () {
    late Directory tmp;
    late LastSuccessfulSourceStore store;

    LastSuccessfulSource value() => LastSuccessfulSource(
          sourceId: EntityId('a'),
          name: 'Source A',
          quality: '1080p',
          at: DateTime(2026, 12, 18, 11),
        );

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('pin216box1');
      Hive.init(tmp.path);
      store = LastSuccessfulSourceStore(
        clock: FakeClock(DateTime(2026, 12, 18, 12)),
      );
    });

    tearDown(() async {
      await Hive.close();
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    test('pin216 box Object? sah terbaca-tertulis persisten', () async {
      await Hive.openBox<Object?>(LastSuccessfulSourceStore.boxName);
      await store.record(
          'ownerA:default', const ProfileId('default'), 't1', value());
      final read =
          store.read('ownerA:default', const ProfileId('default'), 't1');
      expect(read?.name, 'Source A');
      expect(read?.quality, '1080p');
    });

    test('pin216 box Object sah terbaca-tertulis', () async {
      await Hive.openBox<Object>(LastSuccessfulSourceStore.boxName);
      await store.record(
          'ownerA:default', const ProfileId('default'), 't1', value());
      expect(
          store.read('ownerA:default', const ProfileId('default'), 't1')
              ?.name,
          'Source A');
    });

    test('pin216 box asing int default zero-write utuh', () async {
      final box =
          await Hive.openBox<int>(LastSuccessfulSourceStore.boxName);
      await box.put('sentinel', 7);
      expect(store.read('ownerA:default', const ProfileId('default'), 't1'),
          isNull);
      await store.record(
          'ownerA:default', const ProfileId('default'), 't1', value());
      expect(box.get('sentinel'), 7);
      expect(box.length, 1);
    });

    test('pin216 box tertutup default tanpa throw', () async {
      expect(store.read('ownerA:default', const ProfileId('default'), 't1'),
          isNull);
      await store.record(
          'ownerA:default', const ProfileId('default'), 't1', value());
    });

    test('pin216 mistyped default lalu tertimpa', () async {
      await LastSuccessfulSourceStore.init();
      await store.record(
          'ownerA:default', const ProfileId('default'), 't1', value());
      final box = Hive.box(LastSuccessfulSourceStore.boxName);
      await box.put(box.keys.single, 'junk');
      expect(store.read('ownerA:default', const ProfileId('default'), 't1'),
          isNull);
      await store.record(
          'ownerA:default', const ProfileId('default'), 't1', value());
      expect(
          store.read('ownerA:default', const ProfileId('default'), 't1')
              ?.name,
          'Source A');
    });
  });
}
