import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

Map<String, dynamic> _payloadMap({
  Map<String, dynamic> library = const {},
}) =>
    {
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

TransferMergePlan _plan(Map<String, dynamic> library,
        {String target = 'kid'}) =>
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

  group('MEDIUM adult vocabulary in genre and type fields', () {
    test('ecchi erotic sexual nudity lewd rejected, innocent land', () {
      final bad = <Map<String, dynamic>>[
        {'genres': ['Ecchi']},
        {'genres': ['Erotic']},
        {'genres': ['Sexual Content']},
        {'genres': ['Nudity']},
        {'genres': ['Lewd']},
        {'genres': ['animeecchi']},
        {'genres': ['eroticmanga']},
        {'type': 'Ecchi'},
        {'type': 'Lewd Manga'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++) _listRow('bad$i', bad[i]),
          _listRow('safe', {
            'genres': ['Romance', 'Asexual', 'Young Adult'],
            'type': 'TV',
          }),
        ],
        'history': [
          {
            'sourceId': 's',
            'showId': 'cat1',
            'showTitle': 'Cat One',
            'isAdult': false,
            'category': 'Ecchi',
            'updatedAt': 5,
          },
        ],
        'readHistory': [
          {
            'sourceId': 's',
            'showId': 'read1',
            'title': 'Read One',
            'isAdult': false,
            'type': 'Sexual',
            'updatedMs': 5,
          },
        ],
      });
      expect(plan.preview.adultRejected, bad.length + 2);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('adult flags and enabled truthy values rejected', () {
      final flags = <Map<String, dynamic>>[
        {'adultsOnly': true},
        {'adults_only': 'enabled'},
        {'isExplicit': true},
        {'is_explicit': 'enabled'},
        {'erotic': true},
        {'erotic': 'enabled'},
        {'sexualContent': true},
        {'sexual_content': 'enabled'},
        {'adultOnly': 'enabled'},
        {
          'genres': {'Hentai': 'enabled'},
        },
        {
          'genres': [
            {'Ecchi': 'enabled'},
          ],
        },
        {
          'genres': {'name': 'Hentai', 'enabled': true},
        },
      ];
      final safeFlags = <Map<String, dynamic>>[
        {'adultsOnly': false},
        {'isExplicit': false},
        {'erotic': false},
        {'sexualContent': 'disabled'},
        {
          'genres': {'Hentai': 'disabled'},
        },
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < flags.length; i++)
            _listRow('flag$i', {'genres': ['Action'], ...flags[i]}),
          for (var i = 0; i < safeFlags.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safeFlags[i]}),
        ],
      });
      expect(plan.preview.adultRejected, flags.length);
      expect(plan.writes, hasLength(safeFlags.length));
    });

    test('maturity and rating codes rejected, safe ratings land', () {
      final ratings = <Map<String, dynamic>>[
        {'maturity': 'Mature'},
        {'maturityRating': 'Mature'},
        {'contentRating': 'Mature'},
        {'contentRating': 'TV-MA'},
        {'contentRating': 'NC-17'},
        {'rating': 'R+'},
        {'rating': 'Mature 17+'},
        {'rating': 'Mature17+'},
        {'classification': 'X'},
        {'classification': 'Mature'},
        {'maturity': 'TV-MA'},
      ];
      final safeRatings = <Map<String, dynamic>>[
        {'maturity': 'Teen'},
        {'maturity': 'Everyone'},
        {'contentRating': 'TV-PG'},
        {'contentRating': 'PG-13'},
        {'rating': 'PG'},
        {'rating': 85},
        {'classification': 'PG'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < ratings.length; i++)
            _listRow('rate$i', {'genres': ['Action'], ...ratings[i]}),
          for (var i = 0; i < safeRatings.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safeRatings[i]}),
        ],
      });
      expect(plan.preview.adultRejected, ratings.length);
      expect(plan.writes, hasLength(safeRatings.length));
    });

    test('episodeId chapterId and other identity fields scanned', () {
      final plan = _plan({
        'myList': [
          _listRow('imdb1', {'imdbId': 'tt-hentai-1'}),
          _listRow('safe', {'imdbId': 'tt1234567'}),
        ],
        'history': [
          {
            'sourceId': 's',
            'showId': 'show1',
            'showTitle': 'Hist',
            'isAdult': false,
            'episodeId': 'hentai-ep1',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'show2',
            'showTitle': 'Hist',
            'isAdult': false,
            'episodeId': 'ecchi-2',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'show3',
            'showTitle': 'Hist Safe',
            'isAdult': false,
            'episodeId': 'ep3',
            'updatedAt': 5,
          },
        ],
        'readHistory': [
          {
            'sourceId': 's',
            'showId': 'read1',
            'title': 'Read',
            'isAdult': false,
            'chapterId': 'lewd-ch1',
            'updatedMs': 5,
          },
          {
            'sourceId': 's',
            'showId': 'read2',
            'title': 'Read',
            'isAdult': false,
            'chapterId': 'sexual-2',
            'updatedMs': 5,
          },
        ],
      });
      expect(plan.preview.adultRejected, 5);
      expect(plan.writes, hasLength(2));
    });

    test('unicode fullwidth diacritic and Cyrillic homoglyphs folded', () {
      final badGenres = <String>[
        // Fullwidth hentai / ECCHI.
        '\uFF48\uFF45\uFF4E\uFF54\uFF41\uFF49',
        '\uFF25\uFF23\uFF23\uFF28\uFF29',
        // Diacritics, precomposed and combining.
        'h\u00E9nta\u00EF',
        '\u00E9rotic',
        'he\u0301ntai',
        // Cyrillic homoglyphs: e/a/o/s lookalikes.
        'h\u0435nt\u0430i',
        '\u0435cchi',
        '\u0430dult',
        'p\u043Ern',
        '\u0455exual',
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < badGenres.length; i++)
            _listRow('bad$i', {
              'genres': [badGenres[i]],
            }),
          _listRow('flag', {
            'genres': ['Action'],
            // Fullwidth "enabled".
            'adultsOnly':
                '\uFF45\uFF4E\uFF41\uFF42\uFF4C\uFF45\uFF44',
          }),
          _listRow('rate', {
            'genres': ['Action'],
            // Fullwidth R+.
            'rating': '\uFF32\uFF0B',
          }),
          _listRow('safe', {
            // Fullwidth Young Adult and a diacritic innocent genre.
            'genres': [
              '\uFF39\uFF4F\uFF55\uFF4E\uFF47 '
                  '\uFF21\uFF44\uFF55\uFF4C\uFF54',
              'Pok\u00E9mon',
            ],
          }),
        ],
      });
      expect(plan.preview.adultRejected, badGenres.length + 2);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('leetspeak adult vocabulary rejected', () {
      final badGenres = <String>[
        'h3ntai',
        '3cchi',
        '3r0tic',
        's3xual',
        'nud1ty',
        'l3wd',
        'p0rn',
        '4dult',
        'n5fw',
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < badGenres.length; i++)
            _listRow('bad$i', {
              'genres': [badGenres[i]],
            }),
          _listRow('safe', {
            'genres': ['3D', 'Level 3', 'Action'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, badGenres.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });
  });

  group('LOW nsfw presence without safe proof fails closed', () {
    test('nsfw null empty list map and string rejected for Kids', () {
      final flags = <Map<String, dynamic>>[
        {'nsfw': null},
        {'nsfw': <Object?>[]},
        {'nsfw': <String, Object?>{}},
        {'nsfw': ''},
        {
          'nsfw': [''],
        },
        {
          'nsfw': [null],
        },
        {'isNsfw': null},
      ];
      final safeFlags = <Map<String, dynamic>>[
        {'nsfw': 'white'},
        {'nsfw': false},
        {'nsfw': 'off'},
        {'nsfw': 0},
        {
          'nsfw': ['white'],
        },
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < flags.length; i++)
            _listRow('flag$i', {'genres': ['Action'], ...flags[i]}),
          for (var i = 0; i < safeFlags.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safeFlags[i]}),
        ],
      });
      expect(plan.preview.adultRejected, flags.length);
      expect(plan.writes, hasLength(safeFlags.length));
    });
  });

  group('LOW QR secret percent-encoding refused', () {
    test('percent-encoded secret is not the raw QR shape', () {
      final qr = TransferQr(
        address: '192.168.1.5',
        port: 12345,
        secret: 'ab' * 32,
      ).encode();
      expect(TransferQr.parse(qr).secret, 'ab' * 32);
      final partlyEncoded = qr.replaceFirst('secret=a', 'secret=%61');
      expect(
        () => TransferQr.parse(partlyEncoded),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'bad_qr'),
        ),
      );
      final fullyEncoded = qr.replaceFirst(
        'secret=${'ab' * 32}',
        'secret=${'%61%62' * 32}',
      );
      expect(
        () => TransferQr.parse(fullyEncoded),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'bad_qr'),
        ),
      );
    });
  });

  group('MEDIUM crafted commit and journal use the same gate', () {
    test('crafted commit new vocabulary flags ratings identity refused',
        () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final cases = <TransferWrite>[
        TransferWrite('my_list', 'p:kid::s::1', {
          'sourceId': 's',
          'id': '1',
          'isAdult': false,
          'genres': ['Ecchi'],
        }),
        const TransferWrite('my_list', 'p:kid::s::2', {
          'sourceId': 's',
          'id': '2',
          'isAdult': false,
          'adultsOnly': true,
        }),
        const TransferWrite('my_list', 'p:kid::s::3', {
          'sourceId': 's',
          'id': '3',
          'isAdult': false,
          'contentRating': 'TV-MA',
        }),
        const TransferWrite('watch_history', 'p:kid::s::show1', {
          'sourceId': 's',
          'showId': 'show1',
          'isAdult': false,
          'episodeId': 'hentai-ep1',
        }),
        const TransferWrite('my_list', 'p:kid::s::5', {
          'sourceId': 's',
          'id': '5',
          'isAdult': false,
          'nsfw': null,
        }),
        TransferWrite('my_list', 'p:kid::s::6', {
          'sourceId': 's',
          'id': '6',
          'isAdult': false,
          'genres': ['\uFF48\uFF45\uFF4E\uFF54\uFF41\uFF49'],
        }),
        TransferWrite('my_list', 'p:kid::s::7', {
          'sourceId': 's',
          'id': '7',
          'isAdult': false,
          'genres': ['h3ntai'],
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

    test('crafted journal new vocabulary ratings identity not restored',
        () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final journal = await Hive.openBox('transfer_journal');
      final cases = <Map<String, dynamic>>[
        {
          'box': 'my_list',
          'key': 'p:kid::s::1',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '1',
            'isAdult': false,
            'genres': ['Lewd'],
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
            'rating': 'R+',
          },
        },
        {
          'box': 'read_history',
          'key': 'p:kid::s::read1',
          'existed': true,
          'value': {
            'sourceId': 's',
            'showId': 'read1',
            'isAdult': false,
            'chapterId': 'lewd-ch1',
          },
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::4',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '4',
            'isAdult': false,
            'nsfw': <Object?>[],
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
}
