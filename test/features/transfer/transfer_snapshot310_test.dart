// Siklus310 plum: field url non-gambar http/https ber-userinfo +
// port nonstandar dulu tereksport snapshot lalu dibuang diam-diam
// payload clean _safeUrl. Fail-closed sama; https:443/http:80/
// polos/zm/relatif/null/absen utuh.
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
  test('pin310 url userinfo port nonstandar fail-closed sah bertahan',
      () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com:443/1'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'http://example.com:80/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'rel/path'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': null});
    await my.put('s::6', {'sourceId': 's', 'id': '6'});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'episodeUrl': 'https://example.com/e1'});
    final read = await Hive.openBox('read_history');
    await read.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'chapterUrl': 'https://example.com/c1'});
    expect(snap().myList.length, 6);
    for (final bad in [
      'https://user@example.com/x',
      'https://user:pass@example.com/x',
      'https://example.com:8443/x',
      'http://example.com:8080/x',
      'http://user@example.com:80/x',
    ]) {
      await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::7');
    }
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'showUrl': 'https://user@example.com/x'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch showUrl userinfo');
    await watch.delete('s::2');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'episodeUrl': 'https://example.com:8443/e'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch episodeUrl port');
    await watch.delete('s::2');
    await read.put('s::2', {'sourceId': 's', 'showId': '2', 'chapterUrl': 'http://example.com:8080/c'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'read chapterUrl port');
    await read.delete('s::2');
    expect(snap().myList.length, 6);
  });
}
