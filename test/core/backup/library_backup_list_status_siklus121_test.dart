import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';

// Siklus121 RB5 box1: box list_status terbuka
// Box<Object?> oleh jalur lain (pola library
// siklus118/119) — _dumpKeyed/_mergeKeyed asMap:false
// hanya dynamic/String, kedua opener mismatch
// HiveError dan build()/merge backup abort walau
// status String terbaca.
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

  test('siklus121: list_status Box<Object?> tetap ter-backup+merge',
      () async {
    final status = await Hive.openBox<Object?>('list_status');
    await status.put('src::1', 'watching');
    final data = LibraryBackup().build();
    final dumped = data['listStatus'] as Map;
    expect(dumped['src::1'], 'watching');
    await LibraryBackup().merge({
      'listStatus': {'src::2': 'completed', 'src::3': 42},
    });
    expect(status.get('src::2'), 'completed');
    expect(status.containsKey('src::3'), isFalse);
  });
}
