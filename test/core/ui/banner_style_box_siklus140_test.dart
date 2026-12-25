import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/banner_style.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('banner140');
    Hive.init(dir.path);
    BannerStyle.current.value = BannerStyle.defaultId;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(BannerStyle.boxName);
    await foreign.put('homeBannerStyle', ['card']);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(const EntityId('card'));
    expect(BannerStyle.current.value, BannerStyle.defaultId);
    expect(foreign.length, 1);
    expect(foreign.get('homeBannerStyle'), ['card']);
  });

  test('closed app_prefs reads default and never throws', () async {
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(const EntityId('card'));
    expect(BannerStyle.current.value, BannerStyle.defaultId);
  });

  test('Object app_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(BannerStyle.boxName);
    await box.put('homeBannerStyle', 'panels');
    expect(BannerStyle.selectedId, const EntityId('panels'));
    await BannerStyle.select(const EntityId('card'));
    expect(box.get('homeBannerStyle'), 'card');
    expect(BannerStyle.current.value, 'card');
  });

  test('mistyped homeBannerStyle reads default', () async {
    final box = await Hive.openBox(BannerStyle.boxName);
    await box.put('homeBannerStyle', 42);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
  });
}
