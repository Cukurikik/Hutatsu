// Siklus283: isAdult hadir non-null tapi junk
// (non-bool) di watch_history/read_history/
// read_positions dulu tereksport lalu dibersihkan
// diam-diam di payload (spec _bool drop) sehingga
// baris rusak berpindah tampak sah; produsen
// history tidak menulis isAdult, stamp merge
// hanya bool true, sama seperti my_list siklus279.
// bool/null/absen utuh.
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
  test('pin283 isAdult junk history/readHistory/readPositions fail-closed sah bertahan', () async {
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': 'A', 'isAdult': true});
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'showTitle': 'B', 'isAdult': null});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'title': 'A', 'isAdult': false});
    final pos = await Hive.openBox('read_positions');
    await pos.put('s::1::c1', {'pos': 3, 'total': 10, 'read': false, 'isAdult': true});
    expect(snap().history.length, 2);
    expect(snap().readHistory.length, 1);
    expect(snap().readPositions.length, 1);
    for (final junk in <Object>['yes', 1, 0, ['true']]) {
      await watch.put('s::3', {'sourceId': 's', 'showId': '3', 'showTitle': 'C', 'isAdult': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'watch $junk');
      await watch.delete('s::3');
      await read.put('s::3', {'sourceId': 's', 'showId': '3', 'title': 'C', 'isAdult': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'read $junk');
      await read.delete('s::3');
      await pos.put('s::3::c1', {'pos': 1, 'total': 2, 'read': false, 'isAdult': junk});
      expect(snap, throwsA(isA<TransferException>()), reason: 'pos $junk');
      await pos.delete('s::3::c1');
    }
    expect(snap().history.length, 2);
  });
}
