import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/prefs/list_sort.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeSeriesGroupStore implements SeriesGroupStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  @override
  List<SeriesGroup> all() => const [];
  @override
  SeriesGroup? groupOf(String key) => null;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// In-memory fake for [MyListRemote] so the store's pending-queue and
/// pull-merge logic can be tested without a live Supabase project.
class FakeMyListRemote implements MyListRemote {
  final List<Map<String, dynamic>> rows = [];
  final List<Map<String, dynamic>> tombstones = [];
  final Map<String, int> versions = {};
  int listForCalls = 0;
  int changesForCalls = 0;
  EntityNumericId _nextSyncId = EntityNumericId(1);
  bool failNext = false;
  bool failNextDelete = false;
  bool failNextChanges = false;
  bool failNextList = false;
  Future<void> Function()? afterListSnapshot;

  String _scope(String userKey, ProfileId? profileId) =>
      '$userKey|${profileId ?? ''}';

  int _nextVersion(String userKey, ProfileId? profileId) {
    final key = _scope(userKey, profileId);
    return versions[key] = (versions[key] ?? 0) + 1;
  }

  @override
  Future<void> upsert(Map<String, dynamic> row) async {
    if (failNext) {
      failNext = false;
      throw Exception('network down');
    }
    final previous = rows.where(
      (r) =>
          r['user_key'] == row['user_key'] &&
          r['profile_id'] == row['profile_id'] &&
          r['source_id'] == row['source_id'] &&
          r['item_id'] == row['item_id'],
    );
    final existing = previous.isEmpty ? null : previous.first;
    rows.removeWhere(identicalOrSameRow(row));
    final userKey = '${row['user_key']}';
    final profileId = row['profile_id'] as String?;
    final sourceId = '${row['source_id']}';
    final itemId = '${row['item_id']}';
    final version = _nextVersion(userKey, ProfileId.fromNullable(profileId));
    rows.add({
      ...row,
      'sync_id': existing?['sync_id'] ?? _nextSyncId++,
      'sync_version': version,
    });
    tombstones.removeWhere(
      (r) =>
          r['user_key'] == userKey &&
          r['profile_scope'] == (profileId ?? '') &&
          r['source_id'] == sourceId &&
          r['item_id'] == itemId,
    );
  }

  bool Function(Map<String, dynamic>) identicalOrSameRow(
    Map<String, dynamic> row,
  ) =>
      (r) =>
          r['user_key'] == row['user_key'] &&
          r['profile_id'] == row['profile_id'] &&
          r['source_id'] == row['source_id'] &&
          r['item_id'] == row['item_id'];

  @override
  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ItemId itemId, {
    ProfileId? profileId,
  }) async {
    if (failNextDelete) {
      failNextDelete = false;
      throw Exception('network down');
    }
    final matched = rows
        .where(
          (r) =>
              r['user_key'] == userKey &&
              r['profile_id'] == profileId &&
              r['source_id'] == sourceId &&
              r['item_id'] == itemId,
        )
        .toList();
    if (matched.isEmpty) return;
    rows.removeWhere(
      (r) =>
          r['user_key'] == userKey &&
          r['profile_id'] == profileId &&
          r['source_id'] == sourceId &&
          r['item_id'] == itemId,
    );
    tombstones.removeWhere(
      (r) =>
          r['user_key'] == userKey &&
          r['profile_scope'] == (profileId ?? '') &&
          r['source_id'] == sourceId &&
          r['item_id'] == itemId,
    );
    tombstones.add({
      'user_key': userKey,
      'profile_scope': profileId ?? '',
      'source_id': sourceId,
      'item_id': itemId,
      'sync_version': _nextVersion(userKey, profileId),
    });
  }

  @override
  Future<List<Map<String, dynamic>>> listFor(
    String userKey, {
    ProfileId? profileId,
  }) async {
    listForCalls++;
    if (failNextList) {
      failNextList = false;
      throw Exception('network down');
    }
    final snapshot = rows
        .where((r) => r['user_key'] == userKey && r['profile_id'] == profileId)
        .toList();
    final callback = afterListSnapshot;
    afterListSnapshot = null;
    await callback?.call();
    return snapshot;
  }

  @override
  Future<int> currentVersion(String userKey, {ProfileId? profileId}) async =>
      versions[_scope(userKey, profileId)] ?? 0;

  @override
  Future<List<Map<String, dynamic>>> changesFor(
    String userKey, {
    ProfileId? profileId,
    required int afterVersion,
    required int throughVersion,
  }) async {
    changesForCalls++;
    if (failNextChanges) {
      failNextChanges = false;
      throw Exception('network down');
    }
    return [
      for (final row in rows)
        if (row['user_key'] == userKey &&
            row['profile_id'] == profileId &&
            (row['sync_version'] as int? ?? 0) > afterVersion &&
            (row['sync_version'] as int? ?? 0) <= throughVersion)
          {'sync_version': row['sync_version'], 'deleted': false, 'row': row},
      for (final row in tombstones)
        if (row['user_key'] == userKey &&
            row['profile_scope'] == (profileId ?? '') &&
            (row['sync_version'] as int) > afterVersion &&
            (row['sync_version'] as int) <= throughVersion)
          {...row, 'deleted': true},
    ]..sort(
      (a, b) => (a['sync_version'] as int).compareTo(b['sync_version'] as int),
    );
  }

  @override
  Future<Set<String>> deletedKeysFor(
    String userKey, {
    ProfileId? profileId,
  }) async {
    // Mirrors the real remote: exact length-prefixed identity.
    final keys = <String>{};
    for (final row in tombstones) {
      if (row['user_key'] != userKey ||
          row['profile_scope'] != (profileId ?? '')) {
        continue;
      }
      final sourceId = '${row['source_id']}';
      final itemId = '${row['item_id']}';
      keys.add('ml1:${sourceId.length}:$sourceId:${itemId.length}:$itemId');
    }
    return keys;
  }
}

MediaItem _item({SourceId sourceId = const SourceId('src'), EntityId id = const EntityId('id')}) => MediaItem(
  id: EntityId(id),
  sourceId: SourceId(sourceId),
  title: 'Title',
  cover: ImageUrl('cover.png'),
  url: WebUrl('https://x/$id'),
  type: ProviderType.anime,
);

void main() {
  late Directory tmpDir;
  late FakeMyListRemote fake;
  late MyListStore store;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('my_list_test');
    Hive.init(tmpDir.path);
    await MyListStore.init();
    fake = FakeMyListRemote();
    store = MyListStore(SupabaseService(), () => 'user1', remote: fake);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  });

  test('guest add saves locally and rides the pending queue', () async {
    final loggedOut = MyListStore(SupabaseService(), () => null, remote: fake);

    await loggedOut.add(_item(id: EntityId('guest')));

    // P0 fresh install: a bookmark with no account shows in Library
    // immediately; pending shields it from a destructive pull and
    // retryPending pushes it after sign-in. Nothing hits the cloud yet.
    expect(loggedOut.all(), hasLength(1));
    expect(Hive.box<Map>(MyListStore.boxName).isNotEmpty, isTrue);
    expect(loggedOut.pendingKeys(), isNotEmpty);
    expect(fake.rows, isEmpty);
  });

  test(
    'guest removal cannot delete a signed-in account row on retry',
    () async {
      final item = _item(id: EntityId('shared'));
      await store.add(item);
      final loggedOut = MyListStore(
        SupabaseService(),
        () => null,
        remote: fake,
      );

      await loggedOut.remove(item);
      expect(loggedOut.all(), isEmpty);
      expect(loggedOut.pendingDeleteKeys(), isEmpty);

      await store.retryPending();
      expect(fake.rows.any((row) => row['item_id'] == 'shared'), isTrue);
    },
  );

  test('add() upserts a row with the right composite key + fields', () async {
    await store.add(_item());

    expect(fake.rows, hasLength(1));
    final row = fake.rows.single;
    expect(row['user_key'], 'user1');
    expect(row['source_id'], 'src');
    expect(row['item_id'], 'id');
    expect(row['title'], 'Title');
    expect(row['url'], 'https://x/id');
  });

  MediaItem rich({int? year = 2020, bool adult = true, int? savedAtMs}) =>
      MediaItem(
        id: EntityId('rich'),
        sourceId: SourceId('zm'),
        title: 'Rich',
        url: WebUrl('zm://anime/mal:21'),
        type: ProviderType.anime,
        malId: MalId(21),
        imdbId: ImdbId('tt1234567'),
        genres: const ['Action', 'Drama'],
        score: 87,
        savedFrom: 'AniList',
        releaseYear: year,
        isAdult: adult,
        savedAtMs: savedAtMs,
      );

  test('cloud row carries smart fields; pull restores them', () async {
    await store.add(rich(savedAtMs: 4242));
    final row = fake.rows.single;
    expect(row['release_year'], 2020);
    expect(row['is_adult'], isTrue);
    expect(row['imdb_id'], 'tt1234567');
    expect(row['genres'], ['Action', 'Drama']);
    expect(row['score'], 87);
    expect(row['saved_from'], 'AniList');

    await Hive.box<Map>(MyListStore.boxName).clear();
    await store.pullFromCloud();
    final restored = store.all().single;
    expect(restored.releaseYear, 2020);
    expect(restored.isAdult, isTrue);
    expect(restored.imdbId, 'tt1234567');
    expect(restored.genres, ['Action', 'Drama']);
    expect(restored.score, 87);
    expect(restored.savedFrom, 'AniList');
    expect(restored.savedAtMs, 4242);
  });

  test('pull of an old null/false cloud row preserves local evidence',
      () async {
    await store.add(rich(savedAtMs: 4242));
    // An older build re-upserts the row without the new fields.
    fake.rows.single
      ..['release_year'] = null
      ..['is_adult'] = false
      ..['imdb_id'] = null
      ..['genres'] = null
      ..['score'] = null
      ..['saved_from'] = null;
    await store.pullFromCloud();
    final item = store.all().single;
    expect(item.releaseYear, 2020);
    expect(item.isAdult, isTrue);
    expect(item.imdbId, 'tt1234567');
    expect(item.genres, ['Action', 'Drama']);
    expect(item.score, 87);
    expect(item.savedFrom, 'AniList');
    expect(item.savedAtMs, 4242);
  });

  test('corrupt cloud smart fields read as no evidence', () async {
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'corrupt',
      'title': 'Corrupt',
      'url': 'https://x/corrupt',
      'type': 'anime',
      'added_at': 100,
      'release_year': '2021-02-31',
      'is_adult': 'yes',
      'imdb_id': '  ',
      'genres': 'not-a-list',
      'score': 999,
      'saved_from': '',
      'sync_version': 1,
    });
    fake.versions['user1|'] = 1;
    await store.pullFromCloud();
    final item = store.all().single;
    expect(item.releaseYear, isNull);
    expect(item.isAdult, isFalse);
    expect(item.imdbId, isNull);
    expect(item.genres, isEmpty);
    expect(item.score, isNull);
    expect(item.savedFrom, isNull);
  });

  test('add() heals an old row with new year/adult, keeps savedAt/status',
      () async {
    final withStatus = MyListStore(
      SupabaseService(),
      () => 'user1',
      remote: fake,
      statusOf: (_) => 'watching',
    );
    await withStatus.add(rich(year: null, adult: false, savedAtMs: 111));
    expect(withStatus.all().single.releaseYear, isNull);

    await withStatus.add(rich(savedAtMs: 999));
    final healed = withStatus.all().single;
    expect(healed.releaseYear, 2020);
    expect(healed.isAdult, isTrue);
    expect(healed.savedAtMs, 111);
    expect(fake.rows.single['release_year'], 2020);
    expect(fake.rows.single['is_adult'], isTrue);
    expect(fake.rows.single['status'], 'watching');
    expect(fake.rows.single['added_at'], 111);

    // No new evidence: no rewrite, and an unmarked copy never
    // lowers the adult mark or erases the year.
    final version = fake.rows.single['sync_version'];
    await withStatus.add(rich(year: null, adult: false));
    expect(fake.rows.single['sync_version'], version);
    expect(withStatus.all().single.isAdult, isTrue);
    expect(withStatus.all().single.releaseYear, 2020);
  });

  test('pushStatus heals local evidence before pushing', () async {
    await store.add(rich(year: null, adult: false, savedAtMs: 111));
    await store.pushStatus(rich());
    expect(store.all().single.releaseYear, 2020);
    expect(store.all().single.isAdult, isTrue);
    expect(store.all().single.savedAtMs, 111);
    expect(fake.rows.single['release_year'], 2020);
    expect(fake.rows.single['is_adult'], isTrue);
  });

  test('sync and deleting another title keep the newest title first', () async {
    await ListStatusStore.init();
    final cubit = MyListCubit(
      store,
      ListStatusStore(),
      _FakeSeriesGroupStore(),
    );
    addTearDown(cubit.close);
    final old = _item(id: EntityId('old')).copyWith(savedAtMs: 100);
    final newest = _item(id: EntityId('newest')).copyWith(savedAtMs: 200);
    await store.add(old);
    await store.add(newest);
    await store.add(_item(id: EntityId('middle')).copyWith(savedAtMs: 150));

    await store.pullFromCloud();
    await store.remove(old);

    expect(
      store.all().firstWhere((item) => item.id == 'newest').savedAtMs,
      200,
    );
    expect(
      cubit.state
          .firstWhere((entry) => entry.item.id == 'newest')
          .item
          .savedAtMs,
      200,
    );
    expect(
      sortLibrary(
        cubit.state,
        ListSort.added,
        true,
      ).map((entry) => entry.item.id),
      ['newest', 'middle'],
    );
  });

  test(
    'cloud restores the added date and status writes do not replace it',
    () async {
      final item = _item().copyWith(savedAtMs: 123456);
      await store.add(item);
      expect(fake.rows.single['added_at'], 123456);
      await Hive.box<Map>(MyListStore.boxName).clear();

      await store.pullFromCloud();
      expect(store.all().single.savedAtMs, 123456);

      await store.pushStatus(_item());
      expect(fake.rows.single['added_at'], 123456);
    },
  );

  test(
    'incremental sync repairs a missing date and updates the visible list',
    () async {
      await ListStatusStore.init();
      await store.add(_item());
      await store.pullFromCloud();
      final box = Hive.box<Map>(MyListStore.boxName);
      // Only a legacy-spelled row locally, without a save date:
      // the pull dual-reads it and repairs the date.
      await box.clear();
      await box.put('src::id', _item().toJson());
      final cubit = MyListCubit(
        store,
        ListStatusStore(),
        _FakeSeriesGroupStore(),
      );
      addTearDown(cubit.close);
      expect(cubit.state.single.item.savedAtMs, isNull);

      await fake.upsert({...fake.rows.single, 'added_at': 987654});
      await store.pullFromCloud();

      expect(store.all().single.savedAtMs, 987654);
      expect(cubit.state.single.item.savedAtMs, 987654);
    },
  );

  test(
    'legacy cloud rows without a date preserve the local save date',
    () async {
      await store.add(_item().copyWith(savedAtMs: 123456));
      await fake.upsert({...fake.rows.single, 'added_at': 0});

      await store.pullFromCloud();

      expect(store.all().single.savedAtMs, 123456);
    },
  );

  test(
    'profile scoped lists stay separate; default writes anti-forge keys',
    () async {
      var activeProfileId = 'default';
      final scoped = MyListStore(
        SupabaseService(),
        () => 'user1',
        remote: fake,
        currentProfileId: () => activeProfileId,
      );

      await scoped.add(_item(id: EntityId('shared')));
      activeProfileId = 'kid';
      await scoped.add(_item(id: EntityId('shared')));

      expect(scoped.all(), hasLength(1));
      expect(fake.rows.map((r) => r['profile_id']), [null, 'kid']);

      activeProfileId = 'default';
      expect(scoped.all(), hasLength(1));
      expect(scoped.contains(_item(id: EntityId('shared'))), isTrue);
      // New writes land on the length-prefixed key, not the
      // forgeable legacy join.
      expect(
        Hive.box<Map>(MyListStore.boxName).containsKey('ml1:3:src:6:shared'),
        isTrue,
      );
      expect(
        Hive.box<Map>(MyListStore.boxName).containsKey('src::shared'),
        isFalse,
      );
    },
  );

  test(
    'failed upsert enqueues pending key; retryPending() re-sends it',
    () async {
      fake.failNext = true;
      await store.add(_item());

      expect(fake.rows, isEmpty); // cloud write failed
      expect(store.pendingKeys(), contains('ml1:3:src:2:id'));

      await store.retryPending();

      expect(fake.rows, hasLength(1));
      expect(store.pendingKeys(), isNot(contains('ml1:3:src:2:id')));
    },
  );

  test(
    'pullFromCloud() replaces local with remote rows, preserving pending adds',
    () async {
      // A synced item already known to the cloud.
      await store.add(_item(id: EntityId('synced')));

      // A local add whose upload failed — must survive the pull.
      fake.failNext = true;
      await store.add(_item(id: EntityId('unsynced')));
      expect(store.pendingKeys(), contains('ml1:3:src:8:unsynced'));

      // A brand-new item that showed up on the cloud from another device.
      fake.rows.add({
        'user_key': 'user1',
        'source_id': 'src',
        'item_id': 'fromCloud',
        'title': 'Cloud Title',
        'cover': 'c.png',
        'cover_headers': null,
        'url': 'https://x/fromCloud',
        'type': 'anime',
        'added_at': 0,
      });

      await store.pullFromCloud();

      final all = store.all().map((m) => m.id).toSet();
      expect(all, containsAll(['synced', 'fromCloud', 'unsynced']));
      expect(store.pendingKeys(), contains('ml1:3:src:8:unsynced'));
    },
  );

  test(
    'a differently-namespaced backend pulls with its own throttle',
    () async {
      await store.add(_item(id: EntityId('cached')));
      await store.pullFromCloud();
      final supabasePulls = fake.listForCalls;

      final vps = MyListStore(
        SupabaseService(),
        () => 'user1',
        remote: fake,
        backendNamespace: 'vps',
      );
      await vps.pullFromCloud();

      expect(fake.listForCalls, greaterThan(supabasePulls));
    },
  );

  test(
    'a second pull does not download the unchanged full list again',
    () async {
      await store.add(_item(id: EntityId('cached')));
      await store.pullFromCloud();
      final fullListReads = fake.listForCalls;
      final deltaReads = fake.changesForCalls;

      await store.pullFromCloud();

      expect(fake.listForCalls, fullListReads);
      expect(fake.changesForCalls, deltaReads);
      expect(store.all().map((item) => item.id), contains('cached'));
    },
  );

  test(
    'incremental pull applies a remote add without reading the full list',
    () async {
      await store.add(_item(id: EntityId('cached')));
      await store.pullFromCloud();
      final fullListReads = fake.listForCalls;

      await fake.upsert({
        'user_key': 'user1',
        'source_id': 'src',
        'item_id': 'fromOtherDevice',
        'title': 'Cloud Title',
        'cover': 'cloud.png',
        'cover_headers': null,
        'url': 'https://x/cloud',
        'type': 'anime',
        'added_at': 0,
      });
      await store.pullFromCloud();

      expect(fake.listForCalls, fullListReads);
      expect(
        store.all().map((item) => item.id),
        containsAll(['cached', 'fromOtherDevice']),
      );
    },
  );

  test(
    'first sync replays an add that arrives during the full snapshot',
    () async {
      await store.add(_item(id: EntityId('beforeSnapshot')));
      fake.afterListSnapshot = () => fake.upsert({
        'user_key': 'user1',
        'source_id': 'src',
        'item_id': 'duringSnapshot',
        'title': 'Concurrent item',
        'cover': null,
        'cover_headers': null,
        'url': 'https://x/during',
        'type': 'anime',
      });

      await store.pullFromCloud();

      expect(
        store.all().map((item) => item.id),
        containsAll(['beforeSnapshot', 'duringSnapshot']),
      );
    },
  );

  test(
    'incremental pull applies a remote deletion without losing other rows',
    () async {
      await store.add(_item(id: EntityId('keep')));
      await store.add(_item(id: EntityId('remove')));
      await store.pullFromCloud();
      final fullListReads = fake.listForCalls;

      await fake.deleteRow('user1', SourceId('src'), ItemId('remove'));
      await store.pullFromCloud();

      expect(fake.listForCalls, fullListReads);
      expect(store.all().map((item) => item.id), {'keep'});
    },
  );

  test('failed incremental pull retries from the previous cursor', () async {
    await store.add(_item(id: EntityId('cached')));
    await store.pullFromCloud();
    final fullListReads = fake.listForCalls;
    await fake.upsert({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'offlineChange',
      'title': 'Cloud Title',
      'cover': null,
      'cover_headers': null,
      'url': 'https://x/offline',
      'type': 'anime',
    });
    fake.failNextChanges = true;

    await store.pullFromCloud();
    expect(
      store.all().map((item) => item.id),
      isNot(contains('offlineChange')),
    );
    await store.pullFromCloud();

    expect(fake.listForCalls, fullListReads);
    expect(store.all().map((item) => item.id), contains('offlineChange'));
  });

  test(
    'failed first snapshot leaves the local list visible and retries fully',
    () async {
      await store.add(_item(id: EntityId('cached')));
      fake.failNextList = true;

      await store.pullFromCloud();

      expect(store.all().map((item) => item.id), contains('cached'));
      final readsAfterFailure = fake.listForCalls;
      await store.pullFromCloud();

      expect(fake.listForCalls, readsAfterFailure + 1);
      expect(store.all().map((item) => item.id), contains('cached'));
    },
  );

  test('all() survives a row whose coverHeaders is Map<dynamic,dynamic> '
      '(the After-restart My List grey-screen crash)', () {
    // On a cold read from disk Hive returns nested maps as
    // Map<dynamic,dynamic>, which MediaItem.fromJson used to reject with a
    // cast error — crashing the whole My List body into a grey error box.
    // Reproduce that exact runtime type here.
    Hive.box<Map>(MyListStore.boxName).put(
      'src::withHeaders',
      <String, dynamic>{
        'id': 'withHeaders',
        'title': 'Renegade Immortal',
        'cover': 'c.png',
        'coverHeaders': <dynamic, dynamic>{
          'Referer': 'https://anikototv.to/',
          'User-Agent': 'Mozilla/5.0',
        },
        'url': 'https://x/withHeaders',
        'type': 'anime',
        'sourceId': 'src',
      },
    );

    late List<MediaItem> items;
    expect(() => items = store.all(), returnsNormally);
    final item = items.firstWhere((m) => m.id == 'withHeaders');
    expect(item.coverHeaders?['Referer'], 'https://anikototv.to/');
    expect(item.coverHeaders?['User-Agent'], 'Mozilla/5.0');
  });

  // ── Watch-status cloud sync ───────────────────────────────────────────────

  test('status sync: the cloud row carries the local watch status', () async {
    final localStatus = <String, String?>{};
    final store2 = MyListStore(
      SupabaseService(),
      () => 'user1',
      remote: fake,
      statusOf: (m) => localStatus['${m.sourceId}::${m.id}'],
    );

    await store2.add(_item(id: EntityId('a'))); // no status yet
    expect(fake.rows.single['status'], isNull);

    localStatus['src::a'] = 'completed'; // user marks it Completed
    await store2.pushStatus(_item(id: EntityId('a')));
    expect(fake.rows.single['status'], 'completed');
  });

  test(
    'status sync: pullFromCloud hydrates the local status from the cloud',
    () async {
      final hydrated = <String, String?>{};
      final store2 = MyListStore(
        SupabaseService(),
        () => 'user1',
        remote: fake,
        onStatusPulled: (key, name) => hydrated[key] = name,
      );
      fake.rows.add({
        'user_key': 'user1',
        'source_id': 'src',
        'item_id': 'c',
        'title': 'T',
        'cover': null,
        'cover_headers': null,
        'url': 'https://x/c',
        'type': 'anime',
        'status': 'watching',
        'added_at': 0,
      });

      await store2.pullFromCloud();
      expect(hydrated['src::c'], 'watching');
    },
  );

  test(
    'status sync: pullFromCloud back-fills a local status the cloud lacks',
    () async {
      final localStatus = <String, String?>{'src::d': 'completed'};
      final store2 = MyListStore(
        SupabaseService(),
        () => 'user1',
        remote: fake,
        statusOf: (m) => localStatus['${m.sourceId}::${m.id}'],
      );
      fake.rows.add({
        'user_key': 'user1',
        'source_id': 'src',
        'item_id': 'd',
        'title': 'T',
        'cover': null,
        'cover_headers': null,
        'url': 'https://x/d',
        'type': 'anime',
        'status': null, // cloud has no status yet
        'added_at': 0,
      });

      await store2.pullFromCloud();
      await Future<void>.delayed(
        const Duration(milliseconds: 10),
      ); // let backfill run
      final row = fake.rows.firstWhere((r) => r['item_id'] == 'd');
      expect(row['status'], 'completed');
    },
  );

  // ── Backfill / cross-device seed ──────────────────────────────────────────

  test('pushAllLocalToCloud() is absent-only: uploads missing items, never '
      'clobbers a row the cloud already has', () async {
    // Cloud already has "shared" with a status; local has a status-less copy
    // plus a local-only item.
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'shared',
      'title': 'T',
      'cover': null,
      'cover_headers': null,
      'url': 'u',
      'type': 'anime',
      'status': 'completed',
      'added_at': 0,
    });
    // These persisted local rows can come from a signed-in offline session.
    await Hive.box<Map>(MyListStore.boxName).putAll({
      'src::shared': _item(id: EntityId('shared')).toJson(),
      'src::localOnly': _item(id: EntityId('localOnly')).toJson(),
    });

    final r = await store.pushAllLocalToCloud();

    expect(r.failed, 0);
    expect(r.pushed, 1); // only localOnly
    // "shared" untouched — its cloud status survives.
    expect(
      fake.rows.firstWhere((r) => r['item_id'] == 'shared')['status'],
      'completed',
    );
    expect(fake.rows.any((r) => r['item_id'] == 'localOnly'), isTrue);
  });

  test(
    'stale local rows do not resurrect a cloud-deleted item during seeding',
    () async {
      await store.add(_item(id: EntityId('deletedElsewhere')));
      await fake.deleteRow('user1', SourceId('src'), ItemId('deletedElsewhere'));

      final result = await store.pushAllLocalToCloud();

      expect(result.failed, 0);
      expect(result.pushed, 0);
      expect(fake.rows.any((r) => r['item_id'] == 'deletedElsewhere'), isFalse);
    },
  );

  test('failed delete is retried and is not resurrected by a pull', () async {
    await store.add(_item(id: EntityId('x')));
    await store.seedCloudIfNeeded();
    fake.failNextDelete = true;
    await store.remove(_item(id: EntityId('x')));

    expect(store.all().map((m) => m.id), isNot(contains('x')));
    expect(store.pendingDeleteKeys(), contains('ml1:3:src:1:x'));
    expect(fake.rows.any((r) => r['item_id'] == 'x'), isTrue);

    await store.pullFromCloud();
    expect(store.all().map((m) => m.id), isNot(contains('x')));

    await store.retryPending();
    expect(fake.rows.any((r) => r['item_id'] == 'x'), isFalse);
    expect(store.pendingDeleteKeys(), isEmpty);
  });

  test('after seed, a remote delete is applied locally', () async {
    await store.add(_item(id: EntityId('keep')));
    await store.add(_item(id: EntityId('gone')));
    await store.seedCloudIfNeeded();
    await store.pullFromCloud(); // establish the initial-sync cursor
    await fake.deleteRow('user1', SourceId('src'), ItemId('gone'));

    await store.pullFromCloud();

    expect(store.all().map((m) => m.id).toSet(), {'keep'});
  });

  test('after seed, a pending local add survives a pull', () async {
    await store.add(_item(id: EntityId('synced')));
    await store.seedCloudIfNeeded();
    fake.failNext = true;
    await store.add(_item(id: EntityId('unsynced')));

    await store.pullFromCloud();

    expect(store.all().map((m) => m.id).toSet(), {'synced', 'unsynced'});
    expect(store.pendingKeys(), contains('ml1:3:src:8:unsynced'));
  });

  test(
    'pullFromCloud() with an EMPTY cloud does NOT wipe a local-only item',
    () async {
      // A signed-in save remains local if the network write fails; an empty
      // pull before the first successful seed must not erase that queued item.
      fake.failNext = true;
      await store.add(_item(id: EntityId('localOnly')));
      expect(fake.rows.where((r) => r['user_key'] == 'user1'), isEmpty);

      await store.pullFromCloud();

      expect(store.all().map((m) => m.id), contains('localOnly'));
    },
  );

  test(
    'seedCloudIfNeeded() backfills once, then a pull keeps everything',
    () async {
      // Persisted signed-in local rows are backfilled on the next successful
      // sync; unauthenticated users cannot create new My List entries.
      await Hive.box<Map>(MyListStore.boxName).putAll({
        'src::a': _item(id: EntityId('a')).toJson(),
        'src::b': _item(id: EntityId('b')).toJson(),
      });

      await store.seedCloudIfNeeded();
      expect(fake.rows.where((r) => r['user_key'] == 'user1'), hasLength(2));

      await store.pullFromCloud();
      expect(store.all().map((m) => m.id).toSet(), {'a', 'b'});

      // Runs once — a second call makes no new writes.
      final before = fake.rows.length;
      await store.seedCloudIfNeeded();
      expect(fake.rows.length, before);
    },
  );

  // ── Koleksi Cerdas v2 fixer2: bare copy, backfill, storage key ──

  test('pushStatus from a bare copy falls back to the stored row', () async {
    final local = MediaItem(
      id: EntityId('bare'),
      sourceId: SourceId('src'),
      title: 'Stored Title',
      cover: ImageUrl('stored.png'),
      coverHeaders: const {'Referer': 'https://x.test/'},
      url: WebUrl('https://x/bare'),
      type: ProviderType.manga,
      releaseYear: 2020,
      isAdult: true,
      savedAtMs: 111,
    );
    await store.add(local);
    // Bare copy: empty title/url, no cover/headers, default type.
    await store.pushStatus(
      MediaItem(
        id: EntityId('bare'),
        sourceId: SourceId('src'),
        title: '',
        url: WebUrl(''),
        type: ProviderType.anime,
      ),
    );
    final row = fake.rows.single;
    expect(row['title'], 'Stored Title');
    expect(row['cover'], 'stored.png');
    // AY18: coverHeaders never ride sync; the local row keeps them.
    expect(row['cover_headers'], isNull);
    expect(row['url'], 'https://x/bare');
    expect(row['type'], 'manga');
    expect(row['release_year'], 2020);
    expect(row['is_adult'], isTrue);
    expect(row['added_at'], 111);
    // No local status wired: the row honestly carries null.
    expect(row['status'], isNull);
  });

  test(
    'pushAll backfills smart evidence into an existing cloud row, '
    'preserving cloud title/status/added_at; no evidence skips',
    () async {
      fake.rows.addAll([
        {
          'user_key': 'user1',
          'source_id': 'src',
          'item_id': 'shared',
          'title': 'Cloud Title',
          'cover': 'cloud.png',
          'cover_headers': null,
          'url': 'https://cloud/shared',
          'type': 'manga',
          'status': 'completed',
          'added_at': 555,
          'release_year': null,
          'is_adult': false,
          'imdb_id': null,
          'genres': null,
          'score': null,
          'saved_from': null,
        },
        {
          'user_key': 'user1',
          'source_id': 'src',
          'item_id': 'plain',
          'title': 'Plain',
          'url': 'u',
          'type': 'anime',
          'status': 'watching',
          'added_at': 777,
          'release_year': null,
          'is_adult': false,
        },
      ]);
      final evidence = MediaItem(
        id: EntityId('shared'),
        sourceId: SourceId('src'),
        title: 'Local Title',
        url: WebUrl('https://local/shared'),
        type: ProviderType.anime,
        imdbId: ImdbId('tt1234567'),
        genres: const ['Action'],
        score: 87,
        savedFrom: 'AniList',
        releaseYear: 2020,
        isAdult: true,
        savedAtMs: 111,
      );
      // Legacy-spelled local rows: pushAll must find them, and a
      // merge write migrates the exact row to the new key.
      await Hive.box<Map>(MyListStore.boxName).putAll({
        'src::shared': evidence.toJson(),
        'src::plain': _item(id: EntityId('plain')).toJson(),
      });

      final r = await store.pushAllLocalToCloud();
      // Only 'shared' had evidence to fill; 'plain' skipped, and
      // a skip is not counted as a push.
      expect(r, (pushed: 1, failed: 0));
      final row = fake.rows.firstWhere((e) => e['item_id'] == 'shared');
      expect(row['release_year'], 2020);
      expect(row['is_adult'], isTrue);
      expect(row['imdb_id'], 'tt1234567');
      expect(row['genres'], ['Action']);
      expect(row['score'], 87);
      expect(row['saved_from'], 'AniList');
      // Cloud base preserved.
      expect(row['title'], 'Cloud Title');
      expect(row['cover'], 'cloud.png');
      expect(row['url'], 'https://cloud/shared');
      expect(row['type'], 'manga');
      expect(row['status'], 'completed');
      expect(row['added_at'], 555);
      final box = Hive.box<Map>(MyListStore.boxName);
      expect(box.containsKey('ml1:3:src:6:shared'), isTrue);
      expect(box.containsKey('src::shared'), isFalse);
      // No-evidence row untouched and unmigrated (no write).
      expect(box.containsKey('src::plain'), isTrue);

      // Second run: cloud now has the evidence, nothing to fill.
      final again = await store.pushAllLocalToCloud();
      expect(again, (pushed: 0, failed: 0));
    },
  );

  test('pushAll backfill failure counts failed, retry lands it', () async {
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'shared',
      'title': 'Cloud',
      'url': 'u',
      'type': 'anime',
      'status': 'completed',
      'added_at': 555,
      'release_year': null,
      'is_adult': false,
    });
    await Hive.box<Map>(MyListStore.boxName).put(
      'src::shared',
      _item(id: EntityId('shared')).copyWith(releaseYear: 2020).toJson(),
    );
    fake.failNext = true;
    final r = await store.pushAllLocalToCloud();
    expect(r, (pushed: 0, failed: 1));
    expect(fake.rows.single['release_year'], isNull);
    final retry = await store.pushAllLocalToCloud();
    expect(retry, (pushed: 1, failed: 0));
    expect(fake.rows.single['release_year'], 2020);
    expect(fake.rows.single['status'], 'completed');
  });

  MediaItem forge(String source, String id, String title) => MediaItem(
    id: EntityId(id),
    sourceId: SourceId(source),
    title: title,
    url: WebUrl('https://x/$title'),
    type: ProviderType.anime,
  );

  test('storage key cannot be forged with :: in either half', () async {
    final a = forge('a::b', 'c', 'A');
    final b = forge('a', 'b::c', 'B');
    await store.add(a);
    await store.add(b);
    expect(store.all().map((m) => m.title).toSet(), {'A', 'B'});
    expect(store.contains(a), isTrue);
    expect(store.contains(b), isTrue);
    final box = Hive.box<Map>(MyListStore.boxName);
    expect(box.containsKey('ml1:4:a::b:1:c'), isTrue);
    expect(box.containsKey('ml1:1:a:4:b::c'), isTrue);
    expect(fake.rows, hasLength(2));

    await store.remove(a);
    expect(store.all().map((m) => m.title), ['B']);
    expect(store.contains(b), isTrue);
    await store.toggle(b);
    expect(store.all(), isEmpty);
  });

  test('legacy row: contains/heal migrates exact row to new key', () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    await box.put(
      'src::legacy',
      _item(id: EntityId('legacy')).copyWith(savedAtMs: 111).toJson(),
    );
    expect(store.contains(_item(id: EntityId('legacy'))), isTrue);
    expect(store.all().single.savedAtMs, 111);

    await store.add(
      _item(id: EntityId('legacy')).copyWith(releaseYear: 2020, isAdult: true),
    );
    expect(box.containsKey('src::legacy'), isFalse);
    expect(box.containsKey('ml1:3:src:6:legacy'), isTrue);
    expect(store.all().single.releaseYear, 2020);
    expect(store.all().single.isAdult, isTrue);
    expect(store.all().single.savedAtMs, 111);
    expect(fake.rows.single['release_year'], 2020);
  });

  test('legacy forge twin is a different title, never clobbered', () async {
    final a = forge('a::b', 'c', 'A');
    final b = forge('a', 'b::c', 'B');
    final box = Hive.box<Map>(MyListStore.boxName);
    // Old build stored A under the shared legacy join.
    await box.put('a::b::c', a.toJson());
    expect(store.contains(a), isTrue);
    expect(store.contains(b), isFalse);
    expect(store.all().map((m) => m.title), ['A']);

    await store.add(b);
    expect(store.all().map((m) => m.title).toSet(), {'A', 'B'});
    expect(box.containsKey('a::b::c'), isTrue, reason: 'A row untouched');

    await store.remove(b);
    expect(store.all().map((m) => m.title), ['A']);
    expect(box.containsKey('a::b::c'), isTrue);

    await store.remove(a);
    expect(store.all(), isEmpty);
    expect(box.containsKey('a::b::c'), isFalse);
  });

  test('all() dedupes both spellings, new key wins', () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    await box.putAll({
      'src::dup': _item(id: EntityId('dup')).copyWith(title: 'Old').toJson(),
      'ml1:3:src:3:dup': _item(
        id: EntityId('dup'),
      ).copyWith(title: 'New').toJson(),
    });
    expect(store.all(), hasLength(1));
    expect(store.all().single.title, 'New');
    // Delete removes both spellings of the exact row.
    await store.remove(_item(id: EntityId('dup')));
    expect(box.containsKey('src::dup'), isFalse);
    expect(box.containsKey('ml1:3:src:3:dup'), isFalse);
    expect(store.all(), isEmpty);
  });

  test('legacy pending key retries and migrates', () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    await box.put('src::pend', _item(id: EntityId('pend')).toJson());
    await Hive.box(MyListStore.syncMetaBox).put('mylist_pending', [
      'src::pend',
    ]);
    expect(store.pendingKeys(), contains('src::pend'));

    await store.retryPending();
    expect(fake.rows.single['item_id'], 'pend');
    expect(store.pendingKeys(), isEmpty);
    expect(box.containsKey('src::pend'), isFalse);
    expect(box.containsKey('ml1:3:src:4:pend'), isTrue);
  });

  test('cloud apply dual-reads legacy row and migrates it', () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    await box.put(
      'src::legacy',
      _item(id: EntityId('legacy'))
          .copyWith(releaseYear: 2020, isAdult: true, savedAtMs: 111)
          .toJson(),
    );
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'legacy',
      'title': 'Cloud Title',
      'url': 'https://cloud/legacy',
      'type': 'anime',
      'status': 'watching',
      'added_at': 999,
      'release_year': null,
      'is_adult': false,
    });
    await store.pullFromCloud();
    final item = store.all().single;
    expect(item.title, 'Cloud Title');
    expect(item.releaseYear, 2020);
    expect(item.isAdult, isTrue);
    expect(item.savedAtMs, 111);
    expect(box.containsKey('src::legacy'), isFalse);
    expect(box.containsKey('ml1:3:src:6:legacy'), isTrue);
  });

  test('legacy row is found only inside its own profile', () async {
    var activeProfileId = 'default';
    final scoped = MyListStore(
      SupabaseService(),
      () => 'user1',
      remote: fake,
      currentProfileId: () => activeProfileId,
    );
    final box = Hive.box<Map>(MyListStore.boxName);
    await box.put(
      'p:kid::src::shared',
      _item(id: EntityId('shared')).copyWith(savedAtMs: 111).toJson(),
    );
    expect(scoped.contains(_item(id: EntityId('shared'))), isFalse);
    expect(scoped.all(), isEmpty);

    activeProfileId = 'kid';
    expect(scoped.contains(_item(id: EntityId('shared'))), isTrue);
    await scoped.add(
      _item(id: EntityId('shared')).copyWith(releaseYear: 2020),
    );
    expect(box.containsKey('p:kid::src::shared'), isFalse);
    expect(box.containsKey('p:kid::ml1:3:src:6:shared'), isTrue);
    expect(scoped.all().single.releaseYear, 2020);
    expect(scoped.all().single.savedAtMs, 111);
  });

  test('pending delete cannot be forged with :: in either half', () async {
    final a = forge('a::b', 'c', 'A');
    final b = forge('a', 'b::c', 'B');
    await store.add(a);
    await store.add(b);
    await store.seedCloudIfNeeded();
    fake.failNextDelete = true;
    await store.remove(a);

    // Exact mark for A only; the shared legacy join is not used.
    expect(store.pendingDeleteKeys(), {'ml1:4:a::b:1:c'});

    // Pull: A's cloud row stays deleted locally, B is untouched.
    await store.pullFromCloud();
    expect(store.all().map((m) => m.title), ['B']);

    // Retry deletes exactly A in the cloud, never B.
    await store.retryPending();
    expect(fake.rows.map((r) => r['title']), ['B']);
    expect(store.pendingDeleteKeys(), isEmpty);
  });

  test('legacy pending delete is read as-is, exact twin clears with it',
      () async {
    final a = forge('a::b', 'c', 'A');
    final b = forge('a', 'b::c', 'B');
    await store.add(a);
    await store.add(b);
    // Pre-update entry: the old join, parsed as the old build
    // wrote it (first :: splits -> source a, id b::c), plus the
    // exact mark for that same parsed identity.
    await Hive.box(MyListStore.syncMetaBox).put('mylist_pending_delete', [
      'a::b::c',
      'ml1:1:a:4:b::c',
    ]);

    await store.retryPending();
    expect(fake.rows.map((r) => r['title']), ['A']);
    expect(store.pendingDeleteKeys(), isEmpty);
  });

  test('legacy pending delete blocks apply and clears on re-add', () async {
    await store.add(_item(id: EntityId('x')));
    await store.seedCloudIfNeeded();
    // Pre-update legacy entry for src/x.
    await Hive.box(MyListStore.syncMetaBox).put('mylist_pending_delete', [
      'src::x',
    ]);
    await Hive.box<Map>(MyListStore.boxName).delete('ml1:3:src:1:x');

    await store.pullFromCloud();
    expect(store.all(), isEmpty, reason: 'legacy entry still blocks apply');

    await store.add(_item(id: EntityId('x')));
    expect(store.pendingDeleteKeys(), isEmpty);
    expect(store.all(), hasLength(1));
  });

  test('pushAll: forge twin pending add does not resurrect a delete',
      () async {
    final a = forge('a::b', 'c', 'A');
    final b = forge('a', 'b::c', 'B');
    await store.add(a);
    await store.add(b);
    // B deleted in the cloud; the local copy is stale.
    await fake.deleteRow('user1', SourceId('a'), ItemId('b::c'));
    // A legacy-spelled pending add physically naming A sits
    // under the shared legacy join.
    final box = Hive.box<Map>(MyListStore.boxName);
    await box.put('a::b::c', a.toJson());
    await Hive.box(MyListStore.syncMetaBox).put('mylist_pending', [
      'a::b::c',
    ]);

    final r = await store.pushAllLocalToCloud();
    expect(r.failed, 0);
    expect(fake.rows.map((row) => row['title']), ['A']);
  });

  test('toggle/heal/cloud relocate a mismatched occupant', () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    final other = _item(id: EntityId('other')).copyWith(title: 'Other');
    // Toggle: Other sits under X's exact key.
    await box.put('ml1:3:src:1:x', other.toJson());
    await store.add(_item(id: EntityId('x')).copyWith(title: 'X'));
    expect(store.all().map((m) => m.title).toSet(), {'X', 'Other'});
    expect(box.containsKey('ml1:3:src:5:other'), isTrue);

    // Heal: legacy row for Legacy, occupant under its exact key.
    await box.put(
      'src::legacy',
      _item(id: EntityId('legacy')).copyWith(title: 'Legacy').toJson(),
    );
    await box.put(
      'ml1:3:src:6:legacy',
      _item(id: EntityId('squatter')).copyWith(title: 'Squatter').toJson(),
    );
    await store.add(
      _item(id: EntityId('legacy')).copyWith(releaseYear: 2020),
    );
    expect(
      store.all().map((m) => m.title).toSet(),
      {'X', 'Other', 'Legacy', 'Squatter'},
    );
    expect(box.containsKey('ml1:3:src:8:squatter'), isTrue);
    expect(box.containsKey('src::legacy'), isFalse);

    // Cloud apply: occupant under Cloudy's exact key.
    await box.put(
      'ml1:3:src:6:cloudy',
      _item(id: EntityId('tenant')).copyWith(title: 'Tenant').toJson(),
    );
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'cloudy',
      'title': 'Cloudy',
      'url': 'https://cloud/cloudy',
      'type': 'anime',
      'status': 'watching',
      'added_at': 999,
    });
    await store.pullFromCloud();
    expect(store.all().map((m) => m.title), containsAll(['Cloudy', 'Tenant']));
    expect(box.containsKey('ml1:3:src:6:tenant'), isTrue);
  });

  test('duplicate spellings merge legacy evidence in all/backfill/heal',
      () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    // all(): new row is live, legacy evidence folds in.
    await box.putAll({
      'src::dup': _item(id: EntityId('dup'))
          .copyWith(title: 'Old', releaseYear: 2020, isAdult: true)
          .toJson(),
      'ml1:3:src:3:dup': _item(id: EntityId('dup'))
          .copyWith(title: 'New')
          .toJson(),
    });
    final listed = store.all().single;
    expect(listed.title, 'New');
    expect(listed.releaseYear, 2020);
    expect(listed.isAdult, isTrue);

    // Backfill: cloud lacks the evidence, legacy duplicate has it.
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'src',
      'item_id': 'dup',
      'title': 'Cloud',
      'url': 'u',
      'type': 'anime',
      'status': 'completed',
      'added_at': 555,
      'release_year': null,
      'is_adult': false,
    });
    final r = await store.pushAllLocalToCloud();
    expect(r, (pushed: 1, failed: 0));
    expect(fake.rows.single['release_year'], 2020);
    expect(fake.rows.single['is_adult'], isTrue);
    // Duplicate collapsed into the exact key with evidence.
    expect(box.containsKey('src::dup'), isFalse);
    final stored = store.all().single;
    expect(stored.releaseYear, 2020);
    expect(stored.isAdult, isTrue);

    // Heal: a fresh duplicate pair collapses on add() even
    // when the incoming copy carries no new evidence.
    await box.putAll({
      'src::dup2': _item(id: EntityId('dup2'))
          .copyWith(releaseYear: 2021, isAdult: true)
          .toJson(),
      'ml1:3:src:4:dup2': _item(id: EntityId('dup2')).toJson(),
    });
    await store.add(_item(id: EntityId('dup2')));
    expect(box.containsKey('src::dup2'), isFalse);
    final healed = store.all().firstWhere((m) => m.id == 'dup2');
    expect(healed.releaseYear, 2021);
    expect(healed.isAdult, isTrue);
  });


  test('all() duplicate merge folds full raw smart evidence', () async {
    final box = Hive.box<Map>(MyListStore.boxName);
    final legacyRaw = _item(id: EntityId('dup'))
        .copyWith(title: 'Old')
        .toJson()
      ..['releaseYear'] = '2020'
      ..['isAdult'] = true
      ..['imdbId'] = ' tt999 '
      ..['genres'] = '["Drama", " Romance "]'
      ..['score'] = 87.0
      ..['savedFrom'] = ' AniList ';
    final exactRaw = _item(id: EntityId('dup')).copyWith(title: 'New').toJson()
      ..['imdbId'] = ' '
      ..['genres'] = <String>[]
      ..['savedFrom'] = '';
    // Legacy first, then exact first: either order, the live
    // exact row keeps its display fields and gains every smart
    // field only the raw legacy duplicate states validly.
    for (final entries in [
      {'src::dup': legacyRaw, 'ml1:3:src:3:dup': exactRaw},
      {'ml1:3:src:3:dup': exactRaw, 'src::dup': legacyRaw},
    ]) {
      await box.clear();
      await box.putAll(entries);
      final listed = store.all().single;
      expect(listed.title, 'New');
      expect(listed.releaseYear, 2020);
      expect(listed.isAdult, isTrue);
      expect(listed.imdbId, 'tt999');
      expect(listed.genres, ['Drama', 'Romance']);
      expect(listed.score, 87);
      expect(listed.savedFrom, 'AniList');
    }
  });

  test('cross-spelling exact(A)==legacy(B): pending and old-key delete',
      () async {
    // exact(A) and legacy(B) are the same string.
    final a = forge('a:', 'b', 'A');
    final b = forge('ml1:2:a', '1:b', 'B');
    const shared = 'ml1:2:a::1:b';
    final box = Hive.box<Map>(MyListStore.boxName);
    final meta = Hive.box(MyListStore.syncMetaBox);

    // A pending delete spelled exact(A) must not match or be
    // cleared as legacy(B): B's cloud row still applies, and
    // re-adding B leaves A's exact mark alone.
    await meta.put('mylist_pending_delete', [shared]);
    fake.rows.add({
      'user_key': 'user1',
      'source_id': 'ml1:2:a',
      'item_id': '1:b',
      'title': 'B',
      'url': 'https://x/B',
      'type': 'anime',
      'status': 'watching',
      'added_at': 999,
    });
    await store.pullFromCloud();
    expect(store.contains(b), isTrue, reason: 'exact(A) delete is not B');
    await store.remove(b);
    await store.add(b);
    expect(store.pendingDeleteKeys(), {shared});

    // A pending add spelled exact(A) must not be cleared as
    // legacy(B) when B heals/migrates off the shared key, and
    // retry must not push B under A's exact pending key.
    await box.clear();
    fake.rows.clear();
    await box.put(shared, b.toJson());
    await meta.put('mylist_pending', [shared]);
    await store.retryPending();
    expect(fake.rows, isEmpty, reason: 'exact(A) pending is not B legacy');
    expect(store.pendingKeys(), {shared});
    await store.add(b.copyWith(releaseYear: 2020));
    expect(store.pendingKeys(), {shared});
    expect(box.containsKey('ml1:7:ml1:2:a:3:1:b'), isTrue);

    // Same exact(A) pending key with a foreign row C under
    // it: retry still must not push C or clear A's mark.
    await box.clear();
    fake.rows.clear();
    await box.put(shared, forge('src', 'c', 'C').toJson());
    await meta.put('mylist_pending', [shared]);
    await store.retryPending();
    expect(fake.rows, isEmpty);
    expect(store.pendingKeys(), {shared});

    // Heal swap: A occupies exact(B), B sits at legacy(B)==
    // exact(A). Relocating A home then deleting B's old key
    // must only delete it while it still rowMatches B — after
    // the swap it holds A and survives.
    await box.clear();
    await meta.put('mylist_pending', <String>[]);
    await box.putAll({
      'ml1:7:ml1:2:a:3:1:b': a.toJson(),
      shared: b.toJson(),
    });
    await store.add(b.copyWith(releaseYear: 2021));
    expect(store.all().map((m) => m.title).toSet(), {'A', 'B'});
    expect(box.get(shared)!['title'], 'A');
    expect(box.get('ml1:7:ml1:2:a:3:1:b')!['title'], 'B');
  });

  // A list written by a build with extra ProviderType values (the manga branch
  // adds `manga` and `novel`) must not take down the whole screen on a build
  // that only knows anime/movie. Records outlive the schema that wrote them.
  group('records this build cannot decode', () {
    /// Writes a raw row straight into the box, bypassing MediaItem so an
    /// unknown enum value can be stored the way the manga build left it.
    Future<void> putRaw(String key, Map<String, dynamic> row) =>
        Hive.box<Map>(MyListStore.boxName).put(key, row);

    test(
      'all() skips an unreadable row and still returns the good ones',
      () async {
        await store.add(_item(id: EntityId('good1')));
        await store.add(_item(id: EntityId('good2')));
        await putRaw('src::mangaone', {
          'id': 'mangaone',
          'sourceId': 'src',
          'title': 'Blue Lock',
          'cover': 'c.png',
          'url': 'https://x/mangaone',
          'type': 'unknownfuturetype', // not a ProviderType on this build
        });

        final all = store.all();

        expect(
          all.map((i) => i.id),
          containsAll(['good1', 'good2']),
          reason: 'valid rows must survive an undecodable neighbour',
        );
        expect(all.map((i) => i.id), isNot(contains('mangaone')));
        expect(all, hasLength(2));
      },
    );

    test('the unreadable row is kept on disk, not deleted', () async {
      await putRaw('src::mangaone', {
        'id': 'mangaone',
        'sourceId': 'src',
        'title': 'Blue Lock',
        'url': 'https://x/mangaone',
        'type': 'unknownfuturetype',
      });

      store.all(); // read it — must not prune

      expect(
        Hive.box<Map>(MyListStore.boxName).containsKey('src::mangaone'),
        isTrue,
        reason: 'a build that understands manga should still find the row',
      );
    });

    test('pullFromCloud skips a bad row and merges the rest', () async {
      fake.rows.addAll([
        {
          'user_key': 'user1',
          'source_id': 'src',
          'item_id': 'bad',
          'title': 'Manga Title',
          'cover': null,
          'cover_headers': null,
          'url': 'https://x/bad',
          'type': 'unknownfuturetype', // undecodable here
        },
        {
          'user_key': 'user1',
          'source_id': 'src',
          'item_id': 'good',
          'title': 'Anime Title',
          'cover': null,
          'cover_headers': null,
          'url': 'https://x/good',
          'type': 'anime',
        },
      ]);

      await store.pullFromCloud();

      expect(
        store.all().map((i) => i.id),
        contains('good'),
        reason: 'a bad row must not abort the rest of the pull',
      );
      expect(store.all().map((i) => i.id), isNot(contains('bad')));
      expect(
        Hive.box<Map>(MyListStore.boxName).containsKey('ml1:3:src:3:bad'),
        isTrue,
        reason: 'a later build may understand this stored type',
      );
    });

    test('a list with no bad rows is unaffected', () async {
      await store.add(_item(id: EntityId('a')));
      await store.add(_item(id: EntityId('b')));

      expect(store.all().map((i) => i.id), containsAll(['a', 'b']));
      expect(store.all(), hasLength(2));
    });
  });
}
