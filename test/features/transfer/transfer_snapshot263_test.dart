// Siklus263: baris Map identitas-invalid di _ownedRows
// bawah kunci excess-segmen s::a::b dulu terlewat
// diam-diam karena syarat262 segments==2, padahal
// non-Map excess-segmen sudah fail-closed261 dan Map
// excess sah (id mengandung ::) tereksport; fail-closed
// sama seperti junk-row257/260/261/262. Metadata Map
// tanpa :: dan baris Map excess sah tidak disentuh.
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
  test('pin263 my_list Map excess identitas-invalid fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('s::a::b', {'sourceId': 's', 'id': 'a::b', 'title': 'B'});
    await box.put('meta_marker', {'seed': true});
    await box.put('s::c::d', {'sourceId': 's', 'title': 'C'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::c::d'), {'sourceId': 's', 'title': 'C'});
    await box.delete('s::c::d');
    expect(snap().myList.length, 2);
  });
  test('pin263 watch_history Map excess identitas-invalid fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    await box.put('s::x::y::z', {'sourceId': 42, 'showId': ''});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::x::y::z');
    expect(snap().history.length, 1);
  });
}
