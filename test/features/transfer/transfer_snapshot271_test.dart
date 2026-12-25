// Siklus271: posisi Map sah-typed bawah namespace
// identitas bookmark:/h: bentuk non-md5 (bookmark:xyz,
// h:xyz) dan status String bawah h:xyz dulu tereksport
// utuh, padahal produsen hanya menulis
// bookmark:h:<md5> + h:<md5> dan junk non-typed bentuk
// sama sudah fail-closed siklus270. Bentuk md5 sah +
// metadata tanpa prefix + baris sah bertahan persis.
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
  test('pin271 posisi Map bookmark/h non-md5 fail-closed md5 sah bertahan', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'page': 3});
    await box.put('bookmark:h:0123456789abcdef0123456789abcdef', {'page': 7});
    await box.put('h:0123456789abcdef0123456789abcdef', {'page': 6});
    await box.put('junkmeta', {'page': 1});
    expect(snap().readPositions.length, 4);
    await box.put('bookmark:xyz', {'page': 9});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('bookmark:xyz'), {'page': 9});
    await box.delete('bookmark:xyz');
    await box.put('h:xyz', {'page': 8});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('h:xyz');
    expect(snap().readPositions.length, 4);
  });
  test('pin271 status String h non-md5 fail-closed md5 sah bertahan', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::show', 'reading');
    await box.put('h:0123456789abcdef0123456789abcdef', 'paused');
    expect(snap().listStatus.length, 2);
    await box.put('h:xyz', 'paused');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('h:xyz'), 'paused');
    await box.delete('h:xyz');
    expect(snap().listStatus.length, 2);
  });
}
