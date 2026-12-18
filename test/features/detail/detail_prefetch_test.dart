import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_prefetch.dart';

Episode _ep(int n, {bool available = true, String? scanlator}) => Episode(
  id: EntityId('e$n${scanlator ?? ''}'),
  title: 'Episode $n',
  number: n.toDouble(),
  url: WebUrl('/e$n'),
  scanlator: scanlator,
  unavailable: available ? null : 'Not out yet',
);

DetailPrefetchBlock _block({
  bool incognito = false,
  bool isKids = false,
  bool itemIsAdult = false,
  bool detailIsAdult = false,
  Iterable<String> genres = const ['Action'],
  String? ageRating,
  bool nsfwAllowed = false,
  bool sourceSkippable = false,
}) => detailPrefetchBlock(
  incognito: incognito,
  isKids: isKids,
  itemIsAdult: itemIsAdult,
  detailIsAdult: detailIsAdult,
  genres: genres,
  ageRating: ageRating,
  nsfwAllowed: nsfwAllowed,
  sourceSkippable: sourceSkippable,
);

void main() {
  group('detailPrefetchBlock gate', () {
    test('safe title, healthy source, NSFW off: allowed', () {
      expect(_block(), DetailPrefetchBlock.none);
    });

    test('incognito blocks even a safe title', () {
      expect(_block(incognito: true), DetailPrefetchBlock.incognito);
      expect(
        _block(incognito: true, detailIsAdult: true, nsfwAllowed: true),
        DetailPrefetchBlock.incognito,
      );
    });

    test('Kids: proven-safe allowed, unknown and adult blocked', () {
      expect(_block(isKids: true), DetailPrefetchBlock.none);
      expect(
        _block(isKids: true, genres: const []),
        DetailPrefetchBlock.kids,
      );
      expect(
        _block(isKids: true, genres: const ['Hentai'], nsfwAllowed: true),
        DetailPrefetchBlock.kids,
      );
      expect(
        _block(isKids: true, detailIsAdult: true, nsfwAllowed: true),
        DetailPrefetchBlock.kids,
      );
    });

    test('adult title needs NSFW allowed, by flag, genre and rating', () {
      expect(
        _block(detailIsAdult: true),
        DetailPrefetchBlock.adultNsfwOff,
      );
      expect(
        _block(genres: const ['Action', 'Ecchi']),
        DetailPrefetchBlock.adultNsfwOff,
      );
      expect(
        _block(ageRating: '18+'),
        DetailPrefetchBlock.adultNsfwOff,
      );
      expect(
        _block(detailIsAdult: true, nsfwAllowed: true),
        DetailPrefetchBlock.none,
      );
    });

    test('a source in its dead/blacklist window is never probed', () {
      expect(
        _block(sourceSkippable: true),
        DetailPrefetchBlock.sourceUnhealthy,
      );
    });
  });

  group('detailPrefetchNsfwAllowed per ecosystem', () {
    bool allowed({
      bool titleIsMetadata = false,
      String source = 'src-a',
      bool nsfwSources = false,
      bool adultMetadata = false,
      bool showNsfwAniyomi = false,
    }) => detailPrefetchNsfwAllowed(
      titleIsMetadata: titleIsMetadata,
      effectiveSourceId: source,
      nsfwSources: nsfwSources,
      adultMetadata: adultMetadata,
      showNsfwAniyomi: showNsfwAniyomi,
    );

    test('a general source needs nsfwSources, not the other switches', () {
      expect(allowed(nsfwSources: true), isTrue);
      expect(allowed(adultMetadata: true), isFalse);
      expect(allowed(showNsfwAniyomi: true), isFalse);
      expect(allowed(), isFalse);
    });

    test('an Aniyomi source needs showNsfwAniyomi only', () {
      expect(allowed(source: 'ani:123', showNsfwAniyomi: true), isTrue);
      expect(allowed(source: 'ani:123', nsfwSources: true), isFalse);
      expect(allowed(source: 'ani:123', adultMetadata: true), isFalse);
    });

    test('a metadata title needs adultMetadata AND its source switch', () {
      expect(
        allowed(titleIsMetadata: true, adultMetadata: true, nsfwSources: true),
        isTrue,
      );
      expect(allowed(titleIsMetadata: true, nsfwSources: true), isFalse);
      expect(allowed(titleIsMetadata: true, adultMetadata: true), isFalse);
      expect(
        allowed(
          titleIsMetadata: true,
          source: 'ani:123',
          adultMetadata: true,
          showNsfwAniyomi: true,
        ),
        isTrue,
      );
      expect(
        allowed(
          titleIsMetadata: true,
          source: 'ani:123',
          adultMetadata: true,
          nsfwSources: true,
        ),
        isFalse,
      );
    });

    test('an unknown source fails closed', () {
      expect(
        allowed(
          source: '',
          nsfwSources: true,
          adultMetadata: true,
          showNsfwAniyomi: true,
        ),
        isFalse,
      );
    });
  });

  group('detailPrefetchTargetIndices', () {
    final eps = [_ep(1), _ep(2), _ep(3), _ep(4)];

    test('video warms resume plus exactly one next episode', () {
      expect(
        detailPrefetchTargetIndices(
          episodes: eps,
          resumeIndex: 1,
          type: ProviderType.anime,
        ),
        [1, 2],
      );
    });

    test('last episode and film warm only themselves', () {
      expect(
        detailPrefetchTargetIndices(
          episodes: eps,
          resumeIndex: 3,
          type: ProviderType.anime,
        ),
        [3],
      );
      expect(
        detailPrefetchTargetIndices(
          episodes: [_ep(1)],
          resumeIndex: 0,
          type: ProviderType.movie,
        ),
        [0],
      );
    });

    // Changed from [0, 2] / [2] (review M5): warming BEHIND an
    // unavailable row spends a resolve on an episode the viewer
    // cannot reach next, and an unavailable resume means Play has
    // nothing to start at all.
    test('unavailable rows are never jumped over or warmed behind', () {
      final mixed = [_ep(1), _ep(2, available: false), _ep(3)];
      expect(
        detailPrefetchTargetIndices(
          episodes: mixed,
          resumeIndex: 0,
          type: ProviderType.anime,
        ),
        [0],
      );
      expect(
        detailPrefetchTargetIndices(
          episodes: mixed,
          resumeIndex: 1,
          type: ProviderType.anime,
        ),
        isEmpty,
      );
      // Manga behind an unavailable resume chapter: nothing either.
      expect(
        detailPrefetchTargetIndices(
          episodes: mixed,
          resumeIndex: 1,
          type: ProviderType.manga,
        ),
        isEmpty,
      );
    });

    test('manga warms only the next chapter, same scanlation group', () {
      final chapters = [
        _ep(1, scanlator: 'Alpha'),
        _ep(1, scanlator: 'Beta'),
        _ep(2, scanlator: 'Alpha'),
        _ep(2, scanlator: 'Beta'),
      ];
      expect(
        detailPrefetchTargetIndices(
          episodes: chapters,
          resumeIndex: 0,
          type: ProviderType.manga,
        ),
        [2],
      );
      expect(
        detailPrefetchTargetIndices(
          episodes: chapters,
          resumeIndex: 2,
          type: ProviderType.manga,
        ),
        isEmpty,
      );
    });

    test('novel warms nothing and bad indices warm nothing', () {
      expect(
        detailPrefetchTargetIndices(
          episodes: eps,
          resumeIndex: 0,
          type: ProviderType.novel,
        ),
        isEmpty,
      );
      expect(
        detailPrefetchTargetIndices(
          episodes: eps,
          resumeIndex: 99,
          type: ProviderType.anime,
        ),
        isEmpty,
      );
      expect(
        detailPrefetchTargetIndices(
          episodes: const [],
          resumeIndex: 0,
          type: ProviderType.anime,
        ),
        isEmpty,
      );
    });
  });

  group('DetailPrefetchCoordinator', () {
    const delay = Duration(milliseconds: 700);

    testWidgets('fires once after the stay-delay; rebuilds do not re-fire',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        var runs = 0;
        void schedule() => coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async => runs++,
        );
        schedule();
        schedule();
        await tester.pump(const Duration(milliseconds: 699));
        expect(runs, 0);
        await tester.pump(const Duration(milliseconds: 1));
        expect(runs, 1);
        schedule();
        await tester.pump(const Duration(seconds: 5));
        expect(runs, 1);
    });

    testWidgets('cancel before the delay means the work never starts',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        var runs = 0;
        var cancels = 0;
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async => runs++,
          onCancel: () => cancels++,
        );
        coordinator.cancel();
        await tester.pump(const Duration(seconds: 5));
        expect(runs, 0);
        // Nothing started, so nothing cached to drop.
        expect(cancels, 0);
        expect(coordinator.hasPlan, isFalse);
    });

    testWidgets('a new title cancels the pending plan of the old one',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        final runs = <String>[];
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async => runs.add('a'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        coordinator.schedule(
          key: 'title-b',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async => runs.add('b'),
        );
        await tester.pump(const Duration(seconds: 5));
        expect(runs, ['b']);
    });

    testWidgets('gate closing during the delay drops the plan',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        var runs = 0;
        var allowed = true;
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => allowed,
          run: (_) async => runs++,
        );
        // Same key re-scheduled with fresher evidence: incognito on.
        allowed = false;
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => allowed,
          run: (_) async => runs++,
        );
        await tester.pump(const Duration(seconds: 5));
        expect(runs, 0);
        expect(coordinator.hasPlan, isFalse);
    });

    testWidgets('cancel after start drops the cache exactly once',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        var cancels = 0;
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async {},
          onCancel: () => cancels++,
        );
        await tester.pump(delay);
        coordinator.cancel();
        coordinator.cancel();
        expect(cancels, 1);
    });

    testWidgets('gate flip after start: recheckGate cancels and drops cache',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        var allowed = true;
        var cancels = 0;
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => allowed,
          run: (_) async {},
          onCancel: () => cancels++,
        );
        await tester.pump(delay); // plan has started and cached
        expect(coordinator.recheckGate(), isTrue);
        expect(cancels, 0);
        // Incognito / Kids / NSFW flip: the listener rechecks at once.
        allowed = false;
        expect(coordinator.recheckGate(), isFalse);
        expect(cancels, 1);
        expect(coordinator.hasPlan, isFalse);
        // Idempotent: a second flip notification drops nothing more.
        expect(coordinator.recheckGate(), isFalse);
        expect(cancels, 1);
      });

    testWidgets('same-key rebuild with closed gate cancels a started plan',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        var cancels = 0;
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async {},
          onCancel: () => cancels++,
        );
        await tester.pump(delay);
        // Adult badge lands: same plan, gate now closed.
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => false,
          run: (_) async {},
          onCancel: () => cancels++,
        );
        expect(cancels, 1);
        expect(coordinator.hasPlan, isFalse);
      });

    testWidgets('a failing warm is silent, next plan still runs',
      (tester) async {
        await tester.pumpWidget(const SizedBox());
        final coordinator = DetailPrefetchCoordinator();
        coordinator.schedule(
          key: 'title-a',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async => throw StateError('source down'),
        );
        await tester.pump(delay);
        await tester.pump();
        var runs = 0;
        coordinator.schedule(
          key: 'title-b',
          delay: delay,
          stillAllowed: () => true,
          run: (_) async => runs++,
        );
        await tester.pump(delay);
        expect(runs, 1);
    });
  });
}
