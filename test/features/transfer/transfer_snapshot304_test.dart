// Siklus304: field gambar _imageUrl httpsOnly ber-host aton
// pendek (127.1/10.1/192.168.1/0x7f.1/0177.1), wildcard DNS
// (nip.io/sslip.io) dan alamat internal tertanam di hostname
// (evil.127.0.0.1.example.com, x-192-168-1-9.example.com,
// 2130706433.example.com) dulu tereksport snapshot lalu
// dibuang diam-diam payload clean _isInternalHost;
// junkHttpImage siklus302-303 hanya menangkap host literal.
// Fail-closed sama; https publik/8.8.8.8/2024.12.example.com/
// :443/null/absen/relatif polos utuh.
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
  test('pin304 gambar host aton/wildcard/embedded internal fail-closed publik bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://8.8.8.8/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg', 'banner': 'https://2024.12.example.com/b.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com:443/c.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://127.1/c.jpg',
      'https://10.1/c.jpg',
      'https://192.168.1/c.jpg',
      'https://0x7f.1/c.jpg',
      'https://0177.1/c.jpg',
      'https://127.0.0.1.nip.io/c.jpg',
      'https://127-0-0-1.sslip.io/c.jpg',
      'https://evil.127.0.0.1.example.com/c.jpg',
      'https://x-192-168-1-9.example.com/c.jpg',
      'https://2130706433.example.com/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://127.1/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner aton');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://127-0-0-1.sslip.io/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail sslip');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://10.1/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover aton');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
