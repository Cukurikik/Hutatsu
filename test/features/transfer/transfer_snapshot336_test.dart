// Siklus336 plum: zm kind label >63 oktet
// non-kanonis (a*64 a*100 title-+x*60/ep/2) plain
// dulu tereksport snapshot tanpa penolakan (probe
// basis335 threw=false 3/3). Label kind sah maks
// 63 oktet. Kontrol a*63 title/3 my-title/3
// anime/mal:1/ep/2 utuh; whitelist kind penuh
// + kind nama skema residual.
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
  test('pin336 zm kind label >63 plain fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'zm://${'a' * 63}/3'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'zm://title/3'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'zm://my-title/3'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://anime/mal:1/ep/2'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': 'https://example.com:443/1'});
    await my.put('s::6', {'sourceId': 's', 'id': '6', 'url': null});
    expect(snap().myList.length, 6);
    for (final bad in [
      'zm://${'a' * 64}/3',
      'zm://${'a' * 100}/3',
      'zm://title-${'x' * 60}/3/ep/2',
    ]) {
      await my.put('s::7', {'sourceId': 's', 'id': '7', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::7');
    }
    expect(snap().myList.length, 6);
  });
}
