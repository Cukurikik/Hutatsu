// Siklus262: baris Map di _ownedRows bawah kunci
// identitas persis s::1 / hashed h:<md5> dengan
// sourceId/id hilang/non-String/kosong dulu terlewat
// diam-diam sehingga ekspor tampak lengkap padahal
// baris rusak hilang; fail-closed sama seperti
// junk-row257/260/261. Metadata Map tanpa :: dan
// baris Map sah tidak disentuh.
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
  test('pin262 my_list Map identitas-invalid fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('meta_marker', {'seed': true});
    await box.put('s::2', {'sourceId': 's', 'title': 'B'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::2'), {'sourceId': 's', 'title': 'B'});
    await box.delete('s::2');
    expect(snap().myList.length, 1);
  });
  test('pin262 watch_history hashed Map identitas-invalid fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    await box.put('h:0123456789abcdef0123456789abcdef', {'sourceId': 42, 'showId': ''});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('h:0123456789abcdef0123456789abcdef');
    expect(snap().history.length, 1);
  });
}
