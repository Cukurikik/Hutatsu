// Siklus265: junk keyed di _ownedKeyed bawah kunci
// identitas segmen-kosong (status s:: / ::1, posisi
// s::show:: / s::::chap) dulu terlewat diam-diam
// karena syarat258-259 segmen semua non-empty,
// padahal segmen kosong tak pernah source/id/chapter
// sah; fail-closed sama seperti junk-row264.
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
  test('pin265 list_status non-String segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::1', 'watching');
    await box.put('meta_marker', 7);
    await box.put('s::', 7);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::'), 7);
    await box.delete('s::');
    await box.put('::1', 7);
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('::1');
    expect(snap().listStatus.length, 1);
  });
  test('pin265 read_positions non-Map segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'key': 's::show::chap', 'page': 3});
    await box.put('meta_marker', 'x');
    await box.put('s::show::', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::show::'), 'junk');
    await box.delete('s::show::');
    await box.put('s::::chap', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::::chap');
    expect(snap().readPositions.length, 1);
  });
}
