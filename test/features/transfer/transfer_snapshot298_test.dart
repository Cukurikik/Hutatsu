// Siklus298: field gambar _imageUrl httpsOnly
// berskema eksplisit non-https (ftp/data/file/zm)
// + protocol-relative //host dulu tereksport
// snapshot lalu dibuang diam-diam payload clean
// _safeUrl httpsOnly; junkHttpImage siklus297
// hanya menangkap http://. Fail-closed sama;
// https/null/absen/relatif utuh.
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
  test('pin298 gambar skema non-https fail-closed https/null/absen/relatif bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'HTTPS://example.com/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg', 'thumbnail': 'https://example.com/t.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in ['ftp://example.com/c.jpg', 'data:image/png;base64,AAAA', 'file:///tmp/c.jpg', 'zm://example.com/c.jpg', '//example.com/c.jpg']) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'FTP://example.com/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner FTP');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'ftp://example.com/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail ftp');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': '//example.com/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover protocol-relative');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
