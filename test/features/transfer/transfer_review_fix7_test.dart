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

  group('MEDIUM genre gate raw row before truncation/cleaning', () {
    test('genre past position 32 and padded past 64 still rejected', () {
      final plan = _plan({
        'myList': [
          {
            'sourceId': 's',
            'id': 'late',
            'title': 'Late',
            'isAdult': false,
            'genres': [
              for (var i = 0; i < 32; i++) 'Genre$i',
              'Hentai',
            ],
          },
          {
            'sourceId': 's',
            'id': 'padded',
            'title': 'Padded',
            'isAdult': false,
            'genres': ['${' ' * 70}Hentai${' ' * 70}'],
          },
          {
            'sourceId': 's',
            'id': 'safe',
            'title': 'Safe',
            'isAdult': false,
            'genres': ['Young Adult', 'Action'],
            'type': 'TV',
          },
        ],
      });
      expect(plan.preview.adultRejected, 2);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::safe']);
    });

    test('long category and type markers rejected in every collection', () {
      final plan = _plan({
        'history': [
          {
            'sourceId': 's',
            'showId': 'h1',
            'showTitle': 'LongCat',
            'isAdult': false,
            'category': '${' ' * 70}Hentai',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'h2',
            'showTitle': 'CompoundCat',
            'isAdult': false,
            'category': 'Adult Animation',
            'updatedAt': 5,
          },
          {
            'sourceId': 's',
            'showId': 'h3',
            'showTitle': 'SafeHist',
            'isAdult': false,
            'category': 'Anime',
            'updatedAt': 5,
          },
        ],
        'readHistory': [
          {
            'sourceId': 's',
            'showId': 'r1',
            'title': 'Typed',
            'isAdult': false,
            'type': 'HENTAI_MANGA',
            'updatedMs': 5,
          },
        ],
        'myList': [
          {
            'sourceId': 's',
            'id': 'm1',
            'title': 'TypedList',
            'isAdult': false,
            'type': 'hentai',
          },
          {
            'sourceId': 's',
            'id': 'm2',
            'title': 'StatusMark',
            'isAdult': false,
            'status': 'nsfw',
          },
          {
            'sourceId': 's',
            'id': 'm3',
            'title': 'SavedMark',
            'isAdult': false,
            'savedFrom': 'Hentai Source',
          },
          {
            'sourceId': 's',
            'id': 'm4',
            'title': 'BadgeMark',
            'isAdult': false,
            'dubBadge': '18+',
          },
          {
            'sourceId': 'hentai-source',
            'id': 'm5',
            'title': 'SourceMark',
            'isAdult': false,
          },
          {
            'sourceId': 's',
            'id': 'm6',
            'title': 'RawNsfw',
            'isAdult': false,
            'nsfw': true,
          },
          {
            'sourceId': 's',
            'id': 'm7',
            'title': 'RawRating',
            'isAdult': false,
            'contentRating': '18+',
          },
        ],
      });
      expect(plan.preview.adultRejected, 10);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::h3']);
    });

    test('marker evidence survives cleaning for a non-Kids target', () {
      final plan = _plan(
        {
          'myList': [
            {
              'sourceId': 's',
              'id': 'late',
              'title': 'Late',
              'isAdult': false,
              'genres': [
                for (var i = 0; i < 32; i++) 'Genre$i',
                'Hentai',
              ],
            },
          ],
        },
        target: 'default',
      );
      expect(plan.preview.adultRejected, 0);
      expect(plan.writes, hasLength(1));
      final value = plan.writes.single.value as Map;
      expect(value['isAdult'], isTrue);
    });

    test('crafted commit raw markers into Kids refused', () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final cases = <TransferWrite>[
        const TransferWrite('my_list', 'p:kid::s::1', {
          'sourceId': 's',
          'id': '1',
          'isAdult': false,
          'type': 'HENTAI_MANGA',
        }),
        TransferWrite('my_list', 'p:kid::s::2', {
          'sourceId': 's',
          'id': '2',
          'isAdult': false,
          'genres': [for (var i = 0; i < 32; i++) 'Genre$i', 'Hentai'],
        }),
        TransferWrite('my_list', 'p:kid::s::3', {
          'sourceId': 's',
          'id': '3',
          'isAdult': false,
          'genres': ['${' ' * 70}Erotica'],
        }),
        TransferWrite('watch_history', 'p:kid::s::4', {
          'sourceId': 's',
          'showId': '4',
          'isAdult': false,
          'category': '${' ' * 70}Hentai',
        }),
        const TransferWrite('read_history', 'p:kid::s::5', {
          'sourceId': 's',
          'showId': '5',
          'isAdult': false,
          'type': 'nsfw',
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
    });

    test('crafted journal raw markers into Kids not restored', () async {
      await Hive.box('viewer_profiles').put('profiles:local', _kidProfiles);
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'b' * 64}', [
        {
          'box': 'my_list',
          'key': 'p:kid::s::1',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '1',
            'isAdult': false,
            'type': 'hentai',
          },
        },
        {
          'box': 'watch_history',
          'key': 'p:kid::s::2',
          'existed': true,
          'value': {
            'sourceId': 's',
            'showId': '2',
            'isAdult': false,
            'category': '${' ' * 70}Hentai',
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
            'genres': [for (var i = 0; i < 32; i++) 'Genre$i', 'Hentai'],
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('p:kid::s::1'), isNull);
      expect(Hive.box<Map>('watch_history').get('p:kid::s::2'), isNull);
      expect(Hive.box<Map>('my_list').get('p:kid::s::3'), isNull);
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
            'genres': ['Action'],
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('p:kid::s::safe'), isNotNull);
    });
  });

  group('LOW internal quad embedded anywhere in hostname', () {
    test('dotted/dashed internal quad at any position dropped', () {
      const badHosts = [
        'evil.127.0.0.1.example.com',
        'a.b.192.168.1.9.example.com',
        'cdn.10.0.0.5.example.com',
        'foo.0177.0.0.1.example.com',
        'foo.0x7f.0.0.1.example.com',
        'x-127-0-0-1.example.com',
        '127-0-0-1-x.example.com',
        'img.172-16-0-9.example.com',
        '2130706433.example.com',
        'x.3232235521.example.com',
        '0x7f000001.example.com',
      ];
      const goodHosts = [
        'cdn.example.com',
        '8.8.8.8.example.com',
        'v1.2.3.4.example.com',
        '12345678.example.com',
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
