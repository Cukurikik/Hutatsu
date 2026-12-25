// Siklus292: my_list score/releaseYear hadir non-null
// junk dulu tereksport lalu dibuang/di-clamp diam-diam
// payload clean (spec score integer 0..100,
// releaseYear integer 1900..2100 dropOutOfRange).
// Bentuk sah produsen utuh: score int 0..100 +
// double integral JS-shaped (fromJson num toleran),
// releaseYear int/double integral/string 4-digit
// 1900..2100 (toleransi _releaseYearFromJson).
// null/absen + non-num ambigu pin279/280 utuh.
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
  test('pin292 my_list score junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'score': 0});
    await box.put('s::2', {'sourceId': 's', 'id': '2', 'score': 100});
    await box.put('s::3', {'sourceId': 's', 'id': '3', 'score': 85.0});
    await box.put('s::4', {'sourceId': 's', 'id': '4', 'score': null});
    expect(snap().myList.length, 4);
    for (final junk in [101, -1, 85.5]) {
      await box.put('s::9', {'sourceId': 's', 'id': '9', 'score': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'score $junk');
      await box.delete('s::9');
    }
    expect(snap().myList.length, 4);
  });
  test('pin292 my_list releaseYear junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'releaseYear': 1900});
    await box.put('s::2', {'sourceId': 's', 'id': '2', 'releaseYear': 2100});
    await box.put('s::3', {'sourceId': 's', 'id': '3', 'releaseYear': 2020.0});
    await box.put('s::4', {'sourceId': 's', 'id': '4', 'releaseYear': '2020'});
    await box.put('s::5', {'sourceId': 's', 'id': '5', 'releaseYear': null});
    expect(snap().myList.length, 5);
    for (final junk in [1899, 2101, 2020.5]) {
      await box.put('s::9', {'sourceId': 's', 'id': '9', 'releaseYear': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'releaseYear $junk');
      await box.delete('s::9');
    }
    expect(snap().myList.length, 5);
  });
}
