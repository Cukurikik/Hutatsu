// Siklus307: field gambar _imageUrl httpsOnly ber-host
// dashed-quad internal tertanam di dalam label
// berprefix/sufiks huruf (x192-168-1-9y) dulu
// tereksport snapshot lalu dibuang diam-diam payload
// clean regex dashed _isInternalHost; window segmen
// junkHttpImage lolos bentuk ini.
// Fail-closed sama; https publik/example.com/
// x8-8-8-8y/8.8.8.8/:443/null/absen/relatif utuh.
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
  test('pin307 gambar dashed internal dalam label fail-closed publik bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://x8-8-8-8y.example.com/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg', 'banner': 'https://8.8.8.8/b.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com:443/c.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://x192-168-1-9y.example.com/c.jpg',
      'https://foo192-168-1-9bar.example.com/c.jpg',
      'https://x172-16-0-9y.example.com/c.jpg',
      'https://x100-64-1-9y.example.com/c.jpg',
      'https://x198-18-1-9y.example.com/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://x192-168-1-9y.example.com/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner dashed internal');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://x192-168-1-9y.example.com/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail dashed internal');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://x192-168-1-9y.example.com/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover dashed internal');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
