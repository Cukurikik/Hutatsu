import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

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
    await Hive.openBox('privacy_prefs');
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  TransferMergePlan planFor({
    List<Map<String, dynamic>> myList = const [],
    List<Map<String, dynamic>> history = const [],
    Map<String, Map<String, dynamic>> settings = const {},
    String transferId = '',
    String target = 'default',
    bool applySettings = false,
  }) {
    final payload = validateTransferPayload(
      utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: TransferSnapshot(
              profile: const {'id': 'prof-b', 'name': 'Bee'},
              myList: myList,
              history: history,
              settings: settings,
            ),
            transferId: transferId.isEmpty ? 'a' * 64 : transferId,
            createdAtMs: 1,
          ),
        ),
      ),
    );
    final current = TransferHiveStore().snapshot(
      profile: const {'id': 'default', 'name': 'Home'},
      profiles: const [
        {'id': 'default', 'name': 'Home'},
      ],
      profilesKey: 'profiles:local',
    );
    return computeTransferPlan(
      payload: payload,
      current: current,
      targetProfileId: target,
      applySettings: applySettings,
    );
  }

  test('snapshot filters to the selected profile only (G1)', () async {
    final box = Hive.box<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'Default'});
    await box.put('p:prof-b::s::2', {
      'sourceId': 's',
      'id': '2',
      'title': 'Bee row',
    });
    await box.put('p:prof-a::s::3', {
      'sourceId': 's',
      'id': '3',
      'title': 'MARKER-OTHER',
    });
    await box.put('watch_history_pending', {'pending': true});
    final snapshot = TransferHiveStore().snapshot(
      profile: const {'id': 'prof-b', 'name': 'Bee'},
    );
    expect(snapshot.myList.length, 1);
    expect(snapshot.myList.single['title'], 'Bee row');
    final defaultSnapshot = TransferHiveStore().snapshot(
      profile: const {'id': 'default', 'name': 'Home'},
    );
    expect(defaultSnapshot.myList.length, 1);
    expect(defaultSnapshot.myList.single['title'], 'Default');
  });

  test('snapshot settings are allowlist-only, incognito excluded (G6)', () async {
    await Hive.box('privacy_prefs').put('incognito', true);
    await Hive.box('theme_prefs').put('accent', 7);
    final snapshot = TransferHiveStore().snapshot(
      profile: const {'id': 'default', 'name': 'Home'},
    );
    expect(snapshot.settings.containsKey('privacy_prefs'), isFalse);
    expect(snapshot.settings['theme_prefs'], {'accent': 7});
  });

  test('commit applies plan and marks transfer id (F4 idempotent)', () async {
    final plan = planFor(
      myList: [
        {'sourceId': 's', 'id': '1', 'title': 'A'},
      ],
    );
    final store = TransferHiveStore();
    expect(await store.commitPlan(plan), isTrue);
    expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'A');
    expect(await store.alreadyApplied(plan.transferId), isTrue);
    // Ack lost, sender retries same transferId: not applied twice.
    await Hive.box<Map>('my_list').put('s::1', {
      'sourceId': 's',
      'id': '1',
      'title': 'Changed locally',
    });
    expect(await store.commitPlan(plan), isFalse);
    expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'Changed locally');
  });

  test('F2 fault at every commit step rolls back fully', () async {
    await Hive.box<Map>('my_list').put('s::keep', {
      'sourceId': 's',
      'id': 'keep',
      'title': 'Keep',
    });
    await Hive.box('theme_prefs').put('accent', 1);
    final plan = planFor(
      myList: [
        {'sourceId': 's', 'id': '1', 'title': 'A'},
        {'sourceId': 's', 'id': '2', 'title': 'B'},
      ],
      history: [
        {'sourceId': 's', 'showId': '9', 'updatedAt': 5},
      ],
      settings: {
        'theme_prefs': {'accent': 99},
      },
      applySettings: true,
    );
    expect(plan.writes.length, greaterThanOrEqualTo(4));
    for (var step = 0; step < plan.writes.length; step++) {
      final store = TransferHiveStore(
        faultInjector: (s) {
          if (s == step) throw StateError('injected at $step');
        },
      );
      await expectLater(
        store.commitPlan(plan),
        throwsA(isA<TransferException>()),
        reason: 'step $step',
      );
      expect(
        Hive.box<Map>('my_list').keys.toSet(),
        {'s::keep'},
        reason: 'step $step',
      );
      expect(Hive.box<Map>('watch_history').isEmpty, isTrue);
      expect(Hive.box('theme_prefs').get('accent'), 1);
      expect(await store.alreadyApplied(plan.transferId), isFalse);
    }
    // And a clean run afterwards still succeeds.
    expect(await TransferHiveStore().commitPlan(plan), isTrue);
    expect(Hive.box('theme_prefs').get('accent'), 99);
  });

  test('F3 crash journal recovers to the before state', () async {
    await Hive.box<Map>('my_list').put('s::1', {
      'sourceId': 's',
      'id': '1',
      'title': 'Before',
    });
    final plan = planFor(
      history: [
        {'sourceId': 's', 'showId': '1', 'updatedAt': 10},
      ],
      transferId: 'b' * 64,
    );
    // Simulate a crash after snapshot + first write, before applied.
    final journal = await Hive.openBox('transfer_journal');
    await journal.put('pending:${plan.transferId}', [
      {
        'box': 'watch_history',
        'key': 's::1',
        'existed': false,
        'value': null,
      },
      {
        'box': 'my_list',
        'key': 's::1',
        'existed': true,
        'value': {'sourceId': 's', 'id': '1', 'title': 'Before'},
      },
    ]);
    await Hive.box<Map>('watch_history').put('s::1', {
      'sourceId': 's',
      'showId': '1',
      'updatedAt': 10,
    });
    await Hive.box<Map>('my_list').put('s::1', {
      'sourceId': 's',
      'id': '1',
      'title': 'Half-written',
    });
    final recovered = await TransferHiveStore().recoverPending();
    expect(recovered, plan.transferId);
    expect(Hive.box<Map>('watch_history').isEmpty, isTrue);
    expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'Before');
    expect(await TransferHiveStore().recoverPending(), isNull);
  });

  test('F3 journal of a finished commit is just cleared', () async {
    final journal = await Hive.openBox('transfer_journal');
    await journal.put('applied:${'c' * 64}', 'hash');
    await journal.put('pending:${'c' * 64}', const []);
    expect(await TransferHiveStore().recoverPending(), isNull);
    expect(journal.containsKey('pending:${'c' * 64}'), isFalse);
  });

  test('G6 incognito flag untouched by a settings commit', () async {
    await Hive.box('privacy_prefs').put('incognito', true);
    final plan = planFor(
      settings: {
        'theme_prefs': {'accent': 3},
      },
      applySettings: true,
    );
    await TransferHiveStore().commitPlan(plan);
    expect(Hive.box('privacy_prefs').get('incognito'), isTrue);
  });

  test('preview counts equal commit outcome (E8)', () async {
    await Hive.box<Map>('my_list').put('s::2', {
      'sourceId': 's',
      'id': '2',
      'title': 'Existing',
    });
    final plan = planFor(
      myList: [
        {'sourceId': 's', 'id': '1', 'title': 'New'},
        {'sourceId': 's', 'id': '2', 'title': 'Existing'},
        {'sourceId': 's', 'id': '3', 'title': 'Also new'},
      ],
    );
    expect(plan.preview.newRows, 2);
    expect(plan.preview.existingRows, 1);
    await TransferHiveStore().commitPlan(plan);
    expect(Hive.box<Map>('my_list').length, 3);
  });
  group('pin217 box tipe asing fail-closed', () {
    late Directory dir217;

    setUp(() async {
      await Hive.close();
      dir217 = await Directory.systemTemp.createTemp('pin217box1');
      Hive.init(dir217.path);
    });

    tearDown(() async {
      await Hive.close();
      if (dir217.existsSync()) dir217.deleteSync(recursive: true);
    });

    TransferSnapshot snap217() => TransferHiveStore().snapshot(
          profile: const {'id': 'default', 'name': 'Home'},
          profiles: const [
            {'id': 'default', 'name': 'Home'},
          ],
          profilesKey: 'profiles:local',
        );

    test('pin217 box Object? sah terbaca snapshot gate profil utuh',
        () async {
      final box = await Hive.openBox<Object?>('my_list');
      await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'Mine'});
      await box.put('p:other::s::2', {
        'sourceId': 's',
        'id': '2',
        'title': 'Other profile',
      });
      final snap = snap217();
      expect(snap.myList.length, 1);
      expect(snap.myList.single['title'], 'Mine');
      // Siklus257 menang atas pin217: baris non-Map bawah kunci
      // identitas = damaged fail-closed, bukan terlewat diam.
      await box.put('s::3', 'mistyped-row');
      expect(snap217, throwsA(isA<TransferException>()));
    });

    test('pin217 box Object sah terbaca snapshot', () async {
      final box = await Hive.openBox<Object>('my_list');
      await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'Mine'});
      expect(snap217().myList.length, 1);
    });

    test('pin217 box asing int snapshot kosong zero-write utuh', () async {
      final box = await Hive.openBox<int>('my_list');
      await box.put('sentinel', 7);
      // Siklus247 menang atas pin217: box asing terbuka =
      // damaged fail-closed, bukan snapshot kosong tampak lengkap.
      expect(snap217, throwsA(isA<TransferException>()));
      expect(box.get('sentinel'), 7);
      expect(box.length, 1);
    });

    test('pin217 journal Object? alreadyApplied tidak abort', () async {
      final journal = await Hive.openBox<Object?>('transfer_journal');
      await journal.put('applied:abc', true);
      expect(await TransferHiveStore().alreadyApplied('abc'), isTrue);
      expect(await TransferHiveStore().alreadyApplied('xyz'), isFalse);
    });
  });
}
