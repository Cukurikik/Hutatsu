import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_batch_download_plan.dart';

Episode ep(int n, {String? title}) => Episode(
  id: EntityId('e$n'),
  title: title ?? 'Episode $n',
  number: n.toDouble(),
  url: WebUrl('https://example.test/e$n'),
);

void main() {
  group('batchDownloadGate', () {
    BatchDownloadGateBlock? gate({
      bool isKids = false,
      bool identityLoaded = true,
      bool isAdult = false,
      bool adultFlagReported = true,
      bool nsfwAllowed = false,
    }) => batchDownloadGate(
      isKids: isKids,
      identityLoaded: identityLoaded,
      isAdult: isAdult,
      adultFlagReported: adultFlagReported,
      nsfwAllowed: nsfwAllowed,
    );

    test('non-adult reported title passes for everyone', () {
      expect(gate(), isNull);
      expect(gate(isKids: true), isNull);
    });

    test('kids + adult is blocked even with the toggle on', () {
      expect(
        gate(isKids: true, isAdult: true, nsfwAllowed: true),
        BatchDownloadGateBlock.kidsAdult,
      );
    });

    test('kids + unreported adult flag fails closed', () {
      expect(
        gate(isKids: true, adultFlagReported: false),
        BatchDownloadGateBlock.kidsUnknownAdult,
      );
    });

    test('non-kids + unreported flag keeps today behaviour', () {
      expect(gate(adultFlagReported: false), isNull);
    });

    test('adult needs toggle and loaded identity', () {
      expect(
        gate(isAdult: true),
        BatchDownloadGateBlock.nsfwNotAllowed,
      );
      expect(
        gate(isAdult: true, nsfwAllowed: true, identityLoaded: false),
        BatchDownloadGateBlock.identityUnloaded,
      );
      expect(gate(isAdult: true, nsfwAllowed: true), isNull);
    });
  });

  group('planBatchDownload', () {
    final eps = [ep(3), ep(1), ep(2), ep(4)];

    test('unwatched first, in-progress leads, finished skipped', () {
      final plan = planBatchDownload(
        episodes: eps,
        finishedIds: {EntityId('e1')},
        inProgressIds: {EntityId('e2')},
      );
      expect(plan.episodes.map((e) => e.number), [2, 3, 4]);
      expect(plan.skippedFinished, 1);
      expect(plan.skippedUnavailable, 0);
    });

    test('downloaded/queued skipped and not counted in estimate', () {
      final plan = planBatchDownload(
        episodes: eps,
        unavailableIds: {EntityId('e1'), EntityId('e2')},
        perEpisodeBytes: 100,
        estimateSolid: true,
      );
      expect(plan.episodes.map((e) => e.number), [3, 4]);
      expect(plan.skippedUnavailable, 2);
      expect(plan.estimatedBytes, 200);
    });

    test('budget trims the priority tail with a solid estimate', () {
      final plan = planBatchDownload(
        episodes: eps,
        finishedIds: {EntityId('e1')},
        perEpisodeBytes: 100,
        estimateSolid: true,
        budgetBytes: 250,
      );
      expect(plan.episodes.map((e) => e.number), [2, 3]);
      expect(plan.excludedByBudget, 1);
      expect(plan.estimatedBytes, 200);
      expect(plan.budgetEnforced, isTrue);
    });

    test('budget smaller than one episode keeps nothing', () {
      final plan = planBatchDownload(
        episodes: eps,
        perEpisodeBytes: 100,
        estimateSolid: true,
        budgetBytes: 50,
      );
      expect(plan.episodes, isEmpty);
      expect(plan.excludedByBudget, 4);
    });

    test('a guessed estimate never trims; budget reported unenforced', () {
      final plan = planBatchDownload(
        episodes: eps,
        perEpisodeBytes: 100,
        estimateSolid: false,
        budgetBytes: 50,
      );
      expect(plan.episodes, hasLength(4));
      expect(plan.budgetEnforced, isFalse);
      expect(plan.excludedByBudget, 0);
    });

    test('no estimate: no bytes, no enforcement', () {
      final plan = planBatchDownload(episodes: eps, budgetBytes: 50);
      expect(plan.estimatedBytes, isNull);
      expect(plan.budgetEnforced, isFalse);
    });

    test('includeFinished puts finished last', () {
      final plan = planBatchDownload(
        episodes: eps,
        finishedIds: {EntityId('e1'), EntityId('e2')},
        includeFinished: true,
      );
      expect(plan.episodes.map((e) => e.number), [3, 4, 1, 2]);
      expect(plan.skippedFinished, 0);
    });

    test('duplicate urls deduped', () {
      final plan = planBatchDownload(episodes: [ep(1), ep(1), ep(2)]);
      expect(plan.episodes, hasLength(2));
    });
  });

  group('chapter volume', () {
    Episode ch(int n, String title) => Episode(
      id: EntityId('c$n'),
      title: title,
      number: n.toDouble(),
      url: WebUrl('https://example.test/c$n'),
    );

    test('parses stated volumes only', () {
      expect(chapterVolumeOf(ch(1, 'Vol. 3 Chapter 12')), 3);
      expect(chapterVolumeOf(ch(1, 'Volume 12 - Dawn')), 12);
      expect(chapterVolumeOf(ch(1, 'vol 2 ch 5')), 2);
      expect(chapterVolumeOf(ch(1, 'Chapter 12')), isNull);
      expect(chapterVolumeOf(ch(1, 'Evolution 3')), isNull);
    });

    test('next volume stops at the next stated volume', () {
      final chapters = [
        ch(1, 'Vol. 1 Chapter 1'),
        ch(2, 'Chapter 2'),
        ch(3, 'Vol. 1 Chapter 3'),
        ch(4, 'Vol. 2 Chapter 4'),
        ch(5, 'Chapter 5'),
      ];
      final sel = selectNextVolumeChapters(chapters: chapters, startIndex: 0);
      expect(sel?.volume, 1);
      expect(sel?.chapters.map((c) => c.number), [1, 2, 3]);
    });

    test('skips unavailable and starts at the resume volume', () {
      final chapters = [
        ch(1, 'Vol. 1 Chapter 1'),
        ch(2, 'Vol. 1 Chapter 2'),
        ch(3, 'Vol. 2 Chapter 3'),
        ch(4, 'Vol. 2 Chapter 4'),
      ];
      final sel = selectNextVolumeChapters(
        chapters: chapters,
        startIndex: 2,
        unavailableUrls: {WebUrl('https://example.test/c3')},
      );
      // First available chapter states no volume of its own after the
      // skip lands on c4 which does state Vol. 2.
      expect(sel?.volume, 2);
      expect(sel?.chapters.map((c) => c.number), [4]);
    });

    test('no stated volume means no volume preset', () {
      final chapters = [ch(1, 'Chapter 1'), ch(2, 'Chapter 2')];
      expect(
        selectNextVolumeChapters(chapters: chapters, startIndex: 0),
        isNull,
      );
      expect(
        selectNextVolumeChapters(chapters: chapters, startIndex: 9),
        isNull,
      );
    });
  });
}
