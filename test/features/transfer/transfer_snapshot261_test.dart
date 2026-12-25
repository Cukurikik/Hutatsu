// Siklus261: baris non-Map di _ownedRows bawah kunci
// identitas excess-segmen s::a::b (id mengandung ::,
// bentuk Map sah tereksport) dulu terlewat diam-diam
// karena syarat segments==2; fail-closed sama seperti
// junk-row257/260. Metadata tanpa :: dan baris Map
// excess-segmen sah tidak disentuh.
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
  test('pin261 my_list excess-segmen junk fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('s::a::b', {'sourceId': 's', 'id': 'a::b', 'title': 'B'});
    await box.put('meta_marker', 'x');
    await box.put('s::c::d', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::c::d'), 'junk');
    await box.delete('s::c::d');
    expect(snap().myList.length, 2);
  });
  test('pin261 watch_history excess-segmen junk fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    await box.put('s::x::y::z', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::x::y::z'), 42);
    await box.delete('s::x::y::z');
    expect(snap().history.length, 1);
  });
}
