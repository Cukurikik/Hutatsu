// Siklus317 plum: label host invalid LDH (kosong/hyphen-edge/
// >63) plain-url+image dulu tereksport snapshot tanpa
// penolakan (payload clean pun tidak membuangnya, residual
// siklus316 dinilai probe). Fail-closed snapshot; publik/
// trailing-dot/hyphen-tengah/punycode/zm/null utuh.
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
  test('pin317 label host invalid plain+image fail-closed sah bertahan', () async {
    final my = await Hive.openBox('my_list');
    await my.put('s::1', {'sourceId': 's', 'id': '1', 'url': 'https://example.com/1', 'cover': 'https://example.com/c.jpg'});
    await my.put('s::2', {'sourceId': 's', 'id': '2', 'url': 'https://example.com./x'});
    await my.put('s::3', {'sourceId': 's', 'id': '3', 'url': 'https://my-example.com/x', 'cover': 'https://xn--nxasmq6b.example/c.jpg'});
    await my.put('s::4', {'sourceId': 's', 'id': '4', 'url': 'zm://title/4'});
    await my.put('s::5', {'sourceId': 's', 'id': '5', 'url': null});
    expect(snap().myList.length, 5);
    final long64 = 'a' * 64;
    for (final bad in [
      'https://example..com/x',
      'https://.example.com/x',
      'https://-example.com/x',
      'https://example-.com/x',
      'https://$long64.com/x',
      'http://example..com/x',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'url': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my url $bad');
      await my.delete('s::9');
    }
    for (final bad in [
      'https://example..com/c.jpg',
      'https://-example.com/c.jpg',
      'https://example-.com/c.jpg',
    ]) {
      await my.put('s::9', {'sourceId': 's', 'id': '9', 'cover': bad});
      expect(snap, throwsA(isA<TransferException>()), reason: 'my cover $bad');
      await my.delete('s::9');
    }
    expect(snap().myList.length, 5);
  });
}
