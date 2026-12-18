import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';

Map<String, dynamic> _profile([String id = 'prof-b', String name = 'Bee']) => {
  'id': id,
  'name': name,
  'bio': '',
  'avatar': 1,
  'isKids': false,
};

TransferSnapshot _snapshot({
  List<Map<String, dynamic>> myList = const [],
  List<Map<String, dynamic>> history = const [],
  List<Map<String, dynamic>> readHistory = const [],
  List<Map<String, dynamic>> readPositions = const [],
  List<Map<String, dynamic>> listStatus = const [],
  Map<String, Map<String, dynamic>> settings = const {},
  List<Map<String, dynamic>> profiles = const [],
  String profilesKey = '',
  Map<String, dynamic>? profile,
}) => TransferSnapshot(
  profile: profile ?? _profile(),
  myList: myList,
  history: history,
  readHistory: readHistory,
  readPositions: readPositions,
  listStatus: listStatus,
  settings: settings,
  profiles: profiles,
  profilesKey: profilesKey,
);

ValidatedTransferPayload _validated(TransferSnapshot snapshot) =>
    validateTransferPayload(
      utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: snapshot,
            transferId: 'a' * 64,
            createdAtMs: 1,
          ),
        ),
      ),
    );

void main() {
  group('payload build: no credentials (D1-D3, G1)', () {
    test('D1 bait credentials never reach payload bytes', () {
      final payload = buildTransferPayload(
        snapshot: _snapshot(
          profile: {
            ..._profile(),
            'pin': 'BAIT-PIN-1234',
            'pin_hash': 'BAIT-HASH',
            'recovery_code': 'BAIT-RECOVERY',
          },
          myList: [
            {
              'sourceId': 'src',
              'id': '1',
              'title': 'Show',
              'access_token': 'BAIT-TOKEN',
              'cookie': 'BAIT-COOKIE',
              'headers': {'Authorization': 'Bearer BAIT'},
            },
          ],
          settings: {
            'privacy_prefs': {'incognito': false},
            'source_domain_overrides': {'src': 'evil.example'},
            'playback_prefs': {
              'autoplayNext': true,
              'dns': 'BAIT-DNS',
              'externalPlayerPackage': 'com.evil',
            },
            'discord': {'token': 'BAIT-DISCORD'},
            'auth_cache': {'session': 'BAIT-SESSION'},
          },
        ),
        transferId: 'a' * 64,
        createdAtMs: 1,
      );
      final bytes = jsonEncode(payload);
      for (final bait in [
        'BAIT-PIN-1234',
        'BAIT-HASH',
        'BAIT-RECOVERY',
        'BAIT-TOKEN',
        'BAIT-COOKIE',
        'BAIT-DNS',
        'BAIT-DISCORD',
        'BAIT-SESSION',
        'evil.example',
        'com.evil',
      ]) {
        expect(bytes.contains(bait), isFalse, reason: bait);
      }
      expect(scanForbiddenTransferKeys(payload), isEmpty);
      expect(bytes.contains('autoplayNext'), isTrue);
    });

    test('D3 no sources bundle or repo URLs in payload', () {
      final payload = buildTransferPayload(
        snapshot: _snapshot(),
        transferId: 'a' * 64,
        createdAtMs: 1,
      );
      expect(payload.containsKey('sources'), isFalse);
      expect(payload.containsKey('bundles'), isFalse);
      expect(jsonEncode(payload).contains('repo'), isFalse);
    });

    test('G1 rows of other profiles are filtered at build', () {
      final payload = buildTransferPayload(
        snapshot: _snapshot(
          myList: [
            {'sourceId': 's', 'id': '1', 'title': 'Mine', 'profileId': 'prof-b'},
            {
              'sourceId': 's',
              'id': '2',
              'title': 'MARKER-OTHER-PROFILE',
              'profileId': 'prof-a',
            },
          ],
        ),
        transferId: 'a' * 64,
        createdAtMs: 1,
      );
      expect(jsonEncode(payload).contains('MARKER-OTHER-PROFILE'), isFalse);
    });

    test('profile PIN fields are not in the allowlist', () {
      expect(transferProfileFields.contains('pin'), isFalse);
      expect(transferProfileFields.contains('pinHash'), isFalse);
      expect(transferSettingsAllowlist.containsKey('privacy_prefs'), isFalse);
      expect(
        transferSettingsAllowlist.containsKey('source_domain_overrides'),
        isFalse,
      );
      expect(transferSettingsAllowlist.containsKey('viewer_profiles'), isFalse);
    });
  });

  group('releaseYear allowlist (Koleksi Cerdas v2)', () {
    Map<String, dynamic> row(Object? year) => {
      'sourceId': 'src',
      'id': '1',
      'title': 'Show',
      'releaseYear': year,
    };

    test('valid integer year moves', () {
      final v = _validated(_snapshot(myList: [row(2020)]));
      expect(v.snapshot.myList.single['releaseYear'], 2020);
      expect(transferRowAllowlist['myList'], contains('releaseYear'));
    });

    test('out-of-range / fractional / string years drop, never clamp', () {
      for (final bad in [1899, 2101, 1800, 2020.5, '2020', true, null]) {
        final v = _validated(_snapshot(myList: [row(bad)]));
        expect(
          v.snapshot.myList.single.containsKey('releaseYear'),
          isFalse,
          reason: '$bad',
        );
      }
      for (final good in [1900, 2100, 2020.0]) {
        final v = _validated(_snapshot(myList: [row(good)]));
        expect(v.snapshot.myList.single['releaseYear'], good.toInt());
      }
    });
  });

  group('receiver validation (C1, C3, C5, C8, G2)', () {
    List<int> raw(Map<String, dynamic> map) => utf8.encode(jsonEncode(map));

    Map<String, dynamic> base() => buildTransferPayload(
      snapshot: _snapshot(),
      transferId: 'a' * 64,
      createdAtMs: 1,
    );

    test('C1 corrupt JSON and non-object refused whole', () {
      expect(
        () => validateTransferPayload(utf8.encode('{nope')),
        throwsA(isA<TransferException>()),
      );
      expect(
        () => validateTransferPayload(utf8.encode('[1,2]')),
        throwsA(isA<TransferException>()),
      );
      expect(
        () => validateTransferPayload(const [0xff, 0xfe]),
        throwsA(isA<TransferException>()),
      );
    });

    test('C5 newer, older, and missing versions refused whole', () {
      for (final version in [2, 0, 'one', null]) {
        final map = base()..['version'] = version;
        expect(
          () => validateTransferPayload(raw(map)),
          throwsA(
            isA<TransferException>().having(
              (e) => e.code,
              'code',
              'bad_version',
            ),
          ),
          reason: '$version',
        );
      }
    });

    test('sources bundle in crafted payload refused whole', () {
      final map = base()..['sources'] = {'repos': []};
      expect(
        () => validateTransferPayload(raw(map)),
        throwsA(isA<TransferException>()),
      );
    });

    test('forbidden field in crafted payload refused whole', () {
      final map = base();
      (map['library'] as Map)['myList'] = [
        {'sourceId': 's', 'id': '1', 'refresh_token': 'x'},
      ];
      expect(
        () => validateTransferPayload(raw(map)),
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'forbidden_field',
          ),
        ),
      );
    });

    test('G2 other-profile rows dropped and counted by receiver', () {
      final map = base();
      (map['library'] as Map)['myList'] = [
        {'sourceId': 's', 'id': '1', 'title': 'Mine'},
        {'sourceId': 's', 'id': '2', 'title': 'Other', 'profileId': 'prof-a'},
        {'key': 'p:prof-a::s::3', 'sourceId': 's', 'id': '3'},
      ];
      final validated = validateTransferPayload(raw(map));
      expect(validated.snapshot.myList.length, 1);
      expect(validated.rejected, 2);
    });

    test('D2 dangerous settings dropped and counted by receiver', () {
      final map = base();
      map['settings'] = {
        'privacy_prefs': {'incognito': false},
        'playback_prefs': {'autoplayNext': false, 'dns': '1.2.3.4'},
        'theme_prefs': {'accent': 123},
      };
      final validated = validateTransferPayload(raw(map));
      expect(validated.snapshot.settings.containsKey('privacy_prefs'), isFalse);
      expect(
        validated.snapshot.settings['playback_prefs'],
        {'autoplayNext': false},
      );
      expect(validated.rejected, 2);
    });

    test('C8 dangerous URL schemes stripped from rows', () {
      final map = base();
      (map['library'] as Map)['myList'] = [
        {'sourceId': 's', 'id': '1', 'url': 'javascript:alert(1)'},
        {'sourceId': 's', 'id': '2', 'url': 'file:///etc/passwd'},
        {'sourceId': 's', 'id': '3', 'url': 'https://example.com/x'},
      ];
      final validated = validateTransferPayload(raw(map));
      expect(validated.snapshot.myList[0].containsKey('url'), isFalse);
      expect(validated.snapshot.myList[1].containsKey('url'), isFalse);
      expect(validated.snapshot.myList[2]['url'], 'https://example.com/x');
    });

    test('C3 oversize string and deep nesting refused', () {
      final long = base();
      (long['library'] as Map)['myList'] = [
        {'sourceId': 's', 'id': '1', 'title': 'x' * 20000},
      ];
      expect(
        () => validateTransferPayload(raw(long)),
        throwsA(isA<TransferException>()),
      );
      Object nested = 'leaf';
      for (var i = 0; i < 20; i++) {
        nested = {'a': nested};
      }
      final deep = base();
      (deep['library'] as Map)['myList'] = [
        {'sourceId': 's', 'id': '1', 'meta': nested},
      ];
      expect(
        () => validateTransferPayload(raw(deep)),
        throwsA(isA<TransferException>()),
      );
    });

    test('C9 empty payload validates as empty', () {
      final validated = _validated(_snapshot());
      expect(validated.snapshot.myList, isEmpty);
      expect(validated.rejected, 0);
    });
  });

  group('merge plan preview (E1-E10)', () {
    test('E1 identical row counts existing, no write', () {
      final row = {'sourceId': 's', 'id': '1', 'title': 'A'};
      final plan = computeTransferPlan(
        payload: _validated(_snapshot(myList: [row])),
        current: _snapshot(myList: [Map.of(row)]),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.existingRows, 1);
      expect(plan.preview.newRows, 0);
      expect(plan.writes, isEmpty);
    });

    test('E2 history newer wins, older and tie keep receiver', () {
      Map<String, dynamic> hist(int ts, int pos) => {
        'sourceId': 's',
        'showId': '1',
        'updatedAt': ts,
        'positionMs': pos,
      };
      final newer = computeTransferPlan(
        payload: _validated(_snapshot(history: [hist(200, 9)])),
        current: _snapshot(history: [hist(100, 1)]),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(newer.preview.updatedRows, 1);
      expect((newer.writes.single.value as Map)['positionMs'], 9);
      final older = computeTransferPlan(
        payload: _validated(_snapshot(history: [hist(50, 9)])),
        current: _snapshot(history: [hist(100, 1)]),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(older.preview.updatedRows, 0);
      expect(older.writes, isEmpty);
      final tie = computeTransferPlan(
        payload: _validated(_snapshot(history: [hist(100, 9)])),
        current: _snapshot(history: [hist(100, 1)]),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(tie.preview.updatedRows, 0);
    });

    test('E3 My List conflict keeps receiver and says so', () {
      final plan = computeTransferPlan(
        payload: _validated(
          _snapshot(
            myList: [
              {'sourceId': 's', 'id': '1', 'title': 'Sender title'},
            ],
          ),
        ),
        current: _snapshot(
          myList: [
            {'sourceId': 's', 'id': '1', 'title': 'Receiver title'},
          ],
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.existingRows, 1);
      expect(plan.preview.conflicts, 1);
      expect(plan.writes, isEmpty);
    });

    test('E4 nav tab order: receiver order wins, new tabs append', () {
      final plan = computeTransferPlan(
        payload: _validated(
          _snapshot(
            settings: {
              'nav_prefs': {
                'tabs': ['myList', 'home', 'search'],
              },
            },
          ),
        ),
        current: _snapshot(
          settings: {
            'nav_prefs': {
              'tabs': ['home', 'myList'],
            },
          },
        ),
        targetProfileId: 'prof-b',
        applySettings: true,
      );
      final write = plan.writes.singleWhere((w) => w.box == 'nav_prefs');
      expect(write.value, ['home', 'myList', 'search']);
    });

    test('E5 identity-less rows are rejected, never merged', () {
      // Crafted payload: the sender build drops such rows, so the
      // receiver-side rejection is exercised with raw bytes.
      final map = buildTransferPayload(
        snapshot: _snapshot(),
        transferId: 'a' * 64,
        createdAtMs: 1,
      );
      (map['library'] as Map)['myList'] = [
        {'title': 'No identity'},
        {'sourceId': '', 'id': '1'},
      ];
      final plan = computeTransferPlan(
        payload: validateTransferPayload(utf8.encode(jsonEncode(map))),
        current: _snapshot(),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.rejected, 2);
      expect(plan.writes, isEmpty);
    });

    test('E6 same id from different sources stays separate', () {
      final plan = computeTransferPlan(
        payload: _validated(
          _snapshot(
            myList: [
              {'sourceId': 'a', 'id': '1', 'title': 'A'},
              {'sourceId': 'b', 'id': '1', 'title': 'B'},
            ],
          ),
        ),
        current: _snapshot(),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.newRows, 2);
      expect(plan.writes.map((w) => w.key).toSet().length, 2);
    });

    test('C7 duplicate rows in payload dedupe deterministically', () {
      final plan = computeTransferPlan(
        payload: _validated(
          _snapshot(
            history: [
              {'sourceId': 's', 'showId': '1', 'updatedAt': 100, 'positionMs': 1},
              {'sourceId': 's', 'showId': '1', 'updatedAt': 300, 'positionMs': 3},
              {'sourceId': 's', 'showId': '1', 'updatedAt': 200, 'positionMs': 2},
            ],
          ),
        ),
        current: _snapshot(),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.newRows, 1);
      expect(plan.preview.conflicts, 2);
      expect((plan.writes.single.value as Map)['positionMs'], 3);
    });

    test('E7 preview is pure: inputs unmutated', () {
      final incoming = _snapshot(
        myList: [
          {'sourceId': 's', 'id': '1', 'title': 'A'},
        ],
        settings: {
          'theme_prefs': {'accent': 5},
        },
      );
      final current = _snapshot(
        myList: [
          {'sourceId': 's', 'id': '2', 'title': 'B'},
        ],
      );
      final beforeIncoming = jsonEncode(incoming.myList);
      final beforeCurrent = jsonEncode(current.myList);
      computeTransferPlan(
        payload: _validated(incoming),
        current: current,
        targetProfileId: 'prof-b',
        applySettings: true,
      );
      expect(jsonEncode(incoming.myList), beforeIncoming);
      expect(jsonEncode(current.myList), beforeCurrent);
    });

    test('E8 plan hash stable for same inputs, counts match writes', () {
      TransferMergePlan make() => computeTransferPlan(
        payload: _validated(
          _snapshot(
            myList: [
              {'sourceId': 's', 'id': '1'},
              {'sourceId': 's', 'id': '2'},
            ],
            history: [
              {'sourceId': 's', 'showId': '9', 'updatedAt': 5},
            ],
          ),
        ),
        current: _snapshot(
          myList: [
            {'sourceId': 's', 'id': '2'},
          ],
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      final a = make();
      final b = make();
      expect(a.planHash, b.planHash);
      expect(a.preview.newRows, 2);
      expect(a.preview.existingRows, 1);
      expect(a.writes.length, a.preview.newRows + a.preview.updatedRows);
    });

    test('E9 union: receiver-only rows are never deleted', () {
      final plan = computeTransferPlan(
        payload: _validated(_snapshot()),
        current: _snapshot(
          myList: [
            {'sourceId': 's', 'id': 'keep-me'},
          ],
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.writes, isEmpty);
      expect(plan.preview.isEmpty, isTrue);
    });

    test('E10 same payload against merged state is a no-op', () {
      final rows = [
        {'sourceId': 's', 'id': '1', 'title': 'A'},
      ];
      final plan = computeTransferPlan(
        payload: _validated(_snapshot(myList: rows)),
        current: _snapshot(myList: rows),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.newRows, 0);
      expect(plan.writes, isEmpty);
    });

    test('settings counted but only written on explicit opt-in', () {
      final payload = _validated(
        _snapshot(
          settings: {
            'theme_prefs': {'accent': 42},
          },
        ),
      );
      final without = computeTransferPlan(
        payload: payload,
        current: _snapshot(),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(without.preview.settingsChanged, 1);
      expect(without.writes, isEmpty);
      final withOptIn = computeTransferPlan(
        payload: payload,
        current: _snapshot(),
        targetProfileId: 'prof-b',
        applySettings: true,
      );
      expect(withOptIn.writes.single.box, 'theme_prefs');
    });

    test('rows land scoped to the chosen target profile', () {
      final plan = computeTransferPlan(
        payload: _validated(
          _snapshot(
            myList: [
              {'sourceId': 's', 'id': '1'},
            ],
          ),
        ),
        current: _snapshot(),
        targetProfileId: 'prof-target',
        applySettings: false,
      );
      expect(plan.writes.single.key, startsWith('p:prof-target::'));
      final defaultPlan = computeTransferPlan(
        payload: _validated(
          _snapshot(
            myList: [
              {'sourceId': 's', 'id': '1'},
            ],
          ),
        ),
        current: _snapshot(),
        targetProfileId: 'default',
        applySettings: false,
      );
      expect(defaultPlan.writes.single.key, 's::1');
    });

    test('new profile created without PIN; existing never overwritten', () {
      final created = computeTransferPlan(
        payload: _validated(_snapshot()),
        current: _snapshot(
          profiles: [_profile('default', 'Home')],
          profilesKey: 'profiles:local',
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(created.preview.profileCreated, isTrue);
      final written = created.writes.single.value as List;
      expect(written.length, 2);
      expect(jsonEncode(written).contains('pin'), isFalse);

      final conflict = computeTransferPlan(
        payload: _validated(_snapshot()),
        current: _snapshot(
          profiles: [_profile('prof-b', 'Different name')],
          profilesKey: 'profiles:local',
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(conflict.preview.profileCreated, isFalse);
      expect(conflict.preview.profileConflict, isTrue);
      expect(conflict.writes, isEmpty);
    });

    test('kids flag difference is a stated profile conflict', () {
      final plan = computeTransferPlan(
        payload: _validated(
          _snapshot(profile: {..._profile(), 'isKids': true}),
        ),
        current: _snapshot(
          profiles: [_profile()],
          profilesKey: 'profiles:local',
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.profileConflict, isTrue);
    });
  });

  group('12 languages (I1)', () {
    test('every transfer key exists in all 12 ARB files', () {
      const locales = [
        'ar', 'de', 'en', 'es', 'fr', 'id', 'it', 'ja', 'pt', 'tr', 'zh',
        'zh_TW',
      ];
      final en = jsonDecode(
        File('lib/l10n/app_en.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final transferKeys = en.keys
          .where((k) => k.startsWith('transfer') && !k.startsWith('@'))
          .toList();
      expect(transferKeys.length, greaterThanOrEqualTo(30));
      for (final locale in locales) {
        final arb = jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>;
        for (final key in transferKeys) {
          expect(arb.containsKey(key), isTrue, reason: '$locale missing $key');
          // Placeholders must match English exactly.
          final enPlaceholders = RegExp(
            r'\{(\w+)\}',
          ).allMatches(en[key] as String).map((m) => m.group(1)).toSet();
          final placeholders = RegExp(
            r'\{(\w+)\}',
          ).allMatches(arb[key] as String).map((m) => m.group(1)).toSet();
          expect(placeholders, enPlaceholders, reason: '$locale $key');
        }
      }
    });
  });
}
