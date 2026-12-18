// Release year on saved items: recorded at save/refresh when a
// catalogue or detail actually proved one, unknown otherwise, and
// never downgraded by a partial update. This is what makes the
// smart-collection year rule able to judge production rows.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_evaluator.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/features/home/smart_collection_facts.dart';

class _FakeRemote implements MyListRemote {
  final List<Map<String, dynamic>> rows = [];
  int _version = 0;
  bool failNext = false;

  bool _same(Map<String, dynamic> a, Map<String, dynamic> b) =>
      a['profile_id'] == b['profile_id'] &&
      a['source_id'] == b['source_id'] &&
      a['item_id'] == b['item_id'];

  @override
  Future<void> upsert(Map<String, dynamic> row) async {
    if (failNext) {
      failNext = false;
      throw Exception('network down');
    }
    rows.removeWhere((r) => _same(r, row));
    rows.add({...row, 'sync_version': ++_version});
  }

  @override
  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ItemId itemId, {
    ProfileId? profileId,
  }) async {
    rows.removeWhere(
      (r) =>
          r['profile_id'] == profileId &&
          r['source_id'] == sourceId &&
          r['item_id'] == itemId,
    );
    _version++;
  }

  @override
  Future<List<Map<String, dynamic>>> listFor(
    String userKey, {
    ProfileId? profileId,
  }) async => [
    for (final r in rows)
      if (r['profile_id'] == profileId) r,
  ];

  @override
  Future<int> currentVersion(String userKey, {ProfileId? profileId}) async =>
      _version;

  @override
  Future<List<Map<String, dynamic>>> changesFor(
    String userKey, {
    ProfileId? profileId,
    required int afterVersion,
    required int throughVersion,
  }) async => [
    for (final r in rows)
      if (r['profile_id'] == profileId &&
          (r['sync_version'] as int) > afterVersion &&
          (r['sync_version'] as int) <= throughVersion)
        {
          'sync_version': r['sync_version'],
          'deleted': false,
          'row': r,
        },
  ];

  @override
  Future<Set<String>> deletedKeysFor(
    String userKey, {
    ProfileId? profileId,
  }) async => const {};
}

MediaItem _item({String id = 'id', int? year, String sourceId = 'src'}) =>
    MediaItem(
      id: EntityId(id),
      sourceId: SourceId(sourceId),
      title: 'Title $id',
      url: WebUrl('https://x/$id'),
      type: ProviderType.anime,
      releaseYear: year,
    );

void main() {
  group('parseReleaseYear', () {
    test('accepts int, whole double, digit string and ISO date', () {
      expect(parseReleaseYear(2020), 2020);
      expect(parseReleaseYear(2020.0), 2020);
      expect(parseReleaseYear(' 2020 '), 2020);
      expect(parseReleaseYear('2020-04-01'), 2020);
      expect(parseReleaseYear(1900), 1900);
      expect(parseReleaseYear(2100), 2100);
    });

    test('absurd, fractional and wrong-typed values are unknown', () {
      for (final v in [
        null,
        0,
        -5,
        1899,
        2101,
        99999,
        2020.5,
        double.nan,
        double.infinity,
        'year 2020',
        '202',
        '20201',
        true,
        [2020],
        {'year': 2020},
      ]) {
        expect(parseReleaseYear(v), isNull, reason: '$v');
      }
    });
  });

  group('MediaItem serialisation', () {
    test('year round-trips; old rows without the key read unknown', () {
      expect(MediaItem.fromJson(_item(year: 2019).toJson()).releaseYear, 2019);
      final old = _item().toJson()..remove('releaseYear');
      expect(MediaItem.fromJson(old).releaseYear, isNull);
    });

    test('corrupt stored years read unknown, never throw', () {
      for (final v in ['bogus', 99999, 2020.5, true, [2020]]) {
        final json = _item().toJson()..['releaseYear'] = v;
        expect(MediaItem.fromJson(json).releaseYear, isNull, reason: '$v');
      }
      final stringYear = _item().toJson()..['releaseYear'] = '2018';
      expect(MediaItem.fromJson(stringYear).releaseYear, 2018);
    });

    test('copyWith carries the year and equality sees it', () {
      expect(_item(year: 2019).copyWith(title: 'X').releaseYear, 2019);
      expect(_item(year: 2019), isNot(_item(year: 2020)));
      expect(_item(year: 2019), isNot(_item()));
    });
  });

  group('detail year identity guard', () {
    MediaDetail detail({String sourceId = 'src', String? year = '2017'}) =>
        MediaDetail(
          id: EntityId('id'),
          title: 'Title',
          url: WebUrl('https://x/id'),
          type: ProviderType.anime,
          sourceId: SourceId(sourceId),
          year: year,
        );

    test('own-source and catalogue details prove a year', () {
      expect(detailReleaseYearFor(_item(), detail()), 2017);
      expect(
        detailReleaseYearFor(_item(sourceId: 'zm'), detail(sourceId: 'ani:1')),
        2017,
      );
    });

    test('another source detail never stamps the saved row', () {
      expect(detailReleaseYearFor(_item(), detail(sourceId: 'other')), isNull);
      expect(
        itemWithDetailYear(_item(), detail(sourceId: 'other')).releaseYear,
        isNull,
      );
    });

    test('item year wins; startDate fills a missing year string', () {
      expect(
        itemWithDetailYear(_item(year: 2001), detail()).releaseYear,
        2001,
      );
      final dated = MediaDetail(
        id: EntityId('id'),
        title: 'Title',
        url: WebUrl('https://x/id'),
        type: ProviderType.anime,
        sourceId: SourceId('src'),
        startDate: DateTime(2015, 4, 1),
      );
      expect(detailReleaseYearFor(_item(), dated), 2015);
    });
  });

  group('MyListStore year paths', () {
    late Directory tmpDir;
    late _FakeRemote fake;
    late MyListStore store;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('release_year_test');
      Hive.init(tmpDir.path);
      await MyListStore.init();
      fake = _FakeRemote();
      store = MyListStore(SupabaseService(), () => 'user1', remote: fake);
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });

    test('saving with a year stores and syncs it; pull restores it', () async {
      await store.add(_item(year: 2021));
      expect(store.all().single.releaseYear, 2021);
      expect(fake.rows.single['release_year'], 2021);

      await Hive.box<Map>(MyListStore.boxName).clear();
      await store.pullFromCloud();
      expect(store.all().single.releaseYear, 2021);
    });

    test('status push from a year-less item never downgrades the year',
        () async {
      await store.add(_item(year: 2021));
      await store.pushStatus(_item());
      expect(fake.rows.single['release_year'], 2021);
    });

    test('cloud row without a year keeps the locally proven year', () async {
      await store.add(_item(year: 2021));
      // Another (older) device rewrites the row without the key.
      fake.rows.single.remove('release_year');
      fake.rows.single['sync_version'] = 99;
      await store.pullFromCloud();
      expect(store.all().single.releaseYear, 2021);
    });

    test('invalid cloud year is unknown, not fabricated', () async {
      fake.rows.add({
        'user_key': 'user1',
        'source_id': 'src',
        'item_id': 'id',
        'title': 'Title',
        'url': 'https://x/id',
        'type': 'anime',
        'release_year': 'bogus',
        'added_at': 1000,
        'sync_version': 1,
      });
      await store.pullFromCloud();
      expect(store.all().single.releaseYear, isNull);
    });

    test('fill-if-unknown: fills once, never replaces, absent is no-op',
        () async {
      await store.add(_item());
      expect(await store.fillReleaseYearIfUnknown(_item(), 2016), isTrue);
      expect(store.all().single.releaseYear, 2016);
      expect(fake.rows.single['release_year'], 2016);

      // Conflicting or unknown refreshes change nothing.
      expect(await store.fillReleaseYearIfUnknown(_item(), 1999), isFalse);
      expect(await store.fillReleaseYearIfUnknown(_item(), null), isFalse);
      expect(store.all().single.releaseYear, 2016);

      // Never creates a row.
      expect(
        await store.fillReleaseYearIfUnknown(_item(id: 'ghost'), 2016),
        isFalse,
      );
      expect(store.all(), hasLength(1));
    });

    test('fill patches only the year key of a corrupt/legacy row', () async {
      final box = Hive.box<Map>(MyListStore.boxName);
      await store.add(_item());
      final key = box.keys.single;
      final raw = Map<dynamic, dynamic>.from(box.get(key)!)
        ..['futureField'] = 'keep-me'
        ..remove('releaseYear');
      await box.put(key, raw);

      expect(await store.fillReleaseYearIfUnknown(_item(), 2016), isTrue);
      final after = box.get(key)!;
      expect(after['releaseYear'], 2016);
      expect(after['futureField'], 'keep-me');
    });

    test('re-adding a saved title fills a missing year only', () async {
      await store.add(_item());
      await store.add(_item(year: 2014));
      expect(store.all().single.releaseYear, 2014);
      await store.add(_item(year: 1999));
      expect(store.all().single.releaseYear, 2014);
    });

    test('fill is profile-scoped: another profile row is untouched',
        () async {
      var profile = 'p1';
      final scoped = MyListStore(
        SupabaseService(),
        () => 'user1',
        remote: fake,
        currentProfileId: () => profile,
      );
      await scoped.add(_item());
      profile = 'p2';
      expect(await scoped.fillReleaseYearIfUnknown(_item(), 2016), isFalse);
      profile = 'p1';
      expect(scoped.all().single.releaseYear, isNull);
      expect(await scoped.fillReleaseYearIfUnknown(_item(), 2016), isTrue);
      expect(scoped.all().single.releaseYear, 2016);
    });

    test('failed cloud fill stays local and queues a pending retry',
        () async {
      await store.add(_item());
      fake.failNext = true;
      expect(await store.fillReleaseYearIfUnknown(_item(), 2016), isTrue);
      expect(store.all().single.releaseYear, 2016);
      expect(store.pendingKeys(), isNotEmpty);
    });
  });

  group('smart collection year rule over saved items', () {
    SmartVerdict verdictFor(MediaItem item) {
      final facts = SmartFactsBuilder(adultAllowed: true)
          .factsOf(MyListEntry(item, null));
      return evaluateRule(
        SmartRule(kind: SmartRuleKind.year, min: 2015, max: 2020.0),
        facts,
        nowMs: 0,
      );
    }

    test('inclusive match, mismatch and unknown are three-valued', () {
      expect(verdictFor(_item(year: 2015)), SmartVerdict.yes);
      expect(verdictFor(_item(year: 2020)), SmartVerdict.yes);
      expect(verdictFor(_item(year: 2014)), SmartVerdict.no);
      expect(verdictFor(_item(year: 2021)), SmartVerdict.no);
      expect(verdictFor(_item()), SmartVerdict.unknown);
    });
  });

  group('LibraryBackup year fill', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('release_year_backup');
      Hive.init(tmpDir.path);
      await Hive.openBox<Map>('my_list');
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });

    test('restore fills a missing year, never replaces a valid one',
        () async {
      final box = Hive.box<Map>('my_list');
      await box.put('src::id', _item().toJson());
      final backup = LibraryBackup();
      await backup.merge({
        'myList': [_item(year: 2013).toJson()],
      });
      expect(
        MediaItem.fromJson(
          Map<String, dynamic>.from(box.get('src::id')!),
        ).releaseYear,
        2013,
      );

      await backup.merge({
        'myList': [_item(year: 1999).toJson()],
      });
      expect(
        MediaItem.fromJson(
          Map<String, dynamic>.from(box.get('src::id')!),
        ).releaseYear,
        2013,
      );
    });

    test('backup round-trip carries the year to a fresh box', () async {
      final box = Hive.box<Map>('my_list');
      await box.put('src::id', _item(year: 2013).toJson());
      final built = LibraryBackup().build();
      await box.clear();
      await LibraryBackup().merge(built);
      expect(
        MediaItem.fromJson(
          Map<String, dynamic>.from(box.get('src::id')!),
        ).releaseYear,
        2013,
      );
    });
  });
}
