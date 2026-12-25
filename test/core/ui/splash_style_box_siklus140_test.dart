import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/splash_style.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('splash140');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(SplashStyle.boxName);
    await foreign.put('splashStyleId', ['wordmark']);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(const EntityId('wordmark'));
    expect(foreign.length, 1);
    expect(foreign.get('splashStyleId'), ['wordmark']);
  });

  test('closed app_prefs reads default and never throws', () async {
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
    await SplashStyle.select(const EntityId('wordmark'));
  });

  test('Object app_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(SplashStyle.boxName);
    await box.put('splashStyleId', 'wordmark');
    expect(SplashStyle.selectedId, const EntityId('wordmark'));
    await SplashStyle.select(SplashStyle.hutatsuId);
    expect(box.get('splashStyleId'), SplashStyle.hutatsuId);
  });

  test('mistyped splashStyleId reads default', () async {
    final box = await Hive.openBox(SplashStyle.boxName);
    await box.put('splashStyleId', 42);
    expect(SplashStyle.selectedId, SplashStyle.defaultId);
  });
}
