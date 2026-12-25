import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_session.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

Map<String, dynamic> _payloadMap({
  Map<String, dynamic> profile = const {'id': 'prof-b', 'name': 'Bee'},
  Map<String, dynamic> library = const {},
  Map<String, dynamic> settings = const {},
}) => {
  'kind': transferPayloadKind,
  'version': transferPayloadVersion,
  'transferId': 'a' * 64,
  'createdAtMs': 1,
  'profile': profile,
  'library': library,
  'settings': settings,
};

ValidatedTransferPayload _validate(Map<String, dynamic> map) =>
    validateTransferPayload(utf8.encode(jsonEncode(map)));

TransferSnapshot _current({
  String bucketId = '',
  List<Map<String, dynamic>> profiles = const [
    {'id': 'default', 'name': 'Home'},
  ],
}) => TransferSnapshot(
  profile: const {'id': 'default', 'name': 'Home'},
  bucketId: bucketId,
  profiles: profiles,
  profilesKey: 'profiles:local',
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
    await Hive.openBox('theme_prefs');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('H-A guest bucket isolation', () {
    test('guest export reads guest bucket, never account bucket', () async {
      final box = Hive.box<Map>('my_list');
      await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'ACCOUNT-ROW'});
      await box.put('p:__device_guest__::s::2', {
        'sourceId': 's',
        'id': '2',
        'title': 'GUEST-ROW',
      });
      final guest = TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
        dataProfileId: '__device_guest__',
      );
      expect(guest.myList.map((r) => r['title']), ['GUEST-ROW']);
      final account = TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      );
      expect(account.myList.map((r) => r['title']), ['ACCOUNT-ROW']);
    });

    test('guest import writes guest bucket, account row untouched', () async {
      final box = Hive.box<Map>('my_list');
      await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'ACCOUNT-ROW'});
      final payload = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'GUEST-ROW'},
            ],
          },
        ),
      );
      final current = TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
        dataProfileId: '__device_guest__',
        profiles: const [
          {'id': 'default', 'name': 'Home'},
        ],
        profilesKey: 'profiles:local',
      );
      final plan = computeTransferPlan(
        payload: payload,
        current: current,
        targetProfileId: 'default',
        applySettings: false,
      );
      // Guest bucket does not contain the account row, so it is new there.
      expect(plan.preview.newRows, 1);
      expect(plan.writes.single.key, 'p:__device_guest__::s::1');
      await TransferHiveStore().commitPlan(plan);
      expect(box.get('s::1')?['title'], 'ACCOUNT-ROW');
      expect(box.get('p:__device_guest__::s::1')?['title'], 'GUEST-ROW');
    });
  });

  group('H-B strict profile id', () {
    test('dangerous ids rejected, safe ids accepted', () {
      for (final bad in [
        'a::b',
        'a:b',
        '__device_guest__',
        'a b',
        'a\nb',
        '',
        '-a',
        'a/b',
        'a\\b',
        '.a',
      ]) {
        expect(
          () => _validate(_payloadMap(profile: {'id': bad, 'name': 'Bee'})),
          throwsA(isA<TransferException>()),
          reason: 'id=$bad',
        );
      }
      for (final good in ['a', 'default', 'prof-b_1.x', 'A9']) {
        expect(
          _validate(_payloadMap(profile: {'id': good, 'name': 'Bee'})).profile['id'],
          good,
        );
      }
    });

    test('prefix collision a vs a::b does not leak rows into a', () async {
      final box = Hive.box<Map>('my_list');
      await box.put('p:a::s::1', {'sourceId': 's', 'id': '1', 'title': 'A-ROW'});
      await box.put('p:a::b::s::2', {
        'sourceId': 's',
        'id': '2',
        'title': 'AB-ROW',
      });
      final snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a', 'name': 'A'},
      );
      expect(snapshot.myList.map((r) => r['title']), ['A-ROW']);
    });

    test('plan target with colon id refused', () {
      final payload = _validate(_payloadMap());
      expect(
        () => computeTransferPlan(
          payload: payload,
          current: _current(),
          targetProfileId: 'a::b',
          applySettings: false,
        ),
        throwsA(isA<TransferException>()),
      );
    });
  });

  group('M-A name length + adopt', () {
    test('emoji name counted UTF-16 like the store (24 units)', () {
      final name13 = '😀' * 13; // 13 runes, 26 UTF-16 units
      expect(
        () => _validate(
          _payloadMap(profile: {'id': 'prof-b', 'name': name13}),
        ),
        throwsA(isA<TransferException>()),
      );
      final name12 = '😀' * 12; // 24 UTF-16 units: exactly at cap
      expect(
        _validate(_payloadMap(profile: {'id': 'prof-b', 'name': name12}))
            .profile['name'],
        name12,
      );
    });

    test('plan does not create a profile adopt would refuse', () {
      final payload = ValidatedTransferPayload(
        transferId: 'a' * 64,
        profile: {'id': 'prof-b', 'name': '😀' * 13},
        snapshot: const TransferSnapshot(
          profile: {'id': 'prof-b', 'name': 'Bee'},
        ),
        rejected: 0,
      );
      final plan = computeTransferPlan(
        payload: payload,
        current: _current(),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.profileCreated, isFalse);
      expect(plan.preview.profileConflict, isTrue);
      expect(plan.writes.where((w) => w.box == 'viewer_profiles'), isEmpty);
    });

    test('adopt ignores legacy isKids, rejects bad id, save failure honest',
        () async {
      final store = ViewerProfileStore();
      expect(
        await store.adoptTransferredProfile({
          'id': 'prof-x',
          'name': 'Ex',
          'isKids': 'true',
        }),
        isTrue,
      );
      expect(
        await store.adoptTransferredProfile({'id': 'a::b', 'name': 'Ex'}),
        isFalse,
      );
      expect(
        await store.adoptTransferredProfile({
          'id': '__device_guest__',
          'name': 'Ex',
        }),
        isFalse,
      );
      expect(store.profiles.where((p) => p.id == 'prof-x').single.isKids, isFalse);
      // Closed box reopens through the whitelist opener and the
      // adopt persists (RB5); a real _saveLocal failure (fault
      // injector) must not throw or keep a phantom profile.
      await Hive.box('viewer_profiles').close();
      expect(
        await store.adoptTransferredProfile({'id': 'prof-y', 'name': 'Why'}),
        isTrue,
      );
      expect(store.profiles.where((p) => p.id == 'prof-y'), hasLength(1));
      final failing = ViewerProfileStore(
        saveLocalFaultInjector: () async => throw StateError('disk full'),
      );
      expect(
        await failing.adoptTransferredProfile({'id': 'prof-z', 'name': 'Zed'}),
        isFalse,
      );
      expect(failing.profiles.where((p) => p.id == 'prof-z'), isEmpty);
    });
  });

  group('M-C recoverPending robustness', () {
    test('corrupt entry does not block later recovery, not claimed', () async {
      final journal = await Hive.openBox('transfer_journal');
      final box = Hive.box<Map>('my_list');
      await box.put('s::9', {'sourceId': 's', 'id': '9', 'title': 'PARTIAL'});
      // Corrupt first: snapshot is not a List.
      await journal.put('pending:${'b' * 64}', 'not-a-list');
      // Corrupt second: list with a non-map entry.
      await journal.put('pending:${'c' * 64}', ['junk']);
      // Valid third: rollback removes the partial row.
      await journal.put('pending:${'d' * 64}', [
        {'box': 'my_list', 'key': 's::9', 'existed': false, 'value': null},
      ]);
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, 'd' * 64);
      expect(box.get('s::9'), isNull);
      expect(journal.containsKey('pending:${'b' * 64}'), isFalse);
      expect(journal.containsKey('pending:${'c' * 64}'), isFalse);
      expect(journal.containsKey('pending:${'d' * 64}'), isFalse);
    });

    test('only corrupt entries: recovered is null', () async {
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'b' * 64}', 42);
      expect(await TransferHiveStore().recoverPending(), isNull);
    });

    test('concurrent recoverPending joins one run', () async {
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'e' * 64}', [
        {'box': 'my_list', 'key': 's::8', 'existed': false, 'value': null},
      ]);
      final store = TransferHiveStore();
      final results = await Future.wait([
        store.recoverPending(),
        TransferHiveStore().recoverPending(),
      ]);
      expect(results, ['e' * 64, 'e' * 64]);
    });
  });

  group('M-E readPositions key wins', () {
    test('embedded key mismatch rejected on export', () async {
      final box = Hive.box<Map>('read_positions');
      // Fix 6 safe decision: a mismatched embedded key is the
      // orphan-bucket tell, so the row is rejected rather than
      // re-scoped under the real Hive key.
      await box.put('src::show::ch1', {
        'key': 'p:other::evil',
        'pos': 5,
        'total': 10,
      });
      await box.put('src::show::ch2', {
        'key': 'src::show::ch2',
        'pos': 5,
        'total': 10,
      });
      final snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      );
      expect(snapshot.readPositions.single['key'], 'src::show::ch2');
    });
  });

  group('M-F validation tightening', () {
    test('isKids wrong type rejected whole payload', () {
      for (final bad in ['true', 1, 0]) {
        expect(
          () => _validate(
            _payloadMap(profile: {'id': 'prof-b', 'name': 'Bee', 'isKids': bad}),
          ),
          throwsA(isA<TransferException>()),
          reason: 'isKids=$bad',
        );
      }
      expect(
        _validate(
          _payloadMap(profile: {'id': 'prof-b', 'name': 'Bee', 'isKids': true}),
        ).profile['isKids'],
        isTrue,
      );
    });

    test('control and bidi characters in name/bio rejected', () {
      for (final bad in ['Be\u202ee', 'Be\u0007e', 'Be\u2066e', 'Be\u200fe']) {
        expect(
          () => _validate(_payloadMap(profile: {'id': 'prof-b', 'name': bad})),
          throwsA(isA<TransferException>()),
          reason: bad.codeUnits.toString(),
        );
        expect(
          () => _validate(
            _payloadMap(profile: {'id': 'prof-b', 'name': 'Bee', 'bio': bad}),
          ),
          throwsA(isA<TransferException>()),
        );
      }
    });

    test('protocol-relative and userinfo URLs dropped', () {
      final payload = _validate(
        _payloadMap(
          profile: {
            'id': 'prof-b',
            'name': 'Bee',
            'photoUrl': '//evil.example/x.png',
            'coverUrl': 'https://user:pass@evil.example/x.png',
          },
          library: {
            'myList': [
              {
                'sourceId': 's',
                'id': '1',
                'title': 'A',
                'cover': '//evil.example/c.png',
                'url': 'https://user@evil.example/show',
              },
            ],
          },
        ),
      );
      expect(payload.profile.containsKey('photoUrl'), isFalse);
      expect(payload.profile.containsKey('coverUrl'), isFalse);
      final row = payload.snapshot.myList.single;
      expect(row.containsKey('cover'), isFalse);
      expect(row.containsKey('url'), isFalse);
    });

    test('tabs/locale/fontFamily values allowlisted', () {
      final payload = _validate(
        _payloadMap(
          settings: {
            'nav_prefs': {
              'tabs': ['home', 'evilTab', 'profile', 'home'],
              'start': 'evilTab',
              'style': 'evilStyle',
            },
            'locale_prefs': {'locale': 'xx_YY'},
            'reader_prefs': {'fontFamily': 'ComicSansEvil'},
          },
        ),
      );
      final settings = payload.snapshot.settings;
      expect(settings['nav_prefs']?['tabs'], ['home', 'profile']);
      expect(settings['nav_prefs']?.containsKey('start'), isFalse);
      expect(settings['nav_prefs']?.containsKey('style'), isFalse);
      expect(settings.containsKey('locale_prefs'), isFalse);
      expect(settings['reader_prefs']?['fontFamily'], isNull);

      final good = _validate(
        _payloadMap(
          settings: {
            'nav_prefs': {'tabs': ['search', 'profile'], 'start': 'search'},
            'locale_prefs': {'locale': 'zh_TW'},
            'reader_prefs': {'fontFamily': 'serif'},
          },
        ),
      );
      expect(good.snapshot.settings['locale_prefs']?['locale'], 'zh_TW');
      expect(good.snapshot.settings['reader_prefs']?['fontFamily'], 'serif');
      expect(good.snapshot.settings['nav_prefs']?['start'], 'search');
    });
  });

  group('LOW plan/session hardening', () {
    test('plan drops non-string id rows instead of raw fallback', () {
      final payload = ValidatedTransferPayload(
        transferId: 'a' * 64,
        profile: const {'id': 'prof-b', 'name': 'Bee'},
        snapshot: const TransferSnapshot(
          profile: {'id': 'prof-b', 'name': 'Bee'},
          myList: [
            {'sourceId': 's', 'id': 42, 'title': 'Numeric'},
            {'sourceId': 's', 'id': '7', 'title': 'Good'},
          ],
        ),
        rejected: 0,
      );
      final plan = computeTransferPlan(
        payload: payload,
        current: _current(),
        targetProfileId: 'default',
        applySettings: false,
      );
      expect(plan.preview.newRows, 1);
      expect(plan.preview.rejected, 1);
      expect(plan.writes.single.key, 's::7');
    });

    test('host LAN address prefers private, refuses public-only', () {
      expect(
        pickTransferLanAddress(['8.8.8.8', '192.168.1.5', '10.0.0.2']),
        '192.168.1.5',
      );
      expect(pickTransferLanAddress(['172.20.0.3']), '172.20.0.3');
      expect(pickTransferLanAddress(['8.8.8.8', '169.254.1.1']), isNull);
      expect(pickTransferLanAddress(const []), isNull);
    });

    test('sender pre-checks payload cap before manifest', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (target) => _current(),
      );
      final guestFuture = TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => List.filled(transferMaxPayloadBytes + 1, 0),
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (target) => _current(),
      );
      await expectLater(
        guestFuture,
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'payload_too_large',
          ),
        ),
      );
      host.cancel();
      await expectLater(hostFuture, throwsA(isA<TransferException>()));
    });

    test('commit failure reaches sender as its real code, not disconnect',
        () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      List<int> payload(String id) => utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: const TransferSnapshot(
              profile: {'id': 'prof-b', 'name': 'Bee'},
              myList: [
                {'sourceId': 's', 'id': '1', 'title': 'A'},
              ],
            ),
            transferId: id,
            createdAtMs: 1,
          ),
        ),
      );
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: payload,
        decidePreview: (p, planFor) async => planFor('default', false),
        commit: (plan) async => throw const TransferException(
          'adopt_failed',
          'saved but profile failed',
        ),
        currentSnapshot: (target) => _current(),
      );
      final guestFuture = TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: payload,
        decidePreview: (p, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (target) => _current(),
      );
      await expectLater(
        guestFuture,
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'adopt_failed'),
        ),
      );
      await expectLater(
        hostFuture,
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'adopt_failed'),
        ),
      );
    });
  });
}
