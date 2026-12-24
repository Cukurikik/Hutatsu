// jarum142: TrackerBindingStore atas box tracker_bindings yang
// terbuka tipe asing / tertutup tidak boleh throw HiveError
// mentah. Doc: empty/absent = fall back automatic resolution;
// tulis yang tak tersimpan harus StateError, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum142');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Matcher unavailable() => throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'tracker_bindings unavailable',
        ),
      );

  group('jarum142 tracker_bindings tipe asing fail-closed', () {
    test(
        'Box<String> asing: get {} fallback, tulis StateError, '
        'box utuh', () async {
      final foreign =
          await Hive.openBox<String>(TrackerBindingStore.boxName);
      await foreign.put('foreign', 'keep');
      final s = TrackerBindingStore();

      expect(s.get('src|url'), isEmpty);
      await expectLater(
        s.set('src|url', 'AniList', EntityId('999')),
        unavailable(),
      );
      await expectLater(s.remove('src|url', 'AniList'), unavailable());
      await expectLater(s.clear('src|url'), unavailable());
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('tertutup: get {} fallback, tulis StateError', () async {
      final s = TrackerBindingStore();
      expect(s.get('src|url'), isEmpty);
      await expectLater(
        s.set('src|url', 'AniList', EntityId('999')),
        unavailable(),
      );
      await expectLater(s.remove('src|url', 'AniList'), unavailable());
      await expectLater(s.clear('src|url'), unavailable());
    });

    test('dynamic sah: set+get+remove+clear utuh', () async {
      await TrackerBindingStore.init();
      final s = TrackerBindingStore();
      await s.set('src|url', 'AniList', EntityId('999'));
      await s.set('src|url', 'MAL', EntityId('111'));
      expect(s.get('src|url'), {'AniList': '999', 'MAL': '111'});
      await s.remove('src|url', 'AniList');
      expect(s.get('src|url'), {'MAL': '111'});
      await s.clear('src|url');
      expect(s.get('src|url'), isEmpty);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      final s = TrackerBindingStore();
      await Hive.openBox<Object?>(TrackerBindingStore.boxName);
      await s.set('src|url', 'AniList', EntityId('999'));
      expect(s.get('src|url'), {'AniList': '999'});
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(TrackerBindingStore.boxName);
      await s.set('src|url', 'MAL', EntityId('111'));
      expect(s.get('src|url'), {'AniList': '999', 'MAL': '111'});
      await s.remove('src|url', 'MAL');
      expect(s.get('src|url'), {'AniList': '999'});
    });
  });
}
