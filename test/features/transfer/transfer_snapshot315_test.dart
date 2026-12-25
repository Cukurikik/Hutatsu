// Siklus315 plum: field url kosong, zm ber-userinfo, dan
// skema eksplisit uri tak terparse dulu tereksport snapshot
// lalu dibuang diam-diam payload clean _safeUrl (cek kepala
// isEmpty/userInfo/uri null). Fail-closed sama cermin
// junkPlainUrl+junkHttpImage; publik/zm/relatif/null utuh.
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
  test('pin315 url kosong zm-userinfo uri-invalid fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'zm://title/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'rel/path'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': null});
    final watch = await Hive.openBox('watch_history');
    await watch.put('s::1', {'sourceId': 's', 'showId': '1', 'showUrl': 'https://example.com/1', 'episodeUrl': 'https://example.com/e1'});
    expect(snap().myList.length, 4);
    for (final bad in ['', 'zm://user@example.com/x', 'https://[::1/x', 'http://[::1/x']) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url <$bad>');
      await my.delete('s::9');
    }
    await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': 'https://example.com/9', 'cover': ''});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my cover kosong');
    await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': 'https://example.com/9', 'cover': 'https://[::1/c.jpg'});
    expect(snap, throwsA(isA<TransferException>()), reason: 'my cover uri-invalid');
    await my.delete('s::9');
    await watch.put('s::2', {'sourceId': 's', 'showId': '2', 'showUrl': ''});
    expect(snap, throwsA(isA<TransferException>()), reason: 'watch showUrl kosong');
    await watch.delete('s::2');
    expect(snap().myList.length, 4);
  });
}
