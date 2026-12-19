import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';
import 'package:hutatsu/core/stats/wrapped_share_card.dart';

LedgerEntry entry({
  String profileId = 'default',
  String date = '2026-12-16',
  StatsKind kind = StatsKind.watch,
  String showId = 'show1',
  String unit = 'ep1',
  String title = 'Judul Hebat',
  List<String> genres = const ['Action'],
  String format = 'anime',
  int recordedMs = 90 * 60 * 1000,
  int estimatedMs = 0,
  int pagesRead = 0,
  bool completed = true,
  bool? isAdult = false,
}) => LedgerEntry(
  profileId: profileId,
  localDate: date,
  kind: kind,
  sourceId: 'src',
  showId: showId,
  identityKey: statsIdentityKey(sourceId: 'src', showId: showId),
  unitKey: unit,
  title: title,
  genres: genres,
  format: format,
  recordedMs: recordedMs,
  estimatedMs: estimatedMs,
  pagesRead: pagesRead,
  completed: completed,
  isAdult: isAdult,
);

WrappedShareOutcome build(
  List<LedgerEntry> entries, {
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  StatsPeriod period = StatsPeriod.all,
}) => buildWrappedShareCard(
  entries: entries,
  profileId: 'default',
  period: period,
  nowLocal: DateTime(2026, 12, 16, 20),
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
);

void main() {
  group('fail-closed gates', () {
    test('identity not loaded blocks even with data', () {
      final o = build([entry()], identityLoaded: false);
      expect(o.canShare, isFalse);
      expect(o.block, WrappedShareBlock.identityNotLoaded);
    });

    test('kids blocks, and identity gate wins over kids', () {
      expect(build([entry()], isKids: true).block, WrappedShareBlock.kids);
      expect(
        build([entry()], isKids: true, identityLoaded: false).block,
        WrappedShareBlock.identityNotLoaded,
      );
    });

    test('incognito blocks', () {
      expect(
        build([entry()], incognito: true).block,
        WrappedShareBlock.incognito,
      );
    });

    test('empty and adult-only ledgers block as empty, honestly', () {
      expect(build(const []).block, WrappedShareBlock.empty);
      expect(
        build([entry(isAdult: true)]).block,
        WrappedShareBlock.empty,
      );
    });
  });

  group('aggregate-only card', () {
    test('adult rows move no shared total; safe rows aggregate', () {
      final o = build([
        entry(),
        entry(
          showId: 'adult1',
          unit: 'ep9',
          title: 'Judul Dewasa Rahasia',
          genres: const ['Hentai'],
          recordedMs: 600 * 60 * 1000,
          isAdult: true,
        ),
        entry(
          kind: StatsKind.read,
          showId: 'manga1',
          unit: 'ch1',
          title: 'Manga Hebat',
          genres: const ['Action'],
          format: 'manga',
          recordedMs: 10 * 60 * 1000,
          pagesRead: 42,
        ),
      ]);
      final card = o.card!;
      expect(card.recordedMs, 100 * 60 * 1000);
      expect(card.episodesFinished, 1);
      expect(card.chaptersFinished, 1);
      expect(card.pagesRead, 42);
      expect(card.topGenreName, 'Action');
      expect(card.genreCoveragePercent, 100);
    });

    test('unknown-adult rows count anonymously, title never carried', () {
      final card = build([
        entry(isAdult: null, title: 'Judul Tak Dikenal'),
      ]).card!;
      expect(card.recordedMs, 90 * 60 * 1000);
      expect(card.episodesFinished, 1);
      // The card type has no title/profile field at all; the genre is
      // the only free-text it can announce.
      expect(card.topGenreName, 'Action');
    });

    test('sensitive genres stripped; next safe genre wins', () {
      final card = build([
        entry(
          genres: const ['Hentai', 'Ecchi', 'Erotica', 'Action'],
          isAdult: null,
        ),
      ]).card!;
      expect(card.topGenreName, 'Action');
      expect(card.genreCoveragePercent, 100);
    });

    test('only sensitive genres: no genre announced, coverage 0', () {
      final card = build([
        entry(genres: const ['Ｈｅｎｔａｉ', 'e c c h i'], isAdult: null),
      ]).card!;
      expect(card.topGenreName, isNull);
      expect(card.genreCoveragePercent, 0);
    });

    test('innocent genre names survive (Young Adult)', () {
      final card = build([
        entry(genres: const ['Young Adult']),
      ]).card!;
      expect(card.topGenreName, 'Young Adult');
    });

    test('other profiles never enter the card', () {
      final card = build([
        entry(),
        entry(
          profileId: 'other',
          showId: 'show2',
          recordedMs: 999 * 60 * 1000,
        ),
      ]).card!;
      expect(card.recordedMs, 90 * 60 * 1000);
    });

    test('deterministic: permuted input yields an equal card', () {
      final rows = [
        entry(),
        entry(
          date: '2026-12-15',
          showId: 'show2',
          unit: 'ep2',
          genres: const ['Drama'],
          recordedMs: 30 * 60 * 1000,
        ),
        entry(
          date: '2026-12-14',
          kind: StatsKind.read,
          showId: 'manga1',
          unit: 'ch1',
          format: 'manga',
          recordedMs: 5 * 60 * 1000,
          pagesRead: 10,
        ),
      ];
      final a = build(rows).card;
      final b = build(rows.reversed.toList()).card;
      expect(a, isNotNull);
      expect(b, a);
      expect(b.hashCode, a.hashCode);
    });

    test('input entries are not mutated', () {
      final rows = [entry(genres: const ['Hentai', 'Action'], isAdult: null)];
      build(rows);
      expect(rows.single.title, 'Judul Hebat');
      expect(rows.single.genres, ['Hentai', 'Action']);
    });

    test('corrupt free-text format never reaches the card', () {
      final card = build([entry(format: 'Judul Dewasa Rahasia')]).card!;
      expect(card.topFormat, isNull);
      expect(build([entry()]).card!.topFormat, 'anime');
    });

    test('isSensitiveShareGenre folds spellings', () {
      for (final g in [
        'Hentai',
        'Adult Animation',
        'Erotica',
        'Ecchi',
        'EcchiComedy',
        '18+',
        'Dewasa',
      ]) {
        expect(isSensitiveShareGenre(g), isTrue, reason: g);
      }
      for (final g in ['Action', 'Young Adult', 'Sussex', 'Comedy']) {
        expect(isSensitiveShareGenre(g), isFalse, reason: g);
      }
    });
  });
}
