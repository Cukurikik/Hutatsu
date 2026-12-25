// Siklus258: baris keyed junk di box dynamic dulu
// terlewat per baris diam-diam - read_positions
// non-Map bawah kunci source::show::chapter dan
// list_status non-String bawah source::id - sehingga
// ekspor tampak lengkap padahal baris rusak hilang;
// fail-closed yang sama seperti junk-row257.
// Kunci metadata tanpa :: dan baris sah tidak disentuh.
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

  test('pin258 read_positions String kunci identitas fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::c1', {'key': 's::show::c1', 'page': 3});
    await box.put('meta_marker', 'x');
    await box.put('s::show::c2', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::show::c2'), 'junk');
    await box.delete('s::show::c2');
    expect(snap().readPositions.single['page'], 3);
  });

  test('pin258 list_status int kunci identitas fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::1', 'watching');
    await box.put('meta_marker', 7);
    await box.put('s::2', 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('s::2'), 42);
    await box.delete('s::2');
    expect(snap().listStatus.single['status'], 'watching');
  });
}
