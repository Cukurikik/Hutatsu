// Siklus320 plum: backslash tunggal/campuran dalam
// plain-url+image dulu tereksport snapshot tanpa
// penolakan (probe basis319 threw=false), otoritas
// ambigu antar-stack. Fail-closed snapshot;
// https/zm/relatif polos/null utuh.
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
  test('pin320 backslash plain+image fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'zm://title/2'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'rel/path'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': null});
    expect(snap().myList.length, 4);
    for (final bad in [
      r'https:\\example.com/x',
      r'https:/\example.com/x',
      r'\/example.com/x',
      r'\example.com/x',
      r'https://example.com\x',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    for (final bad in [
      r'https:\\example.com/c.jpg',
      r'https:/\example.com/c.jpg',
      r'\/example.com/c.jpg',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my cover $bad');
      await my.delete('s::9');
    }
    expect(snap().myList.length, 4);
  });
}
