// jarum145: MangaBakaService atas box mangabaka yang
// terbuka tipe asing/tertutup tidak boleh throw HiveError
// mentah. Doc S48: persisted values fail-closed ke
// disconnected/default; tulis ke box asing zero-write,
// box asing utuh.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late MangaBakaService svc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum145');
    Hive.init(dir.path);
    svc = MangaBakaService(Dio());
  });

  tearDown(() async {
    svc.dispose();
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum145 mangabaka box tipe asing fail-closed', () {
    test('Box<String> asing: default, zero-write, box utuh', () async {
      final foreign = await Hive.openBox<String>(MangaBakaService.boxName);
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
      expect(Hive.isBoxOpen(MangaBakaService.boxName), isFalse);
    });

    test('dynamic sah: terbaca-tertulis, disconnect menghapus sesi',
        () async {
      await MangaBakaService.init();
      await Hive.box(MangaBakaService.boxName).putAll({
        'accessToken': 'tok',
        'viewerName': 'andi',
      });
      expect(svc.isConnected, isTrue);
      expect(svc.viewerName, 'andi');
      svc.autoSync = false;
      expect(svc.autoSync, isFalse);
      // Drop the token first so disconnect stays offline in
      // this pin; it must still clear the stored viewer.
      await Hive.box(MangaBakaService.boxName).delete('accessToken');
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
      expect(svc.autoSync, isFalse);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      await Hive.openBox<Object?>(MangaBakaService.boxName);
      svc.autoSync = false;
      expect(svc.autoSync, isFalse);
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(MangaBakaService.boxName);
      expect(svc.autoSync, isFalse);
      svc.autoSync = true;
      expect(svc.autoSync, isTrue);
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
    });
  });
}
