// Siklus198 durian: RemoteConfigOptOut read/wrote its shared
// privacy_prefs box with plain Hive.box calls. When the box was
// already open typed compatibly with the bool value (Box<bool>,
// Box<Object?> or Box<Object>), Hive.box<dynamic> threw
// HiveError: init ignored a stored explicit opt-in (fail-closed
// opted out) and an explicit opt-out set(true) early-returned
// without landing on disk, so a later dynamic launch resumed
// fetching despite the user's opt-out; a stored opt-out in an
// Object? box likewise made set(false) non-durable. Whitelist
// the bool-compatible box types for read+write, keep a foreign
// box fail-closed opted out and untouched, and keep valid
// dynamic boxes exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/remote_config/remote_config_service.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus198_durian');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    RemoteConfigOptOut.notifier.value = false;
  });
  tearDown(() async {
    RemoteConfigOptOut.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('bool box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox<bool>(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', false);

    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);

    await RemoteConfigOptOut.set(true);
    expect(RemoteConfigOptOut.optedOut, isTrue);
    expect(box.get('remote_config_opt_out'), isTrue);
  });

  test('Object? box: stored opt-out honoured, opt-in durable', () async {
    final box = await Hive.openBox<Object?>(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', true);

    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);

    await RemoteConfigOptOut.set(false);
    expect(RemoteConfigOptOut.optedOut, isFalse);
    expect(box.get('remote_config_opt_out'), isFalse);
  });

  test('foreign String box: fail closed opted out, untouched', () async {
    final box = await Hive.openBox<String>(RemoteConfigOptOut.boxName);
    await box.put('keep', 'mine');

    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);

    await RemoteConfigOptOut.set(false);
    expect(RemoteConfigOptOut.optedOut, isFalse);
    expect(box.get('keep'), 'mine');
    expect(box.containsKey('remote_config_opt_out'), isFalse);
  });

  test('dynamic box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', false);

    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);

    await RemoteConfigOptOut.set(true);
    expect(box.get('remote_config_opt_out'), isTrue);
  });
}
