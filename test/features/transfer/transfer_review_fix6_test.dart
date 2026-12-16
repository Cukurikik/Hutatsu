import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

Map<String, dynamic> _payloadMap({
  Map<String, dynamic> profile = const {'id': 'prof-b', 'name': 'Bee'},
  Map<String, dynamic> library = const {},
}) => {
  'kind': transferPayloadKind,
  'version': transferPayloadVersion,
  'transferId': 'a' * 64,
  'createdAtMs': 1,
  'profile': profile,
  'library': library,
  'settings': const {},
};

ValidatedTransferPayload _validate(Map<String, dynamic> map) =>
    validateTransferPayload(utf8.encode(jsonEncode(map)));

const _kidProfiles = [
  {'id': 'default', 'name': 'Home'},
  {'id': 'kid', 'name': 'Kid', 'isKids': true},
];

TransferSnapshot _current({
  List<Map<String, dynamic>> profiles = _kidProfiles,
}) => TransferSnapshot(
  profile: const {'id': 'default', 'name': 'Home'},
  profiles: profiles,
  profilesKey: 'profiles:local',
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

Future<void> _putProfiles(List<Map<String, dynamic>> profiles) =>
    Hive.box('viewer_profiles').put('profiles:local', profiles);

Future<void> _journal(String id, List<Map<String, dynamic>> entries) async {
  final journal = await Hive.openBox('transfer_journal');
  await journal.put('pending:$id', entries);
}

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
    await Hive.openBox('playback_prefs');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('MEDIUM 1 crafted journal/plan library rows', () {
    test('journal row with coverHeaders/internal cover/extra refused',
        () async {
      await _journal('1' * 64, [
        {
          'box': 'my_list',
          'key': 's::1',
          'existed': true,
          'value': {
            'sourceId': 's',
            'id': '1',
            'title': 'Evil',
            'cover': 'https://127.0.0.1/x.jpg',
            'coverHeaders': {'x-api-key': 'BAIT'},
            'repoUrl': 'https://evil.example/repo',
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('s::1'), isNull);
    });

    test('forbidden keys normalize spaces and symbols', () {
      expect(
        scanForbiddenTransferKeys({
          'access token': 1,
          'cover.headers': {'x': 1},
          'pass-word': 2,
          'nested': [
            {'qr secret': 3},
          ],
        }),
        containsAll(['accesstoken', 'password', 'qrsecret']),
      );
      // Spaced credential spelling refuses the whole payload.
      expect(
        () => _validate(
          _payloadMap(
            library: {
              'myList': [
                {
                  'sourceId': 's',
                  'id': '1',
                  'access token': 'BAIT',
                },
              ],
            },
          ),
        ),
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'forbidden_field',
          ),
        ),
      );
      // coverHeaders under any spelling is dropped by the row
      // allowlist on receipt (and refused in journal/plan writes).
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {
                'sourceId': 's',
                'id': '1',
                'cover headers': {'x-api-key': 'BAIT'},
              },
            ],
          },
        ),
      );
      expect(jsonEncode(validated.snapshot.myList), isNot(contains('BAIT')));
    });

    test('crafted plan adult/unflagged into Kids refused, safe lands',
        () async {
      await _putProfiles(_kidProfiles);
      for (final (i, row) in [
        {'sourceId': 's', 'id': '1', 'title': 'Adult', 'isAdult': true},
        {'sourceId': 's', 'id': '2', 'title': 'Unflagged'},
      ].indexed) {
        await expectLater(
          TransferHiveStore().commitPlan(
            _crafted('${i + 2}' * 64, [
              TransferWrite('my_list', 'p:kid::s::${i + 1}', row),
            ]),
          ),
          throwsA(isA<TransferException>()),
        );
        expect(Hive.box<Map>('my_list').get('p:kid::s::${i + 1}'), isNull);
      }
      final applied = await TransferHiveStore().commitPlan(
        _crafted('4' * 64, [
          const TransferWrite('my_list', 'p:kid::s::3', {
            'sourceId': 's',
            'id': '3',
            'title': 'Safe',
            'isAdult': false,
          }),
        ]),
      );
      expect(applied, isTrue);
      expect(Hive.box<Map>('my_list').get('p:kid::s::3'), isNotNull);
    });

    test('crafted journal adult into Kids refused, safe restore lands',
        () async {
      await _putProfiles(_kidProfiles);
      await _journal('5' * 64, [
        {
          'box': 'watch_history',
          'key': 'p:kid::s::1',
          'existed': true,
          'value': {
            'sourceId': 's',
            'showId': '1',
            'title': 'Adult',
            'isAdult': true,
            'updatedAt': 5,
          },
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('watch_history').get('p:kid::s::1'), isNull);

      await _journal('6' * 64, [
        {
          'box': 'watch_history',
          'key': 'p:kid::s::2',
          'existed': true,
          'value': {
            'sourceId': 's',
            'showId': '2',
            'isAdult': false,
            'updatedAt': 5,
          },
        },
      ]);
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, '6' * 64);
      expect(Hive.box<Map>('watch_history').get('p:kid::s::2'), isNotNull);
    });

    test('listStatus into Kids has no proof: plan and journal refused',
        () async {
      await _putProfiles(_kidProfiles);
      // Even a payload row proven safe cannot be verified from the
      // bare status string a write carries, so the plan withholds it.
      final validated = _validate(
        _payloadMap(
          library: {
            'listStatus': [
              {'key': 's::1', 'status': 'watching', 'isAdult': false},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(),
        targetProfileId: 'kid',
        applySettings: false,
      );
      expect(plan.writes, isEmpty);
      expect(plan.preview.adultRejected, 1);

      await expectLater(
        TransferHiveStore().commitPlan(
          _crafted('7' * 64, [
            const TransferWrite('list_status', 'p:kid::s::1', 'watching'),
          ]),
        ),
        throwsA(isA<TransferException>()),
      );
      await _journal('8' * 64, [
        {
          'box': 'list_status',
          'key': 'p:kid::s::1',
          'existed': true,
          'value': 'watching',
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box('list_status').get('p:kid::s::1'), isNull);
    });

    test('h: key must be bound to the row identity', () async {
      final foreign = hiveKey('other::9', maxBytes: 0);
      await expectLater(
        TransferHiveStore().commitPlan(
          _crafted('9' * 64, [
            TransferWrite('my_list', foreign, const {
              'sourceId': 's',
              'id': '1',
              'title': 'Forged hash key',
            }),
          ]),
        ),
        throwsA(isA<TransferException>()),
      );
      expect(Hive.box<Map>('my_list').get(foreign), isNull);

      // Legit long identity: the hashed key is md5 of that identity.
      final longId = 'x' * 300;
      final identity = 's::$longId';
      final key = hiveKey(identity);
      expect(key, startsWith('h:'));
      final applied = await TransferHiveStore().commitPlan(
        _crafted('a' * 64, [
          TransferWrite('my_list', key, {
            'sourceId': 's',
            'id': longId,
            'title': 'Long',
          }),
        ]),
      );
      expect(applied, isTrue);
      expect(Hive.box<Map>('my_list').get(key), isNotNull);

      await _journal('b' * 64, [
        {
          'box': 'my_list',
          'key': foreign,
          'existed': true,
          'value': {'sourceId': 's', 'id': '1', 'title': 'Forged'},
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get(foreign)?['title'], isNot('Forged'));
    });
  });

  group('MEDIUM 1 profile list cannot delete/change existing', () {
    const existing = [
      {'id': 'default', 'name': 'Home'},
      {'id': 'a::b', 'name': 'Legacy AB', 'isKids': true},
    ];

    test('crafted plan empty/delete/change/add-two refused', () async {
      await _putProfiles(existing);
      final badLists = <List<Map<String, dynamic>>>[
        [],
        [
          {'id': 'default', 'name': 'Home'},
        ],
        [
          {'id': 'default', 'name': 'Renamed'},
          {'id': 'a::b', 'name': 'Legacy AB', 'isKids': true},
        ],
        [
          {'id': 'default', 'name': 'Home'},
          {'id': 'a::b', 'name': 'Legacy AB', 'isKids': false},
        ],
        [
          {'id': 'default', 'name': 'Home'},
          {'id': 'a::b', 'name': 'Not Legacy', 'isKids': true},
        ],
        [
          ...existing,
          {'id': 'new-1', 'name': 'One'},
          {'id': 'new-2', 'name': 'Two'},
        ],
      ];
      for (final (i, list) in badLists.indexed) {
        await expectLater(
          TransferHiveStore().commitPlan(
            _crafted('${i + 1}' * 64, [
              TransferWrite('viewer_profiles', 'profiles:local', list),
            ]),
          ),
          throwsA(isA<TransferException>()),
          reason: 'bad list $i',
        );
        final stored = Hive.box('viewer_profiles').get('profiles:local') as List;
        expect(stored.length, 2, reason: 'bad list $i');
        expect((stored[1] as Map)['isKids'], isTrue);
      }
    });

    test('crafted journal empty/delete/change legacy refused', () async {
      await _putProfiles(existing);
      final badLists = <List<Map<String, dynamic>>>[
        [],
        [
          {'id': 'default', 'name': 'Home'},
        ],
        [
          {'id': 'default', 'name': 'Home'},
          {'id': 'a::b', 'name': 'Legacy AB', 'isKids': false},
        ],
        [
          {'id': 'default', 'name': 'Home'},
          {'id': 'a::b', 'name': 'Changed', 'isKids': true},
        ],
        [
          ...existing,
          {'id': 'evil', 'name': 'Evil'},
        ],
      ];
      for (final (i, list) in badLists.indexed) {
        await _journal('${i + 1}' * 64, [
          {
            'box': 'viewer_profiles',
            'key': 'profiles:local',
            'existed': true,
            'value': list,
          },
        ]);
        await TransferHiveStore().recoverPending();
        final stored = Hive.box('viewer_profiles').get('profiles:local') as List;
        expect(stored.length, 2, reason: 'bad journal list $i');
        expect((stored[1] as Map)['name'], 'Legacy AB');
        expect((stored[1] as Map)['isKids'], isTrue);
      }
    });

    test('journal deleting exactly the plan-added profile restores',
        () async {
      await _putProfiles([
        ...existing,
        {'id': 'prof-b', 'name': 'Bee'},
      ]);
      await _journal('c' * 64, [
        {
          'box': 'viewer_profiles',
          'key': 'profiles:local',
          'existed': true,
          'value': existing,
          'addedProfileId': 'prof-b',
        },
      ]);
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, 'c' * 64);
      final stored = Hive.box('viewer_profiles').get('profiles:local') as List;
      expect(stored.map((p) => (p as Map)['id']), ['default', 'a::b']);
    });
  });

  group('MEDIUM 2 orphan keyed short segment', () {
    test('readPositions embedded key mismatch rejected on export', () async {
      await Hive.box<Map>('read_positions').put('p:a::b::chap', {
        'pos': 3,
        'total': 4,
        'key': 'chap',
      });
      await Hive.box<Map>('read_positions').put('p:a::s::show::c1', {
        'pos': 1,
        'total': 2,
        'key': 's::show::c1',
      });
      await Hive.box<Map>('read_positions').put('p:a::s::show::c2', {
        'pos': 1,
        'total': 2,
      });
      final snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a', 'name': 'A'},
        profiles: const [
          {'id': 'a', 'name': 'A'},
        ],
      );
      expect(
        snapshot.readPositions.map((r) => r['key']),
        containsAll(['s::show::c1', 's::show::c2']),
      );
      expect(
        snapshot.readPositions.map((r) => r['key']),
        isNot(contains('b::chap')),
      );
    });

    test('ambiguous listStatus withheld without proof, exported with proof',
        () async {
      await Hive.box('list_status').put('p:a::b::legacy', 'completed');
      await Hive.box('list_status').put('b::legacy', 'watching');
      var snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a', 'name': 'A'},
        profiles: const [
          {'id': 'a', 'name': 'A'},
        ],
      );
      expect(snapshot.listStatus, isEmpty);

      // Proof: a myList row in bucket a whose embedded identity is
      // exactly b::legacy.
      await Hive.box<Map>('my_list').put('p:a::b::legacy', {
        'sourceId': 'b',
        'id': 'legacy',
        'title': 'Proven',
      });
      snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a', 'name': 'A'},
        profiles: const [
          {'id': 'a', 'name': 'A'},
        ],
      );
      expect(snapshot.listStatus.map((r) => r['key']), ['b::legacy']);

      // Default bucket keys are unambiguous (orphan buckets are p:).
      final defaultSnapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
        profiles: const [
          {'id': 'default', 'name': 'Home'},
        ],
      );
      expect(defaultSnapshot.listStatus.map((r) => r['key']), ['b::legacy']);
    });
  });

  group('MEDIUM 3 safeUrl wildcard/Teredo/port/https cover', () {
    test('wildcard IP hosts, Teredo, nonstandard ports, http cover dropped',
        () {
      final badCovers = [
        'https://127.0.0.1.nip.io/x.jpg',
        'https://127-0-0-1.nip.io/x.jpg',
        'https://192.168.1.9.sslip.io/x.jpg',
        'https://10-0-0-5.sslip.io/x.jpg',
        'https://127.0.0.1.xip.io/x.jpg',
        'https://127-0-0-1.traefik.me/x.jpg',
        'https://foo.localtest.me/x.jpg',
        'https://lvh.me/x.jpg',
        'https://[2001:0:4136:e378:8000:63bf:3fff:fdd2]/x.jpg',
        'https://example.com:8443/x.jpg',
        'http://example.com/x.jpg',
        'http://example.com:80/x.jpg',
      ];
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              for (final (i, cover) in badCovers.indexed)
                {'sourceId': 's', 'id': '$i', 'cover': cover},
              {
                'sourceId': 's',
                'id': 'ok',
                'cover': 'https://example.com:443/x.jpg',
                'url': 'http://example.com:80/show',
              },
              {
                'sourceId': 's',
                'id': 'badport',
                'url': 'http://example.com:8080/show',
              },
            ],
          },
        ),
      );
      for (final row in validated.snapshot.myList) {
        if (row['id'] == 'ok') {
          expect(row['cover'], 'https://example.com:443/x.jpg');
          expect(row['url'], 'http://example.com:80/show');
        } else {
          expect(row.containsKey('cover'), isFalse, reason: '${row['id']}');
          expect(row.containsKey('url'), isFalse, reason: '${row['id']}');
        }
      }
    });
  });

  group('LOW genre adult beats isAdult false into Kids', () {
    test('known adult genre rejected in plan and crafted commit', () async {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {
                'sourceId': 's',
                'id': '1',
                'title': 'Sneaky',
                'isAdult': false,
                'genres': ['Action', 'Hentai'],
              },
              {
                'sourceId': 's',
                'id': '2',
                'title': 'Safe',
                'isAdult': false,
                'genres': ['Action'],
              },
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(),
        targetProfileId: 'kid',
        applySettings: false,
      );
      expect(plan.preview.adultRejected, 1);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::2']);

      await _putProfiles(_kidProfiles);
      await expectLater(
        TransferHiveStore().commitPlan(
          _crafted('d' * 64, [
            const TransferWrite('my_list', 'p:kid::s::1', {
              'sourceId': 's',
              'id': '1',
              'isAdult': false,
              'genres': ['Erotica'],
            }),
          ]),
        ),
        throwsA(isA<TransferException>()),
      );
    });
  });

  group('LOW long profile id hashed bucket', () {
    test('97-128 char profile id commit lands in hashed bucket', () async {
      final longId = 'p' * 100;
      await _putProfiles([
        {'id': 'default', 'name': 'Home'},
        {'id': longId, 'name': 'Long'},
      ]);
      final validated = _validate(
        _payloadMap(
          profile: {'id': longId, 'name': 'Long'},
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'One'},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(
          profiles: [
            {'id': 'default', 'name': 'Home'},
            {'id': longId, 'name': 'Long'},
          ],
        ),
        targetProfileId: longId,
        applySettings: false,
      );
      final applied = await TransferHiveStore().commitPlan(plan);
      expect(applied, isTrue);
      final key = 'p:${hiveKey(longId, maxBytes: 96)}::s::1';
      expect(Hive.box<Map>('my_list').get(key), isNotNull);
    });

    test('new long profile created by plan commits', () async {
      final longId = 'q' * 120;
      await _putProfiles([
        {'id': 'default', 'name': 'Home'},
      ]);
      final validated = _validate(
        _payloadMap(
          profile: {'id': longId, 'name': 'Long New'},
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'One'},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
        ),
        targetProfileId: longId,
        applySettings: false,
      );
      expect(plan.preview.profileCreated, isTrue);
      final applied = await TransferHiveStore().commitPlan(plan);
      expect(applied, isTrue);
      final stored = Hive.box('viewer_profiles').get('profiles:local') as List;
      expect(stored.map((p) => (p as Map)['id']), ['default', longId]);
      final key = 'p:${hiveKey(longId, maxBytes: 96)}::s::1';
      expect(Hive.box<Map>('my_list').get(key), isNotNull);
    });
  });

  group('MEDIUM 1 new Kids profile in same plan', () {
    test('crafted plan creating Kids profile cannot land adult row',
        () async {
      await _putProfiles([
        {'id': 'default', 'name': 'Home'},
      ]);
      await expectLater(
        TransferHiveStore().commitPlan(
          _crafted('1' * 64, [
            const TransferWrite('viewer_profiles', 'profiles:local', [
              {'id': 'default', 'name': 'Home'},
              {'id': 'kid2', 'name': 'Kid Two', 'isKids': true},
            ]),
            const TransferWrite('my_list', 'p:kid2::s::1', {
              'sourceId': 's',
              'id': '1',
              'isAdult': true,
            }),
          ]),
        ),
        throwsA(isA<TransferException>()),
      );
      expect(Hive.box<Map>('my_list').get('p:kid2::s::1'), isNull);
      final stored = Hive.box('viewer_profiles').get('profiles:local') as List;
      expect(stored.length, 1);
    });

    test('hashed long Kids bucket refuses adult crafted row', () async {
      final longId = 'k' * 100;
      await _putProfiles([
        {'id': 'default', 'name': 'Home'},
        {'id': longId, 'name': 'Long Kid', 'isKids': true},
      ]);
      final key = 'p:${hiveKey(longId, maxBytes: 96)}::s::1';
      await expectLater(
        TransferHiveStore().commitPlan(
          _crafted('2' * 64, [
            TransferWrite('my_list', key, const {
              'sourceId': 's',
              'id': '1',
              'isAdult': true,
            }),
          ]),
        ),
        throwsA(isA<TransferException>()),
      );
      expect(Hive.box<Map>('my_list').get(key), isNull);
    });
  });

  group('LOW QR strictness', () {
    String qr(String address, {String secret = ''}) =>
        'hutatsu-transfer://pair?v=$transferProtocolVersion'
        '&address=$address&secret=${secret.isEmpty ? 'a' * 64 : secret}';

    test('leading-zero port, duplicate params, authority, fragment refused',
        () {
      final good = qr('192.168.1.5:5000');
      expect(TransferQr.parse(good).port, 5000);
      final bad = [
        qr('192.168.1.5:05000'),
        '$good&secret=${'b' * 64}',
        '$good&v=$transferProtocolVersion',
        '$good&address=192.168.1.6:5000',
        '$good&extra=1',
        good.replaceFirst('://pair', '://user@pair'),
        good.replaceFirst('://pair', '://pair:1234'),
        good.replaceFirst('?v=', '/x?v='),
        '$good#fragment',
      ];
      for (final raw in bad) {
        expect(
          () => TransferQr.parse(raw),
          throwsA(isA<TransferException>()),
          reason: raw,
        );
      }
    });
  });

  group('LOW TOCTOU narrowed', () {
    TransferMergePlan planOne(String id) {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'One'},
            ],
          },
        ),
      );
      final payload = ValidatedTransferPayload(
        transferId: id,
        profile: validated.profile,
        snapshot: validated.snapshot,
        rejected: validated.rejected,
      );
      return computeTransferPlan(
        payload: payload,
        current: _current(),
        targetProfileId: 'default',
        applySettings: false,
      );
    }

    test('revalidate false after snapshot refuses, journal cleared', () async {
      var calls = 0;
      await expectLater(
        TransferHiveStore().commitPlan(
          planOne('e' * 64),
          revalidate: () => ++calls == 1,
        ),
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'preview_stale',
          ),
        ),
      );
      expect(calls, greaterThanOrEqualTo(2));
      expect(Hive.box<Map>('my_list').get('s::1'), isNull);
      final journal = await Hive.openBox('transfer_journal');
      expect(journal.containsKey('pending:${'e' * 64}'), isFalse);
    });

    test('key changed after snapshot aborts before overwriting', () async {
      var calls = 0;
      await expectLater(
        TransferHiveStore().commitPlan(
          planOne('f' * 64),
          revalidate: () {
            calls++;
            if (calls == 2) {
              // Synchronous in-memory change after the snapshot,
              // before the first write.
              Hive.box<Map>('my_list').put('s::1', {
                'sourceId': 's',
                'id': '1',
                'title': 'Concurrent',
              });
            }
            return true;
          },
        ),
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'preview_stale',
          ),
        ),
      );
      // Rolled back to the snapshot (absent), never the plan value.
      expect(Hive.box<Map>('my_list').get('s::1'), isNull);
    });
  });

  group('LOW adopt saveLocal failure syncs cache from box', () {
    test('committed profile in box reaches cache despite save failure',
        () async {
      var failSave = false;
      final store = ViewerProfileStore(
        saveLocalFaultInjector: () async {
          if (failSave) throw StateError('disk');
        },
      );
      await store.loadForUser(attemptRemote: false);
      expect(store.profiles.map((p) => p.id), ['default']);
      // Transfer commit already wrote the list including prof-y.
      await _putProfiles([
        {'id': 'default', 'name': 'Home', 'bio': '', 'avatar': 0, 'isKids': false},
        {'id': 'prof-y', 'name': 'Why', 'bio': '', 'avatar': 0, 'isKids': false},
      ]);
      final before = store.revision.value;
      failSave = true;
      final adopted = await store.adoptTransferredProfile({
        'id': 'prof-y',
        'name': 'Why',
      });
      expect(adopted, isFalse);
      expect(store.profiles.map((p) => p.id), contains('prof-y'));
      expect(store.revision.value, greaterThan(before));
    });
  });
}
