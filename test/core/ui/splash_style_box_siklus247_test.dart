import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/splash_style.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('splash247');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<String> sah: select+selectedId round-trip', () async {
    await Hive.openBox<String>(SplashStyle.boxName);
    await SplashStyle.select(EntityId('wordmark'));
    expect(SplashStyle.selectedId, 'wordmark');
  });

  test('Box<Object?> sah: select+selectedId round-trip', () async {
    await Hive.openBox<Object?>(SplashStyle.boxName);
    await SplashStyle.select(EntityId('wordmark'));
    expect(SplashStyle.selectedId, 'wordmark');
  });

  test('box asing bool: default + zero-write utuh', () async {
    final box = await Hive.openBox<bool>(SplashStyle.boxName);
    await box.put('lain', true);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
    expect(box.get('lain'), isTrue);
    expect(box.length, 1);
  });

  test('box asing int: default tanpa throw, utuh', () async {
    final box = await Hive.openBox<int>(SplashStyle.boxName);
    await box.put('lain', 7);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
    expect(box.get('lain'), 7);
    expect(box.length, 1);
  });

  test('box tertutup: default tanpa throw', () async {
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
  });
}
