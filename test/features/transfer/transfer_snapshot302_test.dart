// Siklus302: field gambar _imageUrl httpsOnly
// ber-host underscore/non-label atau internal
// (localhost/IP privat/suffix internal/single-
// label) dulu tereksport snapshot lalu dibuang
// diam-diam payload clean _safeUrl; junkHttpImage
// siklus301 hanya menangkap whitespace/backslash/
// skema/host kosong/userinfo/port. Fail-closed
// sama; https publik/:443/IP publik/null/absen/
// relatif polos utuh.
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
  test('pin302 gambar host underscore/internal fail-closed publik/:443/IP publik/null/absen/relatif bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://cdn.example.com:443/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://8.8.8.8/c.jpg', 'thumbnail': 'https://example.com:443/t.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://bad_host.example.com/c.jpg',
      'https://localhost/c.jpg',
      'https://foo.localhost/c.jpg',
      'https://127.0.0.1/c.jpg',
      'https://192.168.1.1/c.jpg',
      'https://10.0.0.5/c.jpg',
      'https://172.16.0.9/c.jpg',
      'https://foo.local/c.jpg',
      'https://foo.internal/c.jpg',
      'https://foo.lan/c.jpg',
      'https://intranet/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://localhost/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner localhost');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://bad_host.example.com/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail underscore');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://192.168.1.1/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover IP privat');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
