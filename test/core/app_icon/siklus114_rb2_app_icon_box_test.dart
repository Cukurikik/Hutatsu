import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus114 RB2 lime: a closed or foreign-typed open
// app_prefs box must not crash AppIconService. selectedId
// fails closed to the default, select is inert with zero
// writes to a foreign box and no native call, and
// reconciledId still migrates a legacy native alias.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late AppIconService icons;
  String? nativeAlias;
  final setCalls = <String>[];

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('app_icon114');
    Hive.init(tmp.path);
    AppIconService.isSupported = () => true;
    nativeAlias = null;
    setCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/app_icon'), (
          call,
        ) async {
          if (call.method == 'set') {
            setCalls.add((call.arguments as Map)['id'] as String);
            return true;
          }
          if (call.method != 'current') return null;
          if (nativeAlias == null) {
            throw PlatformException(code: 'unavailable');
          }
          return nativeAlias;
        });
    icons = AppIconService();
  });

  tearDown(() async {
    AppIconService.resetSupportedForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('hutatsu/app_icon'),
          null,
        );
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('closed box: selectedId defaults, select inert, no native call',
      () async {
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(EntityId('torii'));
    expect(setCalls, isEmpty);
    nativeAlias = null;
    expect(await icons.reconciledId(), AppIconService.defaultId);
    expect(setCalls, isEmpty);
  });

  test('foreign-typed box: default, inert select, box untouched', () async {
    final foreign = await Hive.openBox<int>(AppIconService.boxName);
    await foreign.put('keep', 7);
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(EntityId('torii'));
    expect(setCalls, isEmpty);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
  });

  test('foreign box: legacy native alias still migrates natively', () async {
    final foreign = await Hive.openBox<int>(AppIconService.boxName);
    await foreign.put('keep', 7);
    nativeAlias = 'classic';
    expect(await icons.reconciledId(), AppIconService.defaultId);
    expect(setCalls, ['torii']);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
  });

  test('valid box round-trips exactly', () async {
    await Hive.openBox(AppIconService.boxName);
    await icons.select(EntityId('torii'));
    expect(icons.selectedId, EntityId('torii'));
    expect(setCalls, ['torii']);
    nativeAlias = 'torii';
    expect(await icons.reconciledId(), 'torii');
  });
}
