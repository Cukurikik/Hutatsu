// Siklus305: field gambar _imageUrl httpsOnly ber-host
// internal trailing-dot (localhost./nas.local./
// svc.internal./router.) dulu tereksport snapshot lalu
// dibuang diam-diam payload clean _isInternalHost yang
// strip trailing-dot; junkHttpImage siklus302-304 hanya
// menangkap bentuk tanpa titik akhir. Fail-closed sama;
// https publik/example.com./8.8.8.8/:443/null/absen/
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
  test('pin305 gambar host internal trailing-dot fail-closed publik bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://example.com./b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg', 'banner': 'https://8.8.8.8/b.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com:443/c.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://localhost./c.jpg',
      'https://foo.localhost./c.jpg',
      'https://nas.local./c.jpg',
      'https://svc.internal./c.jpg',
      'https://router./c.jpg',
      'https://host.home.arpa./c.jpg',
      'https://nas.lan./c.jpg',
      'https://svc.corp./c.jpg',
      'https://svc.intranet./c.jpg',
      'https://svc.private./c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://localhost./b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner localhost.');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://nas.local./t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail nas.local.');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://svc.internal./c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover svc.internal.');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
