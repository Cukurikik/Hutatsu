import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

Map<String, dynamic> _payloadMap({
  Map<String, dynamic> library = const {},
}) => {
  'kind': transferPayloadKind,
  'version': transferPayloadVersion,
  'transferId': 'a' * 64,
  'createdAtMs': 1,
  'profile': const {'id': 'prof-b', 'name': 'Bee'},
  'library': library,
  'settings': const {},
};

ValidatedTransferPayload _validate(Map<String, dynamic> map) =>
    validateTransferPayload(utf8.encode(jsonEncode(map)));

const _kidProfiles = [
  {'id': 'default', 'name': 'Home'},
  {'id': 'kid', 'name': 'Kid', 'isKids': true},
];

TransferSnapshot _current() => const TransferSnapshot(
  profile: {'id': 'default', 'name': 'Home'},
  profiles: _kidProfiles,
  profilesKey: 'profiles:local',
);

TransferMergePlan _plan(Map<String, dynamic> library, {String target = 'kid'}) =>
    computeTransferPlan(
      payload: _validate(_payloadMap(library: library)),
      current: _current(),
      targetProfileId: target,
      applySettings: false,
    );

TransferMergePlan _crafted(String id, List<TransferWrite> writes) =>
    TransferMergePlan(
      transferId: id,
      preview: const TransferPreview(
        newRows: 0,
        updatedRows: 0,
        existingRows: 0,
        conflicts: 0,
        rejected: 0,
        settingsChanged: 0,
        profileCreated: false,
        profileConflict: false,
      ),
      writes: writes,
      planHash: 'x',
    );

Map<String, dynamic> _listRow(String id, Map<String, dynamic> extra) => {
  'sourceId': 's',
  'id': id,
  'title': 'Row $id',
  'isAdult': false,
  ...extra,
};

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await Hive.openBox<Map>('my_list');
    await Hive.openBox<Map>('watch_history');
    await Hive.openBox<Map>('read_history');
    await Hive.openBox<Map>('read_positions');
    await Hive.openBox('list_status');
    await Hive.openBox('viewer_profiles');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('MEDIUM adult gate compound and padded raw markers', () {
    test('compound, spaced and letter-padded markers rejected', () {
      final badGenres = <Object?>[
        ['AdultAnimation'],
        ['animehentai'],
        ['ExplicitContent'],
        ['h e n t a i'],
        ['h  e   n    t a i manga'],
        ['animeerotica'],
        ['animeporn'],
        ['contentnsfw'],
        ['${'x' * 70}Hentai'],
        ['Adult${'x' * 70}'],
        [
          for (var i = 0; i < 32; i++) 'Genre$i',
          'AdultAnimation',
        ],
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < badGenres.length; i++)
            _listRow('bad$i', {'genres': badGenres[i]}),
          _listRow('safe', {
            'genres': ['Action'],
          }),
        ],
        'history': [
          {
            'sourceId': 's',
            'showId': 'cat1',
            'showTitle': 'Cat One',
            'isAdult': false,
            'category': 'animeadult',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'cat2',
            'showTitle': 'Cat Two',
            'isAdult': false,
            'category': '${'x' * 70}Adult',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'cat3',
            'showTitle': 'Cat Three',
            'isAdult': false,
            'category': 'a d u l t animation',
            'updatedAt': 5,
          },
        ],
      });
      expect(plan.preview.adultRejected, badGenres.length + 3);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('young adult and other innocent names still land', () {
      final plan = _plan({
        'myList': [
          _listRow('young-adult-1', {
            'genres': ['Young Adult', 'Adventure'],
          }),
          _listRow('ya2', {
            'genres': ['YoungAdult'],
          }),
          _listRow('ya3', {
            'genres': ['young-adult fiction'],
          }),
          _listRow('ya4', {
            'genres': ['Young Adult Animation', 'Coming of Age'],
          }),
          _listRow('ya5', {
            'genres': ['Adulthood', 'Adulting', 'Animation'],
          }),
        ],
        'history': [
          {
            'sourceId': 's',
            'showId': 'adventure-1',
            'showTitle': 'Adventure',
            'isAdult': false,
            'category': 'Young Adult',
            'updatedAt': 5,
          },
        ],
        'readPositions': [
          {
            'key': 's::young-adult-1::chap1',
            'pos': 1,
            'total': 10,
            'isAdult': false,
          },
        ],
      });
      expect(plan.preview.adultRejected, 0);
      expect(plan.writes, hasLength(7));
    });

    test('genres in map form are caught', () {
      final plan = _plan({
        'myList': [
          _listRow('map1', {
            'genres': [
              {'name': 'Hentai'},
            ],
          }),
          _listRow('map2', {
            'genres': {'name': 'AdultAnimation'},
          }),
          _listRow('map3', {
            'genres': [
              {'name': 'Action'},
              {'label': 'animehentai'},
            ],
          }),
          _listRow('mapsafe', {
            'genres': [
              {'name': 'Young Adult'},
            ],
          }),
        ],
        'history': [
          {
            'sourceId': 's',
            'showId': 'mapcat',
            'showTitle': 'Map Cat',
            'isAdult': false,
            'category': {'name': 'animeadult'},
            'updatedAt': 5,
          },
        ],
      });
      expect(plan.preview.adultRejected, 4);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::mapsafe']);
    });

    test('marker in key, id or showId is caught', () {
      final plan = _plan({
        'myList': [
          _listRow('animehentai-1', {
            'genres': ['Action'],
          }),
          _listRow('explicit-content-1', {
            'genres': ['Action'],
          }),
          _listRow('young-adult-1', {
            'genres': ['Action'],
          }),
        ],
        'history': [
          {
            'sourceId': 's',
            'showId': 'adult-animation-1',
            'showTitle': 'Hist',
            'isAdult': false,
            'category': 'Anime',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'adventure-1',
            'showTitle': 'Hist Safe',
            'isAdult': false,
            'category': 'Anime',
            'updatedAt': 5,
          },
        ],
        'readHistory': [
          {
            'sourceId': 's',
            'showId': 'hentai-1',
            'title': 'Read',
            'isAdult': false,
            'type': 'Manga',
            'updatedMs': 5,
          },
        ],
        'readPositions': [
          {
            'key': 's::animeadult::chap1',
            'pos': 1,
            'total': 10,
            'isAdult': false,
          },
          {
            'key': 's::young-adult-1::chap1',
            'pos': 1,
            'total': 10,
            'isAdult': false,
          },
        ],
      });
      expect(plan.preview.adultRejected, 5);
      expect(plan.writes, hasLength(3));
    });
  });

  group('MEDIUM adult gate raw flags and ratings', () {
    test('raw nsfw and adult flags rejected', () {
      final flags = <Map<String, dynamic>>[
        {'nsfw': 'black'},
        {'nsfw': 'gray'},
        {'nsfw': 'grey'},
        {'nsfw': 'on'},
        {
          'nsfw': [true],
        },
        {
          'nsfw': ['black'],
        },
        {'isNsfw': 'black'},
        {'adultOnly': true},
        {'adult_only': 'true'},
        {'mature': true},
        {'isAdultContent': true},
        {'is_adult_content': 1},
        {'matureContent': 'yes'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < flags.length; i++)
            _listRow('flag$i', {'genres': ['Action'], ...flags[i]}),
          _listRow('safe', {
            'genres': ['Action'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, flags.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('raw content rating and minimum age rejected', () {
      final ratings = <Map<String, dynamic>>[
        {'contentRating': 18},
        {'contentRating': '18+'},
        {'contentRating': 'R18+'},
        {'contentRating': 'R-18'},
        {'ageRating': '18'},
        {'maturityRating': 18},
        {'minimumAge': 18},
        {'minimumAge': 21},
        {'minimumAge': '18+'},
        {'minAge': 18},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < ratings.length; i++)
            _listRow('rate$i', {'genres': ['Action'], ...ratings[i]}),
          _listRow('safe', {
            'genres': ['Action'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, ratings.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('explicitly safe raw flags still land', () {
      final safeFlags = <Map<String, dynamic>>[
        {'nsfw': 'white'},
        {'nsfw': false},
        {'nsfw': 'off'},
        {
          'nsfw': ['white'],
        },
        {'adultOnly': false},
        {'mature': false},
        {'isAdultContent': false},
        {'contentRating': 'PG-13'},
        {'contentRating': '13+'},
        {'minimumAge': 13},
        {'minimumAge': 16},
        {'ageRating': 'Teen'},
        {'rating': 85},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < safeFlags.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safeFlags[i]}),
        ],
      });
      expect(plan.preview.adultRejected, 0);
      expect(plan.writes, hasLength(safeFlags.length));
    });

    test('compound and flag evidence stamps a non-Kids write', () {
      final plan = _plan(
        {
          'myList': [
            _listRow('stamp1', {
              'genres': ['AdultAnimation'],
            }),
            _listRow('stamp2', {'genres': ['Action'], 'nsfw': 'black'}),
            _listRow('animehentai-1', {
              'genres': ['Action'],
            }),
          ],
        },
        target: 'default',
      );
      expect(plan.preview.adultRejected, 0);
      expect(plan.writes, hasLength(3));
      for (final write in plan.writes) {
        expect((write.value as Map)['isAdult'], isTrue, reason: write.key);
      }
    });
  });

  group('MEDIUM crafted commit and journal use the same gate', () {
    test('crafted commit compound, flags, ratings and key refused', () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final cases = <TransferWrite>[
        TransferWrite('my_list', 'p:kid::s::1', {
          'sourceId': 's',
          'id': '1',
          'isAdult': false,
          'genres': ['AdultAnimation'],
        }),
        const TransferWrite('my_list', 'p:kid::s::2', {
          'sourceId': 's',
          'id': '2',
          'isAdult': false,
          'nsfw': 'black',
        }),
        const TransferWrite('my_list', 'p:kid::s::3', {
          'sourceId': 's',
          'id': '3',
          'isAdult': false,
          'adultOnly': true,
        }),
        const TransferWrite('my_list', 'p:kid::s::4', {
          'sourceId': 's',
          'id': '4',
          'isAdult': false,
          'contentRating': 'R18+',
        }),
        const TransferWrite('my_list', 'p:kid::s::5', {
          'sourceId': 's',
          'id': '5',
          'isAdult': false,
          'minimumAge': 18,
        }),
        const TransferWrite('my_list', 'p:kid::s::animehentai-1', {
          'sourceId': 's',
          'id': 'animehentai-1',
          'isAdult': false,
          'genres': ['Action'],
        }),
        const TransferWrite('read_positions', 'p:kid::s::hentai::chap1', {
          'pos': 1,
          'total': 10,
          'isAdult': false,
        }),
        const TransferWrite('watch_history', 'p:kid::s::adult-animation-1', {
          'sourceId': 's',
          'showId': 'adult-animation-1',
          'isAdult': false,
          'category': 'Anime',
        }),
        TransferWrite('my_list', 'p:kid::s::9', {
          'sourceId': 's',
          'id': '9',
          'isAdult': false,
          'genres': [
            {'name': 'Hentai'},
          ],
        }),
      ];
      for (var i = 0; i < cases.length; i++) {
        await expectLater(
          TransferHiveStore().commitPlan(_crafted('${i + 1}' * 64, [cases[i]])),
          throwsA(isA<TransferException>()),
          reason: cases[i].key,
        );
        expect(
          Hive.box<Map>(cases[i].box).get(cases[i].key),
          isNull,
          reason: cases[i].key,
        );
      }
      // A clean crafted write into the same Kids bucket still commits.
      final safe = TransferWrite('my_list', 'p:kid::s::safe', {
        'sourceId': 's',
        'id': 'safe',
        'isAdult': false,
        'genres': ['Young Adult'],
      });
      expect(
        await TransferHiveStore().commitPlan(_crafted('f' * 64, [safe])),
        isTrue,
      );
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });

    test('crafted journal compound, flags and key not restored', () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final journal = await Hive.openBox('transfer_journal');
      // One journal per case: a single invalid entry refuses a whole
      // journal, so bundling would hide which case the gate caught.
      final cases = <Map<String, dynamic>>[
        {
          'box': 'my_list',
          'key': 'p:kid::s::1',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '1',
            'isAdult': false,
            'genres': ['ExplicitContent'],
          },
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::2',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '2',
            'isAdult': false,
            'nsfw': 'gray',
          },
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::3',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '3',
            'isAdult': false,
            'minimumAge': 18,
          },
        },
        {
          'box': 'read_positions',
          'key': 'p:kid::s::animeadult::chap1',
          'existed': true,
          'value': {'pos': 1, 'total': 10, 'isAdult': false},
        },
        {
          'box': 'watch_history',
          'key': 'p:kid::s::4',
          'existed': true,
          'value': {
            'sourceId': 's',
            'showId': '4',
            'isAdult': false,
            'category': 'animeadult',
          },
        },
      ];
      for (var i = 0; i < cases.length; i++) {
        await journal.put('pending:${'${i + 1}' * 64}', [cases[i]]);
        await TransferHiveStore().recoverPending();
        expect(
          Hive.box<Map>(cases[i]['box'] as String).get(cases[i]['key']),
          isNull,
          reason: '${cases[i]['key']}',
        );
      }
      // A clean journal for the same Kids bucket still restores.
      await journal.put('pending:${'c' * 64}', [
        {
          'box': 'my_list',
          'key': 'p:kid::s::safe',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': 'safe',
            'isAdult': false,
            'genres': ['Young Adult'],
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });
  });

  group('LOW short and mixed internal quad embedded in hostname', () {
    test('short and mixed internal forms dropped, public kept', () {
      const badHosts = [
        '127.1.example.com',
        '192.168.1.example.com',
        '10.1.example.com',
        '0x7f.1.example.com',
        '127-0.0.1.example.com',
        '127.0-0-1.example.com',
        '127.0.1.example.com',
        '0177.1.example.com',
        '192-168-1.example.com',
        '10-1.example.com',
        'x.127.1.example.com',
        '172.16.1.example.com',
        '169.254.1.example.com',
      ];
      const goodHosts = [
        'cdn.example.com',
        '8.8.8.8.example.com',
        'v1.2.3.4.example.com',
        '12345678.example.com',
        '2024.12.example.com',
        '1.2.example.com',
        '8.8.example.com',
        'cdn-8-8.example.com',
      ];
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              for (var i = 0; i < badHosts.length; i++)
                {
                  'sourceId': 's',
                  'id': 'bad$i',
                  'isAdult': false,
                  'cover': 'https://${badHosts[i]}/x.jpg',
                },
              for (var i = 0; i < goodHosts.length; i++)
                {
                  'sourceId': 's',
                  'id': 'good$i',
                  'isAdult': false,
                  'cover': 'https://${goodHosts[i]}/x.jpg',
                },
            ],
          },
        ),
      );
      for (final row in validated.snapshot.myList) {
        if ((row['id'] as String).startsWith('bad')) {
          expect(row.containsKey('cover'), isFalse, reason: '${row['id']}');
        } else {
          expect(row['cover'], isNotNull, reason: '${row['id']}');
        }
      }
    });
  });
}
