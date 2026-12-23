import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';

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

  test('siklus92 library box terbuka Box<dynamic> tetap ter-backup+merge',
      () async {
    // Jalur lain membuka box tanpa tipe: Hive.box<Map> lama throw
    // HiveError dan abort SELURUH build()/merge backup.
    final myList = await Hive.openBox<dynamic>('my_list');
    await myList.put('src::1', {
      'id': '1',
      'sourceId': 'src',
      'title': 'A',
      'url': 'u1',
      'type': 'anime',
    });
    await myList.put('p:prof::src::2', {
      'id': '2',
      'sourceId': 'src',
      'title': 'B',
      'url': 'u2',
      'type': 'anime',
    });
    final history = await Hive.openBox<dynamic>('watch_history');
    await history.put('src::1', {
      'sourceId': 'src',
      'showId': '1',
      'positionMs': 100,
      'updatedAt': 100,
    });
    final readHistory = await Hive.openBox<dynamic>('read_history');
    await readHistory.put('manga::1', {'chapter': 3});
    final positions = await Hive.openBox<dynamic>('read_positions');
    await positions.put('manga::1', {'pos': 10, 'total': 20});
    final status = await Hive.openBox<String>('list_status');
    await status.put('src::1', 'watching');

    final data = LibraryBackup().build();
    expect((data['myList'] as List).length, 1);
    expect((data['history'] as List).length, 1);
    expect((data['profileMyList'] as Map).length, 1);
    expect(data['readHistory'], {
      'manga::1': {'chapter': 3},
    });
    expect(data['readPositions'], {
      'manga::1': {'pos': 10, 'total': 20},
    });
    expect(data['listStatus'], {'src::1': 'watching'});

    await myList.clear();
    await history.clear();
    await readHistory.clear();
    await positions.clear();
    await status.clear();
    await LibraryBackup().merge(data);
    expect(myList.containsKey('src::1'), isTrue);
    expect(myList.containsKey('p:prof::src::2'), isTrue);
    expect(history.containsKey('src::1'), isTrue);
    expect(readHistory.containsKey('manga::1'), isTrue);
    expect(positions.containsKey('manga::1'), isTrue);
    expect(status.get('src::1'), 'watching');
  });
}
