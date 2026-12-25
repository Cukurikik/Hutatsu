import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('betaseries-box233');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  BetaSeriesService svc() => BetaSeriesService(Dio(),
      apiKey: 'k', listenForLinks: false);

  test('233 Object? box terbaca-tertulis identity utuh', () async {
    final box = await Hive.openBox<Object?>(BetaSeriesService.boxName);
    final s = svc();
    await s.importSession(
        {'accessToken': 'tok', 'viewerName': 'andi', 'viewerAvatar': null});
    expect(s.isConnected, isTrue);
    expect(s.viewerName, 'andi');
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(s.autoSync, isFalse);
    expect(box.values, contains(false));
    await s.disconnect();
    expect(s.isConnected, isFalse);
    expect(box.isEmpty, isTrue);
  });

  test('233 Object box mistyped fail-closed default lalu tertimpa', () async {
    final box = await Hive.openBox<Object>(BetaSeriesService.boxName);
    final s = svc();
    s.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    final prefix = box.keys
        .whereType<String>()
        .firstWhere((k) => k.endsWith('autoSync'))
        .replaceAll('autoSync', '');
    await box.putAll({
      '${prefix}accessToken': 42,
      '${prefix}viewerName': true,
      '${prefix}viewerAvatar': 7,
      '${prefix}autoSync': 'yes',
    });
    expect(s.isConnected, isFalse);
    expect(s.viewerName, isNull);
    expect(s.viewerAvatar, isNull);
    expect(s.autoSync, isTrue);
    expect(s.exportSession(), isNull);
    s.autoSync = false;
    await Future<void>.delayed(Duration.zero);
    expect(s.autoSync, isFalse);
    expect(box.get('${prefix}autoSync'), isFalse);
  });

  test('233 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(BetaSeriesService.boxName);
    await foreign.put('keep', 7);
    final s = svc();
    expect(s.isConnected, isFalse);
    expect(s.viewerName, isNull);
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    await s.importSession({'accessToken': 'tok', 'viewerName': 'andi'});
    await s.disconnect();
    await Future<void>.delayed(Duration.zero);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(BetaSeriesService.boxName), isTrue);
  });

  test('233 tertutup inert disconnected tanpa reopen', () async {
    final s = svc();
    expect(s.isConnected, isFalse);
    expect(s.viewerName, isNull);
    expect(s.autoSync, isTrue);
    s.autoSync = false;
    await s.disconnect();
    await Future<void>.delayed(Duration.zero);
    expect(Hive.isBoxOpen(BetaSeriesService.boxName), isFalse);
  });
}
