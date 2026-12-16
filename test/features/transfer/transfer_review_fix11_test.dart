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

  group('MEDIUM compound sex smut mature markers', () {
    test('SexComedy SexAnimation SmutAnime MatureAnimation rejected', () {
      final bad = <Map<String, dynamic>>[
        {'genres': ['SexComedy']},
        {'genres': ['SexAnimation']},
        {'genres': ['SmutAnime']},
        {'genres': ['MatureAnimation']},
        {'type': 'SexAnimation'},
        {'category': 'SmutAnime'},
        {'genres': ['AnimeSex']},
        {'genres': ['MatureThemes']},
        {'genres': ['Smut']},
        {'genres': ['SexComedy', 'Action']},
      ];
      final safe = <Map<String, dynamic>>[
        {
          'genres': ['Sussex', 'Middlesex', 'Young Adult', 'Romance'],
        },
        {'genres': ['Essex', 'Wessex']},
        {'genres': ['Immature', 'Premature']},
        {'genres': ['ImmatureAnimation']},
        {'genres': ['SussexComedy']},
        {'genres': ['MiddlesexAnimation']},
        {'genres': ['Sextet', 'Sextant']},
        {'genres': ['Asexual', 'Maturation']},
        {
          'genres': ['Action'],
          'url': 'https://example.com/100%25-action',
          'cover': 'https://example.com/a.jpg',
        },
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++) _listRow('bad$i', bad[i]),
          for (var i = 0; i < safe.length; i++) _listRow('safe$i', safe[i]),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes, hasLength(safe.length));
    });

    test('leet tokens s3x 5ex 5mut nud!ty rejected', () {
      final bad = <Map<String, dynamic>>[
        {'genres': ['s3x']},
        {'genres': ['5ex']},
        {'genres': ['5mut']},
        {'genres': ['nud!ty']},
        {'type': 's3x'},
        {'genres': ['S3xComedy']},
        {'genres': ['5mutAnime']},
        {'category': 'nud!ty'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++) _listRow('bad$i', bad[i]),
          _listRow('safe', {
            'genres': ['Action!', 'Comedy', 'Sussex'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });
  });

  group('MEDIUM X-rated rating in every rating field', () {
    test('X-rated spellings rejected, safe codes land', () {
      const fields = [
        'rating',
        'contentRating',
        'ageRating',
        'maturityRating',
        'maturity',
        'classification',
        'certification',
        'rated',
        'pegi',
        'esrb',
        'ageClassification',
        'maturityLevel',
        'ratingCode',
      ];
      final bad = <Map<String, dynamic>>[
        for (final field in fields) {field: 'X-rated'},
        {'rating': 'X Rated'},
        {'classification': 'XRated'},
        {'rated': 'x-rated'},
        {'ratingCode': 'X-RATED'},
      ];
      final safe = <Map<String, dynamic>>[
        {'rating': 'PG'},
        {'certification': 'PG'},
        {'rated': 'PG-13'},
        {'pegi': 'PEGI 12'},
        {'pegi': 12},
        {'esrb': 'E'},
        {'esrb': 'T'},
        {'esrb': 'Teen'},
        {'ageClassification': '13'},
        {'maturityLevel': 'Teen'},
        {'maturityLevel': 'low'},
        {'ratingCode': 'PG'},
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

  group('MEDIUM CJK markers with inserted format characters', () {
    test('zero-width format variation superscript insertions rejected', () {
      final badGenres = <String>[
        '18\u200B\u7981',
        '1\u200C8\u7981',
        '\u6210\u200D\u4EBA',
        '\u6210\u2060\u4EBA',
        '\u6210\uFE0F\u4EBA',
        '18\uFE0E\u7981',
        '\u00B9\u2078\u7981',
        '18\u00AD\u7981',
        '\u6210\u180E\u4EBA',
        '18 \u7981',
        '\u6210 \u4EBA',
        '\u6210\u200B\u4EBA\u5411\u3051',
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < badGenres.length; i++)
            _listRow('bad$i', {
              'genres': [badGenres[i]],
            }),
          _listRow('safe', {
            'genres': ['Action', '\u6210\u9577', 'Young\u200BAdult'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, badGenres.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });
  });

  group('LOW rating field names', () {
    test('certification rated pegi esrb ageClassification maturityLevel '
        'ratingCode rejected', () {
      final bad = <Map<String, dynamic>>[
        {'certification': '18'},
        {'certification': 'NC-17'},
        {'certification': 'X'},
        {'rated': 'R'},
        {'rated': 'NC-17'},
        {'rated': 'TV-MA'},
        {'pegi': '18'},
        {'pegi': 'PEGI 18'},
        {'pegi': 18},
        {'esrb': 'AO'},
        {'esrb': 'M'},
        {'esrb': 'Mature 17+'},
        {'ageClassification': '18+'},
        {'ageClassification': 'Mature'},
        {'age_classification': 'Adult'},
        {'maturityLevel': 'Mature'},
        {'maturityLevel': 'Adult'},
        {'maturity_level': 'high'},
        {'ratingCode': 'AO'},
        {'ratingCode': 'R18'},
        {'rating_code': 'CERO Z'},
      ];
      final safe = <Map<String, dynamic>>[
        {'certification': 'PG'},
        {'rated': 'PG-13'},
        {'pegi': 'PEGI 7'},
        {'esrb': 'E10+'},
        {'ageClassification': '13'},
        {'maturityLevel': 'Teen'},
        {'ratingCode': 'PG'},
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

  group('LOW adult flag names and descriptor values', () {
    test('hasSexualContent eroticContent nudityFlag and friends rejected',
        () {
      final flags = <Map<String, dynamic>>[
        {'hasSexualContent': true},
        {'has_sexual_content': 'yes'},
        {'eroticContent': true},
        {'erotic_content': 'enabled'},
        {'nudityFlag': true},
        {'nudity_flag': 'on'},
        {'adultContentFlag': true},
        {'adult_content_flag': 1},
        {'containsEroticContent': true},
        {'contains_erotic_content': 'yes'},
        {'hasExplicitContent': true},
        {'has_explicit_content': 'enabled'},
      ];
      final safeFlags = <Map<String, dynamic>>[
        {'hasSexualContent': false},
        {'eroticContent': false},
        {'nudityFlag': false},
        {'adultContentFlag': false},
        {'containsEroticContent': false},
        {'hasExplicitContent': false},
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

    test('descriptor values strong severe high some rejected', () {
      final bad = <Map<String, dynamic>>[
        {'nudity': 'strong'},
        {'sexual': 'severe'},
        {'erotic': 'high'},
        {'isExplicit': 'some'},
        {'hasNudity': 'strong'},
        {'sexualContent': 'severe'},
        {'lewd': 'high'},
        {'explicit': 'some'},
        {'hasSexualContent': 'strong'},
        {'nudityFlag': 'some'},
        {
          'genres': {'Ecchi': 'strong'},
        },
      ];
      final safe = <Map<String, dynamic>>[
        {'nudity': 'none'},
        {'sexual': 'none'},
        {'erotic': 'absent'},
        {'isExplicit': 'no'},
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

  group('MEDIUM crafted commit and journal use the same gate', () {
    test('crafted commit compound leet x-rated fields flags refused',
        () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final cases = <TransferWrite>[
        const TransferWrite('my_list', 'p:kid::s::1', {
          'sourceId': 's',
          'id': '1',
          'isAdult': false,
          'genres': ['SexComedy'],
        }),
        const TransferWrite('my_list', 'p:kid::s::2', {
          'sourceId': 's',
          'id': '2',
          'isAdult': false,
          'genres': ['s3x'],
        }),
        const TransferWrite('my_list', 'p:kid::s::3', {
          'sourceId': 's',
          'id': '3',
          'isAdult': false,
          'genres': ['nud!ty'],
        }),
        const TransferWrite('my_list', 'p:kid::s::4', {
          'sourceId': 's',
          'id': '4',
          'isAdult': false,
          'rating': 'X-rated',
        }),
        const TransferWrite('my_list', 'p:kid::s::5', {
          'sourceId': 's',
          'id': '5',
          'isAdult': false,
          'certification': '18',
        }),
        const TransferWrite('my_list', 'p:kid::s::6', {
          'sourceId': 's',
          'id': '6',
          'isAdult': false,
          'esrb': 'M',
        }),
        const TransferWrite('my_list', 'p:kid::s::7', {
          'sourceId': 's',
          'id': '7',
          'isAdult': false,
          'hasSexualContent': true,
        }),
        const TransferWrite('my_list', 'p:kid::s::8', {
          'sourceId': 's',
          'id': '8',
          'isAdult': false,
          'nudity': 'strong',
        }),
        const TransferWrite('my_list', 'p:kid::s::9', {
          'sourceId': 's',
          'id': '9',
          'isAdult': false,
          'genres': ['18\u200B\u7981'],
        }),
        const TransferWrite('my_list', 'p:kid::s::10', {
          'sourceId': 's',
          'id': '10',
          'isAdult': false,
          'maturityLevel': 'high',
        }),
      ];
      for (var i = 0; i < cases.length; i++) {
        await expectLater(
          TransferHiveStore().commitPlan(_crafted('${'a' * 63}$i', [cases[i]])),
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
        'genres': ['Sussex', 'Immature', 'Young Adult'],
      });
      expect(
        await TransferHiveStore().commitPlan(_crafted('f' * 64, [safe])),
        isTrue,
      );
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });

    test('crafted journal compound leet x-rated fields flags not restored',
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
            'genres': ['MatureAnimation'],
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
            'genres': ['5mut'],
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
            'rated': 'X-rated',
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
            'containsEroticContent': true,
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
            'sexual': 'severe',
          },
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::6',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '6',
            'isAdult': false,
            'genres': ['\u6210\u200D\u4EBA'],
          },
        },
      ];
      for (var i = 0; i < cases.length; i++) {
        await journal.put('pending:${'b' * 63}$i', [cases[i]]);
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
            'genres': ['Middlesex', 'Young Adult'],
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });
  });
}
