import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';

// Siklus120 RB5 box1: box smart_collections terbuka
// Box<Map> oleh jalur lain (SmartCollectionStore._box
// mengakui dynamic/Map/Object/String siklus93/109) —
// _dumpSmartCollections Hive.box polos (=Box<dynamic>)
// mismatch HiveError dan build() backup abort walau
// payload Map terbaca.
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

  test('siklus120: smart Box<Map> tetap ter-backup', () async {
    final smart = await Hive.openBox<Map>('smart_collections');
    await smart.put('__smart_collections__', {
      'v': 1,
      'collections': <dynamic>[],
    });
    final data = LibraryBackup().build();
    final dumped = data['smartCollections'] as Map;
    expect(dumped.containsKey('__smart_collections__'), isTrue);
    expect((dumped['__smart_collections__'] as Map)['v'], 1);
  });
}
