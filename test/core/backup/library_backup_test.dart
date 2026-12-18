import 'dart:io';
import 'package:hive/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/hive/hive_key.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await Hive.openBox<Map>('my_list');
    await Hive.openBox<Map>('watch_history');
    await Hive.openBox<Map>('read_history');
    await Hive.openBox<Map>('read_positions');
    await Hive.openBox('list_status'); // untyped, matches ListStatusStore
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('build then merge: My List union + watch history keep-newer', () async {
    Hive.box<Map>('my_list').put('src::1', {
      'id': '1',
      'sourceId': 'src',
      'title': 'A',
      'url': 'u1',
      'type': 'anime',
    });
    Hive.box<Map>('watch_history').put('src::1', {
      'sourceId': 'src',
      'showId': '1',
      'positionMs': 100,
      'updatedAt': 100,
    });
    final data = LibraryBackup().build();

    await Hive.box<Map>('my_list').clear();
    await Hive.box<Map>('watch_history').clear();
    // a NEWER local history entry must survive the merge
    Hive.box<Map>('watch_history').put('src::1', {
      'sourceId': 'src',
      'showId': '1',
      'positionMs': 500,
      'updatedAt': 500,
    });

    await LibraryBackup().merge(data);

    expect(
      Hive.box<Map>('my_list').containsKey('src::1'),
      isTrue,
    ); // union restored
    expect(
      Hive.box<Map>('watch_history').get('src::1')!['updatedAt'],
      500,
    ); // newer kept
  });

  test(
    'profile-scoped list and history rows keep their profile keys in backup',
    () async {
      const profileListKey = 'p:kid::src::1';
      const profileHistoryKey = 'p:kid::src::1';
      await Hive.box<Map>('my_list').put(profileListKey, {
        'id': '1',
        'sourceId': 'src',
        'title': 'Kid title',
        'url': 'u',
        'type': 'anime',
      });
      await Hive.box<Map>('watch_history').put(profileHistoryKey, {
        'sourceId': 'src',
        'showId': '1',
        'positionMs': 100,
        'updatedAt': 100,
      });

      final data = LibraryBackup().build();
      await Hive.box<Map>('my_list').clear();
      await Hive.box<Map>('watch_history').clear();
      await LibraryBackup().merge(data);

      expect(Hive.box<Map>('my_list').containsKey(profileListKey), isTrue);
      expect(
        Hive.box<Map>('watch_history').containsKey(profileHistoryKey),
        isTrue,
      );
      expect(Hive.box<Map>('my_list').containsKey('src::1'), isFalse);
      expect(Hive.box<Map>('watch_history').containsKey('src::1'), isFalse);
    },
  );

  test('build then merge: manga/novel reading progress round-trips', () async {
    Hive.box<Map>('read_history').put('mihon:src::1', {
      'sourceId': 'mihon:src',
      'showId': '1',
      'title': 'Manga A',
      'chapterId': 'c1',
      'pos': 3,
      'total': 20,
      'updatedMs': 1000,
      'type': 'manga',
    });
    Hive.box<Map>(
      'read_positions',
    ).put('mihon:src::1::c1', {'pos': 3, 'total': 20});
    Hive.box('list_status').put('mihon:src::1', 'reading');

    final data = LibraryBackup().build();

    await Hive.box<Map>('read_history').clear();
    await Hive.box<Map>('read_positions').clear();
    await Hive.box('list_status').clear();

    await LibraryBackup().merge(data);

    expect(Hive.box<Map>('read_history').containsKey('mihon:src::1'), isTrue);
    expect(
      Hive.box<Map>('read_history').get('mihon:src::1')!['title'],
      'Manga A',
    );
    expect(Hive.box<Map>('read_positions').get('mihon:src::1::c1'), {
      'pos': 3,
      'total': 20,
    });
    expect(Hive.box('list_status').get('mihon:src::1'), 'reading');
  });

  test(
    'merge: reading progress is union — existing entries win, nothing is clobbered',
    () async {
      Hive.box(
        'list_status',
      ).put('src::1', 'completed'); // current session's data
      await LibraryBackup().merge({
        'listStatus': {'src::1': 'dropped', 'src::2': 'reading'},
      });

      // pre-existing entry survives untouched...
      expect(Hive.box('list_status').get('src::1'), 'completed');
      // ...but a genuinely new key is still added.
      expect(Hive.box('list_status').get('src::2'), 'reading');
    },
  );

  test(
    'merge: an OLD backup missing the new reading keys imports fine',
    () async {
      // Shape of a backup taken before manga/novel support existed.
      await LibraryBackup().merge({
        'myList': [
          {'id': '1', 'sourceId': 's'},
        ],
        'history': [],
      });

      expect(Hive.box<Map>('my_list').containsKey('s::1'), isTrue);
      expect(Hive.box<Map>('read_history').isEmpty, isTrue);
      expect(Hive.box<Map>('read_positions').isEmpty, isTrue);
      expect(Hive.box('list_status').isEmpty, isTrue);
    },
  );

  test('merge hashes oversized keys the same way the stores do', () async {
    // A source URL carrying a multi-kilobyte ?data={…} blob — the exact
    // scenario hiveKey() was introduced for. Without hiveKey() in merge(),
    // the raw >255-byte key would (a) miss the hashed entry already in the
    // box, and (b) be written as-is, corrupting the Hive file.
    final longUrl = 'https://example.test/e?data=${'x' * 600}';
    final hashedKey = hiveKey('src::$longUrl');

    // ── My List: write the way MyList._key does (hashed) ──
    await Hive.box<Map>('my_list').put(hashedKey, {
      'id': longUrl,
      'sourceId': 'src',
      'title': 'Big URL show',
    });

    // ── Watch History: write the way WatchHistory._key does (hashed) ──
    await Hive.box<Map>('watch_history').put(hashedKey, {
      'sourceId': 'src',
      'showId': longUrl,
      'positionMs': 42000,
      'updatedAt': 100,
    });

    // Build a backup whose payload carries the FIELD values (not the keys).
    // A real backup is built from _dump which iterates .values, so the
    // payload has sourceId + id / showId as plain fields — merge() must
    // rebuild the key through hiveKey() to match what the stores wrote.
    final backup = {
      'myList': [
        {'id': longUrl, 'sourceId': 'src', 'title': 'Big URL show'},
      ],
      'history': [
        {
          'sourceId': 'src',
          'showId': longUrl,
          'positionMs': 99000,
          'updatedAt': 200,
        },
      ],
    };

    // Clear and re-merge — the My List union check and the Watch History
    // keep-newer lookup must both find the existing row by its hashed key.
    await Hive.box<Map>('my_list').clear();
    await Hive.box<Map>('watch_history').clear();

    // Seed a NEWER local history entry so keep-newer has something to keep.
    await Hive.box<Map>('watch_history').put(hashedKey, {
      'sourceId': 'src',
      'showId': longUrl,
      'positionMs': 55000,
      'updatedAt': 500,
    });

    await LibraryBackup().merge(backup);

    // My List: the entry should land under the hashed key, not a raw one.
    expect(
      Hive.box<Map>('my_list').containsKey(hashedKey),
      isTrue,
      reason: 'My List entry should be stored under the hashed key',
    );
    expect(
      Hive.box<Map>('my_list').length,
      1,
      reason: 'no duplicate under a raw key',
    );

    // Watch History: the newer local entry must survive the merge.
    expect(
      Hive.box<Map>('watch_history').get(hashedKey)!['updatedAt'],
      500,
      reason: 'keep-newer must find the existing row by hashed key',
    );
    expect(
      Hive.box<Map>('watch_history').length,
      1,
      reason: 'no duplicate under a raw key',
    );
  });

  test('merge: duplicate spellings collapse into the exact key', () async {
    final box = Hive.box<Map>('my_list');
    // Live exact row without evidence; the backup carries the
    // same title with year/adult evidence.
    await box.put('ml1:3:src:3:dup', {
      'id': 'dup',
      'sourceId': 'src',
      'title': 'New',
      'url': 'u',
      'type': 'anime',
    });
    await LibraryBackup().merge({
      'myList': [
        {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'Old',
          'url': 'u',
          'type': 'anime',
          'releaseYear': 2020,
          'isAdult': true,
        },
      ],
    });
    expect(box.containsKey('src::dup'), isFalse);
    expect(box.get('ml1:3:src:3:dup')!['title'], 'New');
    expect(box.get('ml1:3:src:3:dup')!['releaseYear'], 2020);
    expect(box.get('ml1:3:src:3:dup')!['isAdult'], isTrue);

    // Both spellings in one backup restore as one exact row.
    await box.clear();
    await LibraryBackup().merge({
      'myList': [
        {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'New',
          'url': 'u',
          'type': 'anime',
        },
        {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'Old',
          'url': 'u',
          'type': 'anime',
          'releaseYear': 2021,
          'isAdult': true,
        },
      ],
    });
    expect(box.length, 1);
    expect(box.get('ml1:3:src:3:dup')!['releaseYear'], 2021);
    expect(box.get('ml1:3:src:3:dup')!['isAdult'], isTrue);
  });

  test('merge: forge twin under legacy spelling is not clobbered', () async {
    final box = Hive.box<Map>('my_list');
    await box.put('a::b::c', {
      'id': 'c',
      'sourceId': 'a::b',
      'title': 'A',
      'url': 'u',
      'type': 'anime',
    });
    await LibraryBackup().merge({
      'myList': [
        {
          'id': 'b::c',
          'sourceId': 'a',
          'title': 'B',
          'url': 'u',
          'type': 'anime',
        },
      ],
    });
    expect(box.get('a::b::c')!['title'], 'A');
    expect(box.get('ml1:1:a:4:b::c')!['title'], 'B');
  });

  test('merge: profile duplicate spellings collapse with evidence',
      () async {
    final box = Hive.box<Map>('my_list');
    await LibraryBackup().merge({
      'profileMyList': {
        'p:kid::ml1:3:src:3:dup': {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'New',
          'url': 'u',
          'type': 'anime',
        },
        'p:kid::src::dup': {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'Old',
          'url': 'u',
          'type': 'anime',
          'releaseYear': 2022,
          'isAdult': true,
        },
      },
    });
    expect(box.containsKey('p:kid::src::dup'), isFalse);
    expect(box.get('p:kid::ml1:3:src:3:dup')!['releaseYear'], 2022);
    expect(box.get('p:kid::ml1:3:src:3:dup')!['isAdult'], isTrue);
  });


  test('merge validates smart fields like cloud evidence', () async {
    final box = Hive.box<Map>('my_list');
    // Primary states only invalid smart values; the backup
    // row's valid evidence fills every field, normalised.
    await box.put('ml1:3:src:3:dup', {
      'id': 'dup',
      'sourceId': 'src',
      'title': 'New',
      'url': 'u',
      'type': 'anime',
      'releaseYear': 'bad',
      'imdbId': ' ',
      'genres': 'not-json',
      'score': 999,
      'savedFrom': 42,
    });
    await LibraryBackup().merge({
      'myList': [
        {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'Old',
          'url': 'u',
          'type': 'anime',
          'releaseYear': '2021',
          'isAdult': true,
          'imdbId': ' tt123 ',
          'genres': '["Drama", " Romance "]',
          'score': 88.0,
          'savedFrom': ' AniList ',
        },
      ],
    });
    var row = box.get('ml1:3:src:3:dup')!;
    expect(row['title'], 'New');
    expect(row['releaseYear'], 2021);
    expect(row['isAdult'], isTrue);
    expect(row['imdbId'], 'tt123');
    expect(row['genres'], ['Drama', 'Romance']);
    expect(row['score'], 88);
    expect(row['savedFrom'], 'AniList');

    // Invalid backup evidence never clobbers valid primary
    // evidence.
    await LibraryBackup().merge({
      'myList': [
        {
          'id': 'dup',
          'sourceId': 'src',
          'title': 'Old',
          'url': 'u',
          'type': 'anime',
          'releaseYear': 1800,
          'imdbId': 123,
          'genres': [123, ''],
          'score': 'high',
          'savedFrom': ' ',
        },
      ],
    });
    row = box.get('ml1:3:src:3:dup')!;
    expect(row['releaseYear'], 2021);
    expect(row['imdbId'], 'tt123');
    expect(row['genres'], ['Drama', 'Romance']);
    expect(row['score'], 88);
    expect(row['savedFrom'], 'AniList');
  });

  test('merge: profile foreign occupied key lands at exact home',
      () async {
    final box = Hive.box<Map>('my_list');
    await box.put('p:kid::foreign-key', {
      'id': 'other',
      'sourceId': 'src',
      'title': 'Other',
      'url': 'u',
      'type': 'anime',
    });
    await LibraryBackup().merge({
      'profileMyList': {
        'p:kid::foreign-key': {
          'id': 'b',
          'sourceId': 'src',
          'title': 'B',
          'url': 'u',
          'type': 'anime',
        },
      },
    });
    // The foreign occupant keeps its key; the restored row is
    // not dropped — it lands at its exact home in the profile.
    expect(box.get('p:kid::foreign-key')!['title'], 'Other');
    expect(box.get('p:kid::ml1:3:src:1:b')!['title'], 'B');
  });

  test('merge is a no-op when a box is closed', () async {
    await Hive.box<Map>('my_list').close();
    await Hive.box<Map>('read_history').close();
    await LibraryBackup().merge({
      'myList': [
        {'id': '1', 'sourceId': 's'},
      ],
      'history': [],
      'readHistory': {
        'k': {'a': 1},
      },
    });
  });
}
