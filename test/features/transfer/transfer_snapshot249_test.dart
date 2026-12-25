// Siklus249: list_status Box<Map> snapshot fail-closed,
// bukan status diam-diam terlewat; String/dynamic sah +
// tertutup/Map library sah tetap persis.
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

  test('pin249 list_status Map asing snapshot fail-closed utuh', () async {
    final box = await Hive.openBox<Map>('list_status');
    await box.put('s::1', {'status': 'watching'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::1'), {'status': 'watching'});
    expect(box.length, 1);
  });

  test('pin249 list_status Map kosong tetap fail-closed', () async {
    await Hive.openBox<Map>('list_status');
    expect(snap, throwsA(isA<TransferException>()));
  });

  test('pin249 list_status String sah + Map library persis', () async {
    final status = await Hive.openBox<String>('list_status');
    await status.put('s::1', 'watching');
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    final out = snap();
    expect(out.myList.single['title'], 'A');
    expect(out.listStatus.single['status'], 'watching');
  });
}
