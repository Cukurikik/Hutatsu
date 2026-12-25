// Siklus288: field shortStr spec payload maxLength 64
// over-length dulu tereksport lalu dibuang diam-diam
// payload clean. Nilai persis 64/null/absen utuh;
// savedFrom/score/releaseYear ambigu tidak dinilai.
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
  final ok = 'a' * 64;
  final over = 'a' * 65;
  test('pin288 my_list shortStr over-64 fail-closed 64 bertahan', () async {
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'type': ok, 'genres': [ok]});
    expect(snap().myList.length, 1);
    for (final field in ['type', 'dubBadge', 'imdbId', 'status']) {
      await box.put('s::2', {'sourceId': 's', 'id': '2', field: over});
      expect(snap, throwsA(isA<TransferException>()), reason: field);
      await box.delete('s::2');
    }
    await box.put('s::2', {'sourceId': 's', 'id': '2', 'genres': ['Action', over]});
    expect(snap, throwsA(isA<TransferException>()));
    await box.delete('s::2');
    expect(snap().myList.length, 1);
  });
  test('pin288 history category/type over-64 fail-closed', () async {
    final watch = await Hive.openBox<Map>('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'category': ok});
    expect(snap().history.length, 1);
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'category': over});
    expect(snap, throwsA(isA<TransferException>()));
    await watch.delete('s::2');
    final read = await Hive.openBox<Map>('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'type': ok});
    expect(snap().readHistory.length, 1);
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'type': over});
    expect(snap, throwsA(isA<TransferException>()));
    await read.delete('s::2');
    expect(snap().readHistory.length, 1);
  });
}
