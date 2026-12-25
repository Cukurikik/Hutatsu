// Siklus266: nilai sah-typed keyed di _ownedKeyed
// bawah kunci identitas segmen-kosong (status String
// s:: / ::1, posisi Map s::show:: / s::::chap) dulu
// tereksport utuh karena fail-closed265 hanya cabang
// junk non-String/non-Map, padahal segmen kosong tak
// pernah source/id/chapter sah; fail-closed sama.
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
  test('pin266 list_status String segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::1', 'watching');
    await box.put('meta_marker', 7);
    await box.put('s::', 'watching');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::'), 'watching');
    await box.delete('s::');
    await box.put('::1', 'watching');
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('::1');
    expect(snap().listStatus.length, 1);
  });
  test('pin266 read_positions Map segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'key': 's::show::chap', 'page': 3});
    await box.put('meta_marker', 'x');
    await box.put('s::show::', {'key': 's::show::', 'page': 1});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::show::'), {'key': 's::show::', 'page': 1});
    await box.delete('s::show::');
    await box.put('s::::chap', {'page': 1});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::::chap');
    expect(snap().readPositions.length, 1);
  });
}
