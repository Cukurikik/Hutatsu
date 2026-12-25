// Siklus264: baris junk di _ownedRows bawah kunci
// identitas segmen-kosong (s:: / ::1 / s::::b) dulu
// terlewat diam-diam karena syarat257-263 segments>=2
// semua non-empty, padahal kunci ber-:: adalah bentuk
// identitas source::id dan segmen kosong tak pernah
// identitas sah; fail-closed sama seperti junk-row257.
// Metadata tanpa :: dan baris sah tidak disentuh.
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
  test('pin264 my_list non-Map segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('meta_marker', 'x');
    await box.put('s::', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::'), 'junk');
    await box.delete('s::');
    await box.put('::1', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('::1');
    expect(snap().myList.length, 1);
  });
  test('pin264 watch_history Map-invalid segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    await box.put('s::::b', {'sourceId': 's', 'title': 'B'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::::b'), {'sourceId': 's', 'title': 'B'});
    await box.delete('s::::b');
    expect(snap().history.length, 1);
  });
}
