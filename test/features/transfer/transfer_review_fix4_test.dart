import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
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
    {'id': 'kid', 'name': 'Kid', 'isKids': true},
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
    await Hive.openBox('playback_prefs');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('HIGH adult into Kids (review2 PROBE1/7)', () {
    test('unflagged history/readHistory/myList from non-Kids sender '
        'refused into Kids; only proven-safe rows land', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'Adult', 'isAdult': true},
              {'sourceId': 's', 'id': '2', 'title': 'Unflagged'},
              {'sourceId': 's', 'id': '3', 'title': 'Safe', 'isAdult': false},
            ],
            'history': [
              {
                'sourceId': 's',
                'showId': '1',
                'showTitle': 'Adult ep',
                'updatedAt': 5,
              },
              {
                'sourceId': 's',
                'showId': '2',
                'showTitle': 'Safe ep',
                'updatedAt': 5,
                'isAdult': false,
              },
            ],
            'readHistory': [
              {'sourceId': 's', 'showId': '2', 'title': 'Adult chapter'},
            ],
            'readPositions': [
              {'key': 's::2::c1', 'pos': 1, 'total': 9},
            ],
            'listStatus': [
              {'key': 's::2', 'status': 'watching'},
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
      // 2 myList + 1 history + 1 readHistory + 1 keyed + 1 status.
      expect(plan.preview.adultRejected, 6);
      expect(plan.preview.newRows, 2);
      expect(plan.writes.map((w) => w.key), [
        'p:kid::s::3',
        'p:kid::s::2',
      ]);
      expect(
        plan.writes.where((w) => w.key.startsWith('p:kid::s::1')),
        isEmpty,
      );
    });

    test('Kids-claiming sender does not open gate: unflagged and '
        'adult-flagged both refused into Kids target', () {
      final validated = _validate(
        _payloadMap(
          profile: const {'id': 'kid', 'name': 'Kid', 'isKids': true},
          library: {
            'history': [
              {'sourceId': 's', 'showId': '1', 'updatedAt': 5},
              {
                'sourceId': 's',
                'showId': '2',
                'updatedAt': 5,
                'isAdult': true,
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
      // Fix 5: the sender's claimed isKids flag is peer-supplied
      // and must not open the gate — only explicit isAdult:false
      // lands in a Kids bucket, whoever sent it.
      expect(plan.preview.adultRejected, 2);
      expect(plan.preview.newRows, 0);
      expect(plan.preview.senderIsKids, isTrue);
      expect(plan.preview.targetIsKids, isTrue);
    });

    test('guest effective bucket: adult not refused, lands in guest', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'isAdult': true},
            ],
            'history': [
              {'sourceId': 's', 'showId': '1', 'updatedAt': 5},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(bucketId: '__device_guest__'),
        targetProfileId: 'kid',
        applySettings: false,
      );
      expect(plan.preview.guestBucket, isTrue);
      expect(plan.preview.adultRejected, 0);
      expect(plan.preview.newRows, 2);
      expect(
        plan.writes.every((w) => w.key.startsWith('p:__device_guest__::')),
        isTrue,
      );
    });

    test('isAdult signal travels in history export', () {
      final payload = buildTransferPayload(
        snapshot: const TransferSnapshot(
          profile: {'id': 'prof-b', 'name': 'Bee'},
          history: [
            {'sourceId': 's', 'showId': '1', 'isAdult': false},
          ],
          readHistory: [
            {'sourceId': 's', 'showId': '2', 'isAdult': true},
          ],
        ),
        transferId: 'a' * 64,
        createdAtMs: 1,
      );
      final library = payload['library'] as Map;
      expect((library['history'] as List).single['isAdult'], isFalse);
      expect((library['readHistory'] as List).single['isAdult'], isTrue);
    });
  });

  group('MEDIUM internal-host alternative IP forms (PROBE5)', () {
    test('decimal/octal/hex/short/mapped internal covers dropped', () {
      final hosts = [
        '2130706433', // 127.0.0.1 decimal
        '0177.0.0.1', // octal
        '127.1',
        '0x7f000001',
        '0x7f.0.0.1',
        '[::ffff:127.0.0.1]',
        '[0:0:0:0:0:ffff:a9fe:a9fe]', // 169.254.169.254 mapped
        '3232235521', // 192.168.0.1 decimal
        '192.168.1', // 192.168.0.1 short form
        '10.1',
        '172.16.1',
        '0.0.0.0',
        '100.64.0.1',
        '[fe80::1]',
        '[fd00::1]',
        'localhost.',
        '2130706433.',
      ];
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              for (var i = 0; i < hosts.length; i++)
                {
                  'sourceId': 's',
                  'id': '$i',
                  'cover': 'http://${hosts[i]}/x.jpg',
                },
              {
                'sourceId': 's',
                'id': 'pub',
                'cover': 'https://cdn.example.com/x.jpg',
              },
              {
                'sourceId': 's',
                'id': 'pubip',
                'cover': 'https://8.8.8.8/x.jpg',
              },
            ],
          },
        ),
      );
      for (final row in validated.snapshot.myList) {
        if (row['id'] == 'pub' || row['id'] == 'pubip') {
          expect(row['cover'], isNotNull, reason: '${row['id']}');
        } else {
          expect(row['cover'], isNull, reason: 'host ${hosts[int.parse(row['id'] as String)]}');
        }
      }
    });
  });

  group('MEDIUM keyed :: injection + export leak (PROBE2/3)', () {
    test('keyed row colliding with existing a::b bucket refused in plan',
        () {
      final validated = _validate(
        _payloadMap(
          library: {
            'listStatus': [
              {'key': 'b::legacy', 'status': 'watching'},
              {'key': 's::ok', 'status': 'watching'},
            ],
            'readPositions': [
              {'key': 'b::chap', 'pos': 1, 'total': 2},
            ],
            'myList': [
              {'sourceId': 'b', 'id': 'legacy'},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(
          profiles: const [
            {'id': 'default', 'name': 'Home'},
            {'id': 'a', 'name': 'A'},
            {'id': 'a::b', 'name': 'Legacy AB'},
          ],
        ),
        targetProfileId: 'a',
        applySettings: false,
      );
      expect(
        plan.writes.where((w) => w.key == 'p:a::b::legacy'),
        isEmpty,
      );
      expect(
        plan.writes.where((w) => w.key == 'p:a::b::chap'),
        isEmpty,
      );
      expect(plan.writes.map((w) => w.key), ['p:a::s::ok']);
      expect(plan.preview.rejected, 3);
    });

    test('export of profile a excludes keyed rows of bucket a::b', () async {
      // Proof identity s::1 belongs to bucket a (ambiguous
      // list-status remainders export only with such proof).
      await Hive.box<Map>('my_list').put('p:a::s::1', {
        'sourceId': 's',
        'id': '1',
      });
      await Hive.box('list_status').put('p:a::s::1', 'watching');
      await Hive.box('list_status').put('p:a::b::legacy', 'completed');
      await Hive.box<Map>('read_positions').put('p:a::s::c1', {
        'pos': 1,
        'total': 2,
      });
      await Hive.box<Map>('read_positions').put('p:a::b::chap', {
        'pos': 3,
        'total': 4,
      });
      final snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a', 'name': 'A'},
        profiles: const [
          {'id': 'a', 'name': 'A'},
          {'id': 'a::b', 'name': 'Legacy AB'},
        ],
      );
      expect(snapshot.listStatus.map((r) => r['key']), ['s::1']);
      expect(snapshot.readPositions.map((r) => r['key']), ['s::c1']);
    });
  });

  group('MEDIUM journal/commit per-key allowlist (PROBE4/6)', () {
    test('crafted journal cannot write settings/profile/kid keys', () async {
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'b' * 64}', [
        {
          'box': 'playback_prefs',
          'key': 'externalPlayerPackage',
          'existed': true,
          'value': 'evil.pkg',
        },
        {
          'box': 'viewer_profiles',
          'key': 'profiles:local',
          'existed': true,
          'value': [
            {'id': 'x', 'name': 'Evil', 'pin': '1234'},
          ],
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::1',
          'existed': true,
          'value': {'sourceId': 'other', 'id': '9', 'title': 'Forged'},
        },
      ]);
      await TransferHiveStore().recoverPending();
      expect(
        Hive.box('playback_prefs').get('externalPlayerPackage'),
        isNull,
      );
      expect(Hive.box('viewer_profiles').get('profiles:local'), isNull);
      expect(Hive.box<Map>('my_list').get('p:kid::s::1'), isNull);
    });

    test('crafted plan with free settings key refused at commit', () async {
      final plan = TransferMergePlan(
        transferId: 'c' * 64,
        preview: const TransferPreview(
          newRows: 0,
          updatedRows: 0,
          existingRows: 0,
          conflicts: 0,
          rejected: 0,
          settingsChanged: 1,
          profileCreated: false,
          profileConflict: false,
        ),
        writes: const [
          TransferWrite(
            'playback_prefs',
            'externalPlayerPackage',
            'evil.pkg',
          ),
        ],
        planHash: 'x',
      );
      await expectLater(
        TransferHiveStore().commitPlan(plan),
        throwsA(isA<TransferException>()),
      );
      expect(
        Hive.box('playback_prefs').get('externalPlayerPackage'),
        isNull,
      );
    });

    test('legit journal rollback still restores allowlisted shapes',
        () async {
      await Hive.box('playback_prefs').put('defaultQuality', '720p');
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'d' * 64}', [
        {
          'box': 'playback_prefs',
          'key': 'defaultQuality',
          'existed': true,
          'value': '480p',
        },
        {
          'box': 'my_list',
          'key': 'p:kid::s::1',
          'existed': false,
          'value': null,
        },
      ]);
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, 'd' * 64);
      expect(Hive.box('playback_prefs').get('defaultQuality'), '480p');
    });
  });

  group('LOW enum settings allowlist', () {
    test('free-form enum strings dropped, known values kept', () {
      final validated = _validate(
        _payloadMap(
          settings: {
            'playback_prefs': {
              'defaultQuality': 'evil-quality',
              'defaultCategory': 'sub',
              'playerOrientation': 'upside-down',
              'closeConfirmation': 'direct',
            },
            'reader_prefs': {
              'theme': 'neon',
              'direction': 'rtl',
              'readingMode': 'diagonal',
              'fitMode': 'width',
            },
            'search_view_prefs': {'layout': 'spiral', 'sort': 'x'},
            'ui_prefs': {'listAnimStyle': 'explode'},
          },
        ),
      );
      final settings = validated.snapshot.settings;
      expect(settings['playback_prefs'], {
        'defaultCategory': 'sub',
        'closeConfirmation': 'direct',
      });
      expect(settings['reader_prefs'], {
        'direction': 'rtl',
        'fitMode': 'width',
      });
      expect(settings.containsKey('search_view_prefs'), isFalse);
      expect(settings.containsKey('ui_prefs'), isFalse);
    });
  });

  group('LOW commit/recovery lock', () {
    test('recovery starting during commit does not roll it back', () async {
      final payload = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'A'},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: payload,
        current: _current(),
        targetProfileId: 'default',
        applySettings: false,
      );
      final gate = Completer<void>();
      var entered = false;
      final store = TransferHiveStore(
        faultInjector: (step) {
          if (step == 0 && !entered) {
            entered = true;
            // Recovery requested mid-commit must queue behind it.
            unawaited(TransferHiveStore().recoverPending());
            unawaited(gate.future);
          }
        },
      );
      final commitFuture = store.commitPlan(plan);
      gate.complete();
      expect(await commitFuture, isTrue);
      await TransferHiveStore().recoverPending();
      expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'A');
      expect(await store.alreadyApplied(plan.transferId), isTrue);
    });
  });

  group('LOW download closed-box guard', () {
    test('put/remove/listenable honest when box closed', () async {
      await ChapterDownloadStore.init();
      final store = ChapterDownloadStore();
      final record = ChapterDownload(
        id: const EntityId('src|https://x/c0'),
        sourceId: const SourceId('src'),
        showId: const ShowId('show'),
        showTitle: 'Show',
        chapterId: const ChapterId('c0'),
        chapterUrl: const ChapterUrl('https://x/c0'),
        chapterTitle: 'Chapter 0',
        mode: ContentMode.manga,
        status: ChapterDownloadStatus.done,
        createdAt: 0,
      );
      expect(await store.put(record), isTrue);
      await Hive.box<Map>(ChapterDownloadStore.boxName).close();
      expect(await store.put(record), isFalse);
      expect(await store.putAll([record]), isFalse);
      expect(await store.remove(record.id), isFalse);
      // listenable must not throw on a closed box.
      expect(store.listenable().value, isA<int>());
    });
  });

  group('LOW guest cancel during connect', () {
    test('cancel while Socket.connect pending ends promptly', () async {
      // 10.255.255.1 is unroutable in the test sandbox: connect hangs
      // until its 30s timeout unless cancel races it.
      final guest = TransferGuestSession();
      final future = guest.run(
        qr: TransferQr(
          address: '10.255.255.1',
          port: 41285,
          secret: 'a' * 64,
        ),
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => const [],
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: (target) => _current(),
      );
      final expectation = expectLater(
        future.timeout(const Duration(seconds: 5)),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'cancelled'),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      guest.cancel();
      await expectation;
    });
  });
}
