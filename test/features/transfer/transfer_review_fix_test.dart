import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_session.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

const _baits = [
  'BAIT-ANILIST',
  'BAIT-AUTH',
  'BAIT-JWT',
  'BAIT-CREDS',
  'BAIT-SECRETKEY',
  'BAIT-TRACKER',
  'BAIT-XAPIKEY',
  'BAIT-REPO',
  'BAIT-STREAM',
];

Map<String, dynamic> _baitRow(Map<String, dynamic> base) => {
  ...base,
  'anilistToken': 'BAIT-ANILIST',
  'authToken': 'BAIT-AUTH',
  'jwt': 'BAIT-JWT',
  'credentials': {'user': 'BAIT-CREDS'},
  'secretKey': 'BAIT-SECRETKEY',
  'tracker_token': 'BAIT-TRACKER',
  'headers': {'x-api-key': 'BAIT-XAPIKEY'},
  'coverHeaders': {'x-api-key': 'BAIT-XAPIKEY'},
  'repoUrl': 'https://BAIT-REPO.example/repo.json',
  'streamUrl': 'file:///BAIT-STREAM',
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
  Map<String, dynamic> profile = const {'id': 'prof-b', 'name': 'Bee'},
}) => TransferSnapshot(
  profile: profile,
  myList: myList,
  history: history,
  readHistory: readHistory,
  readPositions: readPositions,
  listStatus: listStatus,
  settings: settings,
  profiles: profiles,
  profilesKey: profilesKey,
);

void main() {
  group('H2 row field allowlist (build + receiver + writes)', () {
    test('bait fields are zero bytes in built payload, every collection', () {
      final payload = buildTransferPayload(
        snapshot: _snapshot(
          myList: [
            _baitRow({'sourceId': 's', 'id': '1', 'title': 'Show'}),
          ],
          history: [
            _baitRow({'sourceId': 's', 'showId': '1', 'updatedAt': 5}),
          ],
          readHistory: [
            _baitRow({'sourceId': 's', 'showId': '1', 'updatedMs': 5}),
          ],
          readPositions: [
            _baitRow({'key': 's::1::c1', 'pos': 1, 'total': 9}),
          ],
          listStatus: [
            _baitRow({'key': 's::1', 'status': 'watching'}),
          ],
        ),
        transferId: 'a' * 64,
        createdAtMs: 1000,
      );
      final bytes = jsonEncode(payload);
      for (final bait in _baits) {
        expect(bytes.contains(bait), isFalse, reason: bait);
      }
      for (final field in [
        'anilistToken',
        'authToken',
        'jwt',
        'credentials',
        'secretKey',
        'tracker_token',
        'headers',
        'coverHeaders',
        'repoUrl',
        'streamUrl',
      ]) {
        expect(bytes.contains(field), isFalse, reason: field);
      }
    });

    test('crafted payload bait never reaches validated rows or writes', () {
      final map = buildTransferPayload(
        snapshot: _snapshot(),
        transferId: 'a' * 64,
        createdAtMs: 1000,
      );
      (map['library'] as Map)['myList'] = [
        _baitRow({'sourceId': 's', 'id': '1', 'title': 'Show'}),
      ];
      (map['library'] as Map)['history'] = [
        _baitRow({'sourceId': 's', 'showId': '1', 'updatedAt': 5}),
      ];
      (map['library'] as Map)['readPositions'] = [
        _baitRow({'key': 's::1::c1', 'pos': 1, 'total': 9}),
      ];
      final validated = validateTransferPayload(
        utf8.encode(jsonEncode(map)),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _snapshot(
          profile: const {'id': 'default', 'name': 'Home'},
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
          profilesKey: 'profiles:local',
        ),
        targetProfileId: 'default',
        applySettings: true,
      );
      final written = jsonEncode([for (final w in plan.writes) w.toJson()]);
      for (final bait in _baits) {
        expect(written.contains(bait), isFalse, reason: bait);
      }
      expect(plan.writes, isNotEmpty);
    });
  });

  group('M1 type/range validation', () {
    test('settings wrong types dropped, numbers clamped, keys previewed', () {
      final map = buildTransferPayload(
        snapshot: _snapshot(
          settings: {
            'playback_prefs': {
              'autoplayNext': 'yes-please',
              'defaultSpeed': 999,
              'seekSeconds': -50,
              'defaultQuality': 'x' * 500,
            },
            'theme_prefs': {'accent': 'red', 'amoled': true},
            'locale_prefs': {'locale': 'not a locale!!'},
            'reader_prefs': {'fontSize': 10000, 'brightness': 42},
            'nav_prefs': {
              'tabs': ['home', 7, 'myList'],
            },
          },
        ),
        transferId: 'a' * 64,
        createdAtMs: 1000,
      );
      final bytes = jsonEncode(map);
      expect(bytes.contains('yes-please'), isFalse);
      expect(bytes.contains('not a locale'), isFalse);
      final validated = validateTransferPayload(utf8.encode(bytes));
      final settings = validated.snapshot.settings;
      expect(settings['playback_prefs']?['autoplayNext'], isNull);
      expect(settings['playback_prefs']?['defaultSpeed'], lessThanOrEqualTo(4));
      expect(settings['playback_prefs']?['seekSeconds'], greaterThanOrEqualTo(1));
      expect(settings['theme_prefs']?['accent'], isNull);
      expect(settings['theme_prefs']?['amoled'], isTrue);
      expect(settings['locale_prefs'], isNull);
      expect(settings['reader_prefs']?['fontSize'], lessThanOrEqualTo(48));
      expect(settings['reader_prefs']?['brightness'], lessThanOrEqualTo(1));
      expect(settings['nav_prefs']?['tabs'], ['home', 'myList']);

      final plan = computeTransferPlan(
        payload: validated,
        current: _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
        targetProfileId: 'default',
        applySettings: false,
      );
      final keys = plan.preview.toJson()['settingsKeys'];
      expect(keys, isA<List>());
      expect(keys, contains('theme_prefs.amoled'));
      expect(keys, contains('playback_prefs.defaultSpeed'));
    });

    test('profile name/bio/avatar/url bounds enforced on receipt', () {
      Map<String, dynamic> withProfile(Map<String, dynamic> profile) {
        final map = buildTransferPayload(
          snapshot: _snapshot(),
          transferId: 'a' * 64,
          createdAtMs: 1000,
        );
        map['profile'] = profile;
        return map;
      }

      // Name beyond the profile store limit refuses the payload.
      expect(
        () => validateTransferPayload(
          utf8.encode(
            jsonEncode(
              withProfile({'id': 'prof-b', 'name': 'N' * 25}),
            ),
          ),
        ),
        throwsA(isA<TransferException>()),
      );
      final validated = validateTransferPayload(
        utf8.encode(
          jsonEncode(
            withProfile({
              'id': 'prof-b',
              'name': 'Bee',
              'bio': 'b' * 500,
              'avatar': 999,
              'photoUrl': 'file:///etc/passwd',
              'coverUrl': 'https://example.com/c.jpg',
              'accentColor': -5,
              'materialYou': 'on',
            }),
          ),
        ),
      );
      expect((validated.profile['bio'] as String).length, lessThanOrEqualTo(160));
      expect(validated.profile['avatar'], lessThanOrEqualTo(11));
      // Wrong-typed isKids rejects the whole payload (fix 2/2 M-F):
      // it must never silently become "not kids".
      expect(
        () => validateTransferPayload(
          utf8.encode(
            jsonEncode(
              withProfile({'id': 'prof-b', 'name': 'Bee', 'isKids': 'yes'}),
            ),
          ),
        ),
        throwsA(isA<TransferException>()),
      );
      expect(validated.profile.containsKey('photoUrl'), isFalse);
      expect(validated.profile['coverUrl'], 'https://example.com/c.jpg');
      expect(validated.profile.containsKey('materialYou'), isFalse);
    });

    test('row types validated and updatedAt clamped to receiver now', () {
      final map = buildTransferPayload(
        snapshot: _snapshot(),
        transferId: 'a' * 64,
        createdAtMs: 1000,
      );
      (map['library'] as Map)['history'] = [
        {
          'sourceId': 's',
          'showId': '1',
          'showTitle': 42,
          'positionMs': -100,
          'durationMs': 'long',
          'updatedAt': 99999999999999,
          'episodeNumber': -3,
          'cover': 'javascript:alert(1)',
        },
        {'sourceId': 7, 'showId': '2', 'updatedAt': 5},
      ];
      final validated = validateTransferPayload(
        utf8.encode(jsonEncode(map)),
      );
      expect(validated.snapshot.history.length, 1);
      final row = validated.snapshot.history.single;
      expect(row.containsKey('showTitle'), isFalse);
      expect(row['positionMs'], greaterThanOrEqualTo(0));
      expect(row.containsKey('durationMs'), isFalse);
      expect(
        row['updatedAt'],
        lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch + 60000),
      );
      expect(row.containsKey('cover'), isFalse);
    });
  });

  group('H1 target profile snapshot semantics', () {
    test('existing-wins and keep-newer use target rows, new profile too', () {
      final payload = validateTransferPayload(
        utf8.encode(
          jsonEncode(
            buildTransferPayload(
              snapshot: _snapshot(
                myList: [
                  {'sourceId': 's', 'id': '1', 'title': 'Incoming'},
                ],
                history: [
                  {'sourceId': 's', 'showId': '1', 'updatedAt': 200},
                ],
              ),
              transferId: 'a' * 64,
              createdAtMs: 1000,
            ),
          ),
        ),
      );
      // Target is the sender profile, which does not exist here yet;
      // orphan rows already scoped to it are the existing state.
      final plan = computeTransferPlan(
        payload: payload,
        current: _snapshot(
          profile: const {'id': 'prof-b', 'name': 'Bee'},
          myList: [
            {'sourceId': 's', 'id': '1', 'title': 'Target existing'},
          ],
          history: [
            {'sourceId': 's', 'showId': '1', 'updatedAt': 300},
          ],
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
          profilesKey: 'profiles:local',
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.profileCreated, isTrue);
      expect(plan.preview.newRows, 0);
      expect(plan.preview.updatedRows, 0);
      expect(plan.preview.existingRows, 2);
      final rowWrites = plan.writes.where((w) => w.box != 'viewer_profiles');
      expect(rowWrites, isEmpty);
    });
  });

  group('LOW QR parser LAN only', () {
    String qr(String address, int port) =>
        'hutatsu-transfer://pair?v=1&address=$address:$port&secret=${'a' * 64}';
    test('public, link-local, multicast and low ports refused', () {
      for (final bad in [
        qr('8.8.8.8', 5000),
        qr('203.0.113.9', 5000),
        qr('169.254.1.1', 5000),
        qr('224.0.0.1', 5000),
        qr('0.0.0.0', 5000),
        qr('192.168.1.2', 80),
        qr('192.168.1.2', 22),
        qr('172.32.0.1', 5000),
      ]) {
        expect(
          () => TransferQr.parse(bad),
          throwsA(isA<TransferException>()),
          reason: bad,
        );
      }
      for (final good in [
        qr('192.168.1.2', 5000),
        qr('10.0.0.5', 49152),
        qr('172.16.0.9', 8080),
        qr('172.31.255.1', 8080),
      ]) {
        expect(TransferQr.parse(good).port, greaterThan(1024), reason: good);
      }
    });
  });

  group('M3/M6 session + journal', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp();
      Hive.init(dir.path);
      await Hive.openBox<Map>('my_list');
      await Hive.openBox<Map>('watch_history');
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('applied first entry does not block second pending recovery', () async {
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('applied:${'c' * 64}', 'hash');
      await journal.put('pending:${'c' * 64}', const []);
      await journal.put('pending:${'d' * 64}', [
        {
          'box': 'my_list',
          'key': 's::1',
          'existed': true,
          'value': {'sourceId': 's', 'id': '1', 'title': 'Before'},
        },
      ]);
      await Hive.box<Map>('my_list').put('s::1', {
        'sourceId': 's',
        'id': '1',
        'title': 'Half-written',
      });
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, 'd' * 64);
      expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'Before');
      expect(journal.keys.where((k) => '$k'.startsWith('pending:')), isEmpty);
    });

    test('unauthenticated first connection does not burn the QR', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      var committed = false;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async =>
            planFor('default', false),
        commit: (plan) async {
          committed = true;
          return true;
        },
        currentSnapshot: (_) => _snapshot(
          profile: const {'id': 'default', 'name': 'Home'},
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
          profilesKey: 'profiles:local',
        ),
      );
      // Attacker / stray device connects first with a wrong secret.
      final wrongQr = TransferQr(
        address: host.qr.address,
        port: host.qr.port,
        secret: 'b' * 64,
      );
      await expectLater(
        TransferGuest.run(
          qr: wrongQr,
          direction: TransferDirection.pushToHost,
          deviceName: 'Stranger',
          confirmSas: (sas, peer, direction) async => true,
          providePayload: (id) => const [],
          decidePreview: (payload, planFor) async => null,
          commit: (plan) async => true,
          currentSnapshot: (_) =>
              _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
        ),
        throwsA(isA<TransferException>()),
      );
      // The legitimate guest with the real QR still gets in.
      List<int> payload(String id) => utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: _snapshot(
              myList: [
                {'sourceId': 's', 'id': '1', 'title': 'Moved'},
              ],
            ),
            transferId: id,
            createdAtMs: 1000,
          ),
        ),
      );
      final guestResult = await TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: payload,
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
      );
      final hostResult = await hostFuture;
      expect(committed, isTrue);
      expect(hostResult.preview.newRows, 1);
      expect(guestResult.preview.newRows, 1);
    });

    test('H1 session plan compares against target, not active profile', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      TransferMergePlan? seenPlan;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async {
          seenPlan = planFor('prof-b', false);
          return seenPlan;
        },
        commit: (plan) async => true,
        currentSnapshot: (targetId) => _snapshot(
          profile: {'id': targetId, 'name': 'Target'},
          // Rows exist only under the target profile; the active
          // (default) profile is empty. If the plan compared
          // against active, the row would count as new.
          myList: targetId == 'prof-b'
              ? [
                  {'sourceId': 's', 'id': '1', 'title': 'Already here'},
                ]
              : const [],
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
          profilesKey: 'profiles:local',
        ),
      );
      List<int> payload(String id) => utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: _snapshot(
              myList: [
                {'sourceId': 's', 'id': '1', 'title': 'Incoming'},
              ],
            ),
            transferId: id,
            createdAtMs: 1000,
          ),
        ),
      );
      await TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: payload,
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
      );
      await hostFuture;
      expect(seenPlan!.preview.newRows, 0);
      expect(seenPlan!.preview.existingRows, 1);
      expect(seenPlan!.preview.profileCreated, isTrue);
    });

    test('M2 SAS confirmation timeout aborts, nothing committed', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      var committed = false;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        // Host user never answers.
        confirmSas: (sas, peer, direction) =>
            Future<bool>.delayed(const Duration(days: 1), () => true),
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => planFor('default', false),
        commit: (plan) async {
          committed = true;
          return true;
        },
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
        confirmTimeout: const Duration(milliseconds: 300),
      );
      final guestFuture = TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
        confirmTimeout: const Duration(seconds: 5),
      );
      final hostExpectation = expectLater(
        hostFuture,
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'timeout'),
        ),
      );
      final guestExpectation = expectLater(
        guestFuture,
        throwsA(isA<TransferException>()),
      );
      await hostExpectation;
      await guestExpectation;
      expect(committed, isFalse);
    });

    test('M2 preview decision timeout aborts, nothing committed', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      var committed = false;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) =>
            Future<TransferMergePlan?>.delayed(
              const Duration(days: 1),
              () => null,
            ),
        commit: (plan) async {
          committed = true;
          return true;
        },
        currentSnapshot: (_) => _snapshot(
          profile: const {'id': 'default', 'name': 'Home'},
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
          profilesKey: 'profiles:local',
        ),
        previewTimeout: const Duration(milliseconds: 300),
      );
      List<int> payload(String id) => utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: _snapshot(
              myList: [
                {'sourceId': 's', 'id': '1', 'title': 'Moved'},
              ],
            ),
            transferId: id,
            createdAtMs: 1000,
          ),
        ),
      );
      final guestFuture = TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: payload,
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
        previewTimeout: const Duration(milliseconds: 300),
      );
      final hostExpectation = expectLater(
        hostFuture,
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'timeout'),
        ),
      );
      final guestExpectation = expectLater(
        guestFuture,
        throwsA(isA<TransferException>()),
      );
      await hostExpectation;
      await guestExpectation;
      expect(committed, isFalse);
    });

    test('M2 guest cancel closes the socket mid-session', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => planFor('default', false),
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
      );
      final guest = TransferGuestSession();
      var sasSeen = false;
      final guestFuture = guest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) {
          sasSeen = true;
          return Future<bool>.delayed(const Duration(days: 1), () => true);
        },
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
      );
      // Wait until the guest is parked at SAS, then cancel: the
      // socket must close so the host session ends too.
      for (var i = 0; i < 100 && !sasSeen; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(sasSeen, isTrue);
      final guestExpectation = expectLater(
        guestFuture,
        throwsA(isA<TransferException>()),
      );
      final hostExpectation = expectLater(
        hostFuture,
        throwsA(isA<TransferException>()),
      );
      guest.cancel();
      await guestExpectation;
      await hostExpectation;
    });

    test('M6 failed attempts are bounded, then the QR burns', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => planFor('default', false),
        commit: (plan) async => true,
        currentSnapshot: (_) =>
            _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
      );
      final wrongQr = TransferQr(
        address: host.qr.address,
        port: host.qr.port,
        secret: 'b' * 64,
      );
      final hostExpectation = expectLater(
        hostFuture,
        throwsA(isA<TransferException>()),
      );
      for (var i = 0; i < transferMaxFailedAttempts; i++) {
        await expectLater(
          TransferGuest.run(
            qr: wrongQr,
            direction: TransferDirection.pushToHost,
            deviceName: 'Stranger',
            confirmSas: (sas, peer, direction) async => true,
            providePayload: (id) => const [],
            decidePreview: (payload, planFor) async => null,
            commit: (plan) async => true,
            currentSnapshot: (_) =>
                _snapshot(profile: const {'id': 'default', 'name': 'Home'}),
          ),
          throwsA(isA<TransferException>()),
          reason: 'attempt $i',
        );
      }
      await hostExpectation;
    });
  });
}
