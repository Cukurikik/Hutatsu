import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/splash_style.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('splash_style');
    Hive.init(tmp.path);
    await Hive.openBox(SplashStyle.boxName);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('an untouched install gets Hutatsu', () {
    expect(SplashStyle.selectedId, 'hutatsu');
    expect(SplashStyle.defaultId, 'hutatsu');
  });

  test('an existing saved Wordmark selection survives reopening', () async {
    await Hive.box(SplashStyle.boxName).put('splashStyleId', 'wordmark');
    await Hive.box(SplashStyle.boxName).close();
    await Hive.openBox(SplashStyle.boxName);
    expect(SplashStyle.selectedId, 'wordmark');
  });

  test('a choice is remembered', () async {
    await SplashStyle.select(EntityId('hutatsu'));
    expect(SplashStyle.selectedId, 'hutatsu');
  });

  test('an id this build no longer ships falls back to the default',
      () async {
    Hive.box(SplashStyle.boxName).put('splashStyleId', 'some-old-style');
    expect(SplashStyle.selectedId, 'hutatsu');
  });

  test('a non-string value falls back rather than throwing', () {
    Hive.box(SplashStyle.boxName).put('splashStyleId', 42);
    expect(SplashStyle.selectedId, 'hutatsu');
  });

  test('an unknown id is refused, not stored', () async {
    await SplashStyle.select(EntityId('hutatsu'));
    await SplashStyle.select(EntityId('nonsense'));
    expect(SplashStyle.selectedId, 'hutatsu');
  });

  test('the default option exists and leads the list', () {
    expect(SplashStyle.options.first.id, SplashStyle.defaultId);
  });

  test('ids are unique — they key the stored preference', () {
    final ids = SplashStyle.options.map((o) => o.id).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('the picker shows the Hutatsu id and label', () {
    // The picker renders SplashStyle.options verbatim (label text + the
    // preview branch keyed on the id), so this locks what it shows.
    final hutatsu =
        SplashStyle.options.where((o) => o.id == SplashStyle.hutatsuId);
    expect(hutatsu, hasLength(1));
    expect(hutatsu.first.label, 'Hutatsu');
    expect(SplashStyle.options.map((o) => o.id), isNot(contains('bankai')));
  });

  group('migration from the legacy bankai id (ronde 11)', () {
    // Honest scope (ronde 15): the two read tests below lock the OBSERVABLE
    // outcome — a stored 'bankai' reads back as 'hutatsu' — not the read
    // branch itself. 'bankai' was the old default and 'hutatsu' is the new
    // one, so the fallback alone would give the same answer without the
    // explicit mapping; the mapping only becomes distinguishable if the
    // default ever changes, which is why it stays (documentation +
    // future-proofing). Only the WRITE mapping is mutation-locked: deleting
    // it fails 'selecting the legacy id stores the Hutatsu id', which checks
    // the raw stored value.
    test('a stored bankai value reads back as the Hutatsu id', () async {
      await Hive.box(SplashStyle.boxName).put('splashStyleId', 'bankai');
      expect(SplashStyle.selectedId, 'hutatsu');
      expect(SplashStyle.selectedId, SplashStyle.defaultId);
      // R-B1: the stored value itself is rewritten, no legacy id left.
      await Future<void>.delayed(Duration.zero);
      expect(Hive.box(SplashStyle.boxName).get('splashStyleId'), 'hutatsu');
    });

    test('a stored bankai value survives reopening as Hutatsu', () async {
      await Hive.box(SplashStyle.boxName).put('splashStyleId', 'bankai');
      await Hive.box(SplashStyle.boxName).close();
      await Hive.openBox(SplashStyle.boxName);
      expect(SplashStyle.selectedId, 'hutatsu');
    });

    test('selecting the legacy id stores the Hutatsu id', () async {
      await SplashStyle.select(EntityId('bankai'));
      expect(SplashStyle.selectedId, 'hutatsu');
      expect(
        Hive.box(SplashStyle.boxName).get('splashStyleId'),
        'hutatsu',
      );
    });

    test('the legacy id only ever lives in the migration shim', () {
      // 'bankai' may appear in lib/ only inside splash_style.dart, where
      // the read/write mapping for already-shipped installs lives. Any
      // other occurrence is a leftover of the rename.
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.path.endsWith('lib/core/ui/splash_style.dart')) continue;
        final lines = entity.readAsStringSync().split('\n');
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].contains('bankai')) {
            offenders.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('read before the box is open', () {
    // The splash is on screen WHILE initDependencies() is still opening boxes,
    // so this is genuinely read against a closed box. Hive.box() throws there,
    // and a throw inside the splash's build is a blank screen on every single
    // cold start — which is exactly what shipped before this guard existed.
    test('falls back to the default instead of throwing', () async {
      await Hive.close();
      expect(() => SplashStyle.selectedId, returnsNormally);
      expect(SplashStyle.selectedId, SplashStyle.defaultId);
    });

    test('a write against a closed box is a no-op, not a crash', () async {
      await Hive.close();
      await expectLater(SplashStyle.select(EntityId('hutatsu')), completes);
    });
  });
}
