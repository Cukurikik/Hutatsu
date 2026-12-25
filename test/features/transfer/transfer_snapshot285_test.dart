// Siklus285: my_list count di atas max spec payload
// (subCount/dubCount >100000) + tracker id di atas
// max (malId/anilistId/tmdbId >2147483647) dulu
// tereksport lalu di-clamp diam-diam di payload
// sehingga baris rusak berpindah tampak sah;
// produsen MediaItem hanya menulis count/tracker id
// dalam rentang spec. Nilai persis max/null/absen
// utuh. score/releaseYear ambigu tidak dinilai.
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
  test('pin285 my_list count tracker over-max fail-closed max persis bertahan', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A', 'subCount': 100000, 'dubCount': 100000, 'malId': 2147483647, 'anilistId': 2147483647, 'tmdbId': 2147483647});
    await box.put('s::2', {'sourceId': 's', 'id': '2', 'title': 'B', 'subCount': null, 'malId': null});
    expect(snap().myList.length, 2);
    for (final junk in <Map<String, dynamic>>[
      {'subCount': 100001}, {'dubCount': 999999999},
      {'malId': 2147483648}, {'anilistId': 9999999999},
      {'tmdbId': 2147483648},
    ]) {
      await box.put('s::3', {'sourceId': 's', 'id': '3', 'title': 'C', ...junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '$junk');
      await box.delete('s::3');
    }
    expect(snap().myList.length, 2);
  });
}
