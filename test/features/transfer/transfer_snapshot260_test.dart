// Siklus260: baris non-Map di _ownedRows (my_list/
// watch_history/read_history) bawah kunci hashed
// h:<md5> dulu terlewat diam-diam karena tanpa ::;
// fail-closed sama seperti junk-row259. Metadata
// tanpa :: dan baris hashed Map sah tidak disentuh.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp(); Hive.init(dir.path); });
  tearDown(() async { await Hive.deleteFromDisk(); if (dir.existsSync()) await dir.delete(recursive: true); });
  TransferSnapshot snap() => TransferHiveStore().snapshot(profile: const {'id': 'default', 'name': 'Home'});
  const hashed = 'h:0123456789abcdef0123456789abcdef';
  const hashedOk = 'h:fedcba9876543210fedcba9876543210';
  test('pin260 my_list hashed junk fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put(hashedOk, {'sourceId': 's', 'id': 'long', 'title': 'B'});
    await box.put('meta_marker', 'x');
    await box.put(hashed, 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get(hashed), 'junk');
    await box.delete(hashed);
    expect(snap().myList.length, 2);
  });
  test('pin260 watch_history hashed junk fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    await box.put(hashed, 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get(hashed), 42);
    await box.delete(hashed);
    expect(snap().history.length, 1);
  });
}
