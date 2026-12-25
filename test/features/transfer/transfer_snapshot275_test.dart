// Siklus275: baris Map identitas SAH _ownedRows
// bawah namespace h: non-md5 / bookmark: dulu
// ikut tereksport diam-diam (remainder tanpa ::
// lolos cek mismatch), padahal produsen library
// hanya source::id + h:<md5 persis identitasnya>
// dan bookmark: hanya produsen read_positions;
// junk bentuk sama fail-closed274. Legacy tanpa
// prefix + h:<md5> sah + baris sah bertahan.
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
  test('pin275 my_list Map sah h non-md5 dan bookmark fail-closed', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('legacy1', {'sourceId': 's', 'id': '9', 'title': 'L'});
    expect(snap().myList.length, 2);
    await box.put('h:xyz', {'sourceId': 's', 'id': '2', 'title': 'B'});
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('h:xyz'), {'sourceId': 's', 'id': '2', 'title': 'B'});
    await box.delete('h:xyz');
    await box.put('bookmark:xyz', {'sourceId': 's', 'id': '3', 'title': 'C'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('bookmark:xyz');
    expect(snap().myList.length, 2);
  });
  test('pin275 watch_history Map sah bookmark fail-closed', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1'});
    expect(snap().history.length, 1);
    await box.put('h:0123456789abcdef0123456789abcdef', {'sourceId': 's', 'showId': '2'});
    expect(snap().history.length, 2);
    await box.put('bookmark:xyz', {'sourceId': 's', 'showId': '3'});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('bookmark:xyz');
    expect(snap().history.length, 2);
  });
}
