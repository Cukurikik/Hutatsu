import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late AppIconService icons;
  final setCalls = <String>[];

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('app_icon241');
    Hive.init(tmp.path);
    AppIconService.isSupported = () => true;
    setCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/app_icon'), (
          call,
        ) async {
          if (call.method == 'set') {
            setCalls.add((call.arguments as Map)['id'] as String);
            return true;
          }
          if (call.method == 'current') return 'torii';
          return null;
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

  test('Box<String> asing: fail-closed default, zero-write, native utuh',
      () async {
    // Siklus164 menang atas siklus241: app_prefs Box<String>
    // adalah tipe asing, bukan sah.
    final box = await Hive.openBox<String>(AppIconService.boxName);
    await box.put('appIconId', 'classic');
    expect(icons.selectedId, AppIconService.defaultId);
    expect(await icons.reconciledId(), AppIconService.defaultId);
    expect(box.get('appIconId'), 'classic');
    await icons.select(EntityId('torii'));
    expect(icons.selectedId, AppIconService.defaultId);
    expect(setCalls, isEmpty);
  });

  test('Box<Object?> sah: round-trip tanpa throw', () async {
    final box = await Hive.openBox<Object?>(AppIconService.boxName);
    await icons.select(EntityId('torii'));
    expect(box.get('appIconId'), 'torii');
    expect(icons.selectedId, 'torii');
    expect(await icons.reconciledId(), 'torii');
  });

  test('box asing int: fail-closed default, zero-write utuh, '
      'native tidak disentuh', () async {
    final box = await Hive.openBox<int>(AppIconService.boxName);
    await box.put('appIconId', 42);
    await box.put('lain', 7);
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(EntityId('torii'));
    expect(await icons.reconciledId(), AppIconService.defaultId);
    expect(box.get('appIconId'), 42);
    expect(box.get('lain'), 7);
    expect(setCalls, isEmpty);
  });

  test('box tertutup: selectedId default tanpa throw', () async {
    expect(Hive.isBoxOpen(AppIconService.boxName), isFalse);
    expect(icons.selectedId, AppIconService.defaultId);
    await icons.select(EntityId('torii'));
    expect(setCalls, isEmpty);
    expect(Hive.isBoxOpen(AppIconService.boxName), isFalse);
  });
}
