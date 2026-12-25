import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/library_filter.dart';

void main() {
  group('LibraryTabPrefs box guard siklus232', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('lib_tab232');
      Hive.init(dir.path);
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('foreign typed box: order default, save inert, box intact', () async {
      final foreign = await Hive.openBox<String>('ui_prefs');
      await foreign.put('keep', 'v');
      expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
      await LibraryTabPrefs.save(const [EntityId('all')]);
      expect(foreign.get('keep'), 'v');
      expect(foreign.length, 1);
    });

    test('closed box: order default, save inert', () async {
      expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
      await LibraryTabPrefs.save(const [EntityId('all')]);
      expect(Hive.isBoxOpen('ui_prefs'), isFalse);
    });

    test('valid box round-trips saved order', () async {
      await Hive.openBox<dynamic>('ui_prefs');
      await LibraryTabPrefs.save(const [
        EntityId('all'),
        EntityId('status:watching'),
      ]);
      expect(LibraryTabPrefs.order().take(2), ['all', 'status:watching']);
    });
  });
}
