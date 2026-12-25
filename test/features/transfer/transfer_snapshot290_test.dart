// Siklus290: field url/imageUrl spec payload maxLength
// 4096 over-length dulu tereksport lalu dibuang
// diam-diam payload clean. Persis 4096/null/absen
// utuh; format URL tidak dinilai.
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
  final ok = 'https://example.com/${'a' * (4096 - 20)}';
  final over = '${ok}a';
  test('pin290 my_list url over-4096 fail-closed 4096 bertahan', () async {
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'cover': ok, 'banner': ok, 'url': ok});
    expect(snap().myList.length, 1);
    for (final field in ['cover', 'banner', 'url']) {
      await box.put('s::2', {'sourceId': 's', 'id': '2', field: over});
      expect(snap, throwsA(isA<TransferException>()), reason: field);
      await box.delete('s::2');
    }
    expect(snap().myList.length, 1);
  });
  test('pin290 history url over-4096 fail-closed', () async {
    final watch = await Hive.openBox<Map>('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': ok, 'thumbnail': ok, 'showUrl': ok, 'episodeUrl': ok});
    expect(snap().history.length, 1);
    for (final field in ['cover', 'thumbnail', 'showUrl', 'episodeUrl']) {
      await watch.put('s::2', {'sourceId': 's', 'showId': '2', field: over});
      expect(snap, throwsA(isA<TransferException>()), reason: field);
      await watch.delete('s::2');
    }
    final read = await Hive.openBox<Map>('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': ok, 'cover': ok, 'chapterUrl': ok});
    expect(snap().readHistory.length, 1);
    for (final field in ['showUrl', 'cover', 'chapterUrl']) {
      await read.put('s::2', {'sourceId': 's', 'showId': '2', field: over});
      expect(snap, throwsA(isA<TransferException>()), reason: field);
      await read.delete('s::2');
    }
    expect(snap().readHistory.length, 1);
  });
}
