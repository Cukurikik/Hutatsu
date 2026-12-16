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
  List<Map<String, dynamic>> profiles = const [
    {'id': 'default', 'name': 'Home'},
    {'id': 'kid', 'name': 'Kid', 'isKids': true},
  ],
}) => TransferSnapshot(
  profile: const {'id': 'default', 'name': 'Home'},
  profiles: profiles,
  profilesKey: 'profiles:local',
);

ChapterDownload _download(String id, {List<String> pagePaths = const []}) =>
    ChapterDownload(
      id: EntityId(id),
      sourceId: const SourceId('src'),
      showId: const ShowId('show'),
      showTitle: 'Show',
      chapterId: const ChapterId('c1'),
      chapterUrl: const ChapterUrl('https://x/c1'),
      chapterTitle: 'Chapter 1',
      mode: ContentMode.manga,
      status: ChapterDownloadStatus.done,
      pagePaths: pagePaths,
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
    await Hive.openBox('locale_prefs');
    await Hive.openBox('reader_prefs');
    await Hive.openBox('nav_prefs');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('MEDIUM 1 sender isKids claim does not open adult gate', () {
    test('Kids-claiming sender: only explicit isAdult:false lands in Kids', () {
      final validated = _validate(
        _payloadMap(
          profile: const {'id': 'kid', 'name': 'Kid', 'isKids': true},
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'Unflagged'},
              {'sourceId': 's', 'id': '2', 'title': 'Safe', 'isAdult': false},
              {'sourceId': 's', 'id': '3', 'title': 'Adult', 'isAdult': true},
            ],
            'history': [
              {'sourceId': 's', 'showId': '1', 'updatedAt': 5},
              {
                'sourceId': 's',
                'showId': '2',
                'updatedAt': 5,
                'isAdult': false,
              },
            ],
            'readPositions': [
              {'key': 's::1::c1', 'pos': 1, 'total': 9},
            ],
            'listStatus': [
              {'key': 's::1', 'status': 'watching'},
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
      expect(plan.preview.senderIsKids, isTrue);
      expect(plan.preview.targetIsKids, isTrue);
      expect(plan.preview.adultRejected, 5);
      expect(plan.preview.newRows, 2);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::2', 'p:kid::s::2']);
      final json = plan.preview.toJson();
      expect(json['senderIsKids'], isTrue);
      expect(json['targetIsKids'], isTrue);
    });

    test('non-Kids sender into Kids target flags both sides honestly', () {
      final validated = _validate(_payloadMap());
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(),
        targetProfileId: 'kid',
        applySettings: false,
      );
      expect(plan.preview.senderIsKids, isFalse);
      expect(plan.preview.targetIsKids, isTrue);
    });
  });

  group('MEDIUM 2 safeUrl aligned with isPublicHost', () {
    test('single-label and intranet suffix covers dropped', () {
      final hosts = [
        'router',
        'nas',
        'host.lan',
        'host.home',
        'host.corp',
        'host.intranet',
        'host.localdomain',
        'host.private',
        'host.local',
        'host.internal',
        'host.home.arpa',
        'localhost',
      ];
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              for (var i = 0; i < hosts.length; i++)
                {
                  'sourceId': 's',
                  'id': '$i',
                  'cover': 'https://${hosts[i]}/x.jpg',
                },
              {
                'sourceId': 's',
                'id': 'pub',
                'cover': 'https://cdn.example.com/x.jpg',
              },
            ],
          },
        ),
      );
      for (final row in validated.snapshot.myList) {
        if (row['id'] == 'pub') {
          expect(row['cover'], isNotNull);
        } else {
          expect(
            row['cover'],
            isNull,
            reason: 'host ${hosts[int.parse(row['id'] as String)]}',
          );
        }
      }
    });

    test('fec0/NAT64/SIIT covers dropped even with public embedded IPv4', () {
      final hosts = [
        '[fec0::1]',
        '[feff::1]',
        '[64:ff9b::808:808]', // NAT64 well-known, embeds 8.8.8.8
        '[64:ff9b:1::808:808]', // NAT64 local-use
        '[64:ff9b:1:2::1]',
        '[::ffff:0:808:808]', // SIIT, embeds 8.8.8.8
        '[::ffff:0:7f00:1]',
      ];
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              for (var i = 0; i < hosts.length; i++)
                {
                  'sourceId': 's',
                  'id': '$i',
                  'cover': 'https://${hosts[i]}/x.jpg',
                },
              {
                'sourceId': 's',
                'id': 'pub',
                'cover': 'https://[2606:4700:4700::1111]/x.jpg',
              },
            ],
          },
        ),
      );
      for (final row in validated.snapshot.myList) {
        if (row['id'] == 'pub') {
          expect(row['cover'], isNotNull);
        } else {
          expect(
            row['cover'],
            isNull,
            reason: 'host ${hosts[int.parse(row['id'] as String)]}',
          );
        }
      }
    });
  });

  group('MEDIUM 3 QR IPv4 leading zeros', () {
    String qr(String address) =>
        'hutatsu-transfer://pair?v=$transferProtocolVersion'
        '&address=$address&secret=${'a' * 64}';

    test('leading-zero octets refused', () {
      for (final address in [
        '192.168.001.1:5000',
        '010.0.0.1:5000',
        '172.016.0.1:5000',
        '192.168.0.01:5000',
        '00.0.0.0:5000',
      ]) {
        expect(
          () => TransferQr.parse(qr(address)),
          throwsA(isA<TransferException>()),
          reason: address,
        );
      }
    });

    test('canonical address returned from parsed octets', () {
      final parsed = TransferQr.parse(qr('192.168.0.1:5000'));
      expect(parsed.address, '192.168.0.1');
      expect(parsed.port, 5000);
      expect(pickTransferLanAddress(['192.168.001.1']), isNull);
      expect(pickTransferLanAddress(['10.0.0.5']), '10.0.0.5');
    });
  });

  group('LOW journal plausible values, same validation as plan', () {
    test('crafted journal enum/locale/profile values refused', () async {
      final journal = await Hive.openBox('transfer_journal');
      // One pending entry per bad value: a whole-snapshot refusal
      // for one entry must not mask another entry landing.
      final badEntries = <List<Map<String, dynamic>>>[
        [
          {
            'box': 'playback_prefs',
            'key': 'defaultQuality',
            'existed': true,
            'value': 'evil-quality',
          },
        ],
        [
          {
            'box': 'locale_prefs',
            'key': 'locale',
            'existed': true,
            'value': 'xx_EVIL',
          },
        ],
        [
          {
            'box': 'reader_prefs',
            'key': 'theme',
            'existed': true,
            'value': 'neon',
          },
        ],
        [
          {
            'box': 'nav_prefs',
            'key': 'tabs',
            'existed': true,
            'value': ['home', 'evil-tab'],
          },
        ],
        [
          {
            'box': 'viewer_profiles',
            'key': 'profiles:local',
            'existed': true,
            'value': [
              {
                'id': 'x',
                'name': 'Evil',
                'avatar': 'not-a-number',
                'photoUrl': 'https://127.0.0.1/x.jpg',
                'isKids': 'yes',
              },
            ],
          },
        ],
      ];
      for (var i = 0; i < badEntries.length; i++) {
        await journal.put('pending:${'$i' * 64}', badEntries[i]);
      }
      await TransferHiveStore().recoverPending();
      expect(Hive.box('playback_prefs').get('defaultQuality'), isNull);
      expect(Hive.box('locale_prefs').get('locale'), isNull);
      expect(Hive.box('reader_prefs').get('theme'), isNull);
      expect(Hive.box('nav_prefs').get('tabs'), isNull);
      expect(Hive.box('viewer_profiles').get('profiles:local'), isNull);
    });

    test('legit journal enum/locale/profile rollback still restores', () async {
      await Hive.box('playback_prefs').put('defaultQuality', '720p');
      await Hive.box('locale_prefs').put('locale', 'en');
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'d' * 64}', [
        {
          'box': 'playback_prefs',
          'key': 'defaultQuality',
          'existed': true,
          'value': '480p',
        },
        {
          'box': 'locale_prefs',
          'key': 'locale',
          'existed': true,
          'value': 'id',
        },
        {
          'box': 'viewer_profiles',
          'key': 'profiles:local',
          'existed': true,
          'value': [
            {'id': 'default', 'name': 'Home', 'isKids': false},
          ],
        },
      ]);
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, 'd' * 64);
      expect(Hive.box('playback_prefs').get('defaultQuality'), '480p');
      expect(Hive.box('locale_prefs').get('locale'), 'id');
      expect(Hive.box('viewer_profiles').get('profiles:local'), isNotNull);
    });
  });

  group('LOW profileCreated with legacy a::b existing', () {
    test('commit succeeds keeping legacy profile, adds sender profile',
        () async {
      await Hive.box('viewer_profiles').put('profiles:local', [
        {'id': 'default', 'name': 'Home'},
        {'id': 'a::b', 'name': 'Legacy AB'},
      ]);
      final validated = _validate(
        _payloadMap(
          profile: const {'id': 'prof-b', 'name': 'Bee'},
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
            {'id': 'a::b', 'name': 'Legacy AB'},
          ],
        ),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.profileCreated, isTrue);
      final applied = await TransferHiveStore().commitPlan(plan);
      expect(applied, isTrue);
      final profiles = Hive.box('viewer_profiles').get('profiles:local') as List;
      expect(profiles.map((p) => (p as Map)['id']), [
        'default',
        'a::b',
        'prof-b',
      ]);
      expect(Hive.box<Map>('my_list').get('p:prof-b::s::1'), isNotNull);
    });

    test('crafted plan inventing a new legacy id is refused at commit',
        () async {
      await Hive.box('viewer_profiles').put('profiles:local', [
        {'id': 'default', 'name': 'Home'},
      ]);
      final plan = TransferMergePlan(
        transferId: 'c' * 64,
        preview: const TransferPreview(
          newRows: 0,
          updatedRows: 0,
          existingRows: 0,
          conflicts: 0,
          rejected: 0,
          settingsChanged: 0,
          profileCreated: true,
          profileConflict: false,
        ),
        writes: const [
          TransferWrite('viewer_profiles', 'profiles:local', [
            {'id': 'default', 'name': 'Home'},
            {'id': 'x::y', 'name': 'Forged Legacy'},
          ]),
        ],
        planHash: 'x',
      );
      await expectLater(
        TransferHiveStore().commitPlan(plan),
        throwsA(isA<TransferException>()),
      );
      final profiles = Hive.box('viewer_profiles').get('profiles:local') as List;
      expect(profiles.length, 1);
    });

    test('journal restoring existing legacy profile list succeeds', () async {
      await Hive.box('viewer_profiles').put('profiles:local', [
        {'id': 'default', 'name': 'Home'},
        {'id': 'a::b', 'name': 'Legacy AB'},
        {'id': 'prof-b', 'name': 'Bee'},
      ]);
      final journal = await Hive.openBox('transfer_journal');
      await journal.put('pending:${'e' * 64}', [
        {
          'box': 'viewer_profiles',
          'key': 'profiles:local',
          'existed': true,
          'value': [
            {'id': 'default', 'name': 'Home'},
            {'id': 'a::b', 'name': 'Legacy AB'},
          ],
          'addedProfileId': 'prof-b',
        },
      ]);
      final recovered = await TransferHiveStore().recoverPending();
      expect(recovered, 'e' * 64);
      final profiles = Hive.box('viewer_profiles').get('profiles:local') as List;
      expect(profiles.map((p) => (p as Map)['id']), ['default', 'a::b']);
    });
  });

  group('LOW orphan keyed a::b export does not leak into a', () {
    test('orphan bucket rows excluded, legit a rows kept', () async {
      // Proof identity s::1 belongs to bucket a (ambiguous
      // list-status remainders export only with such proof).
      await Hive.box<Map>('my_list').put('p:a::s::1', {
        'sourceId': 's',
        'id': '1',
      });
      // Proof identity s::1 belongs to bucket a (ambiguous
      // list-status remainders export only with such proof).
      await Hive.box<Map>('my_list').put('p:a::s::1', {
        'sourceId': 's',
        'id': '1',
      });
      await Hive.box('list_status').put('p:a::s::1', 'watching');
      // Orphan bucket a::b (profile no longer registered): its own
      // legacy keys are s::9 / s::show::c9 under the a::b prefix.
      await Hive.box('list_status').put('p:a::b::s::9', 'completed');
      await Hive.box<Map>('read_positions').put('p:a::s::show::c1', {
        'pos': 1,
        'total': 2,
      });
      await Hive.box<Map>('read_positions').put('p:a::b::s::show::c9', {
        'pos': 3,
        'total': 4,
      });
      final snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a', 'name': 'A'},
        profiles: const [
          {'id': 'a', 'name': 'A'},
        ],
      );
      expect(snapshot.listStatus.map((r) => r['key']), ['s::1']);
      expect(snapshot.readPositions.map((r) => r['key']), ['s::show::c1']);
    });

    test('keyed row with excess :: segments refused in payload plan', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'listStatus': [
              {'key': 'b::s::9', 'status': 'watching'},
              {'key': 's::ok', 'status': 'watching'},
            ],
            'readPositions': [
              {'key': 'b::s::show::c9', 'pos': 1, 'total': 2},
              {'key': 's::show::c1', 'pos': 1, 'total': 2},
            ],
          },
        ),
      );
      expect(validated.snapshot.listStatus.map((r) => r['key']), ['s::ok']);
      expect(validated.snapshot.readPositions.map((r) => r['key']), [
        's::show::c1',
      ]);
    });
  });

  group('LOW download remove race/cache', () {
    test('cache shared across store instances', () async {
      await ChapterDownloadStore.init();
      final a = ChapterDownloadStore();
      final b = ChapterDownloadStore();
      expect(b.all(), isEmpty);
      await a.put(_download('src|https://x/c1'));
      expect(b.all().map((d) => d.id), ['src|https://x/c1']);
      await a.remove(const EntityId('src|https://x/c1'));
      expect(b.all(), isEmpty);
    });

    test('concurrent remove and put of same id settle consistently',
        () async {
      await ChapterDownloadStore.init();
      final store = ChapterDownloadStore();
      final page = File('${dir.path}/page1.jpg');
      await page.writeAsString('x');
      await store.put(
        _download('src|https://x/c1', pagePaths: [page.path]),
      );
      final removing = store.remove(const EntityId('src|https://x/c1'));
      final putting = store.put(_download('src|https://x/c1'));
      await Future.wait([removing, putting]);
      // Serialized mutations: remove ran first (started first), so
      // the later put record survives and is visible everywhere.
      expect(store.get(const EntityId('src|https://x/c1')), isNotNull);
      expect(ChapterDownloadStore().all().length, 1);
      expect(await page.exists(), isFalse);
    });
  });

  group('LOW TOCTOU revalidation inside commit lock', () {
    TransferMergePlan planFor(String transferId, String title) {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': title},
            ],
          },
        ),
      );
      // Distinct transfer ids per plan.
      final payload = ValidatedTransferPayload(
        transferId: transferId,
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

    test('revalidate false inside lock refuses before any write', () async {
      final plan = planFor('f' * 64, 'One');
      await expectLater(
        TransferHiveStore().commitPlan(plan, revalidate: () => false),
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'preview_stale',
          ),
        ),
      );
      expect(Hive.box<Map>('my_list').get('s::1'), isNull);
    });

    test('second commit revalidates after first commit lands', () async {
      final first = planFor('1' * 64, 'First');
      final second = planFor('2' * 64, 'Second');
      final store = TransferHiveStore();
      final firstFuture = store.commitPlan(first);
      // Revalidation must run inside the lock, after the first
      // commit: by then s::1 exists, so this plan is stale.
      final secondFuture = store.commitPlan(
        second,
        revalidate: () => Hive.box<Map>('my_list').get('s::1') == null,
      );
      expect(await firstFuture, isTrue);
      await expectLater(
        secondFuture,
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'preview_stale',
          ),
        ),
      );
      expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'First');
    });
  });
}
