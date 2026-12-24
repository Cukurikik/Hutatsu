// jarum150: AniListStore atas box anilist yang terbuka
// tipe asing/tertutup tidak boleh throw HiveError mentah.
// Doc S82/S83: sesi/preferensi rusak fail-closed jadi
// tidak ada sesi/default, bukan TypeError. Tulis ke box
// asing zero-write, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum150');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum150 anilist box tipe asing fail-closed', () {
    test('Box<String> asing: tanpa sesi, zero-write, box utuh', () async {
      final foreign = await Hive.openBox<String>(AniListStore.boxName);
      await foreign.put('foreign', 'keep');
      final store = AniListStore();

      expect(store.token, isNull);
      expect(store.hasValidToken, isFalse);
      expect(store.viewerId, isNull);
      expect(store.autoSync, isTrue);
      expect(store.pendingScrobbles, isEmpty);
      await store.saveSession(token: 'tok150', expiresAt: 9999999999999);
      await store.saveViewer(id: EntityNumericId(7), name: 'Viewer');
      store.autoSync = false;
      await store.clearSession();

      expect(store.token, isNull);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('Box<Object?> terbaca-tertulis-terhapus', () async {
      final box = await Hive.openBox<Object?>(AniListStore.boxName);
      final store = AniListStore();
      await store.saveSession(token: 'tok150', expiresAt: 9999999999999);
      await store.saveViewer(id: EntityNumericId(7), name: 'Viewer');
      expect(store.token, 'tok150');
      expect(store.viewerId, EntityNumericId(7));
      expect(box.get('accessToken'), 'tok150');
      await store.clearSession();
      expect(store.token, isNull);
      expect(box.get('accessToken'), isNull);
    });

    test('tertutup: tanpa sesi, tulis degradasi tanpa throw', () async {
      final store = AniListStore();
      expect(store.token, isNull);
      expect(store.autoSync, isTrue);
      expect(store.pendingScrobbles, isEmpty);
      await store.saveSession(token: 'tok150', expiresAt: 9999999999999);
      store.autoSync = false;
      await store.clearSession();
      expect(store.token, isNull);
      expect(Hive.isBoxOpen(AniListStore.boxName), isFalse);
    });

    test('dynamic dan Box<Object> sah terbaca-tertulis', () async {
      await Hive.openBox(AniListStore.boxName);
      var store = AniListStore();
      await store.saveSession(token: 'tok150', expiresAt: 9999999999999);
      expect(store.token, 'tok150');
      await Hive.close();
      Hive.init(dir.path);

      final box = await Hive.openBox<Object>(AniListStore.boxName);
      store = AniListStore();
      expect(store.token, 'tok150');
      await store.saveViewer(id: EntityNumericId(7), name: 'Viewer');
      expect(store.viewerName, 'Viewer');
      expect(box.get('viewerName'), 'Viewer');
      await store.clearSession();
      expect(store.token, isNull);
      expect(box.get('accessToken'), isNull);
    });
  });
}
