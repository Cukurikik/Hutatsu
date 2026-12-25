import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  final calls = <MethodCall>[];
  String? nativeAlias;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('icon139');
    Hive.init(dir.path);
    calls.clear();
    nativeAlias = null;
    AppIconService.isSupported = () => true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('hutatsu/app_icon'),
      (call) async {
        calls.add(call);
        if (call.method == 'current') return nativeAlias;
        return true;
      },
    );
  });
  tearDown(() async {
    AppIconService.resetSupportedForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/app_icon'), null);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed, zero writes, native tried',
      () async {
    final foreign = await Hive.openBox<List>(AppIconService.boxName);
    await foreign.put('appIconId', ['crescent']);
    nativeAlias = 'crescent';
    final svc = AppIconService();
    expect(svc.selectedId, AppIconService.defaultId);
    await svc.select(const EntityId('crescent'));
    expect(calls.where((c) => c.method == 'set').length, 0);
    expect(await svc.reconciledId(), AppIconService.defaultId);
    expect(foreign.length, 1);
    expect(foreign.get('appIconId'), ['crescent']);
  });

  test('closed app_prefs reads default and never throws', () async {
    final svc = AppIconService();
    expect(svc.selectedId, AppIconService.defaultId);
    await svc.select(const EntityId('crescent'));
    expect(calls.where((c) => c.method == 'set').length, 0);
    expect(await svc.reconciledId(), AppIconService.defaultId);
  });

  test('Object app_prefs is read and legacy pref rewritten', () async {
    final box = await Hive.openBox<Object>(AppIconService.boxName);
    await box.put('appIconId', 'crescent');
    final svc = AppIconService();
    expect(svc.selectedId, AppIconService.defaultId);
    await box.put('appIconId', 'classic');
    expect(await svc.reconciledId(), AppIconService.defaultId);
    expect(box.get('appIconId'), AppIconService.defaultId);
  });

  test('mistyped appIconId reads default', () async {
    final box = await Hive.openBox(AppIconService.boxName);
    await box.put('appIconId', 42);
    expect(AppIconService().selectedId, AppIconService.defaultId);
  });
}
