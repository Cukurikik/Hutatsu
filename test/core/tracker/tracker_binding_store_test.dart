import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('pin218 box tipe asing fail-closed', () {
    late Directory dir218;
    setUp(() async {
      await Hive.close();
      dir218 = await Directory.systemTemp.createTemp('pin218box1');
      Hive.init(dir218.path);
    });
    tearDown(() async {
      await Hive.close();
      if (dir218.existsSync()) dir218.deleteSync(recursive: true);
    });
    test('pin218 box Object? sah terbaca-tertulis persisten', () async {
      final box = await Hive.openBox<Object?>(TrackerBindingStore.boxName);
      final store = TrackerBindingStore();
      expect(store.get('k218'), isEmpty);
      await store.set('k218', 'AniList', EntityId('a218'));
      await store.set('k218', 'MAL', EntityId('m218'));
      expect(store.get('k218'), {'AniList': 'a218', 'MAL': 'm218'});
      expect(box.get('k218'), {'AniList': 'a218', 'MAL': 'm218'});
      await store.remove('k218', 'MAL');
      expect(store.get('k218'), {'AniList': 'a218'});
      await store.clear('k218');
      expect(store.get('k218'), isEmpty);
    });
    test('pin218 box Object sah terbaca-tertulis', () async {
      await Hive.openBox<Object>(TrackerBindingStore.boxName);
      final store = TrackerBindingStore();
      await store.set('k218o', 'AniList', EntityId('a219'));
      expect(store.get('k218o'), {'AniList': 'a219'});
      await store.remove('k218o', 'AniList');
      expect(store.get('k218o'), isEmpty);
    });
    test('pin218 box asing int default zero-write utuh', () async {
      final box = await Hive.openBox<int>(TrackerBindingStore.boxName);
      await box.put('sentinel', 7);
      final store = TrackerBindingStore();
      expect(store.get('k218x'), isEmpty);
      // jarum142: an unsaved pin must fail honestly, not inert.
      await expectLater(store.set('k218x', 'AniList', EntityId('a220')),
          throwsStateError);
      await expectLater(store.remove('k218x', 'AniList'), throwsStateError);
      await expectLater(store.clear('k218x'), throwsStateError);
      expect(store.get('k218x'), isEmpty);
      expect(box.get('sentinel'), 7);
      expect(box.length, 1);
    });
    test('pin218 mistyped default lalu tertimpa', () async {
      final box = await Hive.openBox(TrackerBindingStore.boxName);
      await box.put('k218m', 'x');
      await box.put('k218n', {'AniList': 42, 'MAL': 'm221'});
      final store = TrackerBindingStore();
      expect(store.get('k218m'), isEmpty);
      expect(store.get('k218n'), {'MAL': 'm221'});
      await store.set('k218m', 'AniList', EntityId('a221'));
      expect(store.get('k218m'), {'AniList': 'a221'});
    });
    test('pin218 box tertutup default tanpa reopen', () async {
      final store = TrackerBindingStore();
      expect(store.get('k218c'), isEmpty);
      await expectLater(store.set('k218c', 'AniList', EntityId('a222')),
          throwsStateError);
      await expectLater(store.clear('k218c'), throwsStateError);
      expect(store.get('k218c'), isEmpty);
      expect(Hive.isBoxOpen(TrackerBindingStore.boxName), isFalse);
    });
  });
}
