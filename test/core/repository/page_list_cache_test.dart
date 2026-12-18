import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/reading_provider.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Counts what it was actually asked for, so a test can tell a cache hit from
/// a second request.
class _CountingProvider implements BaseProvider, ReadingProvider {
  _CountingProvider(this.sourceId, {this.empty = false});

  @override
  final SourceId sourceId;

  /// Answers with an empty page list — the transient source hiccup the reader
  /// already retries for.
  final bool empty;

  final List<String> calls = [];

  @override
  String get displayName => sourceId;

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) async {
    calls.add(chapterUrl);
    if (empty) return const [];
    return [PageImage(url: WebUrl('https://img/$chapterUrl/1.jpg'))];
  }

  @override
  Future<ProviderInfo> getInfo() => throw UnimplementedError();
  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) =>
      throw UnimplementedError();
  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) => throw UnimplementedError();
  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) => throw UnimplementedError();
  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();
  @override
  Future<List<Episode>> getEpisodes(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();
  final List<String> videoCalls = [];

  /// When set, video resolves wait on this gate — for in-flight tests.
  Completer<List<VideoSource>>? videoGate;

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) {
    videoCalls.add(episodeUrl);
    final gate = videoGate;
    if (gate != null) return gate.future;
    return Future.value([
      VideoSource(url: WebUrl('https://vid/$episodeUrl'), quality: '720p'),
    ]);
  }
  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) => throw UnimplementedError();
}

SourceRepository _repoWith(AniyomiManager ani) => SourceRepository(
  manager: ProviderManager(dio: Dio()),
  csManager: CloudStreamManager(),
  aniManager: ani,
  activeSource: ActiveSourceCubit(),
  prefs: PlaybackPrefs(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A fresh repository per test — the cache is an instance field, so this is
  /// what keeps one test's fetch out of the next one's.
  (SourceRepository, _CountingProvider) harness({bool empty = false}) {
    final ani = AniyomiManager();
    final fake = _CountingProvider(SourceId('ani:manga'), empty: empty);
    ani.register(fake);
    return (_repoWith(ani), fake);
  }

  group('page-list cache', () {
    // The reported symptom: opening a chapter sat on a spinner for seconds,
    // and opening the SAME chapter again paid the identical wait, because
    // nothing remembered the answer.
    test('reopening a chapter does not re-request its pages', () async {
      final (repo, fake) = harness();

      final first = await repo.pages(ChapterUrl('c1'), sourceId: SourceId('ani:manga'));
      final second = await repo.pages(ChapterUrl('c1'), sourceId: SourceId('ani:manga'));

      expect(fake.calls, ['c1']); // asked once, not twice
      expect(second, first);
    });

    test('a different chapter is still fetched', () async {
      final (repo, fake) = harness();

      await repo.pages(ChapterUrl('c1'), sourceId: SourceId('ani:manga'));
      await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));

      expect(fake.calls, ['c1', 'c2']);
    });

    // An empty answer is the transient failure `_fetchPages` retries for.
    // Caching it would make one bad response stick for ten minutes and turn a
    // self-healing hiccup into "this chapter is broken until you restart".
    test('an empty page list is never cached', () async {
      final (repo, fake) = harness(empty: true);

      await repo.pages(ChapterUrl('c1'), sourceId: SourceId('ani:manga'));
      await repo.pages(ChapterUrl('c1'), sourceId: SourceId('ani:manga'));

      expect(fake.calls, ['c1', 'c1']);
    });

    test('warmPages makes the next chapter free to open', () async {
      final (repo, fake) = harness();

      await repo.warmPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      expect(fake.calls, ['c2']);

      final pages = await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      expect(fake.calls, ['c2']); // still one — the reader opened from cache
      expect(pages, isNotEmpty);
    });

    // Measured on a real source: a page list took 8-14 SECONDS. Warming the
    // next chapter, then tapping through to it before the warm landed, fired
    // the SAME 8-second request twice — the result cache can't help, because
    // neither request has finished. The second caller must join the first.
    test(
      'two overlapping requests for one chapter make a single fetch',
      () async {
        final ani = AniyomiManager();
        final gate = Completer<List<PageImage>>();
        final fake = _GatedProvider(SourceId('ani:manga'), gate.future);
        ani.register(fake);
        final repo = _repoWith(ani);

        final a = repo.pages(ChapterUrl('c1'), sourceId: SourceId('ani:manga')); // the warm
        final b = repo.pages(
          ChapterUrl('c1'),
          sourceId: SourceId('ani:manga'),
        ); // the user tapping in

        gate.complete([const PageImage(url: WebUrl('https://img/1.jpg'))]);
        expect(await a, await b);
        expect(fake.calls, ['c1']); // one request, both callers served
      },
    );

    test('forgetWarmedPages drops a guessed page list', () async {
      final (repo, fake) = harness();
      await repo.warmPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      expect(fake.calls, ['c2', 'c2']);
    });

    test('peekResolvedSources reads cache only, never resolves', () async {
      final (repo, fake) = harness();
      // Nothing cached: peek is null and asks the provider nothing.
      expect(
        await repo.peekResolvedSources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        ),
        isNull,
      );
      expect(fake.videoCalls, isEmpty);
      // After a prefetch warm, peek returns what it already resolved
      // without a second provider call.
      await repo.prefetchAndWait(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
      );
      final peeked = await repo.peekResolvedSources(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
      );
      expect(peeked, isNotNull);
      expect(peeked, isNotEmpty);
      expect(fake.videoCalls, ['e2']);
    });

    test('cancelPrefetch drops a guessed resolve, Play re-resolves', () async {
      final (repo, fake) = harness();
      repo.prefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
      repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
      final sources = await repo.sources(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
        fast: true,
      );
      expect(sources, isNotEmpty);
      // The guessed resolve plus the explicit one: the guess was not served.
      expect(fake.videoCalls, ['e2', 'e2']);
    });

    test(
      'forgetWarmedPages tombstones an in-flight manga warm (H3)',
      () async {
        final ani = AniyomiManager();
        final gate = Completer<List<PageImage>>();
        final fake = _GatedProvider(SourceId('ani:manga'), gate.future);
        ani.register(fake);
        final repo = _repoWith(ani);

        final warm = repo.warmPages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.calls, ['c2']);
        // Cancel while the fetch is still in the air, then let it land:
        // the late result must not refill the 10-minute cache.
        repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        gate.complete([const PageImage(url: WebUrl('https://img/2.jpg'))]);
        await warm;
        await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        expect(fake.calls, ['c2', 'c2']);
      },
    );

    test(
      'explicit reader join promotes an in-flight warm past a cancel',
      () async {
        final ani = AniyomiManager();
        final gate = Completer<List<PageImage>>();
        final fake = _GatedProvider(SourceId('ani:manga'), gate.future);
        ani.register(fake);
        final repo = _repoWith(ani);

        final warm = repo.warmPages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        final opened = repo.pages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        gate.complete([const PageImage(url: WebUrl('https://img/2.jpg'))]);
        await warm;
        expect(await opened, isNotEmpty);
        // Promoted by the explicit opening: still cached, one fetch.
        await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        expect(fake.calls, ['c2']);
      },
    );

    test('forgetWarmedPages keeps a page list the reader opened', () async {
      final (repo, fake) = harness();
      await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      expect(fake.calls, ['c2']);
    });

    test(
      're-warming after a cancel revives the in-flight fetch, no duplicate',
      () async {
        final ani = AniyomiManager();
        final gate = Completer<List<PageImage>>();
        final fake = _GatedProvider(SourceId('ani:manga'), gate.future);
        ani.register(fake);
        final repo = _repoWith(ani);

        final first = repo.warmPages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        final second = repo.warmPages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        gate.complete([const PageImage(url: WebUrl('https://img/2.jpg'))]);
        await Future.wait([first, second]);
        expect(fake.calls, ['c2']);
        // Revived guess landed in cache for the reader.
        await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        expect(fake.calls, ['c2']);
      },
    );

    test(
      'cancelPrefetch drops a speculative resolved entry, keeps explicit',
      () async {
        final (repo, fake) = harness();
        // Guess lands in the 20-minute resolved cache (the Z Mode shape).
        await repo.sourcesSpeculative(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(fake.videoCalls, ['e2', 'e2']);
        // That explicit Play resolve is now the viewer's own cache:
        // a later cancel must not drop it.
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(fake.videoCalls, ['e2', 'e2']);
      },
    );

    test(
      'cancel tombstones an in-flight speculative resolve (H2)',
      () async {
        final (repo, fake) = harness();
        fake.videoGate = Completer<List<VideoSource>>();
        final warm = repo.sourcesSpeculative(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.videoCalls, ['e2']);
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        fake.videoGate!.complete([
          const VideoSource(url: WebUrl('https://vid/e2'), quality: '720p'),
        ]);
        fake.videoGate = null;
        await warm;
        // Late guess never refilled the resolved cache: Play re-resolves.
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(fake.videoCalls, ['e2', 'e2']);
      },
    );

    test(
      'incognito Play never consumes a speculative entry (M4)',
      () async {
        final (repo, fake) = harness();
        repo.prefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        await pumpEventQueue();
        IncognitoMode.notifier.value = true;
        addTearDown(() => IncognitoMode.notifier.value = false);
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        // Guessed resolve plus a fresh explicit one: guess not served.
        expect(fake.videoCalls, ['e2', 'e2']);
      },
    );

    test(
      'incognito Play never serves a speculative resolved entry',
      () async {
        final (repo, fake) = harness();
        await repo.sourcesSpeculative(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        IncognitoMode.notifier.value = true;
        addTearDown(() => IncognitoMode.notifier.value = false);
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(fake.videoCalls, ['e2', 'e2']);
      },
    );

    test(
      'prefetchAndWait dedupes and revives after cancel, no duplicate',
      () async {
        final (repo, fake) = harness();
        fake.videoGate = Completer<List<VideoSource>>();
        final first = repo.prefetchAndWait(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        final second = repo.prefetchAndWait(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.videoCalls, ['e2']);
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        final revived = repo.prefetchAndWait(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        fake.videoGate!.complete([
          const VideoSource(url: WebUrl('https://vid/e2'), quality: '720p'),
        ]);
        await Future.wait([first, second, revived]);
        expect(fake.videoCalls, ['e2']);
      },
    );

    // Re-review probe: the cancel lands SYNCHRONOUSLY after the warm
    // is scheduled — before the downloaded-chapter lookup and the
    // provider load have run, let alone the fetch. The state must
    // already be registered for the tombstone to land; otherwise
    // the late fetch refills the 10-minute cache after the cancel.
    test(
      'forgetWarmedPages synchronously after warmPages tombstones it',
      () async {
        final ani = AniyomiManager();
        final gate = Completer<List<PageImage>>();
        final fake = _GatedProvider(SourceId('ani:manga'), gate.future);
        ani.register(fake);
        final repo = _repoWith(ani);

        final warm = repo.warmPages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        gate.complete([const PageImage(url: WebUrl('https://img/2.jpg'))]);
        await warm;
        await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        // The cancelled guess never refilled the cache: reader re-fetches.
        expect(fake.calls, ['c2', 'c2']);
      },
    );

    // Same window on the stream side: cancel synchronously after
    // scheduling, before the provider-ready await settles. The
    // resolve must not even start, and nothing may be cached.
    test(
      'cancelPrefetch synchronously after sourcesSpeculative drops it',
      () async {
        final (repo, fake) = harness();
        fake.videoGate = Completer<List<VideoSource>>();
        final warm = repo.sourcesSpeculative(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        expect(await warm, isEmpty);
        expect(fake.videoCalls, isEmpty);
        fake.videoGate = null;
        final sources = await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(sources, isNotEmpty);
        expect(fake.videoCalls, ['e2']);
      },
    );

    // Explicit reader join in the same synchronous window promotes
    // the guess: a forget right after must not drop the chapter the
    // reader is opening, and both callers share one fetch.
    test(
      'explicit pages join synchronously after warmPages promotes it',
      () async {
        final ani = AniyomiManager();
        final gate = Completer<List<PageImage>>();
        final fake = _GatedProvider(SourceId('ani:manga'), gate.future);
        ani.register(fake);
        final repo = _repoWith(ani);

        final warm = repo.warmPages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        final opened = repo.pages(
          ChapterUrl('c2'),
          sourceId: SourceId('ani:manga'),
        );
        repo.forgetWarmedPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        gate.complete([const PageImage(url: WebUrl('https://img/2.jpg'))]);
        await warm;
        expect(await opened, isNotEmpty);
        await repo.pages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
        expect(fake.calls, ['c2']);
      },
    );

    // Dedup/revive across the two speculative entries, both ways:
    // a guess started through one entry and cancelled is revived —
    // not duplicated — when re-scheduled through the other.
    test(
      'cancelled prefetchAndWait revives through sourcesSpeculative',
      () async {
        final (repo, fake) = harness();
        fake.videoGate = Completer<List<VideoSource>>();
        final first = repo.prefetchAndWait(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.videoCalls, ['e2']);
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        final warm = repo.sourcesSpeculative(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.videoCalls, ['e2']); // revived, not duplicated
        fake.videoGate!.complete([
          const VideoSource(url: WebUrl('https://vid/e2'), quality: '720p'),
        ]);
        fake.videoGate = null;
        expect(await warm, isNotEmpty);
        await first;
        // Landed as a speculative resolved entry: cancel drops it.
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(fake.videoCalls, ['e2', 'e2']);
      },
    );

    test(
      'cancelled sourcesSpeculative revives through prefetchAndWait',
      () async {
        final (repo, fake) = harness();
        fake.videoGate = Completer<List<VideoSource>>();
        final warm = repo.sourcesSpeculative(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.videoCalls, ['e2']);
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        final revived = repo.prefetchAndWait(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
        );
        await pumpEventQueue();
        expect(fake.videoCalls, ['e2']); // revived, not duplicated
        fake.videoGate!.complete([
          const VideoSource(url: WebUrl('https://vid/e2'), quality: '720p'),
        ]);
        fake.videoGate = null;
        expect(await warm, isNotEmpty);
        await revived;
        // Play consumes the revived guess without a second resolve,
        // and promoting it makes a later cancel keep the entry.
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
        await repo.sources(
          EpisodeUrl('e2'),
          sourceId: SourceId('ani:manga'),
          fast: true,
        );
        expect(fake.videoCalls, ['e2']);
      },
    );

    // LOW1: revive lifts the repository tombstone itself — a guess
    // cancelled in the stream-resolve window and re-scheduled lands
    // for real instead of empty, and stays speculative afterwards.
    test('revivePrefetch lifts a cancel tombstone in flight', () async {
      final (repo, fake) = harness();
      fake.videoGate = Completer<List<VideoSource>>();
      final warm = repo.sourcesSpeculative(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
      );
      await pumpEventQueue();
      expect(fake.videoCalls, ['e2']);
      repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
      repo.revivePrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
      fake.videoGate!.complete([
        const VideoSource(url: WebUrl('https://vid/e2'), quality: '720p'),
      ]);
      fake.videoGate = null;
      expect(await warm, isNotEmpty);
      expect(fake.videoCalls, ['e2']); // revived, not duplicated
      // Still a guess: a later cancel drops its resolved entry.
      repo.cancelPrefetch(EpisodeUrl('e2'), sourceId: SourceId('ani:manga'));
      await repo.sources(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
        fast: true,
      );
      expect(fake.videoCalls, ['e2', 'e2']);
    });

    // LOW4: the speculative page warm never even requests in
    // incognito (reader next-chapter path reaches warmPages with
    // no Detail gate in front of it).
    test('warmPages makes no request in incognito', () async {
      final (repo, fake) = harness();
      IncognitoMode.notifier.value = true;
      addTearDown(() => IncognitoMode.notifier.value = false);
      await repo.warmPages(ChapterUrl('c2'), sourceId: SourceId('ani:manga'));
      expect(fake.calls, isEmpty);
    });

    // A prefetch guess that landed empty does not block the next
    // schedule for the whole TTL: it retries the resolve.
    test('empty prefetchAndWait entry retries on re-schedule', () async {
      final (repo, fake) = harness();
      fake.videoGate = Completer<List<VideoSource>>();
      final first = repo.prefetchAndWait(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
      );
      await pumpEventQueue();
      fake.videoGate!.complete(const []);
      fake.videoGate = null;
      await first;
      await pumpEventQueue();
      await repo.prefetchAndWait(
        EpisodeUrl('e2'),
        sourceId: SourceId('ani:manga'),
      );
      expect(fake.videoCalls, ['e2', 'e2']);
    });

    test('warmPages swallows a source failure', () async {
      final ani = AniyomiManager();
      final repo = _repoWith(ani); // nothing registered — pages() will throw

      await expectLater(
        repo.warmPages(ChapterUrl('c9'), sourceId: SourceId('ani:missing')),
        completes,
      );
    });

    // Reading a long series must not grow the cache without bound; a page list
    // is small but 500 of them are not.
    test('the cache holds a bounded number of chapters', () async {
      final (repo, fake) = harness();

      for (var i = 0; i < 14; i++) {
        await repo.pages(ChapterUrl('c$i'), sourceId: SourceId('ani:manga'));
      }
      // c0 and c1 were pushed out by the 12-chapter cap; c13 is still there.
      await repo.pages(ChapterUrl('c13'), sourceId: SourceId('ani:manga'));
      expect(fake.calls.where((c) => c == 'c13').length, 1);

      await repo.pages(ChapterUrl('c0'), sourceId: SourceId('ani:manga'));
      expect(fake.calls.where((c) => c == 'c0').length, 2);
    });
  });
}

/// Holds its answer open so a test can start a second request while the first
/// is still in the air.
class _GatedProvider extends _CountingProvider {
  _GatedProvider(super.sourceId, this.gate);

  final Future<List<PageImage>> gate;

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) {
    calls.add(chapterUrl);
    return gate;
  }
}
