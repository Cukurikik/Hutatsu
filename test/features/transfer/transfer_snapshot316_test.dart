// Siklus316 plum: url plain IPv6 Teredo/NAT64/6to4-privat/
// SIIT dulu tereksport snapshot lalu dibuang diam-diam
// payload clean _safeUrl _isInternalHost (junkPlainUrl hanya
// isPublicHost). Fail-closed sama cermin subset itu;
// publik/IPv6 publik/zm/relatif/null utuh.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });
  TransferSnapshot snap() => TransferHiveStore()
      .snapshot(profile: const {'id': 'default', 'name': 'Home'});
  test('pin316 plain ipv6 teredo nat64 6to4 siit fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'https://[2606:4700:4700::1111]/x'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': null});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'episodeUrl': 'https://example.com/e1'});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://[2001:0:4136:e378:8000:63bf:3fff:fdd2]/x',
      'https://[64:ff9b::808:808]/x',
      'https://[2002:0a00:1::]/x',
      'https://[::ffff:0:808:808]/x',
      'http://[2001:0::1]/x',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'showUrl': 'https://[64:ff9b::808:808]/x'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch showUrl nat64');
    await watch.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
