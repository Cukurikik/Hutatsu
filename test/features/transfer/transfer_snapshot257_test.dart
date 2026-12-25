// Siklus257: baris non-Map (String/int) di box dynamic
// bawah kunci identitas persis source::id dulu terlewat
// per baris diam-diam sehingga ekspor tampak lengkap
// padahal baris rusak hilang; fail-closed yang sama
// seperti box String248. Kunci metadata tanpa :: dan
// baris Map sah tidak disentuh.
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

  test('pin257 baris String kunci identitas fail-closed utuh', () async {
    final box = await Hive.openBox('my_list');
    await box.put('s::1', {'sourceId': 's', 'id': '1', 'title': 'A'});
    await box.put('s::2', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::2'), 'junk');
    await box.delete('s::2');
    expect(snap().myList.single['title'], 'A');
  });

  test('pin257 baris int history fail-closed metadata sah', () async {
    final box = await Hive.openBox('watch_history');
    await box.put('watch_history_pending', 'marker');
    await box.put('s::9', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::9'), 42);
    await box.delete('s::9');
    expect(snap().history, isEmpty);
  });
}
