import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/banner_style.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('banner159');
    Hive.init(dir.path);
    BannerStyle.current.value = BannerStyle.defaultId;
  });
  tearDown(() async {
    await Hive.close();
    BannerStyle.current.value = BannerStyle.defaultId;
    await dir.delete(recursive: true);
  });
  test('typed String app_prefs banner sah round-trip (semantik siklus248)', () async {
    final foreign = await Hive.openBox<String>(BannerStyle.boxName);
    await foreign.put('k', 'v');
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.panelsId);
    expect(BannerStyle.current.value, BannerStyle.panelsId);
    expect(foreign.length, 2);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int app_prefs banner fail-closed zero-write', () async {
    final foreign = await Hive.openBox<int>(BannerStyle.boxName);
    await foreign.put('k', 7);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('Object app_prefs banner round-trip', () async {
    await Hive.openBox<Object>(BannerStyle.boxName);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.panelsId);
    expect(BannerStyle.current.value, BannerStyle.panelsId);
    await BannerStyle.select(BannerStyle.defaultId);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
  });
  test('mistyped dynamic defaults; closed no-op', () async {
    final box = await Hive.openBox<dynamic>(BannerStyle.boxName);
    await box.put('homeBannerStyle', 42);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.panelsId);
    await box.close();
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
  });
}
