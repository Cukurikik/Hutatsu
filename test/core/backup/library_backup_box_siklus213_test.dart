import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lib213');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Object?/Object library boxes build and merge persistently', () async {
    final list = await Hive.openBox<Object?>('my_list');
    await list.put('src::1', {'id': '1', 'sourceId': 'src', 'title': 'A'});
    final hist = await Hive.openBox<Object>('watch_history');
    await hist.put('src::1', {'sourceId': 'src', 'showId': '1', 'updatedAt': 100});
    final status = await Hive.openBox<Object?>('list_status');
    await status.put('src::1', 'watching');
    final data = LibraryBackup().build();
    expect((data['myList'] as List).length, 1);
    expect((data['history'] as List).length, 1);
    expect(data['listStatus'], {'src::1': 'watching'});
    await list.clear();
    await hist.clear();
    await status.clear();
    await LibraryBackup().merge(data);
    expect(list.length, 1);
    expect(hist.length, 1);
    expect(status.get('src::1'), 'watching');
    await list.close();
    final reopened = await Hive.openBox<Object?>('my_list');
    expect(reopened.length, 1);
  });

  test('foreign typed library box skipped zero-write, closed skipped', () async {
    final foreign = await Hive.openBox<String>('my_list');
    await foreign.put('k', 'v');
    final data = LibraryBackup().build();
    expect(data['myList'], isEmpty);
    await LibraryBackup().merge({
      'myList': [
        {'id': '1', 'sourceId': 'src', 'title': 'A'}
      ],
    });
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(Hive.isBoxOpen('watch_history'), isFalse);
  });

  test('mistyped rows skipped in build, mistyped history overwritten', () async {
    final list = await Hive.openBox<dynamic>('my_list');
    await list.put('bad', 'bukan-map');
    await list.put('src::1', {'id': '1', 'sourceId': 'src', 'title': 'A'});
    final hist = await Hive.openBox<dynamic>('watch_history');
    await hist.put('src::1', {'sourceId': 'src', 'showId': '1', 'updatedAt': 'x'});
    final data = LibraryBackup().build();
    expect((data['myList'] as List).length, 1);
    await LibraryBackup().merge({
      'history': [
        {'sourceId': 'src', 'showId': '1', 'updatedAt': 50}
      ],
    });
    expect((hist.get('src::1') as Map)['updatedAt'], 50);
  });
}
