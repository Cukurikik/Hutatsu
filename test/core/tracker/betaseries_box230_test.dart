import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  BetaSeriesService service() => BetaSeriesService(
        Dio(),
        apiKey: 'k230',
        identityLoaded: () => true,
        isKids: () => false,
        incognito: () => false,
        scopeKey: () => 'scope230',
        listenForLinks: false,
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('beta_box230');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign String box: reads fail closed, writes inert, row kept',
      () async {
    final box = await Hive.openBox<String>(BetaSeriesService.boxName);
    await box.put('keep', 'v');
    final svc = service();
    expect(svc.viewerName, isNull);
    expect(svc.viewerAvatar, isNull);
    expect(svc.isConnected, isFalse);
    expect(svc.autoSync, isTrue);
    svc.autoSync = false;
    await svc.disconnect();
    expect(svc.exportSession(), isNull);
    expect(Hive.box<String>(BetaSeriesService.boxName).get('keep'), 'v');
    expect(Hive.box<String>(BetaSeriesService.boxName).length, 1);
  });

  test('foreign int box: reads fail closed, disconnect inert', () async {
    final box = await Hive.openBox<int>(BetaSeriesService.boxName);
    await box.put('keep', 7);
    final svc = service();
    expect(svc.viewerName, isNull);
    expect(svc.autoSync, isTrue);
    await svc.disconnect();
    expect(Hive.box<int>(BetaSeriesService.boxName).get('keep'), 7);
  });

  test('closed box: reads fail closed without reopening', () async {
    final svc = service();
    expect(svc.viewerName, isNull);
    expect(svc.autoSync, isTrue);
    svc.autoSync = false;
    await svc.disconnect();
    expect(Hive.isBoxOpen(BetaSeriesService.boxName), isFalse);
  });

  test('junk values in dynamic box: casts fail closed', () async {
    await BetaSeriesService.init();
    final svc = service();
    await svc.importSession(const {
      'accessToken': 'tok230',
      'viewerName': 'viewer230',
      'viewerAvatar': 'https://x/a.png',
    });
    expect(svc.isConnected, isTrue);
    final box = Hive.box<dynamic>(BetaSeriesService.boxName);
    final prefix = box.keys
        .whereType<String>()
        .firstWhere((k) => k.endsWith('accessToken'))
        .replaceAll('accessToken', '');
    await box.put('${prefix}accessToken', 42);
    await box.put('${prefix}viewerName', 42);
    await box.put('${prefix}viewerAvatar', 42);
    await box.put('${prefix}autoSync', 'junk');
    expect(svc.viewerName, isNull);
    expect(svc.viewerAvatar, isNull);
    expect(svc.isConnected, isFalse);
    expect(svc.autoSync, isTrue);
    expect(svc.exportSession(), isNull);
  });

  test('Object box: session round-trips through whitelist', () async {
    await Hive.openBox<Object>(BetaSeriesService.boxName);
    final svc = service();
    await svc.importSession(const {
      'accessToken': 'tok230',
      'viewerName': 'viewer230',
      'viewerAvatar': 'https://x/a.png',
    });
    expect(svc.viewerName, 'viewer230');
    expect(svc.isConnected, isTrue);
    await svc.disconnect();
    expect(svc.viewerName, isNull);
  });
}
