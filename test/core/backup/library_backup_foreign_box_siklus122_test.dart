import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';

// Siklus122 RB5 box1: box library my_list terbuka
// Box<String> tipe asing oleh jalur lain —
// _LibraryMapBox.open hanya Map/dynamic/Object?/
// Object, keempat opener mismatch lalu throw
// HiveError tipe-tak-dikenal dan build()/merge
// backup abort SELURUHNYA (seam tersisa pola
// siklus118-121; list_status/smart/settings sudah
// fail-closed). Tipe asing harus fail-closed:
// bagian itu kosong/no-op, bagian lain tetap jalan.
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

  test('siklus122: my_list Box<String> asing fail-closed, lain jalan',
      () async {
    final myList = await Hive.openBox<String>('my_list');
    await myList.put('src::1', 'bukan-map');
    final status = await Hive.openBox<String>('list_status');
    await status.put('src::1', 'watching');
    final data = LibraryBackup().build();
    expect(data['myList'], isEmpty);
    expect(data['profileMyList'], isEmpty);
    final dumped = data['listStatus'] as Map;
    expect(dumped['src::1'], 'watching');
    await LibraryBackup().merge({
      'myList': [
        {'sourceId': 'src', 'id': '2'},
      ],
      'listStatus': {'src::2': 'completed'},
    });
    expect(status.get('src::2'), 'completed');
    expect(myList.get('src::1'), 'bukan-map');
  });
}
