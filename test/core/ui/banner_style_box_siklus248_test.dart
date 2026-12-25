import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/banner_style.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('banner248');
    Hive.init(tmp.path);
    BannerStyle.current.value = BannerStyle.defaultId;
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<String> sah: select+selectedId+current round-trip', () async {
    await Hive.openBox<String>(BannerStyle.boxName);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.selectedId, BannerStyle.panelsId);
    expect(BannerStyle.current.value, BannerStyle.panelsId);
  });

  test('Box<Object?> sah: select+selectedId round-trip', () async {
    await Hive.openBox<Object?>(BannerStyle.boxName);
    await BannerStyle.select(EntityId('card'));
    expect(BannerStyle.selectedId, 'card');
    expect(BannerStyle.current.value, 'card');
  });

  test('box asing bool: default + zero-write utuh + current tetap',
      () async {
    final box = await Hive.openBox<bool>(BannerStyle.boxName);
    await box.put('lain', true);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(box.get('lain'), isTrue);
    expect(box.length, 1);
    expect(BannerStyle.current.value, BannerStyle.defaultId);
  });

  test('box asing int: default tanpa throw, utuh', () async {
    final box = await Hive.openBox<int>(BannerStyle.boxName);
    await box.put('lain', 7);
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(box.get('lain'), 7);
    expect(box.length, 1);
    expect(BannerStyle.current.value, BannerStyle.defaultId);
  });

  test('box tertutup: default tanpa throw, current tetap', () async {
    expect(BannerStyle.selectedId, BannerStyle.defaultId);
    await BannerStyle.select(BannerStyle.panelsId);
    expect(BannerStyle.current.value, BannerStyle.defaultId);
  });
}
