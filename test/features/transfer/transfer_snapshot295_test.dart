// Siklus295: my_list savedFrom String >100 char
// dulu tereksport snapshot lalu dibuang diam-diam
// payload clean (_shortStr maxLength 64) sehingga
// ekspor tampak lengkap padahal field rusak hilang;
// produsen share_link maxSavedFromLength=100.
// Fail-closed yang sama; 65-100 ambigu bertahan
// residual, persis 100/null/absen utuh.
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
  test('pin295 my_list savedFrom over100 fail-closed sah bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'savedFrom': 'mal'});
    await box.put('s::2', {'sourceId': 's', 'id': '2', 'savedFrom': 'x' * 64});
    await box.put('s::3', {'sourceId': 's', 'id': '3', 'savedFrom': 'x' * 100});
    await box.put('s::4', {'sourceId': 's', 'id': '4', 'savedFrom': null});
    await box.put('s::5', {'sourceId': 's', 'id': '5'});
    expect(snap().myList.length, 5);
    await box.put('s::6', {'sourceId': 's', 'id': '6', 'savedFrom': 'x' * 101});
    expect(snap, throwsA(isA<TransferException>()), reason: 's::6 over100');
    await box.delete('s::6');
    expect(snap().myList.length, 5);
  });
}
