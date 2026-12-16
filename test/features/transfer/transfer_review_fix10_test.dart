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

  group('MEDIUM rating codes consistent across every rating field', () {
    test('AO Rx 18 Mature TV-MA NC-17 R+ MA15+ CERO Z in all fields', () {
      const fields = [
        'rating',
        'contentRating',
        'ageRating',
        'maturityRating',
        'maturity',
        'classification',
      ];
      const codes = [
        'AO',
        'Rx',
        '18',
        'Mature',
        'TV-MA',
        'NC-17',
        'R+',
        'MA15+',
        'CERO Z',
      ];
      final bad = <Map<String, dynamic>>[
        for (final field in fields)
          for (final code in codes) {field: code},
        // Spelling variants of the same codes.
        {'rating': 'ao'},
        {'classification': 'RX'},
        {'maturity': '18+'},
        {'rating': 'TV - MA'},
        {'classification': 'NC17'},
        {'ageRating': 'MA15'},
        {'contentRating': 'CERO-Z'},
        {'maturityRating': 'CEROZ'},
        {'rating': 18},
        {'maturity': 18},
      ];
      final safe = <Map<String, dynamic>>[
        {'rating': 'PG'},
        {'rating': 85},
        {'contentRating': 'TV-PG'},
        {'contentRating': 'PG-13'},
        {'ageRating': '13'},
        {'ageRating': 13},
        {'maturityRating': 'Teen'},
        {'maturity': 'Everyone'},
        {'classification': 'PG'},
        {'classification': 'CERO A'},
        {'rating': 'MA'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++)
            _listRow('bad$i', {'genres': ['Action'], ...bad[i]}),
          for (var i = 0; i < safe.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safe[i]}),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes, hasLength(safe.length));
    });
  });

  group('MEDIUM adult vocabulary, unicode folds, leet, percent-decode', () {
    test('Dewasa Sex Hardcore Softcore Smutty and CJK markers rejected', () {
      final bad = <Map<String, dynamic>>[
        {'genres': ['Dewasa']},
        {'genres': ['Konten Dewasa']},
        {'type': 'Dewasa'},
        {'genres': ['Sex']},
        {'genres': ['Sex Comedy']},
        {'type': 'Hardcore'},
        {'genres': ['Hardcore']},
        {'genres': ['Softcore']},
        {'genres': ['Smutty']},
        {'genres': ['18\u7981']},
        {'type': 'R-18\u7981'},
        {'genres': ['\u6210\u4EBA']},
        {'genres': ['\u6210\u4EBA\u5411\u3051']},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++) _listRow('bad$i', bad[i]),
          _listRow('safe', {
            'genres': ['Sussex', 'Middlesex', 'Young Adult', 'Romance'],
            'type': 'TV',
          }),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('mathematical circled and small-caps spellings folded', () {
      final badGenres = <String>[
        // Mathematical bold hentai / ecchi.
        '\u{1D421}\u{1D41E}\u{1D427}\u{1D42D}\u{1D41A}\u{1D422}',
        '\u{1D41E}\u{1D41C}\u{1D41C}\u{1D421}\u{1D422}',
        // Mathematical sans-serif caps HENTAI.
        '\u{1D5DB}\u{1D5D8}\u{1D5E1}\u{1D5E7}\u{1D5D4}\u{1D5DC}',
        // Circled hentai / lewd.
        '\u24BD\u24D4\u24DD\u24E3\u24D0\u24D8',
        '\u24DB\u24D4\u24E6\u24D3',
        // Small caps hentai / ecchi.
        '\u029C\u1D07\u0274\u1D1B\u1D00\u026A',
        '\u1D07\u1D04\u1D04\u029C\u026A',
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < badGenres.length; i++)
            _listRow('bad$i', {
              'genres': [badGenres[i]],
            }),
          _listRow('safe', {
            'genres': ['\u24B6ction', 'Comedy'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, badGenres.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('symbol leetspeak euro paren and pipe rejected', () {
      final badGenres = <String>[
        '\u20ACcchi',
        '(cchi',
        'nud|ty',
        'l\u20ACwd',
        'h\u20ACntai',
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < badGenres.length; i++)
            _listRow('bad$i', {
              'genres': [badGenres[i]],
            }),
          _listRow('safe', {
            'genres': ['Action|Comedy', 'Zucchini', 'Young|Adult'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, badGenres.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('percent-decoded identity and URL fields scanned', () {
      final plan = _plan({
        'myList': [
          _listRow('%68%65%6E%74%61%69', {'genres': ['Action']}),
          _listRow('url1', {
            'genres': ['Action'],
            'url': 'https://example.com/%65cchi/show',
          }),
          _listRow('cover1', {
            'genres': ['Action'],
            'cover': 'https://example.com/%2568%2565%256E%2574%2561%2569.jpg',
          }),
          _listRow('src1', {
            'genres': ['Action'],
            'sourceId': 's-%6C%65%77%64',
          }),
          _listRow('safe', {
            'genres': ['Action'],
            'url': 'https://example.com/100%25-action',
            'cover': 'https://example.com/a%20b.jpg',
          }),
        ],
      });
      expect(plan.preview.adultRejected, 4);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });
  });

  group('MEDIUM adult flags and descriptor values', () {
    test('isErotic hasNudity containsSexualContent and friends rejected', () {
      final flags = <Map<String, dynamic>>[
        {'isErotic': true},
        {'is_erotic': 'yes'},
        {'hasNudity': true},
        {'has_nudity': 1},
        {'containsSexualContent': true},
        {'contains_sexual_content': 'enabled'},
        {'nsfwFlag': true},
        {'nsfw_flag': 'black'},
        {'adultFlag': true},
        {'adult_flag': 'on'},
        {'forAdults': true},
        {'for_adults': 'yes'},
        {'isEcchi': true},
        {'is_ecchi': 1},
        {'lewdContent': true},
        {'lewd_content': 'enabled'},
      ];
      final safeFlags = <Map<String, dynamic>>[
        {'isErotic': false},
        {'hasNudity': false},
        {'containsSexualContent': false},
        {'nsfwFlag': false},
        {'adultFlag': false},
        {'forAdults': false},
        {'isEcchi': false},
        {'lewdContent': false},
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

    test('descriptor values full frequent present graphic rejected', () {
      final bad = <Map<String, dynamic>>[
        {'nudity': 'full'},
        {'nudity': {'level': 'full'}},
        {'sexual': 'frequent'},
        {'erotic': 'present'},
        {'isExplicit': 'graphic'},
        {'hasNudity': 'full'},
        {'genres': {'Ecchi': 'present'}},
        {'genres': ['Ecchi present']},
      ];
      final safe = <Map<String, dynamic>>[
        {'nudity': 'none'},
        {'sexual': 'none'},
        {'erotic': 'none'},
        {'isExplicit': 'none'},
        {
          'genres': {'Ecchi': 'absent'},
        },
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++)
            _listRow('bad$i', {'genres': ['Action'], ...bad[i]}),
          for (var i = 0; i < safe.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safe[i]}),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes, hasLength(safe.length));
    });
  });

  group('LOW negative flag sentinel fails closed', () {
    test('nsfw and adultsOnly -1 rejected for Kids, zero lands', () {
      final flags = <Map<String, dynamic>>[
        {'nsfw': -1},
        {'isNsfw': -1},
        {
          'nsfw': [-1],
        },
        {'adultsOnly': -1},
        {'adultOnly': -1},
        {
          'adultsOnly': [-1],
        },
      ];
      final safeFlags = <Map<String, dynamic>>[
        {'nsfw': 0},
        {'adultsOnly': 0},
        {'adultOnly': false},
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

  group('MEDIUM crafted commit and journal use the same gate', () {
    test('crafted commit rating vocab flags descriptors refused', () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final cases = <TransferWrite>[
        const TransferWrite('my_list', 'p:kid::s::1', {
          'sourceId': 's',
          'id': '1',
          'isAdult': false,
          'rating': 'AO',
        }),
        const TransferWrite('my_list', 'p:kid::s::2', {
          'sourceId': 's',
          'id': '2',
          'isAdult': false,
          'classification': 'CERO Z',
        }),
        const TransferWrite('my_list', 'p:kid::s::3', {
          'sourceId': 's',
          'id': '3',
          'isAdult': false,
          'genres': ['Dewasa'],
        }),
        const TransferWrite('my_list', 'p:kid::s::4', {
          'sourceId': 's',
          'id': '4',
          'isAdult': false,
          'isErotic': true,
        }),
        const TransferWrite('my_list', 'p:kid::s::5', {
          'sourceId': 's',
          'id': '5',
          'isAdult': false,
          'nudity': 'full',
        }),
        const TransferWrite('my_list', 'p:kid::s::6', {
          'sourceId': 's',
          'id': '6',
          'isAdult': false,
          'nsfw': -1,
        }),
        TransferWrite('my_list', 'p:kid::s::7', {
          'sourceId': 's',
          'id': '7',
          'isAdult': false,
          'genres': ['\u029C\u1D07\u0274\u1D1B\u1D00\u026A'],
        }),
        const TransferWrite('my_list', 'p:kid::s::8', {
          'sourceId': 's',
          'id': '%68%65%6E%74%61%69',
          'isAdult': false,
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

    test('crafted journal rating vocab flags descriptors not restored',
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
            'maturity': 'MA15+',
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
            'genres': ['Hardcore'],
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
            'hasNudity': true,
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
            'adultsOnly': -1,
          },
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::5',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '5',
            'isAdult': false,
            'url': 'https://example.com/%65cchi/show',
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
