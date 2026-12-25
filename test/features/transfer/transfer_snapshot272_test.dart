// Siklus272: status bawah namespace bookmark: (String
// sah-typed bookmark:xyz / bookmark:h:<md5> dan junk
// non-String bookmark:junk) dulu tereksport utuh /
// terlewat diam-diam, padahal namespace bookmark: hanya
// produsen read_positions bookmark:h:<md5>; list_status
// hanya source::id + h:<md5>. Bentuk sah bertahan persis.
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
  test('pin272 status String bookmark fail-closed sah bertahan', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::show', 'reading');
    await box.put('h:0123456789abcdef0123456789abcdef', 'paused');
    expect(snap().listStatus.length, 2);
    await box.put('bookmark:xyz', 'paused');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('bookmark:xyz'), 'paused');
    await box.delete('bookmark:xyz');
    await box.put('bookmark:h:0123456789abcdef0123456789abcdef', 'paused');
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('bookmark:h:0123456789abcdef0123456789abcdef');
    expect(snap().listStatus.length, 2);
  });
  test('pin272 junk status bookmark non-String fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::show', 'reading');
    expect(snap().listStatus.length, 1);
    await box.put('bookmark:junk', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('bookmark:junk'), 42);
    await box.delete('bookmark:junk');
    expect(snap().listStatus.length, 1);
  });
}
