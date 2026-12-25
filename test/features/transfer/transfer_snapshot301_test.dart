// Siklus301: field gambar _imageUrl httpsOnly
// ber-whitespace/control atau awalan backslash
// ganda dulu tereksport snapshot lalu dibuang
// diam-diam payload clean _safeUrl; junkHttpImage
// siklus300 hanya menangkap skema/host kosong/
// userinfo/port. Fail-closed sama; https polos/
// :443/null/absen/relatif polos utuh. Host
// underscore/internal residual tidak dinilai.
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
  test('pin301 gambar whitespace/backslash fail-closed https/:443/null/absen/relatif bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://example.com:443/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg', 'thumbnail': 'https://example.com:443/t.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      ' https://example.com/c.jpg',
      'https://example.com/c .jpg',
      'https://example.com/c.jpg ',
      'https://exa mple.com/c.jpg',
      'https://example.com/\tc.jpg',
      r'\\example.com\c.jpg',
      r'\\example.com/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': ' https://example.com/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner whitespace');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': r'\\example.com\t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail backslash');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://example.com/c .jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover whitespace');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
