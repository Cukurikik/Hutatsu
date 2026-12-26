import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/zmode/playback_resolver.dart';
import 'package:hutatsu/core/zmode/source_matcher.dart';
import 'package:hutatsu/core/zmode/source_score_store.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/zmode/zmode_source_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _show = ZCanonical(ZKind.anime, EntityId('mal:100'));

/// The sweep's match save is real Hive IO: under CI load a single
/// pumpEventQueue can return before episodes/sources are asked.
/// Wait (bounded) for the log entry instead of asserting on a
/// half-landed sweep, which then leaked HiveError after teardown.
Future<void> _waitForLog(_SweepSrc src, String entry) async {
  for (var i = 0; i < 200 && !src.log.contains(entry); i++) {
    await pumpEventQueue();
    if (src.log.contains(entry)) break;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
const _ep2 = 'zm://anime/mal:100/ep/2';

class _SweepSrc implements SourceRepository {
  _SweepSrc({
    required this.aEps,
    required this.bEps,
    this.hangs = const <String>{},
    this.emptySources = const <String>{},
  });

  /// Sources whose explicit stream resolve answers empty.
  final Set<String> emptySources;

  final List<Episode> aEps;
  final List<Episode> bEps;

  /// Sources whose episode call never answers — a real one measured 38s.
  final Set<String> hangs;
  final log = <String>[];

  /// Every category this source was asked for.
  final cats = <String>[];

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<({EntityId id, String name})> get loadedSources => [
    (id: EntityId('src-a'), name: 'A'),
    (id: EntityId('src-b'), name: 'B'),
  ];

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  bool hasSource(SourceId sourceId) => true;

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  // Shown per row by the "Where to watch" sheet.
  @override
  String displayName(SourceId sourceId) => sourceId;

  @override
  Future<List<MediaItem>> search(String q, {String category = 'sub', SourceId? sourceId}) async {
    log.add('search:$sourceId');
    if (sourceId == 'src-a') {
      return [MediaItem(id: EntityId('a'), title: 'FMA', url: WebUrl('https://a/show'), type: ProviderType.anime, sourceId: SourceId('src-a'))];
    }
    if (sourceId == 'src-b') {
      return [MediaItem(id: EntityId('b'), title: 'FMA', url: WebUrl('https://b/show'), type: ProviderType.anime, sourceId: SourceId('src-b'))];
    }
    return const [];
  }

  @override
  Future<List<Episode>> episodes(WebUrl url, {String category = 'sub', SourceId? sourceId}) async {
    log.add('episodes:$url:$sourceId');
    cats.add(category);
    if (hangs.contains(sourceId)) return Completer<List<Episode>>().future;
    if (sourceId == 'src-a') return aEps;
    if (sourceId == 'src-b') return bEps;
    return const [];
  }

  /// When set, explicit stream resolves wait on this gate — for the
  /// Play-consumption window tests.
  Completer<List<VideoSource>>? sourcesGate;

  /// Per-call gates, consumed in call order — for two Play
  /// consumptions of the same winner landing different answers.
  final sourcesGates = <Completer<List<VideoSource>>>[];

  @override
  Future<List<VideoSource>> sources(EpisodeUrl episodeUrl, {SourceId? sourceId, bool fast = false}) async {
    log.add('sources:$episodeUrl:$sourceId');
    if (sourcesGates.isNotEmpty) return sourcesGates.removeAt(0).future;
    final gate = sourcesGate;
    if (gate != null) return gate.future;
    if (emptySources.contains(sourceId)) return const [];
    if (sourceId == 'src-a') return const [VideoSource(url: WebUrl('https://a/stream'))];
    if (sourceId == 'src-b') return const [VideoSource(url: WebUrl('https://b/stream'))];
    return const [];
  }

  @override
  Future<({List<VideoSource> sources, bool done})> polledSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) async {
    log.add('polled:$episodeUrl:$sourceId');
    return (
      sources: await sources(episodeUrl, sourceId: sourceId, fast: true),
      done: true,
    );
  }

  /// Speculative warm calls and cancels, for prefetchMatched tests.
  final speculativeLog = <String>[];
  final cancelledSpeculative = <String>[];
  final revivedSpeculative = <String>[];
  Completer<List<VideoSource>>? speculativeGate;

  /// Models the repository tombstone: a gated speculative resolve
  /// cancelled underneath lands empty unless revived/promoted first.
  bool speculativeCancelled = false;

  @override
  Future<List<VideoSource>> sourcesSpeculative(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) {
    speculativeLog.add('speculative:$episodeUrl:$sourceId');
    final gate = speculativeGate;
    if (gate != null) {
      // A fresh speculative call revives the repository pending
      // resolve, like SourceRepository.sourcesSpeculative.
      speculativeCancelled = false;
      return gate.future.then(
        (streams) => speculativeCancelled ? const <VideoSource>[] : streams,
      );
    }
    return sources(episodeUrl, sourceId: sourceId, fast: true);
  }

  @override
  void cancelPrefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    cancelledSpeculative.add('cancel:$episodeUrl:$sourceId');
    speculativeCancelled = true;
  }

  @override
  void revivePrefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    revivedSpeculative.add('revive:$episodeUrl:$sourceId');
    speculativeCancelled = false;
  }

  @override
  void promotePrefetch(EpisodeUrl episodeUrl, {SourceId? sourceId}) {
    revivedSpeculative.add('promote:$episodeUrl:$sourceId');
    speculativeCancelled = false;
  }
}

void main() {
  late Directory dir;
  late MatchStore store;
  late ZSourcePrefs prefs;
  late SourceHealthStore health;
  late SourceScoreStore scores;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('playback-resolver');
    Hive.init(dir.path);
    await SourceHealthStore.init();
    health = SourceHealthStore();
    store = await MatchStore.open();
    prefs = await ZSourcePrefs.open();
    scores = await SourceScoreStore.open();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  PlaybackResolver resolver({
    required SourceRepository sources,
    required SourceMatcher matcher,
    String? preferred,
    Duration? budget,
  }) {
    if (preferred != null) prefs.set(_show.kind, SourceId(preferred));
    final r = PlaybackResolver(
      matcher: matcher,
      sources: sources,
      store: store,
      prefs: prefs,
      health: health,
      candidates: (_) => [(id: EntityId('src-a'), name: 'A'), (id: EntityId('src-b'), name: 'B')],
      perSourceBudget: budget,
      scores: scores,
    );
    r.bindTitleLookup((_) async => (title: 'FMA', alt: null, malId: MalId(100)));
    return r;
  }

  test('switching a title\'s source drops its cached winners', () async {
    // The reported bug: play an episode, change source, press play — and the
    // OLD source's stream came back until the app was restarted. The episode
    // list refreshed, so the screen looked right; only playback was stale,
    // because sources() answers from _winners before consulting the pin.
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');
    matcher.bindSourceChanged(r.invalidateShow);

    // Played once on A — the winner is now cached for this episode.
    expect((await r.resolveForPlayback(EpisodeUrl(_ep2))).match.sourceId, 'src-a');
    expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');

    // The user switches this title to B.
    await matcher.pinTitleToSource(_show, SourceId('src-b'), title: 'FMA');

    // Without the invalidation this still answered from A's cached winner.
    expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull, reason: 'cached winner survived');
    final streams = await r.sources(EpisodeUrl(_ep2));
    expect(streams.single.url, 'https://b/stream');
  });

  test('a resolved playback credits the source that served it', () async {
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');

    expect((await r.resolveForPlayback(EpisodeUrl(_ep2))).match.sourceId, 'src-a');

    expect(scores.plays(EntityId('src-a')), 1);
    expect(scores.plays(EntityId('src-b')), 0,
        reason: 'only the source that served the stream is credited');
  });

  test('a different show keeps its cached winner', () async {
    // invalidateShow is prefix-matched, so it must not empty the cache for
    // every title that happens to be resolved.
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');
    matcher.bindSourceChanged(r.invalidateShow);

    await r.resolveForPlayback(EpisodeUrl(_ep2));
    expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');

    r.invalidateShow(const ZCanonical(ZKind.anime, EntityId('mal:999')));
    expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a', reason: 'wrong show cleared');
  });

  test('tries second source when first lacks the episode', () async {
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');
    final out = await r.resolveForPlayback(EpisodeUrl(_ep2));
    expect(out.match.sourceId, 'src-b');
    expect(out.episodeUrl, 'https://b/2');
    expect(src.log, contains('sources:https://b/2:src-b'));
  });

  test('prefers pinned source over preferred', () async {
    await store.pin(_show, const SourceMatch(
      sourceId: SourceId('src-a'),
      showUrl: ShowUrl('https://a/show'),
      showId: ShowId('a'),
      showTitle: 'FMA',
      pinned: true,
    ));
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    prefs.set(_show.kind, SourceId('src-b'));
    final r = resolver(sources: src, matcher: matcher);
    final out = await r.resolveForPlayback(EpisodeUrl(_ep2));
    expect(out.match.sourceId, 'src-a');
  });

  test('Continue Watching prewarm asks only the remembered source', () async {
    await store.pin(_show, const SourceMatch(
      sourceId: SourceId('src-a'),
      showUrl: ShowUrl('https://a/show'),
      showId: ShowId('a'),
      showTitle: 'FMA',
      pinned: true,
    ));
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher);

    final streams = await r.prewarmRememberedSource(EpisodeUrl(_ep2));

    expect(streams, isEmpty);
    expect(src.log.where((call) => call.startsWith('sources:')), isEmpty);
    expect(src.log.where((call) => call.endsWith(':src-b')), isEmpty);
  });

  group('prefetchMatched (Detail Z prefetch)', () {
    _SweepSrc sweepSrc({required bool aHasEp2}) => _SweepSrc(
      aEps: [
        const Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        if (aHasEp2)
          const Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );

    PlaybackResolver resolverFor(_SweepSrc src, {String? preferred}) {
      final matcher = SourceMatcher(
        sources: src,
        store: store,
        prefs: prefs,
        candidates: (_) =>
            src.loadedSources.map((e) => (id: EntityId(e.id), name: e.name)).toList(),
      );
      return resolver(sources: src, matcher: matcher, preferred: preferred);
    }

    SourceProbe probeFor(
      String sourceId,
      String episodeUrl, {
      String category = 'sub',
    }) => SourceProbe(
      sourceId: SourceId(sourceId),
      name: sourceId,
      episodeUrl: EpisodeUrl(episodeUrl),
      category: category,
      match: SourceMatch(
        sourceId: SourceId(sourceId),
        showUrl: ShowUrl(
          sourceId == 'src-a' ? 'https://a/show' : 'https://b/show',
        ),
        showId: ShowId(sourceId == 'src-a' ? 'a' : 'b'),
        showTitle: 'FMA',
        pinned: false,
      ),
    );

    test('matched source empty: no Auto Resolve sweep (H1)', () async {
      final src = sweepSrc(aHasEp2: false);
      final r = resolverFor(src);
      final streams = await r.prefetchMatched(
        EpisodeUrl(_ep2),
        SourceId('src-a'),
      );
      expect(streams, isEmpty);
      // src-b was never searched, listed or resolved on the guess.
      expect(src.log.where((call) => call.endsWith(':src-b')), isEmpty);
      expect(src.speculativeLog, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
    });

    test('cancel drops the guessed winner and its stream entry (H2)',
        () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      final streams = await r.prefetchMatched(
        EpisodeUrl(_ep2),
        SourceId('src-a'),
      );
      expect(streams, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      // Dropped under the source's own episode URL, not the zm:// URL.
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
    });

    test('cancel keeps an explicit Play winner', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      await r.resolveForPlayback(EpisodeUrl(_ep2));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    });

    test('cancel in flight: late result writes no winner', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
    });

    test('re-prefetch after cancel revives the running warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final first = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      final second = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await first, isNotEmpty);
      expect(await second, isNotEmpty);
      // One speculative resolve for both schedules, and the revive
      // reached the repository layer whose tombstone would
      // otherwise have landed the warm empty (stream-resolve window).
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      expect(src.revivedSpeculative, ['revive:https://a/2:src-a']);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    });
    // Re-review probe: the warm is gated in flight while an explicit
    // Play sweep lands a winner on a DIFFERENT source. The warm
    // landing afterwards must not overwrite that winner or re-mark
    // it speculative — cancelling the guess keeps the Play winner.
    test(
      'warm landing after an explicit sweep keeps the sweep winner',
      () async {
        final src = _SweepSrc(
          aEps: const [
            Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
            Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
          ],
          bEps: const [
            Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
            Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
          ],
          // Explicit resolve on A answers empty, so the sweep's
          // winner is B while the A guess is still gated.
          emptySources: const {'src-a'},
        );
        src.speculativeGate = Completer<List<VideoSource>>();
        final r = resolverFor(src);
        final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
        await pumpEventQueue();
        expect(src.speculativeLog, ['speculative:https://a/2:src-a']);

        final played = await r.resolveForPlayback(EpisodeUrl(_ep2));
        expect(played.match.sourceId, 'src-b');
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b');

        src.speculativeGate!.complete(const [
          VideoSource(url: WebUrl('https://a/stream')),
        ]);
        expect(await warm, isNotEmpty);
        // The late guess did not overwrite the explicit winner...
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b');
        // ...and cancelling it cannot drop the Play winner either.
        r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b');
        expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      },
    );

    // A speculative warm never persists a MatchStore guess: no
    // viewing trace, and a match deleted mid-warm stays deleted.
    test('warm never persists a MatchStore guess', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      final streams = await r.prefetchMatched(
        EpisodeUrl(_ep2),
        SourceId('src-a'),
      );
      expect(streams, isNotEmpty);
      expect(store.get(_show, SourceId('src-a')), isNull);
    });

    test('match deleted mid-warm is not re-persisted', () async {
      await store.save(
        _show,
        const SourceMatch(
          sourceId: SourceId('src-a'),
          showUrl: ShowUrl('https://a/show'),
          showId: ShowId('a'),
          showTitle: 'FMA',
          pinned: false,
        ),
      );
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      await store.forget(_show, SourceId('src-a'));
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isNotEmpty);
      expect(store.get(_show, SourceId('src-a')), isNull);
    });

    // Incognito: a speculative winner that already landed is never
    // consumed or promoted by an explicit path — it is dropped and
    // the episode resolves fresh. Checked on all three entry points.
    Future<PlaybackResolver> landedWarm(_SweepSrc src) async {
      final r = resolverFor(src);
      final streams = await r.prefetchMatched(
        EpisodeUrl(_ep2),
        SourceId('src-a'),
      );
      expect(streams, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      src.log.clear();
      IncognitoMode.notifier.value = true;
      addTearDown(() => IncognitoMode.notifier.value = false);
      return r;
    }

    test('incognito sources() drops a landed speculative winner', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = await landedWarm(src);
      final streams = await r.sources(EpisodeUrl(_ep2), fast: true);
      expect(streams.single.url, 'https://a/stream');
      // Fresh sweep (search ran), guess cancelled — not consumed.
      expect(src.log, contains('search:src-a'));
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      // The winner is explicit now: a prefetch cancel keeps it.
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    });

    test(
      'incognito resolveProgressive drops a landed speculative winner',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = await landedWarm(src);
        final first = await r.resolveProgressive(EpisodeUrl(_ep2)).first;
        expect(first.streams.single.url, 'https://a/stream');
        expect(src.log, contains('search:src-a'));
        expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
        r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      },
    );

    test('incognito polledSources drops a landed speculative winner',
        () async {
      final src = sweepSrc(aHasEp2: true);
      final r = await landedWarm(src);
      final polled = await r.polledSources(EpisodeUrl(_ep2));
      expect(polled.sources.single.url, 'https://a/stream');
      expect(src.log, contains('search:src-a'));
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    });

    // MEDIUM probe: warm landed, Play sources(fast) is consuming the
    // winner while its stream resolve is still gated, and the Detail
    // cancel lands synchronously in that window. Promotion is
    // synchronous now, so the cancel drops neither the winner nor
    // its resolved entry.
    test('cancel during sources() consumption keeps the winner', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      src.sourcesGate = Completer<List<VideoSource>>();
      final play = r.sources(EpisodeUrl(_ep2), fast: true);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      src.sourcesGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await play, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(src.cancelledSpeculative, isEmpty);
    });

    // Same window on the progressive hit path.
    test(
      'cancel during resolveProgressive consumption keeps the winner',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = resolverFor(src);
        await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        src.sourcesGate = Completer<List<VideoSource>>();
        final first = r.resolveProgressive(EpisodeUrl(_ep2)).first;
        await pumpEventQueue();
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        src.sourcesGate!.complete(const [
          VideoSource(url: WebUrl('https://a/stream')),
        ]);
        expect((await first).streams, isNotEmpty);
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        expect(src.cancelledSpeculative, isEmpty);
      },
    );

    // Consumption that lands nothing hands provenance back: the
    // cancel inside the window is a no-op, the NEXT cancel drops
    // the unused guess.
    test('empty sources() consumption restores provenance', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      src.sourcesGate = Completer<List<VideoSource>>();
      final play = r.sources(EpisodeUrl(_ep2), fast: true);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      src.sourcesGate!.complete(const []);
      expect(await play, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(src.cancelledSpeculative, isEmpty);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
    });


    // Re-review probe (restore provenance): warm src-a landed, Play A
    // consumes the guessed winner gated empty while Play B consumes
    // the IDENTICAL winner gated non-empty. A landing empty must not
    // hand provenance back over B's consumption — the Detail cancel
    // afterwards keeps the winner B is using. Checked on every
    // consumption path: sources, resolveProgressive, polled, sweep.
    Future<PlaybackResolver> warmSrcA(_SweepSrc src) async {
      final r = resolverFor(src);
      await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      return r;
    }

    const aStream = [VideoSource(url: WebUrl('https://a/stream'))];

    test('empty A does not re-mark winner B consumed via sources', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = await warmSrcA(src);
      final gateA = Completer<List<VideoSource>>();
      final gateB = Completer<List<VideoSource>>();
      src.sourcesGates.addAll([gateA, gateB]);
      final a = r.sources(EpisodeUrl(_ep2), fast: true);
      final b = r.sources(EpisodeUrl(_ep2), fast: true);
      gateB.complete(aStream);
      expect(await b, isNotEmpty);
      gateA.complete(const []);
      expect(await a, isEmpty);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(src.cancelledSpeculative, isEmpty);
    });

    test(
      'empty A does not re-mark winner B consumed via resolveProgressive',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = await warmSrcA(src);
        final gateA = Completer<List<VideoSource>>();
        final gateB = Completer<List<VideoSource>>();
        src.sourcesGates.addAll([gateA, gateB]);
        final a = r.sources(EpisodeUrl(_ep2), fast: true);
        final b = r.resolveProgressive(EpisodeUrl(_ep2)).first;
        await pumpEventQueue();
        gateB.complete(aStream);
        expect((await b).streams, isNotEmpty);
        gateA.complete(const []);
        expect(await a, isEmpty);
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        expect(src.cancelledSpeculative, isEmpty);
      },
    );

    // Abort variant: A is the progressive consumption, aborted while
    // gated; B already consumed the identical winner via sources.
    test(
      'aborted progressive A does not re-mark winner B consumed',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = await warmSrcA(src);
        final gateA = Completer<List<VideoSource>>();
        final gateB = Completer<List<VideoSource>>();
        src.sourcesGates.addAll([gateA, gateB]);
        final a = r.resolveProgressive(EpisodeUrl(_ep2)).first;
        await pumpEventQueue();
        final b = r.sources(EpisodeUrl(_ep2), fast: true);
        gateB.complete(aStream);
        expect(await b, isNotEmpty);
        r.abortSweeps();
        await expectLater(a, throwsA(isA<PlaybackAborted>()));
        gateA.complete(const []);
        await pumpEventQueue();
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        expect(src.cancelledSpeculative, isEmpty);
      },
    );

    test('empty A does not re-mark winner B polled', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = await warmSrcA(src);
      final gateA = Completer<List<VideoSource>>();
      final gateB = Completer<List<VideoSource>>();
      src.sourcesGates.addAll([gateA, gateB]);
      final a = r.sources(EpisodeUrl(_ep2), fast: true);
      final b = r.polledSources(EpisodeUrl(_ep2));
      gateB.complete(aStream);
      expect((await b).sources, isNotEmpty);
      gateA.complete(const []);
      expect(await a, isEmpty);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(src.cancelledSpeculative, isEmpty);
    });

    // Sweep variant: B's explicit sweep re-writes the identical
    // winner (same episode url, same source) while A is gated empty.
    // Write-generation identity, not field equality, decides.
    test('empty A does not re-mark identical winner B sweep wrote', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = await warmSrcA(src);
      final gateA = Completer<List<VideoSource>>();
      final gateSweepA = Completer<List<VideoSource>>();
      final gateSweepB = Completer<List<VideoSource>>();
      src.sourcesGates.addAll([gateA, gateSweepA, gateSweepB]);
      final a = r.sources(EpisodeUrl(_ep2), fast: true);
      final b = r.resolveForPlayback(EpisodeUrl(_ep2));
      await pumpEventQueue();
      gateSweepA.complete(aStream);
      gateSweepB.complete(
        const [VideoSource(url: WebUrl('https://b/stream'))],
      );
      expect((await b).match.sourceId, 'src-a');
      gateA.complete(const []);
      expect(await a, isEmpty);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(src.cancelledSpeculative, isEmpty);
    });

    // Refcount, not a one-way promotion: when EVERY consumption
    // lands empty, the last one hands provenance back and the
    // cancel drops the unused guess. A cancel while B is still
    // in flight drops nothing.
    test('all consumptions empty: last restores provenance', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = await warmSrcA(src);
      final gateA = Completer<List<VideoSource>>();
      final gateB = Completer<List<VideoSource>>();
      src.sourcesGates.addAll([gateA, gateB]);
      final a = r.sources(EpisodeUrl(_ep2), fast: true);
      final b = r.sources(EpisodeUrl(_ep2), fast: true);
      gateA.complete(const []);
      expect(await a, isEmpty);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      gateB.complete(const []);
      expect(await b, isEmpty);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
    });

    // Re-review probe (pending restore): the empty consumption
    // lands while an explicit sweep for the same key is still in
    // flight, so its provenance restore is deferred by the sweep
    // guard. The sweep then fails WITHOUT writing a winner: the
    // deferred restore must close when the sweep settles, or
    // cancel/incognito no longer recognise the guess. A cancel
    // mid-sweep must not tombstone the explicit candidate resolve.
    test(
      'empty consumption during a failing sweep restores provenance',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = await warmSrcA(src);
        final gateConsume = Completer<List<VideoSource>>();
        final gateSweepA = Completer<List<VideoSource>>();
        final gateSweepB = Completer<List<VideoSource>>();
        src.sourcesGates.addAll([gateConsume, gateSweepA, gateSweepB]);
        final consume = r.sources(EpisodeUrl(_ep2), fast: true);
        final sweep = r.resolveForPlayback(EpisodeUrl(_ep2));
        await pumpEventQueue();
        gateConsume.complete(const []);
        expect(await consume, isEmpty);
        // Mid-sweep cancel: no tombstone on the explicit candidate
        // resolve, and the winner survives while the sweep runs.
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        expect(src.cancelledSpeculative, isEmpty);
        gateSweepA.complete(const []);
        gateSweepB.complete(const []);
        await expectLater(sweep, throwsA(isA<EpisodeNotAvailable>()));
        // Sweep wrote no winner, so provenance is back: the next
        // cancel drops the unused guess and its stream entry.
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
        expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      },
    );

    // Abort variant of the pending-restore probe: the sweep is
    // abandoned mid-flight and writes no winner either.
    test(
      'empty consumption during an aborted sweep restores provenance',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = await warmSrcA(src);
        final gateConsume = Completer<List<VideoSource>>();
        final gateSweepA = Completer<List<VideoSource>>();
        final gateSweepB = Completer<List<VideoSource>>();
        src.sourcesGates.addAll([gateConsume, gateSweepA, gateSweepB]);
        final consume = r.sources(EpisodeUrl(_ep2), fast: true);
        final sweep = r.resolveForPlayback(EpisodeUrl(_ep2));
        await pumpEventQueue();
        gateConsume.complete(const []);
        expect(await consume, isEmpty);
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        expect(src.cancelledSpeculative, isEmpty);
        r.abortSweeps();
        await expectLater(sweep, throwsA(isA<PlaybackAborted>()));
        gateSweepA.complete(const []);
        gateSweepB.complete(const []);
        await pumpEventQueue();
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
        expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      },
    );

    // Same deferred restore, but the sweep SUCCEEDS and re-writes
    // the identical winner (same episode url, same source) as a new
    // explicit write: closing the pending restore must not re-mark
    // that winner speculative, so the cancel keeps it.
    test(
      'sweep success writing identical winner keeps it explicit',
      () async {
        final src = sweepSrc(aHasEp2: true);
        final r = await warmSrcA(src);
        final gateConsume = Completer<List<VideoSource>>();
        final gateSweepA = Completer<List<VideoSource>>();
        final gateSweepB = Completer<List<VideoSource>>();
        src.sourcesGates.addAll([gateConsume, gateSweepA, gateSweepB]);
        final consume = r.sources(EpisodeUrl(_ep2), fast: true);
        final sweep = r.resolveForPlayback(EpisodeUrl(_ep2));
        await pumpEventQueue();
        gateConsume.complete(const []);
        expect(await consume, isEmpty);
        // Mid-sweep cancel does not tombstone the candidate resolve:
        // the sweep still lands its winner below.
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(src.cancelledSpeculative, isEmpty);
        gateSweepA.complete(aStream);
        gateSweepB.complete(
          const [VideoSource(url: WebUrl('https://b/stream'))],
        );
        expect((await sweep).match.sourceId, 'src-a');
        r.cancelPrefetchedMatched(
          EpisodeUrl(_ep2),
          sourceId: SourceId('src-a'),
        );
        expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
        expect(src.cancelledSpeculative, isEmpty);
      },
    );

    // LOW2 probe: invalidateShow while the warm is still in flight
    // tombstones it — the old source's winner must not return when
    // the guess lands. Re-scheduling afterwards retries fresh.
    test('invalidateShow tombstones an in-flight warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      r.invalidateShow(_show);
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      // A fresh schedule after the invalidation warms for real.
      src.speculativeGate = null;
      src.speculativeCancelled = false;
      final streams = await r.prefetchMatched(
        EpisodeUrl(_ep2),
        SourceId('src-a'),
      );
      expect(streams, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    });

    // Re-review probe: invalidateShow tombstones the warm, so a Play
    // afterwards must not join/promote the stale guess back to life
    // (that wrote the OLD source's winner after the switch). Play
    // sweeps on the new source while the guess is still gated; the
    // guess then lands empty and writes nothing. Both join paths.
    test('sources() does not join a warm stale after invalidateShow',
        () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src, preferred: 'src-b');
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      r.invalidateShow(_show);
      final play = r.sources(EpisodeUrl(_ep2), fast: true);
      await _waitForLog(src, 'sources:https://b/2:src-b');
      // The sweep ran instead of waiting on the gated guess.
      expect(src.log, contains('sources:https://b/2:src-b'));
      expect(src.revivedSpeculative, isEmpty,
          reason: 'stale warm must not be promoted');
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect((await play).single.url, 'https://b/stream');
      expect(await warm, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b');
    });

    test('resolveProgressive does not join a stale warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src, preferred: 'src-b');
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      r.invalidateShow(_show);
      final first = r.resolveProgressive(EpisodeUrl(_ep2)).first;
      await _waitForLog(src, 'sources:https://b/2:src-b');
      expect(src.log, contains('sources:https://b/2:src-b'));
      expect(src.revivedSpeculative, isEmpty,
          reason: 'stale warm must not be promoted');
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect((await first).match.sourceId, 'src-b');
      expect(await warm, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b');
    });

    // Re-scheduling the same guess after invalidateShow must not
    // revive the tombstoned warm either: a fresh warm starts on the
    // current generation, and the stale one lands write-free
    // without cancelling the fresh guess's repository resolve.
    test('re-prefetch after invalidateShow starts a fresh warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final first = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      r.invalidateShow(_show);
      final second = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, hasLength(2),
          reason: 'stale warm was revived instead of replaced');
      expect(src.revivedSpeculative, isEmpty,
          reason: 'stale warm must not be revived');
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await first, isEmpty);
      expect(await second, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    });

    // Re-review probe: useProbed promoted EVERY warm for the
    // episode, so picking src-b made the src-a guess explicit and
    // cancel-proof, and it landed over the pick. Only the picked
    // source's warm may be promoted; the other guess stays
    // speculative, writes no winner over the pick, and its cancel
    // still drops what it cached.
    test('useProbed does not promote another source warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      await r.useProbed(EpisodeUrl(_ep2), probeFor('src-b', 'https://b/2'));
      expect(src.revivedSpeculative, isEmpty,
          reason: 'another source warm must not be promoted');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b',
          reason: 'the pick must own the sub winner key playback reads');
      // Play reads the pick at once — it must not wait on the
      // other source's gated guess first.
      final first = await r.resolveProgressive(EpisodeUrl(_ep2)).first;
      expect(first.match.sourceId, 'src-b');
      expect(first.streams.single.url, 'https://b/stream');
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b',
          reason: 'the other source guess overwrote the pick');
      expect(scores.plays(EntityId('src-b')), 1);
      expect(scores.plays(EntityId('src-a')), 0);
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
    });

    // Landed variant: the other source's guess already wrote its
    // speculative winner when the pick lands. Marking it consumed
    // would leave it cancel-proof over the pick; it is dropped
    // with its stream entry instead.
    test('useProbed drops a landed other-source guess', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      await r.useProbed(EpisodeUrl(_ep2), probeFor('src-b', 'https://b/2'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b',
          reason: 'landed guess survived the pick as category winner');
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      expect(scores.plays(EntityId('src-b')), 1);
      expect(scores.plays(EntityId('src-a')), 0);
    });

    // Positive control: the picked source's own warm IS promoted,
    // so its landing is explicit and a Detail cancel keeps it.
    test('useProbed promotes the same source warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      await r.useProbed(EpisodeUrl(_ep2), probeFor('src-a', 'https://a/2'));
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(src.cancelledSpeculative, isEmpty);
    });

    // LOW probe: useProbed credited the picked source after its
    // rememberLastPlayed await with no generation check, so an
    // invalidation landing in that window still scored the source
    // it had just forgotten.
    test('useProbed score bump is generation-guarded', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      await store.rememberLastPlayed(_show, SourceId('src-a'));
      final pending =
          r.useProbed(EpisodeUrl(_ep2), probeFor('src-b', 'https://b/2'));
      // Lands synchronously, before the rememberLastPlayed await
      // settles and the score bump would run.
      r.invalidateShow(_show);
      await pending;
      expect(scores.plays(EntityId('src-b')), 0,
          reason: 'stale useProbed credited the forgotten source');
      expect(store.lastPlayed(_show), 'src-a',
          reason: 'stale useProbed re-remembered the forgotten source');
      await r.useProbed(EpisodeUrl(_ep2), probeFor('src-b', 'https://b/2'));
      expect(scores.plays(EntityId('src-b')), 1);
      expect(store.lastPlayed(_show), 'src-b');
    });

    // Re-review probe (MEDIUM): an explicit sub winner for src-a
    // already owned the category key when the viewer hand-picked
    // src-b in the sheet (which probes sub by default). useProbed
    // wrote the bare url key playback never reads, so the explicit
    // src-a winner kept playing over the pick. The pick must
    // replace the explicit winner in ITS category only — the dub
    // explicit winner is a different episode list and survives.
    test('useProbed pick replaces explicit winner in its category only',
        () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src, preferred: 'src-a');
      await r.sources(EpisodeUrl(_ep2));
      await r.sources(EpisodeUrl(_ep2), category: 'dub');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'), 'src-a');

      await r.useProbed(EpisodeUrl(_ep2), probeFor('src-b', 'https://b/2'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b',
          reason: 'explicit sub winner kept playing over the pick');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'), 'src-a',
          reason: 'sub pick dropped the dub explicit winner');

      src.log.clear();
      final streams = await r.sources(EpisodeUrl(_ep2), fast: true);
      expect(streams.single.url, 'https://b/stream');
      expect(src.log, ['sources:https://b/2:src-b'],
          reason: 'fast playback must read the pick, not re-sweep');
      final dubStreams =
          await r.sources(EpisodeUrl(_ep2), fast: true, category: 'dub');
      expect(dubStreams.single.url, 'https://a/stream');
    });

    // The mirror image: a dub pick replaces the dub explicit
    // winner and leaves the sub explicit winner playing.
    test('useProbed dub pick replaces dub winner, sub survives', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src, preferred: 'src-a');
      await r.sources(EpisodeUrl(_ep2));
      await r.sources(EpisodeUrl(_ep2), category: 'dub');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'), 'src-a');

      await r.useProbed(
        EpisodeUrl(_ep2),
        probeFor('src-b', 'https://b/2', category: 'dub'),
      );
      expect(r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'), 'src-b',
          reason: 'explicit dub winner kept playing over the pick');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a',
          reason: 'dub pick dropped the sub explicit winner');

      src.log.clear();
      final dubStreams =
          await r.sources(EpisodeUrl(_ep2), fast: true, category: 'dub');
      expect(dubStreams.single.url, 'https://b/stream');
      expect(src.log, ['sources:https://b/2:src-b'],
          reason: 'fast dub playback must read the pick, not re-sweep');
      final subStreams = await r.sources(EpisodeUrl(_ep2), fast: true);
      expect(subStreams.single.url, 'https://a/stream');
    });

    // The category rides the probe: probeEach asks the source for
    // the probed cut and stamps it on the result, so the pick
    // that follows writes that cut's winner key. The sheet's
    // default pass is sub.
    test('probeEach stamps its category on the pick', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src, preferred: 'src-a');
      final subProbes = await r.probeEach(EpisodeUrl(_ep2)).toList();
      final subHit = subProbes.lastWhere((p) => p.hasEpisode);
      expect(subHit.category, 'sub');
      expect(src.cats, contains('sub'));

      src.cats.clear();
      final dubProbes =
          await r.probeEach(EpisodeUrl(_ep2), category: 'dub').toList();
      final dubHit = dubProbes.lastWhere((p) => p.hasEpisode);
      expect(dubHit.category, 'dub');
      expect(src.cats, contains('dub'),
          reason: 'dub probe asked the source for the sub cut');
      await r.useProbed(EpisodeUrl(_ep2), dubHit);
      expect(
        r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'),
        dubHit.sourceId,
      );
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull,
          reason: 'dub pick leaked into the sub winner key');
    });

    // LOW probe: cancelling a warm twice (Detail dispose plus a
    // gate flip, say) must stay idempotent, and re-scheduling the
    // same guess afterwards must warm for real again — in flight
    // (revive, no duplicate resolve) and landed (fresh warm).
    test('double cancel then re-prefetch warms again', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      final revived = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, hasLength(1),
          reason: 're-prefetch duplicated the in-flight resolve');
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isNotEmpty);
      expect(await revived, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');

      // Landed variant: double cancel drops the guess once, and
      // the next schedule starts a fresh warm that lands again.
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      src.speculativeGate = null;
      final streams =
          await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      expect(streams, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      r.cancelPrefetchedMatched(EpisodeUrl(_ep2), sourceId: SourceId('src-a'));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull,
          reason: 're-warmed guess was not cancellable');
    });

    // Re-review probe: invalidateWinner dropped the winner but left
    // the warm alive, so the guess landed afterwards and wrote the
    // forgotten source straight back. It must tombstone the warm —
    // in flight and settled — like invalidateShow does.
    test('invalidateWinner tombstones an in-flight warm', () async {
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/2:src-a']);
      r.invalidateWinner(EpisodeUrl(_ep2));
      expect(src.cancelledSpeculative, ['cancel:https://a/2:src-a']);
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await warm, isEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      // A fresh schedule after the retry warms for real...
      src.speculativeGate = null;
      final streams =
          await r.prefetchMatched(EpisodeUrl(_ep2), SourceId('src-a'));
      expect(streams, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
      // ...and invalidating the settled warm drops its stream
      // entry with the winner.
      r.invalidateWinner(EpisodeUrl(_ep2));
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), isNull);
      expect(src.cancelledSpeculative, hasLength(2));
    });

    // The episode token is per episode: retrying ep2 must not stale
    // the ep1 guess, which Play can still join and promote.
    test('invalidateWinner leaves neighbour episode warm joinable',
        () async {
      const ep1 = 'zm://anime/mal:100/ep/1';
      final src = sweepSrc(aHasEp2: true);
      src.speculativeGate = Completer<List<VideoSource>>();
      final r = resolverFor(src);
      final warm = r.prefetchMatched(EpisodeUrl(ep1), SourceId('src-a'));
      await pumpEventQueue();
      expect(src.speculativeLog, ['speculative:https://a/1:src-a']);
      r.invalidateWinner(EpisodeUrl(_ep2));
      final play = r.sources(EpisodeUrl(ep1), fast: true);
      await pumpEventQueue();
      expect(src.revivedSpeculative, ['promote:https://a/1:src-a']);
      src.speculativeGate!.complete(const [
        VideoSource(url: WebUrl('https://a/stream')),
      ]);
      expect(await play, isNotEmpty);
      expect(await warm, isNotEmpty);
      expect(r.resolvedSourceId(EpisodeUrl(ep1)), 'src-a');
    });

    // Re-review probe: invalidateWinner also left the in-flight
    // flight registered, so the retry joined the very sweep it
    // asked to forget, and that sweep landed writing winner,
    // last-played and score. The flight goes, the retry sweeps
    // fresh, and the stale sweep lands write-free.
    test('invalidateWinner drops flight and stales its sweep', () async {
      final src = sweepSrc(aHasEp2: true);
      final r = resolverFor(src);
      final gateA1 = Completer<List<VideoSource>>();
      final gateB1 = Completer<List<VideoSource>>();
      src.sourcesGates.addAll([gateA1, gateB1]);
      final stale = r.resolveForPlayback(EpisodeUrl(_ep2));
      // Both candidate sweeps must be in flight before invalidating.
      // One pumpEventQueue is not enough under CI load: src-b's
      // search chain can lag src-a's by several turns (shard12
      // 2026-12-26 saw only sources:src-a). Pump until both land.
      for (var i = 0;
          i < 100 &&
              src.log.where((l) => l.startsWith('sources:')).length < 2;
          i++) {
        await pumpEventQueue();
      }
      expect(src.log.where((l) => l.startsWith('sources:')), hasLength(2));
      r.invalidateWinner(EpisodeUrl(_ep2));
      await prefs.set(_show.kind, SourceId('src-b'));
      final gateB2 = Completer<List<VideoSource>>();
      final gateA2 = Completer<List<VideoSource>>();
      src.sourcesGates.addAll([gateB2, gateA2]);
      final fresh = r.resolveForPlayback(EpisodeUrl(_ep2));
      for (var i = 0;
          i < 100 &&
              src.log.where((l) => l.startsWith('sources:')).length < 4;
          i++) {
        await pumpEventQueue();
      }
      expect(src.log.where((l) => l.startsWith('sources:')), hasLength(4),
          reason: 'retry joined the stale flight instead of sweeping');
      const aStream = [VideoSource(url: WebUrl('https://a/stream'))];
      const bStream = [VideoSource(url: WebUrl('https://b/stream'))];
      gateB2.complete(bStream);
      gateA2.complete(aStream);
      gateA1.complete(aStream);
      gateB1.complete(bStream);
      expect((await fresh).match.sourceId, 'src-b');
      expect((await stale).match.sourceId, 'src-a',
          reason: 'stale caller keeps its streams');
      expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-b');
      expect(store.lastPlayed(_show), 'src-b');
      expect(scores.plays(EntityId('src-a')), 0);
      expect(scores.plays(EntityId('src-b')), 1);
    });
  });

  test('throws EpisodeNotAvailable when episode missing everywhere', () async {
    final src = _SweepSrc(
      aEps: const [Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1'))],
      bEps: const [Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1'))],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher);
    expect(
      () => r.resolveForPlayback(EpisodeUrl('zm://anime/mal:100/ep/5')),
      throwsA(isA<EpisodeNotAvailable>().having((e) => e.hadTitleMatch, 'hadTitleMatch', isTrue)),
    );
  });

  test('dedupes in-flight resolves for the same episode url', () async {
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');
    final a = r.resolveForPlayback(EpisodeUrl(_ep2));
    final b = r.resolveForPlayback(EpisodeUrl(_ep2));
    expect(identical(await a, await b), isTrue);
  });

  test('a source that hangs is abandoned at the budget, and the sweep goes on',
      () async {
    // The freeze this budget exists for: on a real device one provider held
    // the sweep 38 seconds and the whole tap took 100. src-a never answers.
    final src = _SweepSrc(
      aEps: const [],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
      hangs: const {'src-a'},
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(
      sources: src,
      matcher: matcher,
      preferred: 'src-a',
      budget: const Duration(milliseconds: 60),
    );

    final out = await r.resolveForPlayback(EpisodeUrl(_ep2));
    expect(out.match.sourceId, 'src-b');
    expect(out.episodeUrl, 'https://b/2');
  });

  test('a source that blew the budget is skipped on the next sweep', () async {
    // Without this the very next resolve pays the same wait again — which is
    // exactly what the device log showed, the same source twice in a row.
    final src = _SweepSrc(
      aEps: const [],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
        Episode(id: EntityId('3'), title: 'Ep 3', number: 3, url: WebUrl('https://b/3')),
      ],
      hangs: const {'src-a'},
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(
      sources: src,
      matcher: matcher,
      preferred: 'src-a',
      budget: const Duration(milliseconds: 60),
    );

    await r.resolveForPlayback(EpisodeUrl(_ep2));
    src.log.clear();
    await r.resolveForPlayback(EpisodeUrl('zm://anime/mal:100/ep/3'));

    expect(src.log.where((l) => l.endsWith(':src-a')), isEmpty,
        reason: 'src-a blew the budget once; it must not be asked again');
    expect(src.log, contains('sources:https://b/3:src-b'));
  });

  test('a source pinned by hand is asked again after it timed out', () async {
    // The viewer picked it, so a slow answer must not put it on the skip list:
    // that turned their next tap into "no sources" without trying anything.
    await store.pin(_show, const SourceMatch(
      sourceId: SourceId('src-a'),
      showUrl: ShowUrl('https://a/show'),
      showId: ShowId('a'),
      showTitle: 'FMA',
      pinned: true,
    ));
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
      hangs: const {'src-a'},
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(
      sources: src,
      matcher: matcher,
      budget: const Duration(milliseconds: 60),
    );

    await expectLater(r.resolveForPlayback(EpisodeUrl(_ep2)), throwsA(anything));
    src.log.clear();
    // Another episode, so the remembered "nothing has it" for ep 2 isn't what
    // answers — only the over-budget skip is under test.
    await expectLater(
      r.resolveForPlayback(EpisodeUrl('zm://anime/mal:100/ep/1')),
      throwsA(anything),
    );

    expect(src.log.where((l) => l.endsWith(':src-a')), isNotEmpty,
        reason: 'a pinned source is tried every time, not skipped');
  });

  test('invalidateWinner clears over-budget so an episode tap retries', () async {
    // A tap / Retry is intentional: sources that timed out must be eligible
    // again. The cooldown only protects automatic follow-on sweeps.
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
        Episode(id: EntityId('3'), title: 'Ep 3', number: 3, url: WebUrl('https://a/3')),
      ],
      // b can serve ep2 (so the first sweep finishes) but not ep3 — the retry
      // must fall through to src-a, which is only possible if the cooldown
      // was cleared.
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
      hangs: const {'src-a'},
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(
      sources: src,
      matcher: matcher,
      preferred: 'src-a',
      budget: const Duration(milliseconds: 60),
    );

    await r.resolveForPlayback(EpisodeUrl(_ep2));
    src.log.clear();
    r.invalidateWinner(EpisodeUrl('zm://anime/mal:100/ep/3'));
    await expectLater(
      r.resolveForPlayback(EpisodeUrl('zm://anime/mal:100/ep/3')),
      throwsA(isA<EpisodeNotAvailable>()),
    );

    expect(src.log.where((l) => l.endsWith(':src-a')), isNotEmpty,
        reason: 'after invalidateWinner, src-a must be tried again');
  });

  test('dub and sub are resolved and cached separately', () async {
    // The reported bug lives here. sub and dub are different episode lists
    // for the SAME zm:// url, so a cache keyed on the url alone hands a dub
    // request whatever sub resolved earlier — and the category never reached
    // the source at all, so every fetch came back sub regardless.
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');

    // Play once as sub. This is what fills the winner cache.
    await r.sources(EpisodeUrl(_ep2));
    expect(r.resolvedSourceId(EpisodeUrl(_ep2)), 'src-a');
    // Nothing is remembered for dub yet — a shared key would claim otherwise.
    expect(
      r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'),
      isNull,
      reason: 'the sub winner was returned for dub',
    );

    src.log.clear();
    src.cats.clear();

    // sources() answers from _winners BEFORE consulting anything else, so on
    // a shared key this returns the sub stream and never asks the source.
    await r.sources(EpisodeUrl(_ep2), category: 'dub');
    expect(
      src.cats,
      contains('dub'),
      reason: 'dub was served from the sub cache without asking the source',
    );
    expect(r.resolvedSourceId(EpisodeUrl(_ep2), category: 'dub'), 'src-a');
  });

  test('the category reaches the source', () async {
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [],
    );
    final matcher = SourceMatcher(
      sources: src,
      store: store,
      prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher, preferred: 'src-a');
    await r.resolveForPlayback(EpisodeUrl(_ep2), category: 'dub');
    // Hutatsu JS and CloudStream sources key their episode list on this and
    // quietly answer with sub when it is missing, which is why Dub never
    // played: the argument was never sent.
    expect(src.cats, contains('dub'));
  });

  test('a sweep that found nothing is remembered, not repeated', () async {
    // The catalogue lists an episode no source has (an airing show's announced
    // count). Rediscovering that cost a real episode-list fetch against every
    // candidate — and ran again the moment Home re-asked after backing out of
    // the player.
    final src = _SweepSrc(
      aEps: const [Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1'))],
      bEps: const [Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1'))],
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher);

    await expectLater(r.resolveForPlayback(EpisodeUrl(_ep2)), throwsA(isA<EpisodeNotAvailable>()));
    expect(src.log.where((l) => l.startsWith('episodes:')), isNotEmpty);

    src.log.clear();
    await expectLater(r.resolveForPlayback(EpisodeUrl(_ep2)), throwsA(isA<EpisodeNotAvailable>()));
    expect(src.log, isEmpty,
        reason: 'the second ask must answer from memory, not 36 more fetches');

    // Retry / a source switch has to get a real sweep back.
    r.invalidateWinner(EpisodeUrl(_ep2));
    await expectLater(r.resolveForPlayback(EpisodeUrl(_ep2)), throwsA(isA<EpisodeNotAvailable>()));
    expect(src.log.where((l) => l.startsWith('episodes:')), isNotEmpty);
  });

  test('probeEach is bounded by time, not by a count of sources', () async {
    // Counting sources was the wrong dial: most answer in 0-1ms from a
    // remembered miss, so a count cap spent itself on free questions and
    // stopped before the slow ones that actually matter.
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher);

    final asked = await r
        .probeEach(EpisodeUrl(_ep2), wallClock: Duration.zero)
        .where((p) => !p.checking)
        .toList();
    expect(asked, isEmpty, reason: 'no time left, so nothing is asked');

    final full = await r
        .probeEach(EpisodeUrl(_ep2))
        .where((p) => !p.checking)
        .toList();
    expect(full.length, 2, reason: 'with time, every candidate is asked');
    // The probe answers "has the episode" WITHOUT resolving streams — that is
    // the expensive half, and it measured 3-13s per source on device.
    expect(src.log.where((l) => l.startsWith('sources:')), isEmpty);
    expect(full.every((p) => p.hasEpisode), isTrue);

    // …and `skip` resumes past one rather than asking it again.
    final rest = await r
        .probeEach(EpisodeUrl(_ep2), skip: {full.first.sourceId})
        .where((p) => !p.checking)
        .toList();
    expect(rest.map((p) => p.sourceId), isNot(contains(full.first.sourceId)));
    expect(rest, isNotEmpty);
  });

  test('cancelling probeEach stops it asking more sources', () async {
    // The Stop button, and closing the dialog: this is real work on a shared
    // isolate, so abandoning it has to actually abandon it.
    final src = _SweepSrc(
      aEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://a/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://a/2')),
      ],
      bEps: const [
        Episode(id: EntityId('1'), title: 'Ep 1', number: 1, url: WebUrl('https://b/1')),
        Episode(id: EntityId('2'), title: 'Ep 2', number: 2, url: WebUrl('https://b/2')),
      ],
    );
    final matcher = SourceMatcher(
      sources: src, store: store, prefs: prefs,
      candidates: (_) => (src.loadedSources).map((e) => (id: EntityId(e.id), name: e.name)).toList(),
    );
    final r = resolver(sources: src, matcher: matcher);

    final sub = r.probeEach(EpisodeUrl(_ep2)).listen(null);
    await sub.cancel();
    src.log.clear();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(src.log, isEmpty, reason: 'cancelled means cancelled');
  });
}
