// Siklus303: field gambar _imageUrl httpsOnly
// ber-host IPv6 literal internal/translator
// ([::1]/link-local/ULA/mapped-privat/NAT64/
// multicast/documentation) dulu tereksport
// snapshot lalu dibuang diam-diam payload clean
// _safeUrl; junkHttpImage siklus302 hanya
// menangkap host non-IPv6. Fail-closed sama;
// https publik/IPv6 publik/:443/null/absen/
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
  test('pin303 gambar host IPv6 internal fail-closed publik/IPv6 publik/:443/null/absen/relatif bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'cover': 'https://example.com/c.jpg', 'banner': 'https://[2606:4700:4700::1111]/b.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'cover': null});
    await my.put('s::3', {'sourceId': 's', 'id': '3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'cover': 'covers/rel.jpg'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://8.8.8.8/c.jpg', 'thumbnail': 'https://example.com:443/t.jpg'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'cover': 'https://example.com/c.jpg'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://[::1]/c.jpg',
      'https://[::]/c.jpg',
      'https://[fe80::1]/c.jpg',
      'https://[fd00::1]/c.jpg',
      'https://[fc00::1]/c.jpg',
      'https://[::ffff:127.0.0.1]/c.jpg',
      'https://[::ffff:10.0.0.5]/c.jpg',
      'https://[64:ff9b::a9fe:a9fe]/c.jpg',
      'https://[ff02::1]/c.jpg',
      'https://[2001:db8::1]/c.jpg',
      'https://[2001::1]/c.jpg',
    ]) {
      await my.put('s::5', {'sourceId': 's', 'id': '5', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my_list cover $bad');
      await my.delete('s::5');
    }
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'banner': 'https://[::1]/b.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my_list banner loopback v6');
    await my.delete('s::5');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'thumbnail': 'https://[fe80::1]/t.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch thumbnail link-local v6');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'cover': 'https://[fd00::1]/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read cover ULA v6');
    await read.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
