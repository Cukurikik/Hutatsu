// Siklus293: timestamp savedAtMs/updatedAt/updatedMs
// far-future (>2100-01-01 UTC ms) dulu tereksport
// lalu di-clamp diam-diam ke nowMs payload clean
// (spec _stamp timestamp, _cleanValue clamp
// v>nowMs) sehingga baris rusak menang keep-newer
// tampak sah; produsen hanya menulis now ms.
// Persis batas/null/absen utuh.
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
  const maxStamp = 4102444800000;
  test('pin293 timestamp far-future fail-closed sah bertahan', () async {
    final my = await Hive.openBox<Map>('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'savedAtMs': 0});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'savedAtMs': maxStamp});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'savedAtMs': null});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showTitle': 'A', 'updatedAt': maxStamp});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'title': 'A', 'updatedMs': maxStamp});
    expect(snap().myList.length, 3);
    expect(snap().history.length, 1);
    expect(snap().readHistory.length, 1);
    await my.put('s::9', {'sourceId': 's', 'id': '9', 'savedAtMs': maxStamp + 1});
    expect(snap, throwsA(isA<TransferException>()), reason: 'savedAtMs far-future');
    await my.delete('s::9');
    await watch.put('s::9', {'sourceId': 's', 'showId': '9', 'showTitle': 'Z', 'updatedAt': 99999999999999});
    expect(snap, throwsA(isA<TransferException>()), reason: 'updatedAt far-future');
    await watch.delete('s::9');
    await read.put('s::9', {'sourceId': 's', 'showId': '9', 'title': 'Z', 'updatedMs': maxStamp + 1});
    expect(snap, throwsA(isA<TransferException>()), reason: 'updatedMs far-future');
    await read.delete('s::9');
    expect(snap().myList.length, 3);
  });
}
