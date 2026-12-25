// Siklus321 plum: A-label satu-karakter (xn--a/xn--1)
// plain-url+image dulu tereksport snapshot tanpa
// penolakan (probe basis320 threw=false); sisa 1
// karakter tak pernah A-label IDNA valid.
// Fail-closed snapshot; xn--7a/xn--bcher-kva/https/
// zm/relatif polos/null utuh.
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
  test('pin321 A-label satu-karakter plain+image fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://xn--7a.example.com/1', 'cover': 'https://xn--bcher-kva.example/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'zm://title/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'rel/path'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': null});
    expect(snap().myList.length, 4);
    for (final bad in [
      'https://xn--a.example.com/x',
      'https://xn--1.example.com/x',
      'https://example.xn--a/x',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    for (final bad in [
      'https://xn--a.example.com/c.jpg',
      'https://example.xn--1/c.jpg',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my cover $bad');
      await my.delete('s::9');
    }
    expect(snap().myList.length, 4);
  });
}
