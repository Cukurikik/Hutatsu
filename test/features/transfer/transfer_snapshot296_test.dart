// Siklus296: my_list genres di atas 32 item dulu
// tereksport snapshot lalu dipotong diam-diam
// payload clean (stringList take(32)) sehingga
// ekspor tampak lengkap padahal genre rusak
// hilang; item <=64 sudah fail-closed siklus288.
// Fail-closed yang sama; persis 32/null/absen
// utuh.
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
  test('pin296 my_list genres over32 fail-closed sah bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'genres': ['Action']});
    await box.put('s::2', {'sourceId': 's', 'id': '2', 'genres': [for (var i = 0; i < 32; i++) 'g$i']});
    await box.put('s::3', {'sourceId': 's', 'id': '3', 'genres': null});
    await box.put('s::4', {'sourceId': 's', 'id': '4'});
    await box.put('s::5', {'sourceId': 's', 'id': '5', 'genres': <String>[]});
    expect(snap().myList.length, 5);
    await box.put('s::6', {'sourceId': 's', 'id': '6', 'genres': [for (var i = 0; i < 33; i++) 'g$i']});
    expect(snap, throwsA(isA<TransferException>()), reason: 's::6 genres 33');
    await box.delete('s::6');
    expect(snap().myList.length, 5);
  });
}
