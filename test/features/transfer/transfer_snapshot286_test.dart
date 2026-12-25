// Siklus286: watch_history malId di atas max spec
// payload _trackerId (2147483647) dulu tereksport
// lalu di-clamp/drop diam-diam di payload sehingga
// riwayat rusak berpindah tampak sah; produsen
// watch_history put hanya MalId int/null dalam
// rentang spec, sama my_list siklus285. Nilai
// persis max/null/absen utuh. score/releaseYear
// ambigu merge cloud tidak dinilai.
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
  test('pin286 watch_history malId over-max fail-closed max persis bertahan', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': 'A', 'malId': 2147483647, 'positionMs': 5000, 'durationMs': 60000, 'updatedAt': 1000});
    await box.put('s::2', {'sourceId': 's', 'showId': '2', 'showTitle': 'B', 'malId': null});
    await box.put('s::3', {'sourceId': 's', 'showId': '3', 'showTitle': 'C'});
    expect(snap().history.length, 3);
    for (final junk in <int>[2147483648, 9999999999]) {
      await box.put('s::4', {'sourceId': 's', 'showId': '4', 'showTitle': 'D', 'malId': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: '$junk');
      await box.delete('s::4');
    }
    expect(snap().history.length, 3);
  });
}
