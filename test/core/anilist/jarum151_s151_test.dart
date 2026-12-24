// jarum151: AniListService atas box anilist yang terbuka
// tipe asing/tertutup tidak boleh throw HiveError mentah.
// Doc S41/S45: mark connect fail-closed (unsolicited
// diabaikan), S67-S70 pending/held fail-closed, store
// siklus150 tanpa sesi. Tulis ke box asing zero-write,
// box asing utuh.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum151');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum151 anilist service box tipe asing fail-closed', () {
    test('Box<String> asing: disconnect/import/flush degradasi, box utuh',
        () async {
      final foreign = await Hive.openBox<String>(AniListStore.boxName);
      await foreign.put('foreign', 'keep');
      final svc = AniListService(Dio());
      addTearDown(svc.dispose);

      expect(svc.isConnected, isFalse);
      await svc.disconnect();
      await svc.importSession({
        'accessToken': 'tok151',
        'expiresAt': 9999999999999,
        'viewerId': 7,
        'viewerName': 'Viewer',
      });
      await svc.flushPending();

      expect(svc.isConnected, isFalse);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('Box<Object?> terbaca-tertulis-terhapus lewat service', () async {
      final box = await Hive.openBox<Object?>(AniListStore.boxName);
      await box.put('loginStartedAt', '123.abc');
      final svc = AniListService(Dio());
      addTearDown(svc.dispose);

      await svc.importSession({
        'accessToken': 'tok151',
        'expiresAt': 9999999999999,
        'viewerId': 7,
        'viewerName': 'Viewer',
      });
      expect(svc.isConnected, isTrue);
      expect(box.get('accessToken'), 'tok151');

      await svc.disconnect();
      expect(svc.isConnected, isFalse);
      expect(box.get('loginStartedAt'), isNull);
      expect(box.get('accessToken'), isNull);
    });

    test('tertutup: disconnect/import/flush tanpa throw', () async {
      final svc = AniListService(Dio());
      addTearDown(svc.dispose);

      expect(svc.isConnected, isFalse);
      await svc.disconnect();
      await svc.importSession({
        'accessToken': 'tok151',
        'expiresAt': 9999999999999,
        'viewerId': 7,
      });
      await svc.flushPending();
      expect(svc.isConnected, isFalse);
      expect(Hive.isBoxOpen(AniListStore.boxName), isFalse);
    });

    test('dynamic dan Box<Object> sah terbaca-tertulis-terhapus', () async {
      var box = await Hive.openBox(AniListStore.boxName);
      await box.put('loginStartedAt', '123.abc');
      var svc = AniListService(Dio());
      await svc.disconnect();
      expect(box.get('loginStartedAt'), isNull);
      svc.dispose();
      await Hive.close();
      Hive.init(dir.path);

      final objBox = await Hive.openBox<Object>(AniListStore.boxName);
      await objBox.put('loginStartedAt', '456.def');
      svc = AniListService(Dio());
      addTearDown(svc.dispose);
      await svc.importSession({
        'accessToken': 'tok151',
        'expiresAt': 9999999999999,
        'viewerId': 7,
        'viewerName': 'Viewer',
      });
      expect(svc.isConnected, isTrue);
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
      expect(objBox.get('loginStartedAt'), isNull);
      expect(objBox.get('accessToken'), isNull);
    });
  });
}
