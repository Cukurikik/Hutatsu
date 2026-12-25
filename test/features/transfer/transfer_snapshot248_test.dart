// Siklus248: box Map-valued terbuka Box<String> snapshot
// fail-closed, bukan baris diam-diam terlewat; list_status
// String sah + tertutup/Map sah tetap persis.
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

  TransferSnapshot snap() => TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      );

  test('pin248 my_list String asing snapshot fail-closed utuh', () async {
    final box = await Hive.openBox<String>('my_list');
    await box.put('s::1', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::1'), 'junk');
    expect(box.length, 1);
  });

  test('pin248 read_positions String asing snapshot fail-closed', () async {
    final box = await Hive.openBox<String>('read_positions');
    await box.put('s::1', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::1'), 'junk');
  });

  test('pin248 list_status String sah + Map sah terbaca persis', () async {
    final status = await Hive.openBox<String>('list_status');
    await status.put('s::1', 'watching');
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    final out = snap();
    expect(out.myList.single['title'], 'A');
    expect(out.listStatus.single['status'], 'watching');
  });
}
