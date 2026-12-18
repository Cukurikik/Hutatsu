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
  bool isKids = false,
  bool isGuest = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  bool titleAdult = false,
  ProfileId? profileId = const ProfileId('default'),
  String identityKey = 'owner:default',
}) => SourceTransparencyContext(
  identityLoaded: identityLoaded,
  isKids: isKids,
  isGuest: isGuest,
  isIncognito: isIncognito,
  adultToggle18: adultToggle18,
  titleAdult: titleAdult,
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
    test('allowed adult context passes', () {
      expect(ctx().allowed, isTrue);
      expect(ctx(titleAdult: true, adultToggle18: true).allowed, isTrue);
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

    test('kids, guest and incognito are refused', () {
      expect(ctx(isKids: true).block, SourceTransparencyBlock.kids);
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

    test('adult title needs the 18+ toggle', () {
      expect(
        ctx(titleAdult: true).block,
        SourceTransparencyBlock.adultTitle,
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
            (id: EntityId('s$i'), checking: false, skipped: false, hasEpisode: true),
          (id: EntityId('s5'), checking: false, skipped: true, hasEpisode: false),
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
          (id: EntityId('a'), checking: true, skipped: false, hasEpisode: false),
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
        const ProfileId('default'),
        titleKey,
        LastSuccessfulSource(
          sourceId: EntityId('a'),
          name: 'Source A',
          quality: '1080p',
          at: DateTime(2026, 12, 18, 11),
        ),
      );
      final read = store.read(const ProfileId('default'), titleKey);
      expect(read?.name, 'Source A');
      expect(read?.quality, '1080p');
      expect(store.read(const ProfileId('other'), titleKey), isNull);
      await store.record(
        kGuestProfileId,
        titleKey,
        LastSuccessfulSource(sourceId: EntityId('b'), name: 'B'),
      );
      expect(store.read(kGuestProfileId, titleKey), isNull);
      final box = Hive.box(LastSuccessfulSourceStore.boxName);
      for (final v in box.values) {
        expect(v.toString().contains('secret'), isFalse);
        expect(v.toString().contains('http'), isFalse);
      }
    });
  });
}
