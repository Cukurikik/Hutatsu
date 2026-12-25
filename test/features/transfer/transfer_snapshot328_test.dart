// Siklus328 plum: zm path/id non-kanonis (id absen/kosong,
// segmen kosong/dot, query/fragment, persen, trailing
// slash) plain dulu tereksport snapshot tanpa penolakan
// (probe basis327 threw=false); zm sah hanya
// zm://<kind>/<id>[/segmen...] tanpa bentuk ambigu.
// Kontrol zm://title/3, zm://anime/mal:1,
// zm://anime/mal:1/ep/2, https:443/http:80/relatif/null/
// single-dot utuh.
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
  test('pin328 zm path non-kanonis plain fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com:443/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'http://example.com:80/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://anime/mal:1'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': 'zm://anime/mal:1/ep/2'});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': 'rel/path'});
    await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': null});
    await my.put('s::8', {'sourceId': 's', 'id': '8', 'url': 'https://example.com./8', 'cover': 'https://example.com./c.jpg'});
    expect(snap().myList.length, 8);
    for (final bad in ['zm://title', 'zm://title/', 'zm://title//3', 'zm://title/./3', 'zm://title/../3', 'zm://title/3?x=1', 'zm://title/3#frag', 'zm://title/%33', 'zm://title/3/']) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    expect(snap().myList.length, 8);
  });
}
