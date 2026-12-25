// Siklus329 plum: zm kind ZKind ep non-kanonis (ep/abc,
// ep/0, ep/-1, ep/01, ep/+1, ep/1.5, ep tanpa n,
// ep/2/extra, segmen bukan ep) plain dulu tereksport
// snapshot tanpa penolakan (probe basis328 threw=false);
// zm ZKind sah hanya /<id> atau /<id>/ep/<n positif
// kanonis>. Kontrol anime/mal:1, anime/mal:1/ep/2,
// title/3 generik, novel/al:1, movie/tmdb:1/ep/1,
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
  test('pin329 zm ZKind ep non-kanonis plain fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com:443/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'http://example.com:80/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://anime/mal:1'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://anime/mal:1/ep/2'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': 'zm://title/3'});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': 'zm://novel/al:1'});
    await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': 'zm://movie/tmdb:1/ep/1'});
    await my.put('s::8', {'sourceId': 's', 'id': '8', 'url': 'rel/path'});
    await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': null});
    expect(snap().myList.length, 9);
    for (final bad in ['zm://anime/mal:1/ep/abc', 'zm://anime/mal:1/ep/0', 'zm://anime/mal:1/ep/-1', 'zm://anime/mal:1/ep/01', 'zm://anime/mal:1/ep/+1', 'zm://anime/mal:1/ep/1.5', 'zm://anime/mal:1/ep', 'zm://anime/mal:1/ep/2/extra', 'zm://anime/mal:1/xyz/2', 'zm://manga/mal:1/ep/abc', 'zm://tv/tmdb:1/ep/0']) {
      await my.put('s::10', {'sourceId': 's', 'id': '10', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::10');
    }
    expect(snap().myList.length, 9);
  });
}
