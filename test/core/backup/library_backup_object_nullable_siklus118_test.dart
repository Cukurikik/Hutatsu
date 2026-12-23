import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';

// Siklus118 RB5 box1: box library (my_list) terbuka
// Box<Object?> oleh jalur lain — _LibraryMapBox.open
// hanya Box<Map>/Box<dynamic> siklus92 sehingga kedua
// opener mismatch HiveError dan build()/merge backup
// abort walau nilai Map terbaca (pola sources_backup
// siklus113-117).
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

  test('siklus118: library Box<Object?> tetap ter-backup+merge', () async {
    final myList = await Hive.openBox<Object?>('my_list');
    await myList.put('src::1', {
      'id': '1',
      'sourceId': 'src',
      'title': 'A',
      'url': 'u1',
      'type': 'anime',
    });
    final data = LibraryBackup().build();
    expect((data['myList'] as List).length, 1);
    await myList.clear();
    await LibraryBackup().merge(data);
    expect(myList.containsKey('src::1'), isTrue);
  });
}
