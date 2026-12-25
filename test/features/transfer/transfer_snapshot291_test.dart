// Siklus291: field _idStr spec payload maxLength
// 1024 over-length (sourceId/id/showId/episodeId/
// chapterId) dulu tereksport lalu dibuang diam-diam
// payload clean sehingga identitas hilang. Persis
// 1024/null/absen utuh; savedFrom (produsen maks
// 100 vs spec 64) ambigu tidak dinilai.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp(); Hive.init(dir.path); });
  tearDown(() async { await Hive.deleteFromDisk(); if (dir.existsSync()) await dir.delete(recursive: true); });
  TransferSnapshot snap() => TransferHiveStore().snapshot(profile: const {'id': 'default', 'name': 'Home'});
  final ok = 'a' * 1024;
  final over = '${ok}a';
  test('pin291 my_list idStr over-1024 fail-closed 1024 bertahan', () async {
    final box = await Hive.openBox<Map>('my_list');
    await box.put(hiveKey('$ok::$ok'), {'sourceId': ok, 'id': ok});
    expect(snap().myList.length, 1);
    await box.put(hiveKey('$over::2'), {'sourceId': over, 'id': '2'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'sourceId');
    await box.delete(hiveKey('$over::2'));
    await box.put(hiveKey('s::$over'), {'sourceId': 's', 'id': over});
    expect(snap, throwsA(isA<TransferException>()), reason: 'id');
    await box.delete(hiveKey('s::$over'));
    expect(snap().myList.length, 1);
  });
  test('pin291 history idStr over-1024 fail-closed', () async {
    final watch = await Hive.openBox<Map>('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'episodeId': ok});
    expect(snap().history.length, 1);
    await watch.put(hiveKey('s::$over'), {'sourceId': 's', 'showId': over});
    expect(snap, throwsA(isA<TransferException>()), reason: 'showId');
    await watch.delete(hiveKey('s::$over'));
    await watch.put('s::3', {'sourceId': 's', 'showId': '3', 'episodeId': over});
    expect(snap, throwsA(isA<TransferException>()), reason: 'episodeId');
    await watch.delete('s::3');
    final read = await Hive.openBox<Map>('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'chapterId': ok});
    expect(snap().readHistory.length, 1);
    await read.put(hiveKey('$over::2'), {'sourceId': over, 'showId': '2'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read sourceId');
    await read.delete(hiveKey('$over::2'));
    await read.put('s::3', {'sourceId': 's', 'showId': '3', 'chapterId': over});
    expect(snap, throwsA(isA<TransferException>()), reason: 'chapterId');
    await read.delete('s::3');
    expect(snap().readHistory.length, 1);
  });
}
