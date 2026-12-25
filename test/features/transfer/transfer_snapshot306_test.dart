// Siklus306: field gambar _imageUrl httpsOnly ber-host
// TEST-NET-2 198.51.100.x (polos/dashed tertanam/
// IPv6-mapped) + mapped TEST-NET-3 203.0.113.x dulu
// tereksport snapshot lalu dibuang diam-diam payload
// clean _safeUrl isPublicHost; junkHttpImage hanya
// cermin _isInternalHost tanpa 198.51/203.0.
// Fail-closed sama; https publik/example.com/
// 8.8.8.8/:443/null/absen/relatif polos utuh.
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
  test('pin306 gambar host TEST-NET fail-closed publik bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://198.52.100.9/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg', 'banner': 'https://8.8.8.8/b.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com:443/c.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://198.51.100.9/c.jpg',
      'https://198.51.0.1/c.jpg',
      'https://198-51-100-9.example.com/c.jpg',
      'https://[::ffff:198.51.100.9]/c.jpg',
      'https://[::ffff:203.0.113.9]/c.jpg',
      'https://[::ffff:c633:6409]/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://198.51.100.9/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner TEST-NET-2');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://198.51.100.9/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail TEST-NET-2');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://198.51.100.9/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover TEST-NET-2');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
