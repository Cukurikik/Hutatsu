import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/splash_style.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('splash160');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('typed String app_prefs splash sah round-trip (semantik siklus247)', () async {
    final foreign = await Hive.openBox<String>(SplashStyle.boxName);
    await foreign.put('k', 'v');
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
    expect(SplashStyle.selectedId, EntityId('wordmark'));
    expect(foreign.length, 2);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int app_prefs splash fail-closed zero-write', () async {
    final foreign = await Hive.openBox<int>(SplashStyle.boxName);
    await foreign.put('k', 7);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('Object app_prefs splash round-trip', () async {
    await Hive.openBox<Object>(SplashStyle.boxName);
    await SplashStyle.select(EntityId('wordmark'));
    expect(SplashStyle.selectedId, EntityId('wordmark'));
    await SplashStyle.select(SplashStyle.defaultId);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
  });
  test('mistyped dynamic defaults; closed no-op', () async {
    final box = await Hive.openBox<dynamic>(SplashStyle.boxName);
    await box.put('splashStyleId', 42);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
    expect(SplashStyle.selectedId, EntityId('wordmark'));
    await box.close();
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(EntityId('wordmark'));
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
  });
}
