// Siklus326 plum: zm tanpa // (zm:title/3 zm:/title/3
// plain) dulu tereksport snapshot tanpa penolakan
// (probe basis325 threw=false); otoritas absen
// non-kanonis ambigu antar-stack, url zm sah hanya
// zm://title/N. Fail-closed snapshot; zm://title/3,
// https:443/http:80/relatif/null utuh.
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
  test('pin326 zm tanpa // plain fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com:443/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'http://example.com:80/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'rel/path'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': null});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': 'https://example.com./6', 'cover': 'https://example.com./c.jpg'});
    expect(snap().myList.length, 6);
    for (final bad in ['zm:title/3', 'zm:/title/3', 'ZM:title/3', 'ZM:/title/3', 'zm:', 'zm:/']) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    expect(snap().myList.length, 6);
  });
}
