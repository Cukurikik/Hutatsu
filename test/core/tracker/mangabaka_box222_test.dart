import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mangabaka222');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('222 Object?/Object box terbaca-tertulis identity utuh', () async {
    final box = await Hive.openBox<Object?>(MangaBakaService.boxName);
    await box.put('accessToken', 'tok-1');
    await box.put('viewerName', 'Nama');
    final svc = MangaBakaService(Dio());
    expect(svc.isConnected, isTrue);
    expect(svc.viewerName, 'Nama');
    svc.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(svc.autoSync, isFalse);
    svc.dispose();
  });

  test('222 Object box terbaca identity utuh', () async {
    final box = await Hive.openBox<Object>(MangaBakaService.boxName);
    await box.put('accessToken', 'tok-2');
    final svc = MangaBakaService(Dio());
    expect(svc.isConnected, isTrue);
    expect(svc.autoSync, isTrue);
    svc.dispose();
  });

  test('222 box asing int inert zero-write disconnected tanpa reopen',
      () async {
    final foreign = await Hive.openBox<int>(MangaBakaService.boxName);
    await foreign.put('keep', 7);
    final svc = MangaBakaService(Dio());
    expect(svc.isConnected, isFalse);
    expect(svc.viewerName, isNull);
    expect(svc.viewerAvatar, isNull);
    expect(svc.autoSync, isTrue);
    svc.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(MangaBakaService.boxName), isTrue);
    svc.dispose();
  });

  test('222 tertutup inert disconnected tanpa reopen', () async {
    final svc = MangaBakaService(Dio());
    expect(svc.isConnected, isFalse);
    expect(svc.viewerName, isNull);
    expect(svc.autoSync, isTrue);
    svc.autoSync = false;
    expect(Hive.isBoxOpen(MangaBakaService.boxName), isFalse);
    svc.dispose();
  });
}
