// jarum139: SyncCollectionPrefs.hive atas box bersama
// library_sync_meta yang terbuka tipe asing tidak boleh throw
// HiveError mentah. Doc: missing/unopened/corrupt reads enabled;
// write opt-out yang tidak tersimpan harus error eksplisit,
// bukan dikira berhasil, dan box asing tidak disentuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_collection_prefs.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum139');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  group('jarum139 prefs box bersama tipe asing fail-closed', () {
    test('Box<String> asing: read enabled, write SyncException, utuh',
        () async {
      final foreign =
          await Hive.openBox<String>(SyncCollectionPrefs.boxName);
      await foreign.put('foreign', 'keep');
      final prefs = SyncCollectionPrefs.hive();

      expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
      expect(prefs.isOptedOut('user-1', 'mylist'), isFalse);
      await expectLater(
        prefs.setEnabled('user-1', 'mylist', enabled: false),
        throwsA(
          isA<SyncException>()
              .having((e) => e.code, 'code', 'sync_unavailable'),
        ),
      );
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('box tertutup read enabled; dynamic terbaca-tertulis-hapus',
        () async {
      final prefs = SyncCollectionPrefs.hive();
      expect(prefs.isEnabled('user-1', 'mylist'), isTrue);

      await prefs.setEnabled('user-1', 'mylist', enabled: false);
      expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
      expect(prefs.isEnabled('user-2', 'mylist'), isTrue);
      await prefs.setEnabled('user-1', 'mylist', enabled: true);
      expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      final prefs = SyncCollectionPrefs.hive();
      await Hive.openBox<Object?>(SyncCollectionPrefs.boxName);
      await prefs.setEnabled('user-1', 'history', enabled: false);
      expect(prefs.isEnabled('user-1', 'history'), isFalse);
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(SyncCollectionPrefs.boxName);
      await prefs.setEnabled('user-1', 'categories', enabled: false);
      expect(prefs.isEnabled('user-1', 'categories'), isFalse);
      await prefs.setEnabled('user-1', 'categories', enabled: true);
      expect(prefs.isEnabled('user-1', 'categories'), isTrue);
    });
  });
}
