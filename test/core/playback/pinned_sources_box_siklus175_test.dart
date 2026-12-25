import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/pinned_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pin175');
    Hive.init(dir.path);
    PinnedSources.notifier.value = const [];
  });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign int box init defaults, toggle zero-write', () async {
    final foreign = await Hive.openBox<int>(PinnedSources.boxName);
    await foreign.put('k', 7);
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(EntityId('src1'));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('mistyped dynamic defaults, toggle overwrites', () async {
    final box = await Hive.openBox<dynamic>(PinnedSources.boxName);
    await box.put('ids', 'junk');
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(EntityId('src1'));
    expect(PinnedSources.isPinned(EntityId('src1')), isTrue);
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['src1']);
  });
  test('dynamic round-trip toggle off', () async {
    await Hive.openBox<dynamic>(PinnedSources.boxName);
    await PinnedSources.toggle(EntityId('a'));
    await PinnedSources.toggle(EntityId('b'));
    expect(PinnedSources.notifier.value, ['a', 'b']);
    await PinnedSources.toggle(EntityId('a'));
    expect(PinnedSources.notifier.value, ['b']);
  });
  test('Object box round-trip', () async {
    await Hive.openBox<Object>(PinnedSources.boxName);
    await PinnedSources.toggle(EntityId('x'));
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['x']);
  });
  test('Object? box round-trip', () async {
    await Hive.openBox<Object?>(PinnedSources.boxName);
    await PinnedSources.toggle(EntityId('y'));
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['y']);
  });
}
