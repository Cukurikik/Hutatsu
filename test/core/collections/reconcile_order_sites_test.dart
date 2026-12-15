import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
import 'package:hutatsu/core/zmode/source_order_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_rows_composer.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/features/home/library_filter.dart';

/// Ronde 65 site migrations onto reconcileOrder. Each test pins the
/// surface's OWN policy (append/byRank/omit) and the deliberate
/// duplicate-collapse changes; behaviour that must not move is also
/// covered by the pre-existing per-surface suites.
void main() {
  group('applySourceOrder (append, ranked arrival preserved)', () {
    ({EntityId id, String name}) src(String id, String name) =>
        (id: EntityId(id), name: name);

    test('duplicate candidate first-wins with AND without saved order', () {
      final candidates = [
        src('a', 'A first'),
        src('b', 'B'),
        src('a', 'A duplicate from another repo'),
      ];
      // Empty order was already first-wins; the non-empty path used
      // a map comprehension and kept the LAST name (the R65 fix).
      expect(
        applySourceOrder(candidates, []).map((c) => c.name),
        ['A first', 'B'],
      );
      expect(
        applySourceOrder(candidates, ['b', 'a']).map((c) => c.name),
        ['B', 'A first'],
      );
    });

    test('stale saved id drops; unranked tail keeps arrival order', () {
      final candidates = [src('x', 'X'), src('a', 'A'), src('y', 'Y')];
      expect(
        applySourceOrder(candidates, ['gone', 'a']).map((c) => c.id),
        ['a', 'x', 'y'],
      );
    });
  });

  group('orderLibraryTabs (append)', () {
    test('duplicate tabs collapse first-wins, new tabs append', () {
      // No ui_prefs box open: LibraryTabPrefs.order() is the default
      // built-in order, so cat:new is the unarranged tail.
      final tabs = [
        'all',
        'status:watching',
        'all',
        'cat:new',
        'status:watching',
      ];
      expect(orderLibraryTabs(tabs, (t) => t), [
        'status:watching',
        'all',
        'cat:new',
      ]);
    });
  });

  group('sanitizeLayout (structural byRank, sections append)', () {
    test('duplicate available id collapses instead of doubling', () {
      final out = sanitizeLayout(
        ['local:continue'],
        ['local:continue', 'section:A', 'section:A'],
      );
      expect(out.map(encodeRowEntry), ['local:continue', 'section:A']);
    });

    test('!id vs id conflict: first stored occurrence wins visibility', () {
      final available = ['local:continue', 'tracker:watching'];
      expect(
        sanitizeLayout(['!tracker:watching', 'tracker:watching'], available)
            .map(encodeRowEntry),
        ['local:continue', '!tracker:watching'],
      );
      expect(
        sanitizeLayout(['tracker:watching', '!tracker:watching'], available)
            .map(encodeRowEntry),
        ['local:continue', 'tracker:watching'],
      );
    });

    test('new section appends even when saved sections lead', () {
      final out = sanitizeLayout(
        ['section:B', 'section:A'],
        ['local:continue', 'section:A', 'section:B', 'section:C'],
      );
      expect(out.map(encodeRowEntry), [
        'local:continue',
        'section:B',
        'section:A',
        'section:C',
      ]);
    });
  });

  group('CategoryStore.reorder (append unnamed, positions rewritten)', () {
    late Directory dir;
    late CategoryStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('r65_cat');
      Hive.init(dir.path);
      await Hive.openBox(CategoryStore.boxName);
      store = CategoryStore();
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('stale and duplicate ids collapse; unnamed keeps order at end',
        () async {
      final a = (await store.create('A'))!;
      final b = (await store.create('B'))!;
      final c = (await store.create('C'))!;
      await store.reorder([c.id, EntityId('gone'), c.id, a.id]);
      expect(store.all().map((x) => x.name), ['C', 'A', 'B']);
      expect(store.all().map((x) => x.position), [0, 1, 2]);
      expect(b.name, 'B');
    });
  });

  group('NavPrefs.tabs parse (omit; pinned/cap still wrapper)', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('r65_nav');
      Hive.init(dir.path);
      await Hive.openBox(NavPrefs.boxName);
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('stale, duplicate and non-string names drop; unnamed tab '
        'does not auto-join; pinned appended', () async {
      await Hive.box(NavPrefs.boxName).put('tabs', [
        'downloads',
        'no-such-tab',
        'home',
        'downloads',
        42,
        'search',
      ]);
      // sources/history/myList were never named: omit keeps them out.
      expect(NavPrefs().tabs, [
        DockTab.downloads,
        DockTab.home,
        DockTab.search,
        DockTab.profile,
      ]);
    });
  });

  group('series member join in _collapseGroups (omit)', () {
    MediaItem item(String id, String title) => MediaItem(
      sourceId: const SourceId('s'),
      id: EntityId(id),
      title: title,
      type: ProviderType.anime,
      url: WebUrl('s::$id'),
      cover: const ImageUrl(''),
      savedAtMs: 0,
    );

    test('duplicate + stale member keys collapse/drop, hand order kept, '
        'ungrouped stays out of the card', () async {
      final group = SeriesGroup(
        id: const EntityId('g1'),
        title: 'Group',
        memberKeys: const ['s::2', 's::gone', 's::1', 's::2'],
        position: 0,
      );
      final cubit = MyListCubit(
        _FakeMyListStore([item('1', 'One'), item('2', 'Two'), item('3', 'Three')]),
        _FakeListStatusStore(),
        _FakeSeriesGroupStore([group]),
      );
      addTearDown(cubit.close);
      final card = cubit.state.whereType<SeriesCardEntry>().single;
      expect(card.memberItems.map((m) => m.title), ['Two', 'One']);
      // The ungrouped title is its own row, not a card member.
      expect(cubit.state, hasLength(2));
    });
  });
}

class _FakeMyListStore implements MyListStore {
  _FakeMyListStore(this._items) : revision = ValueNotifier<int>(0);
  final List<MediaItem> _items;
  @override
  final ValueNotifier<int> revision;
  @override
  List<MediaItem> all() => List<MediaItem>.from(_items);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeListStatusStore implements ListStatusStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  @override
  WatchStatus? statusOf(MediaItem m) => null;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeSeriesGroupStore implements SeriesGroupStore {
  _FakeSeriesGroupStore(this._groups) : revision = ValueNotifier<int>(0);
  final List<SeriesGroup> _groups;
  @override
  final ValueNotifier<int> revision;
  @override
  List<SeriesGroup> all() => _groups;
  @override
  SeriesGroup? groupOf(String key) {
    for (final g in _groups) {
      if (g.memberKeys.contains(key)) return g;
    }
    return null;
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
