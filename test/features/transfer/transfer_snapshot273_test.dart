// Siklus273: read_positions bucket default kunci
// 2-segmen s::show (Map sah-typed dan junk
// non-Map) dulu tereksport utuh / terlewat
// diam-diam, padahal produsen hanya menulis
// source::show::chapter + h:<md5> +
// bookmark:h:<md5>; 2-segmen bentuk list_status.
// Bucket default tak ambigu (orphan berawalan
// p:). Bentuk sah bertahan persis.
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
  test('pin273 posisi Map 2-segmen default fail-closed sah bertahan', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'page': 3});
    await box.put('h:0123456789abcdef0123456789abcdef', {'page': 6});
    await box.put('bookmark:h:0123456789abcdef0123456789abcdef', {'page': 7});
    await box.put('junkmeta', {'page': 1});
    expect(snap().readPositions.length, 4);
    await box.put('s::show', {'page': 9});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::show'), {'page': 9});
    await box.delete('s::show');
    expect(snap().readPositions.length, 4);
  });
  test('pin273 junk posisi 2-segmen default fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::chap', {'page': 3});
    expect(snap().readPositions.length, 1);
    await box.put('s::show', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::show'), 42);
    await box.delete('s::show');
    expect(snap().readPositions.length, 1);
  });
}
