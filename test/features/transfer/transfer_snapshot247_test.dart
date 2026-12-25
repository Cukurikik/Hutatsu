// Siklus247: box sumber snapshot asing terbuka fail-closed,
// bukan ekspor diam-diam kosong; box tertutup/sah tetap persis.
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

  TransferSnapshot snap() => TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      );

  test('pin247 my_list int asing snapshot fail-closed utuh', () async {
    final box = await Hive.openBox<int>('my_list');
    await box.put('keep', 7);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('keep'), 7);
    expect(box.length, 1);
  });

  test('pin247 playback_prefs bool asing snapshot fail-closed', () async {
    final box = await Hive.openBox<bool>('playback_prefs');
    await box.put('autoplayNext', true);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('autoplayNext'), isTrue);
  });

  test('pin247 tertutup kosong sah + Map sah terbaca persis', () async {
    expect(snap().myList, isEmpty);
    final box = await Hive.openBox<Map>('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    expect(snap().myList.single['title'], 'A');
  });
}
