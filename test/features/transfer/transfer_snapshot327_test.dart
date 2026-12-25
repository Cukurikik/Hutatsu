// Siklus327 plum: zm otoritas non-kanonis (port/IP/
// localhost/dot/underscore/persen/bracket) plain dulu
// tereksport snapshot tanpa penolakan (probe basis326
// threw=false); otoritas zm sah hanya label kind
// tunggal, ambigu antar-stack fail-closed. Kontrol
// zm://title/3, zm://anime/mal:1, https:443/http:80/
// relatif/null/single-dot utuh.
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
  test('pin327 zm otoritas non-kanonis plain fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com:443/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'http://example.com:80/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://anime/mal:1'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': 'rel/path'});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': null});
    await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': 'https://example.com./7', 'cover': 'https://example.com./c.jpg'});
    expect(snap().myList.length, 7);
    for (final bad in ['zm://title:443/3', 'zm://title:/3', 'zm://127.0.0.1/3', 'zm://localhost/3', 'zm://LOCALHOST/3', 'zm://.title/3', 'zm://ti_tle/3', 'zm://%74itle/3', 'zm://[::1]/3', 'zm://title./3', 'zm://ti.tle/3']) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    expect(snap().myList.length, 7);
  });
}
