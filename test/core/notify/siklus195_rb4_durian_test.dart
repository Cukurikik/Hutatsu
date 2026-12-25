// Siklus195 durian: IncognitoMode read/wrote its privacy_prefs
// box with plain Hive.box calls. When the shared box was already
// open typed compatibly with the bool value (Box<bool>,
// Box<Object?> or Box<Object>), Hive.box<dynamic> threw
// HiveError: init failed closed for the session but ignored a
// stored explicit off, and turning incognito off (or on) never
// became durable, so a later launch reading the box dynamically
// saw the old stored value. Whitelist the bool-compatible box
// types for read+write, keep an incompatible foreign box
// fail-closed and untouched, and keep valid dynamic boxes
// exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus195_durian');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    IncognitoMode.resetForTest();
  });
  tearDown(() async {
    IncognitoMode.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('bool box: stored off honoured, on durable', () async {
    final box = await Hive.openBox<bool>(IncognitoMode.boxName);
    await box.put('incognito', false);

    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse);

    await IncognitoMode.set(true);
    expect(IncognitoMode.on, isTrue);
    expect(box.get('incognito'), isTrue);
  });

  test('Object? box: stored on honoured, off durable', () async {
    final box = await Hive.openBox<Object?>(IncognitoMode.boxName);
    await box.put('incognito', true);

    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);

    await IncognitoMode.set(false);
    expect(IncognitoMode.on, isFalse);
    expect(box.get('incognito'), isFalse);
  });

  test('foreign String box: fail closed, untouched', () async {
    final box = await Hive.openBox<String>(IncognitoMode.boxName);
    await box.put('keep', 'mine');

    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);

    await IncognitoMode.set(true);
    expect(IncognitoMode.on, isTrue);
    expect(box.get('keep'), 'mine');
    expect(box.containsKey('incognito'), isFalse);
  });

  test('dynamic box: stored off honoured, on durable', () async {
    final box = await Hive.openBox(IncognitoMode.boxName);
    await box.put('incognito', false);

    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse);

    await IncognitoMode.set(true);
    expect(box.get('incognito'), isTrue);
  });
}
