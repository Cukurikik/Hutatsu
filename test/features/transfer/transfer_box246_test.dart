// Siklus246: box target asing/bertipelain fail-closed
// TransferException zero-write utuh, box sah round-trip persis.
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
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  TransferMergePlan plan() {
    final payload = validateTransferPayload(
      utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: const TransferSnapshot(
              profile: {'id': 'prof-b', 'name': 'Bee'},
              myList: [
                {'sourceId': 's', 'id': '1', 'title': 'A'},
              ],
              history: [],
              settings: {},
            ),
            transferId: 'b' * 64,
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
      targetProfileId: 'default',
      applySettings: false,
    );
  }

  test('pin246 my_list int asing fail-closed utuh zero-write', () async {
    final p = plan();
    final box = await Hive.openBox<int>('my_list');
    await box.put('keep', 7);
    await expectLater(
      TransferHiveStore().commitPlan(p),
      throwsA(isA<TransferException>()),
    );
    expect(box.get('keep'), 7);
    expect(box.length, 1);
    expect(await TransferHiveStore().alreadyApplied(p.transferId), isFalse);
  });

  test('pin246 my_list String bertipelain fail-closed utuh', () async {
    final p = plan();
    final box = await Hive.openBox<String>('my_list');
    await box.put('keep', 'yes');
    await expectLater(
      TransferHiveStore().commitPlan(p),
      throwsA(isA<TransferException>()),
    );
    expect(box.get('keep'), 'yes');
    expect(box.length, 1);
  });

  test('pin246 my_list Map sah commit round-trip persis', () async {
    await Hive.openBox<Map>('my_list');
    final p = plan();
    expect(await TransferHiveStore().commitPlan(p), isTrue);
    expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'A');
    expect(await TransferHiveStore().alreadyApplied(p.transferId), isTrue);
  });
}
