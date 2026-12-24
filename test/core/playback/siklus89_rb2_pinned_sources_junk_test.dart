import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/pinned_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus89 RB2 lime: junk entries / foreign-typed box in pinned_sources
// must fail closed instead of stringifying junk into fake pinned ids or
// crashing the source picker.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pinned89_test');
    Hive.init(tempDir.path);
    PinnedSources.notifier.value = const [];
  });

  tearDown(() async {
    await Hive.close();
    PinnedSources.notifier.value = const [];
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('junk list entries dropped, sane ids deduped in order', () async {
    await PinnedSources.init();
    final box = Hive.box(PinnedSources.boxName);
    await box.put('ids', <Object?>[
      'src-a',
      null,
      123,
      true,
      '',
      '   ',
      <String, String>{'x': 'y'},
      'src-b',
      'src-a',
    ]);
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['src-a', 'src-b']);
    expect(PinnedSources.isPinned(EntityId('src-a')), isTrue);
    expect(PinnedSources.isPinned(EntityId('null')), isFalse);
    expect(PinnedSources.isPinned(EntityId('123')), isFalse);
  });

  test('non-list junk reads as empty', () async {
    await PinnedSources.init();
    await Hive.box(PinnedSources.boxName).put('ids', 'src-a');
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
  });

  test('foreign-typed open box: init empty, toggle inert', () async {
    await Hive.openBox<String>(PinnedSources.boxName);
    PinnedSources.notifier.value = const ['src-old'];
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(EntityId('src-a'));
    expect(PinnedSources.notifier.value, isEmpty);
  });

  test('toggle blank id inert, sane toggle round trip', () async {
    await PinnedSources.init();
    await PinnedSources.toggle(EntityId(''));
    await PinnedSources.toggle(EntityId('   '));
    expect(PinnedSources.notifier.value, isEmpty);
    await PinnedSources.toggle(EntityId('src-a'));
    await PinnedSources.toggle(EntityId('src-b'));
    expect(PinnedSources.notifier.value, ['src-a', 'src-b']);
    await PinnedSources.toggle(EntityId('src-a'));
    expect(PinnedSources.notifier.value, ['src-b']);
    PinnedSources.notifier.value = const [];
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['src-b']);
  });

  test('closed box reopens with values intact', () async {
    await PinnedSources.init();
    await PinnedSources.toggle(EntityId('src-a'));
    await Hive.box(PinnedSources.boxName).close();
    PinnedSources.notifier.value = const [];
    await PinnedSources.init();
    expect(PinnedSources.notifier.value, ['src-a']);
  });
}
