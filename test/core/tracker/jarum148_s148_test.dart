// jarum148: MalService atas box mal yang terbuka
// tipe asing/tertutup tidak boleh throw HiveError mentah.
// Doc S48: persisted values fail-closed ke
// disconnected/default; tulis ke box asing zero-write,
// box asing utuh.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late MalService svc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum148');
    Hive.init(dir.path);
    svc = MalService(Dio());
  });

  tearDown(() async {
    svc.dispose();
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum148 mal box tipe asing fail-closed', () {
    test('Box<String> asing: default, zero-write, box utuh', () async {
      final foreign = await Hive.openBox<String>(MalService.boxName);
      await foreign.put('foreign', 'keep');

      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
      expect(svc.viewerAvatar, isNull);
      expect(svc.autoSync, isTrue);

      svc.autoSync = false;
      await svc.disconnect();

      expect(svc.autoSync, isTrue);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('tertutup: default, tulis/hapus degradasi tanpa throw', () async {
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
      expect(svc.autoSync, isTrue);
      svc.autoSync = false;
      await svc.disconnect();
      expect(svc.autoSync, isTrue);
      expect(Hive.isBoxOpen(MalService.boxName), isFalse);
    });

    test('dynamic sah: terbaca-tertulis, disconnect menghapus sesi',
        () async {
      final box = await Hive.openBox(MalService.boxName);
      await box.putAll(
          {'accessToken': 'test-token', 'viewerName': 'tester'});
      expect(svc.isConnected, isTrue);
      expect(svc.viewerName, 'tester');
      svc.autoSync = false;
      expect(svc.autoSync, isFalse);
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
      expect(box.get('accessToken'), isNull);
      // autoSync bukan kunci sesi: disconnect tidak menghapusnya.
      expect(svc.autoSync, isFalse);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      await Hive.openBox<Object?>(MalService.boxName);
      svc.autoSync = false;
      expect(svc.autoSync, isFalse);
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(MalService.boxName);
      expect(svc.autoSync, isFalse);
      svc.autoSync = true;
      expect(svc.autoSync, isTrue);
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
      expect(svc.autoSync, isTrue);
    });
  });
}
