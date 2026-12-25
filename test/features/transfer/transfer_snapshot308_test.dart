// Siklus308: field gambar _imageUrl httpsOnly ber-host numericish
// aton bukan dotted-quad bersih (pendek publik 8.8.8/8.1/8.8, hex
// 0x8.8.8.8, lima label/oktet>255) dulu tereksport snapshot lalu
// dibuang diam-diam payload clean isPublicHost. Fail-closed sama;
// 8.8.8.8/example.com/:443/null/absen/relatif utuh.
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
  test('pin308 gambar aton numericish bukan quad bersih fail-closed publik bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://8.8.8.8/c.jpg', 'banner': 'https://example.com/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg', 'banner': 'https://example.com:443/b.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://8.8.8/c.jpg',
      'https://8.1/c.jpg',
      'https://8.8/c.jpg',
      'https://0x8.8.8.8/c.jpg',
      'https://8.8.8.8.8/c.jpg',
      'https://256.8.8.8/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://8.8.8/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner aton pendek');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://0x8.8.8.8/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail hex');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://8.1/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover aton pendek');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
