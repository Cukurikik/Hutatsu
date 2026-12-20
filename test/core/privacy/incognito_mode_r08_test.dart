// Audit R8: incognito must fail closed. A damaged privacy box, a
// wrong-typed stored value, or a throwing init must never silently
// resume recording — and must never block boot either: init degrades
// to "recording paused, app continues locally".
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Legacy {}

class _Id116Adapter extends TypeAdapter<_Legacy> {
  @override
  final EntityNumericId typeId = EntityNumericId(116);
  @override
  _Legacy read(BinaryReader reader) => _Legacy();
  @override
  void write(BinaryWriter writer, _Legacy obj) {}
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('incognito_r08');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    IncognitoMode.resetForTest();
  });

  tearDown(() async {
    IncognitoMode.resetForTest();
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// Runs [body] swallowing Hive's orphan unhandled error from a failed
  /// openBox (see safe_box_test): the recovered result is what matters.
  Future<void> ignoringOrphanError(Future<void> Function() body) {
    final done = Completer<void>();
    runZonedGuarded(() async {
      try {
        await body();
        done.complete();
      } catch (e, s) {
        done.completeError(e, s);
      }
    }, (_, _) {});
    return done.future.timeout(const Duration(seconds: 10));
  }

  test('fresh install (healthy box, nothing stored) records: off',
      () async {
    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse);
  });

  test('stored true/false are honoured', () async {
    final box = await Hive.openBox(IncognitoMode.boxName);
    await box.put('incognito', true);
    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);
    await box.put('incognito', false);
    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse);
  });

  test('wrong-typed stored value fails closed, init does not throw',
      () async {
    final box = await Hive.openBox(IncognitoMode.boxName);
    await box.put('incognito', 'yes');
    // Old code: `as bool` cast threw out of initDependencies and boot
    // landed on the error screen.
    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);
  });

  test('quarantined privacy box fails closed and persists ON', () async {
    if (!Hive.isAdapterRegistered(116)) {
      Hive.registerAdapter(_Id116Adapter());
    }
    final seed = await Hive.openBox(IncognitoMode.boxName);
    await seed.put('incognito', _Legacy());
    await seed.close();
    Hive.resetAdapters();

    await ignoringOrphanError(IncognitoMode.init);

    expect(quarantinedBoxes, contains(IncognitoMode.boxName));
    expect(IncognitoMode.on, isTrue,
        reason: 'a lost stored true must not resume recording');
    // Persisted into the fresh box, so the next launch reads ON back
    // until the user explicitly turns it off.
    expect(Hive.box(IncognitoMode.boxName).get('incognito'), isTrue);
    await IncognitoMode.set(false);
    expect(IncognitoMode.on, isFalse);
    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse,
        reason: 'explicit off after quarantine is respected');
  });

  test('persist failure keeps session ON and retries to durable',
      () async {
    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse);
    var attempts = 0;
    IncognitoMode.persistRetryDelay = const Duration(milliseconds: 10);
    IncognitoMode.persistOverrideForTest = (value) async {
      attempts++;
      if (attempts < 3) throw StateError('disk busy');
      await Hive.box(IncognitoMode.boxName).put('incognito', value);
    };
    await IncognitoMode.set(true);
    expect(IncognitoMode.on, isTrue,
        reason: 'turning on never waits for disk');
    // Bounded retry lands it without another user action.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(attempts, 3);
    expect(Hive.box(IncognitoMode.boxName).get('incognito'), isTrue);
  });

  test('set with same value retries a failed persist', () async {
    await IncognitoMode.init();
    var fail = true;
    IncognitoMode.persistRetryDelay = const Duration(hours: 1);
    IncognitoMode.persistOverrideForTest = (value) async {
      if (fail) throw StateError('disk busy');
      await Hive.box(IncognitoMode.boxName).put('incognito', value);
    };
    await IncognitoMode.set(true);
    expect(Hive.box(IncognitoMode.boxName).get('incognito'), isNull);
    fail = false;
    // Same value, but the previous persist never landed: must retry
    // instead of early-returning (old UI-on/restart-off hole).
    await IncognitoMode.set(true);
    expect(Hive.box(IncognitoMode.boxName).get('incognito'), isTrue);
  });
}
