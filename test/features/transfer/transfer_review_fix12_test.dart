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

/// Every rating/classification field name the gate knows, old and new.
const _ratingFields = [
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
  'parentalRating',
  'contentClassification',
  'cero',
  'certificate',
  'fsk',
  'recommendedAge',
  'maturityClassification',
];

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

  group('MEDIUM reversed X rating in every rating field', () {
    test('Rated X rated-x X Rating X certificate Certificate X rejected',
        () {
      const forms = [
        'Rated X',
        'rated-x',
        'X Rating',
        'X certificate',
        'Certificate X',
      ];
      for (final form in forms) {
        final plan = _plan({
          'myList': [
            for (var i = 0; i < _ratingFields.length; i++)
              _listRow('bad$i', {
                'genres': ['Action'],
                _ratingFields[i]: form,
              }),
            _listRow('safe', {
              'genres': ['Action'],
              'rating': 'PG',
            }),
          ],
        });
        expect(plan.preview.adultRejected, _ratingFields.length,
            reason: form);
        expect(plan.writes.map((w) => w.key), ['p:kid::s::safe'],
            reason: form);
      }
      // Embedded in a longer classification string, not just the
      // whole value.
      final embedded = <Map<String, dynamic>>[
        {'rating': 'Classification: Rated X'},
        {'rating': 'Rated X (uncut)'},
        {'classification': 'Certificate X issued'},
        {'contentRating': 'This is an X Rating title'},
        {'certificate': 'Awarded X certificate in 2020'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < embedded.length; i++)
            _listRow('emb$i', {'genres': ['Action'], ...embedded[i]}),
          _listRow('safe', {
            'genres': ['Action'],
            'rating': 'Rated PG (family)',
          }),
        ],
      });
      expect(plan.preview.adultRejected, embedded.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('compound X18 18R AO18 Rx18 rejected in every rating field', () {
      const forms = ['X18', '18R', 'AO18', 'Rx18', 'X18+', 'AO18+'];
      for (final form in forms) {
        final plan = _plan({
          'myList': [
            for (var i = 0; i < _ratingFields.length; i++)
              _listRow('bad$i', {
                'genres': ['Action'],
                _ratingFields[i]: form,
              }),
            _listRow('safe', {
              'genres': ['Action'],
              'rating': 'PG-13',
            }),
          ],
        });
        expect(plan.preview.adultRejected, _ratingFields.length,
            reason: form);
        expect(plan.writes.map((w) => w.key), ['p:kid::s::safe'],
            reason: form);
      }
    });

    test('innocent rating words still land', () {
      final safe = <Map<String, dynamic>>[
        {'rating': 'PG'},
        {'rating': 'Rated PG'},
        {'rated': 'PG-13'},
        {'classification': 'Certificate PG'},
        {'certificate': 'PG'},
        {'rating': 'Xylophone'},
        {'rating': 'Rated Xylophone'},
        {'parentalRating': 'TV-PG'},
        {'contentClassification': 'PG'},
        {'cero': 'A'},
        {'cero': 'B'},
        {'cero': 'C'},
        {'fsk': 'FSK 12'},
        {'fsk': 12},
        {'recommendedAge': 13},
        {'recommendedAge': '13+'},
        {'maturityClassification': 'Teen'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < safe.length; i++)
            _listRow('safe$i', {'genres': ['Action'], ...safe[i]}),
        ],
      });
      expect(plan.preview.adultRejected, 0);
      expect(plan.writes, hasLength(safe.length));
    });
  });

  group('MEDIUM scheme strip only exact http:// or https://', () {
    test('compound host and genre scheme lookalikes rejected', () {
      final bad = <Map<String, dynamic>>[
        {'url': 'http://sexcdn.example/x'},
        {'url': 'http://sexcomedy.example/x'},
        {'url': 'https://sexcdn.example/x'},
        {'cover': 'https://sexcomedy.example/a.jpg'},
        {'cover': 'http://sexcdn.example/a.jpg'},
        {'genres': ['HttpSexComedy']},
        {'genres': ['HttpsmutAnime']},
        {'genres': ['HttpSmutAnime']},
        {'type': 'HttpSexAnimation'},
        {'url': 'https://example.com/sex'},
        {'url': 'http://example.com/sexcomedy'},
        {'genres': ['SexampleHentai']},
      ];
      final safe = <Map<String, dynamic>>[
        {
          'genres': ['Action'],
          'url': 'https://example.com/action',
          'cover': 'https://example.com/a.jpg',
        },
        {
          'genres': ['Comedy'],
          'url': 'http://example.com/action',
        },
        {
          'genres': ['Sussex', 'Example', 'Comedy'],
          'url': 'https://example.com/sussex',
        },
        {
          'genres': ['Sexample', 'Comedy'],
          'url': 'https://sexample.com/action',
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
  });

  group('LOW leet and script variants', () {
    test('se><ual s3></ long-s section regional SEX rejected', () {
      final bad = <Map<String, dynamic>>[
        {'genres': ['se><ual']},
        {'genres': ['s3></']},
        {'genres': ['ſex']},
        {'genres': ['§ex']},
        // Regional indicator S E X.
        {'genres': ['\u{1F1F8}\u{1F1EA}\u{1F1FD}']},
        {'type': 'se><ual'},
        {'category': 'ſexComedy'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++) _listRow('bad$i', bad[i]),
          _listRow('safe', {
            'genres': ['Action', 'Sussex'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('other-script 18 digits and CJK/Korean adult markers rejected', () {
      final bad = <Map<String, dynamic>>[
        // Arabic-Indic, Devanagari, Thai digits + 禁.
        {'genres': ['١٨禁']},
        {'genres': ['१८禁']},
        {'genres': ['๑๘禁']},
        {'genres': ['18歳以上']},
        {'genres': ['성인']},
        {'genres': ['成人']},
        {'rating': '١٨禁'},
        {'contentRating': '18歳以上'},
        {'classification': '성인'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++) _listRow('bad$i', bad[i]),
          _listRow('safe', {
            'genres': ['Action', '成長'],
          }),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });
  });

  group('LOW rating field names', () {
    test('parentalRating contentClassification cero certificate fsk '
        'recommendedAge maturityClassification rejected', () {
      final bad = <Map<String, dynamic>>[
        {'parentalRating': 'TV-MA'},
        {'parental_rating': 'X'},
        {'contentClassification': 'AO'},
        {'content_classification': '18'},
        {'cero': 'Z'},
        {'cero': 'CERO Z'},
        {'cero': 'D'},
        {'certificate': 'X'},
        {'certificate': '18'},
        {'certificate': 'R18'},
        {'fsk': 'FSK 18'},
        {'fsk': 18},
        {'fsk': '18'},
        {'recommendedAge': 18},
        {'recommendedAge': '18+'},
        {'recommended_age': 'ages 18 and up'},
        {'maturityClassification': 'Mature'},
        {'maturity_classification': 'Adult'},
      ];
      final plan = _plan({
        'myList': [
          for (var i = 0; i < bad.length; i++)
            _listRow('bad$i', {'genres': ['Action'], ...bad[i]}),
          _listRow('safe', {
            'genres': ['Action'],
            'fsk': 'FSK 6',
          }),
        ],
      });
      expect(plan.preview.adultRejected, bad.length);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });
  });

  group('LOW adult flag names and descriptor values', () {
    test('hasEroticContent sexualContentFlag explicitContentFlag '
        'containsExplicitContent adultOnlyFlag rejected', () {
      final flags = <Map<String, dynamic>>[
        {'hasEroticContent': true},
        {'has_erotic_content': 'yes'},
        {'sexualContentFlag': true},
        {'sexual_content_flag': 'on'},
        {'explicitContentFlag': true},
        {'explicit_content_flag': 1},
        {'containsExplicitContent': true},
        {'contains_explicit_content': 'enabled'},
        {'adultOnlyFlag': true},
        {'adult_only_flag': 'yes'},
      ];
      final safeFlags = <Map<String, dynamic>>[
        {'hasEroticContent': false},
        {'sexualContentFlag': false},
        {'explicitContentFlag': false},
        {'containsExplicitContent': false},
        {'adultOnlyFlag': false},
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

    test('descriptor values moderate partial pervasive intense detected '
        'rejected', () {
      final bad = <Map<String, dynamic>>[
        {'nudity': 'moderate'},
        {'sexual': 'partial'},
        {'erotic': 'pervasive'},
        {'isExplicit': 'intense'},
        {'hasNudity': 'detected'},
        {'sexualContent': 'moderate'},
        {'lewd': 'pervasive'},
        {'explicit': 'detected'},
        {'hasEroticContent': 'intense'},
        {'adultOnlyFlag': 'detected'},
        {
          'genres': {'Ecchi': 'moderate'},
        },
      ];
      final safe = <Map<String, dynamic>>[
        {'nudity': 'none'},
        {'sexual': 'absent'},
        {'erotic': 'no'},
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
    test('crafted commit reversed-x scheme leet fields flags refused',
        () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final cases = <TransferWrite>[
        const TransferWrite('my_list', 'p:kid::s::1', {
          'sourceId': 's',
          'id': '1',
          'isAdult': false,
          'rating': 'Rated X',
        }),
        const TransferWrite('my_list', 'p:kid::s::2', {
          'sourceId': 's',
          'id': '2',
          'isAdult': false,
          'classification': 'Certificate X',
        }),
        const TransferWrite('my_list', 'p:kid::s::3', {
          'sourceId': 's',
          'id': '3',
          'isAdult': false,
          'ratingCode': 'AO18',
        }),
        const TransferWrite('my_list', 'p:kid::s::4', {
          'sourceId': 's',
          'id': '4',
          'isAdult': false,
          'genres': ['HttpSexComedy'],
        }),
        const TransferWrite('my_list', 'p:kid::s::5', {
          'sourceId': 's',
          'id': '5',
          'isAdult': false,
          'url': 'http://sexcdn.example/x',
        }),
        const TransferWrite('my_list', 'p:kid::s::6', {
          'sourceId': 's',
          'id': '6',
          'isAdult': false,
          'genres': ['se><ual'],
        }),
        const TransferWrite('my_list', 'p:kid::s::7', {
          'sourceId': 's',
          'id': '7',
          'isAdult': false,
          'cero': 'Z',
        }),
        const TransferWrite('my_list', 'p:kid::s::8', {
          'sourceId': 's',
          'id': '8',
          'isAdult': false,
          'hasEroticContent': true,
        }),
        const TransferWrite('my_list', 'p:kid::s::9', {
          'sourceId': 's',
          'id': '9',
          'isAdult': false,
          'nudity': 'pervasive',
        }),
        const TransferWrite('my_list', 'p:kid::s::10', {
          'sourceId': 's',
          'id': '10',
          'isAdult': false,
          'genres': ['١٨禁'],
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
        'genres': ['Sussex', 'Young Adult'],
        'url': 'https://example.com/action',
      });
      expect(
        await TransferHiveStore().commitPlan(_crafted('f' * 64, [safe])),
        isTrue,
      );
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });

    test('crafted journal reversed-x scheme leet fields flags not restored',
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
            'rated': 'X Rating',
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
            'genres': ['HttpsmutAnime'],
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
            'certificate': 'X certificate',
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
            'adultOnlyFlag': true,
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
            'sexual': 'intense',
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
            'genres': ['성인'],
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
            'url': 'https://example.com/action',
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });
  });
}
