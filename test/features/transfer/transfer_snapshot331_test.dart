// Siklus331 plum: zm skema/kind case non-kanonis +
// id kind ZKind bukan (mal|al|tmdb):<positif kanonis>
// plain dulu tereksport snapshot tanpa penolakan
// (probe basis330 threw=false 12 bentuk); parseShow
// ZmodeIds case-sensitive, kind ZKind anime/movie/
// tv/manga/novel, id mal/al/tmdb:<n>. Kontrol
// title/3, title/3/ep/2, anime/mal:1, anime/mal:1/
// ep/2, novel/al:1, movie/tmdb:1/ep/1, https:443/
// http:80/relatif/null utuh; whitelist kind penuh
// residual.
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
  test('pin331 zm case/id ZKind non-kanonis plain fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com:443/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'http://example.com:80/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://title/3/ep/2'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': 'zm://anime/mal:1'});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': 'zm://anime/mal:1/ep/2'});
    await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': 'zm://novel/al:1'});
    await my.put('s::8', {'sourceId': 's', 'id': '8', 'url': 'zm://movie/tmdb:1/ep/1'});
    await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': 'rel/path'});
    await my.put('s::10', {'sourceId': 's', 'id': '10', 'url': null});
    expect(snap().myList.length, 10);
    for (final bad in ['ZM://anime/mal:1', 'zm://ANIME/mal:1', 'zm://Anime/mal:1', 'zm://anime/MAL:1', 'zm://anime/mal:abc', 'zm://anime/mal:0', 'zm://anime/mal:01', 'zm://anime/mal:-1', 'zm://novel/al:xyz', 'zm://movie/tmdb:0', 'zm://anime/123', 'zm://anime/foo:1']) {
      await my.put('s::11', {'sourceId': 's', 'id': '11', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::11');
    }
    expect(snap().myList.length, 10);
  });
}
