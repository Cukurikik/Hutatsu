// Siklus297: field gambar spec payload _imageUrl
// httpsOnly (my_list cover/banner, watch_history
// cover/thumbnail, read_history cover) berskema
// http eksplisit dulu tereksport snapshot lalu
// dibuang diam-diam payload clean _safeUrl
// httpsOnly sehingga ekspor tampak lengkap
// padahal gambar hilang. Fail-closed yang sama;
// https/null/absen/relatif utuh, format URL lain
// residual tidak dinilai.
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
  test('pin297 gambar http fail-closed https/null/absen/relatif bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://example.com/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg', 'thumbnail': 'https://example.com/t.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': 'http://example.com/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover http');
    await my.delete('s::5');
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'HTTP://example.com/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner HTTP');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'http://example.com/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail http');
    await watch.delete('s::2');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'http://example.com/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch cover http');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'http://example.com/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover http');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
