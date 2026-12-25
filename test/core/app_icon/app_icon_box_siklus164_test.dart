import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  final setCalls = <String>[];
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('app_icon164');
    Hive.init(dir.path);
    AppIconService.isSupported = () => true;
    setCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/app_icon'),
            (call) async {
      if (call.method == 'set') {
        setCalls.add((call.arguments as Map)['id'] as String);
        return true;
      }
      throw PlatformException(code: 'unavailable');
    });
  });
  tearDown(() async {
    AppIconService.resetSupportedForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('hutatsu/app_icon'), null);
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String app_prefs: default, zero-write, no native', () async {
    final foreign = await Hive.openBox<String>(AppIconService.boxName);
    await foreign.put('k', 'v');
    final icons = AppIconService();
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(const EntityId('crescent'));
    expect(await icons.reconciledId(), AppIconService.defaultId);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(setCalls, isEmpty);
  });
  test('foreign int app_prefs: default, zero-write', () async {
    final foreign = await Hive.openBox<int>(AppIconService.boxName);
    await foreign.put('k', 7);
    final icons = AppIconService();
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(const EntityId('crescent'));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
    expect(setCalls, isEmpty);
  });
  test('closed app_prefs: default, select no-throw zero-write', () async {
    final icons = AppIconService();
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(const EntityId('crescent'));
    expect(await icons.reconciledId(), AppIconService.defaultId);
    expect(setCalls, isEmpty);
  });
  test('dynamic mistyped pref falls back to default', () async {
    final box = await Hive.openBox<dynamic>(AppIconService.boxName);
    await box.put('appIconId', 42);
    expect(AppIconService().selectedId, AppIconService.defaultId);
  });
  test('Object box: stored id readable and select writable', () async {
    final box = await Hive.openBox<Object>(AppIconService.boxName);
    // Legacy crescent is no longer offered (torii only): it
    // reads as default and select(torii) writes through Object.
    await box.put('appIconId', 'crescent');
    final icons = AppIconService();
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(AppIconService.defaultId);
    expect(box.get('appIconId'), 'torii');
    expect(setCalls, ['torii']);
  });
  test('Object? box: legacy pref reconciles to default', () async {
    final box = await Hive.openBox<Object?>(AppIconService.boxName);
    await box.put('appIconId', 'classic');
    expect(await AppIconService().reconciledId(),
        AppIconService.defaultId);
    expect(box.get('appIconId'), AppIconService.defaultId);
  });
}
