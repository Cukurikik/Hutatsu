// Siklus267: keyed bucket default excess-segmen
// dengan segmen kosong (status String s::::b /
// s::a::, posisi Map s::::show::chap) dulu terlewat
// diam-diam di cabang excess continue _ownedKeyed,
// padahal segmen kosong tak pernah source/id/chapter
// sah dan bentuk persis-segmen kosong sudah
// fail-closed265/266; fail-closed yang sama hanya
// bucket default excess+kosong. Excess semua
// non-kosong, metadata tanpa ::, baris sah utuh.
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
  test('pin267 list_status String excess kosong fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::1', 'watching');
    await box.put('meta_marker', 7);
    await box.put('s::a::b', 'watching');
    expect(snap().listStatus.length, 1);
    await box.put('s::::b', 'watching');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::::b'), 'watching');
    await box.delete('s::::b');
    await box.put('s::a::', 'watching');
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::a::');
    expect(snap().listStatus.length, 1);
  });
  test('pin267 read_positions Map excess kosong fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'key': 's::show::chap', 'page': 3});
    await box.put('meta_marker', 'x');
    await box.put('s::show::chap::x', {'page': 2});
    expect(snap().readPositions.length, 1);
    await box.put('s::::show::chap', {'page': 1});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::::show::chap'), {'page': 1});
    await box.delete('s::::show::chap');
    expect(snap().readPositions.length, 1);
  });
}
