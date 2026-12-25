import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('simkl-box226');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('226 Object? box terbaca-tertulis identity utuh', () async {
    final box = await Hive.openBox<Object?>(SimklService.boxName);
    await box.putAll({'accessToken': 'tok', 'viewerName': 'andi'});
    final s = SimklService(Dio());
    expect(s.isConnected, isTrue);
    expect(s.viewerName, 'andi');
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(s.autoSync, isFalse);
    expect(box.get('autoSync'), isFalse);
  });

  test('226 Object box mistyped fail-closed default lalu tertimpa', () async {
    final box = await Hive.openBox<Object>(SimklService.boxName);
    await box.putAll({'accessToken': 42, 'viewerName': true, 'autoSync': 'yes'});
    final s = SimklService(Dio());
    expect(s.isConnected, isFalse);
    expect(s.viewerName, isNull);
    expect(s.viewerAvatar, isNull);
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(s.autoSync, isFalse);
    expect(box.get('autoSync'), isFalse);
  });

  test('226 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(SimklService.boxName);
    await foreign.put('keep', 7);
    final s = SimklService(Dio());
    expect(s.isConnected, isFalse);
    expect(s.viewerName, isNull);
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(SimklService.boxName), isTrue);
  });

  test('226 tertutup inert disconnected tanpa reopen', () async {
    final s = SimklService(Dio());
    expect(s.isConnected, isFalse);
    expect(s.viewerName, isNull);
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    expect(Hive.isBoxOpen(SimklService.boxName), isFalse);
  });
}
