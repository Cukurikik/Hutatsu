// Siklus294: list_status status String kosong /
// >64 char bawah kunci identitas s::id / h:<md5>
// dulu tereksport snapshot lalu dibuang diam-diam
// payload clean (_shortStr maxLength 64) sehingga
// ekspor tampak lengkap padahal status rusak
// hilang; produsen list_status_store hanya menulis
// status.name maks 9 char. Fail-closed yang sama;
// status sah + legacy planned/reading <=64 ambigu
// bertahan, metadata tanpa :: tidak disentuh.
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
  test('pin294 list_status status kosong over64 fail-closed sah bertahan', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::1', 'planning');
    await box.put('s::2', 'watching');
    await box.put('s::3', 'completed');
    await box.put('s::4', 'paused');
    await box.put('s::5', 'dropped');
    await box.put('h:0123456789abcdef0123456789abcdef', 'watching');
    await box.put('s::6', 'planned');
    await box.put('s::7', 'reading');
    await box.put('s::8', 'x' * 64);
    await box.put('metadata', '');
    expect(snap().listStatus.length, 10);
    await box.put('s::9', '');
    expect(snap, throwsA(isA<TransferException>()), reason: 's::9 kosong');
    await box.delete('s::9');
    await box.put('h:fedcba9876543210fedcba9876543210', 'x' * 65);
    expect(snap, throwsA(isA<TransferException>()), reason: 'h: over64');
    await box.delete('h:fedcba9876543210fedcba9876543210');
    await box.put('s::10', 'x' * 65);
    expect(snap, throwsA(isA<TransferException>()), reason: 's::10 over64');
    await box.delete('s::10');
    expect(snap().listStatus.length, 10);
  });
}
