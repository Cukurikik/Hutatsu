import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/home/library_filter.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('Watching leads by default; other tabs keep their place after', () {
    final tabs = ['all', 'status:completed', 'status:watching', 'cat:x'];
    expect(orderLibraryTabs(tabs, (t) => t), [
      'status:watching',
      'all',
      'status:completed',
      'cat:x',
    ]);
  });

  test(
    'saved custom tabs can lead, and new tabs keep their fallback order',
    () async {
      final dir = await Directory.systemTemp.createTemp('library_tab_order');
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      await Hive.openBox('ui_prefs');

      await LibraryTabPrefs.save([EntityId('cat:second'), EntityId('all'), EntityId('cat:deleted')]);
      await Hive.box('ui_prefs').close();
      await Hive.openBox('ui_prefs');

      final tabs = ['all', 'cat:first', 'cat:second', 'cat:new'];
      expect(orderLibraryTabs(tabs, (t) => t), [
        'cat:second',
        'all',
        'cat:first',
        'cat:new',
      ]);
      expect(
        orderLibraryTabs(tabs, (t) => t, profileId: ProfileId('another-profile')),
        tabs,
      );

      final hiddenPosition = LibraryTabPrefs.order().indexOf('cat:second');
      await LibraryTabPrefs.save([...(defaultLibraryTabIds).map(EntityId.new), EntityId('cat:first')]);
      expect(LibraryTabPrefs.order().indexOf('cat:second'), hiddenPosition);
    },
  );
}
