import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/banner_style.dart';

// Siklus124 lime: BannerStyle read/write used a plain
// Hive.box('app_prefs') call — a foreign-typed box crashed
// HiveError on selectedId/select. Fail closed: default id,
// writes inert zero-write, foreign box untouched, never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('banner124');
    Hive.init(dir.path);
    BannerStyle.current.value = BannerStyle.defaultId;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: default, select inert zero-write', () async {
    final foreign = await Hive.openBox<int>(BannerStyle.boxName);
    await foreign.put('keep', 7);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    expect(BannerStyle.current.value, BannerStyle.defaultId);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('closed box: default/inert, opened box round-trips', () async {
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(const EntityId('card'));
    expect(Hive.isBoxOpen(BannerStyle.boxName), isFalse);
    expect(BannerStyle.current.value, BannerStyle.defaultId);
    final box = await Hive.openBox(BannerStyle.boxName);
    await BannerStyle.select(const EntityId('card'));
    expect(BannerStyle.selectedId, const EntityId('card'));
    expect(BannerStyle.current.value, 'card');
    expect(box.get('homeBannerStyle'), 'card');
  });

  test('junk values default, valid selection round-trips exact', () async {
    final box = await Hive.openBox(BannerStyle.boxName);
    await box.put('homeBannerStyle', 42);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await box.put('homeBannerStyle', 'nope');
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.panelsId);
    expect(BannerStyle.current.value, 'panels');
    await BannerStyle.select(const EntityId('nope'));
    expect(BannerStyle.selectedId, BannerStyle.panelsId);
  });
}
