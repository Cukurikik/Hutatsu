import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/pinned_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pinned162');
    Hive.init(dir.path);
    PinnedSources.notifier.value = const [];
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String pinned_sources init empty toggle zero-write', () async {
    final foreign = await Hive.openBox<String>(PinnedSources.boxName);
    await foreign.put('k', 'v');
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(const EntityId('a'));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int pinned_sources init empty toggle zero-write', () async {
    final foreign = await Hive.openBox<int>(PinnedSources.boxName);
    await foreign.put('k', 7);
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(const EntityId('a'));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('Object pinned_sources whitelist round-trip', () async {
    await Hive.openBox<Object>(PinnedSources.boxName);
    await PinnedSources.init();
    await PinnedSources.toggle(const EntityId('a'));
    expect(PinnedSources.isPinned(const EntityId('a')), isTrue);
    PinnedSources.notifier.value = const [];
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['a']);
    await PinnedSources.toggle(const EntityId('a'));
    expect(PinnedSources.notifier.value, isEmpty);
  });
  test('mistyped dynamic empty; dynamic round-trip', () async {
    final box = await Hive.openBox<dynamic>(PinnedSources.boxName);
    await box.put('ids', 42);
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(const EntityId('b'));
    PinnedSources.notifier.value = const [];
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['b']);
  });
}
