// Siklus270: junk non-Map/non-String bawah namespace
// identitas bookmark:/h: bentuk non-md5 (bookmark:xyz,
// bookmark:, h:xyz) dulu terlewat diam-diam di cabang
// junk _ownedKeyed, padahal produsen hanya menulis
// bookmark:h:<md5> + h:<md5> dan bentuk md5 junk sudah
// fail-closed siklus259. Metadata tanpa prefix +
// baris sah bertahan persis.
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
  test('pin270 posisi junk bookmark/h non-md5 fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'page': 3});
    await box.put('junkmeta', 'junk');
    expect(snap().readPositions.length, 1);
    await box.put('bookmark:xyz', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('bookmark:xyz'), 'junk');
    await box.delete('bookmark:xyz');
    await box.put('h:xyz', 42);
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('h:xyz');
    expect(snap().readPositions.length, 1);
  });
  test('pin270 status junk h non-md5 fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::show', 'reading');
    expect(snap().listStatus.length, 1);
    await box.put('h:xyz', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('h:xyz'), 42);
    await box.delete('h:xyz');
    expect(snap().listStatus.length, 1);
  });
}
