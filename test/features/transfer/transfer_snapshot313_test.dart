// Siklus313 plum: field url non-gambar aton internal
// tertanam dulu tereksport snapshot lalu dibuang
// diam-diam payload clean _isInternalHost.
// Fail-closed sama; publik/zm/relatif/null/absen utuh.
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
  test('pin313 url aton internal tertanam fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com/1'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'https://8.8.8.8.example.com/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'https://2024.12.example.com/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://title/4'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': 'rel/path'});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': null});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'episodeUrl': 'https://example.com/e1'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'chapterUrl': 'https://example.com/c1'});
    expect(snap().myList.length, 6);
    for (final bad in [
      'https://127.1.example.com/x',
      'https://10.0.0.9.example.com/x',
      'https://2130706433.example.com/x',
      'https://0x7f000001.example.com/x',
      'https://192.168.1.example.com/x',
      'https://x.127.0.0.1.example.com/x',
    ]) {
      await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::7');
    }
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'showUrl': 'https://127.1.example.com/x'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch showUrl aton');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'chapterUrl': 'https://2130706433.example.com/c'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read chapterUrl integer');
    await read.delete('s::2');
    expect(snap().myList.length, 6);
  });
}
