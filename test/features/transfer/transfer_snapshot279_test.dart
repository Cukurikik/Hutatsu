// Siklus279: baris identitas my_list dengan field
// count/stamp/tracker-id/bool hadir non-null tapi
// junk dulu tereksport lalu dibersihkan diam-diam
// di payload (di-clamp/dibuang) sehingga baris
// rusak berpindah tampak sah; produsen MediaItem
// hanya menulis int>=0 count/stamp, int>=1 tracker
// id, bool tmdbIsTv/isAdult, atau null. score/
// releaseYear merge cloud ambigu tidak dinilai.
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
  test('pin279 my_list count stamp tracker bool junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A', 'subCount': 12, 'dubCount': 3, 'savedAtMs': 1000, 'malId': 7, 'anilistId': 8, 'tmdbId': 9, 'tmdbIsTv': true, 'isAdult': false, 'score': null, 'releaseYear': null});
    await box.put('junkmeta', {'page': 1});
    expect(snap().myList.length, 1);
    for (final junk in <Map<String, dynamic>>[
      {'subCount': 'x'}, {'dubCount': -1}, {'savedAtMs': 1.5},
      {'malId': 0}, {'anilistId': 'x'}, {'tmdbId': -2},
      {'tmdbIsTv': 'yes'}, {'isAdult': 1},
    ]) {
      await box.put('s::2', {'sourceId': 's', 'id': '2', 'title': 'B', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '$junk');
      await box.delete('s::2');
    }
    expect(snap().myList.length, 1);
  });
  test('pin279 my_list null absen score year ambigu bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A', 'subCount': null, 'savedAtMs': null, 'malId': null, 'score': 'x', 'releaseYear': '2020'});
    expect(snap().myList.length, 1);
  });
}
