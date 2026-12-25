// Siklus269: read_positions Map embedded-key mismatch
// bawah kunci bucket default segmen-kosong 3-segmen
// (s::::chap / s::show::) dulu terlewat diam-diam di
// continue embedded-mismatch _ownedKeyed, padahal
// kunci sama embedded cocok fail-closed siklus266
// dan bucket default tak ambigu. Mismatch semua
// non-kosong + baris sah bertahan persis.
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
  test('pin269 embedded mismatch kunci segmen-kosong fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'key': 's::show::chap', 'page': 3});
    await box.put('src::show::ch1', {'key': 'p:other::evil', 'page': 5});
    expect(snap().readPositions.length, 1);
    await box.put('s::::chap', {'key': 'lain', 'page': 1});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::::chap'), {'key': 'lain', 'page': 1});
    await box.delete('s::::chap');
    await box.put('s::show::', {'key': 42, 'page': 1});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::show::');
    expect(snap().readPositions.length, 1);
  });
  test('pin269 embedded mismatch segmen-kosong kedua bentuk', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'page': 3});
    expect(snap().readPositions.length, 1);
    await box.put('::show::chap', {'key': 's::show::chap', 'page': 1});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('::show::chap');
    expect(snap().readPositions.length, 1);
  });
}
