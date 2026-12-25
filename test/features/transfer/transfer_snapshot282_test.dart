// Siklus282: watch_history malId hadir non-null
// tapi junk (non-int/<1) dulu tereksport lalu
// dibersihkan diam-diam di payload (trackerId
// drop) sehingga riwayat rusak berpindah tampak
// sah; produsen watch_history put hanya menulis
// MalId int/null, sama seperti my_list malId
// siklus279. coverHeaders sah (sengaja
// dieksklusi payload, bisa bawa API key) dan
// null/absen utuh.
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
  test('pin282 watch_history malId junk fail-closed sah bertahan', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': 'A', 'malId': 123, 'coverHeaders': {'Referer': 'https://example.com/'}, 'positionMs': 5000, 'durationMs': 60000, 'updatedAt': 1000});
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'showTitle': 'B', 'malId': null});
    expect(snap().history.length, 2);
    for (final junk in <Object>['x', 0, -1, 1.5, true, ['1']]) {
      await box.put('s::3', {'sourceId': 's', 'showId': '3', 'showTitle': 'C', 'malId': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '');
      await box.delete('s::3');
    }
    expect(snap().history.length, 2);
  });
}
