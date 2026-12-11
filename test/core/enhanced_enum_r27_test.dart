import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/prefs/list_sort.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';

// Round 27: selected enums became enhanced enums (const fields instead of
// extension switches). These tests lock the persisted surface — values
// order, name, and index — plus every per-value attribute exactly as the
// old switches returned it.
void main() {
  group('WatchStatus', () {
    test('values order, name, and index are unchanged', () {
      expect(WatchStatus.values, [
        WatchStatus.planning,
        WatchStatus.watching,
        WatchStatus.completed,
        WatchStatus.paused,
        WatchStatus.dropped,
      ]);
      expect(WatchStatus.values.map((s) => s.name).toList(), [
        'planning',
        'watching',
        'completed',
        'paused',
        'dropped',
      ]);
      for (var i = 0; i < WatchStatus.values.length; i++) {
        expect(WatchStatus.values[i].index, i);
        expect(WatchStatus.values[i].key, WatchStatus.values[i].name);
      }
    });

    test('per-value attributes match the old extension switches', () {
      const expected = <WatchStatus, (String, String, String, String, String)>{
        WatchStatus.planning: (
          'Plan to Watch',
          'Planning',
          'PLANNING',
          'plan_to_watch',
          'plantowatch',
        ),
        WatchStatus.watching: (
          'Watching',
          'Watching',
          'CURRENT',
          'watching',
          'watching',
        ),
        WatchStatus.completed: (
          'Completed',
          'Completed',
          'COMPLETED',
          'completed',
          'completed',
        ),
        WatchStatus.paused: (
          'Paused',
          'Paused',
          'PAUSED',
          'on_hold',
          'hold',
        ),
        WatchStatus.dropped: (
          'Dropped',
          'Dropped',
          'DROPPED',
          'dropped',
          'dropped',
        ),
      };
      for (final s in WatchStatus.values) {
        final e = expected[s]!;
        expect(s.label, e.$1, reason: '${s.name}.label');
        expect(s.shortLabel, e.$2, reason: '${s.name}.shortLabel');
        expect(s.anilist, e.$3, reason: '${s.name}.anilist');
        expect(s.mal, e.$4, reason: '${s.name}.mal');
        expect(s.simkl, e.$5, reason: '${s.name}.simkl');
      }
    });
  });

  group('ContentMode', () {
    test('values order, name, and index are unchanged', () {
      expect(ContentMode.values, [
        ContentMode.anime,
        ContentMode.manga,
        ContentMode.novel,
      ]);
      expect(ContentMode.values.map((m) => m.name).toList(), [
        'anime',
        'manga',
        'novel',
      ]);
      for (var i = 0; i < ContentMode.values.length; i++) {
        expect(ContentMode.values[i].index, i);
      }
    });

    test('per-value label/icon and logic match the old extension', () {
      expect(ContentMode.anime.label, 'Streaming');
      expect(ContentMode.manga.label, 'Manga');
      expect(ContentMode.novel.label, 'Novel');
      expect(ContentMode.anime.icon, Icons.play_circle_outline_rounded);
      expect(ContentMode.manga.icon, Icons.auto_stories_outlined);
      expect(ContentMode.novel.icon, Icons.menu_book_outlined);
      expect(ContentMode.anime.isReading, isFalse);
      expect(ContentMode.manga.isReading, isTrue);
      expect(ContentMode.novel.isReading, isTrue);
      for (final t in ProviderType.values) {
        expect(
          ContentMode.anime.matchesProvider(t),
          t == ProviderType.anime || t == ProviderType.movie,
        );
        expect(
          ContentMode.manga.matchesProvider(t),
          t == ProviderType.manga,
        );
        expect(
          ContentMode.novel.matchesProvider(t),
          t == ProviderType.novel,
        );
      }
    });
  });

  group('ListSort', () {
    test('values order, name, and index are unchanged', () {
      expect(ListSort.values, [
        ListSort.title,
        ListSort.added,
        ListSort.score,
        ListSort.updated,
      ]);
      expect(ListSort.values.map((s) => s.name).toList(), [
        'title',
        'added',
        'score',
        'updated',
      ]);
      for (var i = 0; i < ListSort.values.length; i++) {
        expect(ListSort.values[i].index, i);
      }
    });

    test('per-value labels match the old switch functions', () {
      const expected = <ListSort, (String, String, String)>{
        ListSort.title: ('Title', 'A → Z', 'Z → A'),
        ListSort.added: ('Recently added', 'Oldest first', 'Newest first'),
        ListSort.score: ('Score', 'Low → High', 'High → Low'),
        ListSort.updated: ('Last updated', 'Oldest first', 'Recent first'),
      };
      for (final s in ListSort.values) {
        final e = expected[s]!;
        expect(s.label, e.$1, reason: '${s.name}.label');
        expect(s.ascendingLabel, e.$2, reason: '${s.name}.ascendingLabel');
        expect(s.descendingLabel, e.$3, reason: '${s.name}.descendingLabel');
        expect(listSortLabel(s), e.$1);
        expect(listSortDirectionLabel(s, false), e.$2);
        expect(listSortDirectionLabel(s, true), e.$3);
      }
    });
  });

  group('MetaSeason', () {
    test('values order, name, index, and labels are unchanged', () {
      expect(MetaSeason.values, [
        MetaSeason.winter,
        MetaSeason.spring,
        MetaSeason.summer,
        MetaSeason.fall,
      ]);
      expect(MetaSeason.values.map((s) => s.name).toList(), [
        'winter',
        'spring',
        'summer',
        'fall',
      ]);
      expect(MetaSeason.values.map((s) => s.label).toList(), [
        'Winter',
        'Spring',
        'Summer',
        'Fall',
      ]);
      for (var i = 0; i < MetaSeason.values.length; i++) {
        expect(MetaSeason.values[i].index, i);
      }
    });
  });

  group('MetaFormat', () {
    test('values order, name, and index are unchanged', () {
      expect(MetaFormat.values, [
        MetaFormat.tv,
        MetaFormat.movie,
        MetaFormat.ova,
        MetaFormat.special,
        MetaFormat.manga,
        MetaFormat.novel,
        MetaFormat.oneShot,
      ]);
      expect(MetaFormat.values.map((f) => f.name).toList(), [
        'tv',
        'movie',
        'ova',
        'special',
        'manga',
        'novel',
        'oneShot',
      ]);
      for (var i = 0; i < MetaFormat.values.length; i++) {
        expect(MetaFormat.values[i].index, i);
      }
    });

    test('per-value label/anilist match the old switches', () {
      expect(MetaFormat.values.map((f) => f.label).toList(), [
        'TV',
        'Movie',
        'OVA',
        'Special',
        'Manga',
        'Novel',
        'One shot',
      ]);
      expect(MetaFormat.values.map((f) => f.anilist).toList(), [
        'TV',
        'MOVIE',
        'OVA',
        'SPECIAL',
        'MANGA',
        'NOVEL',
        'ONE_SHOT',
      ]);
    });
  });

  group('MetaStatus', () {
    test('values order, name, and index are unchanged', () {
      expect(MetaStatus.values, [
        MetaStatus.releasing,
        MetaStatus.finished,
        MetaStatus.notYetReleased,
        MetaStatus.cancelled,
      ]);
      expect(MetaStatus.values.map((s) => s.name).toList(), [
        'releasing',
        'finished',
        'notYetReleased',
        'cancelled',
      ]);
      for (var i = 0; i < MetaStatus.values.length; i++) {
        expect(MetaStatus.values[i].index, i);
      }
    });

    test('per-value label/anilist match the old switches', () {
      expect(MetaStatus.values.map((s) => s.label).toList(), [
        'Airing',
        'Finished',
        'Upcoming',
        'Cancelled',
      ]);
      expect(MetaStatus.values.map((s) => s.anilist).toList(), [
        'RELEASING',
        'FINISHED',
        'NOT_YET_RELEASED',
        'CANCELLED',
      ]);
    });
  });
}
