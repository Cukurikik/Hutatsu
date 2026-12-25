// Siklus259: baris keyed junk bawah kunci hashed
// h:<md5> (bentuk hiveKey produsen read_store/
// list_status_store untuk identitas >255 byte) dan
// bookmark:h:<md5> dulu terlewat per baris diam-diam
// karena tanpa ::, sehingga ekspor tampak lengkap
// padahal baris rusak hilang; fail-closed yang sama
// seperti junk-row257/258. Kunci metadata tanpa ::
// dan baris hashed sah tidak disentuh.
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

  const hashed = 'h:0123456789abcdef0123456789abcdef';
  const hashedOk = 'h:fedcba9876543210fedcba9876543210';

  test('pin259 read_positions hashed+bookmark junk fail-closed', () async {
    final box = await Hive.openBox('read_positions');
    await box.put('s::show::c1', {'key': 's::show::c1', 'page': 3});
    await box.put(hashedOk, {'page': 5});
    await box.put('meta_marker', 'x');
    await box.put(hashed, 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get(hashed), 'junk');
    await box.delete(hashed);
    await box.put('bookmark:$hashed', 'junk');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get('bookmark:$hashed'), 'junk');
    await box.delete('bookmark:$hashed');
    final rows = snap().readPositions;
    expect(rows.length, 2);
    expect(rows.any((r) => r['key'] == hashedOk && r['page'] == 5), isTrue);
  });

  test('pin259 list_status hashed junk fail-closed', () async {
    final box = await Hive.openBox('list_status');
    await box.put('s::1', 'watching');
    await box.put(hashedOk, 'planned');
    await box.put('meta_marker', 7);
    await box.put(hashed, 42);
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.get(hashed), 42);
    await box.delete(hashed);
    final rows = snap().listStatus;
    expect(rows.length, 2);
    expect(
      rows.any((r) => r['key'] == hashedOk && r['status'] == 'planned'),
      isTrue,
    );
  });
}
