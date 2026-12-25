// Siklus194 durian: PushOptOut read/wrote its privacy_prefs box
// with plain Hive.box calls. When the shared box was already
// open typed compatibly with the bool value (Box<bool>,
// Box<Object?> or Box<Object>), Hive.box<dynamic> threw
// HiveError: init failed closed for the session but ignored a
// stored opt-in and burned persist retries, and an explicit
// opt-out never became durable, so a later launch reading the
// box dynamically saw the old stored false and push came back.
// Whitelist the bool-compatible box types for read+write, keep
// an incompatible foreign box fail-closed and untouched, and
// keep valid dynamic boxes exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/notify/push_service.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus194_durian');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    PushOptOut.resetForTest();
  });
  tearDown(() async {
    PushOptOut.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('bool box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox<bool>(PushOptOut.boxName);
    await box.put('push_notifications_opt_out', false);

    await PushOptOut.init();
    expect(PushOptOut.optedOut, isFalse);

    await PushOptOut.set(true);
    expect(PushOptOut.optedOut, isTrue);
    expect(box.get('push_notifications_opt_out'), isTrue);
  });

  test('Object? box: stored opt-out honoured, opt-in durable', () async {
    final box = await Hive.openBox<Object?>(PushOptOut.boxName);
    await box.put('push_notifications_opt_out', true);

    await PushOptOut.init();
    expect(PushOptOut.optedOut, isTrue);

    await PushOptOut.set(false);
    expect(PushOptOut.optedOut, isFalse);
    expect(box.get('push_notifications_opt_out'), isFalse);
  });

  test('foreign String box: fail closed, untouched', () async {
    final box = await Hive.openBox<String>(PushOptOut.boxName);
    await box.put('keep', 'mine');

    await PushOptOut.init();
    expect(PushOptOut.optedOut, isTrue);

    await PushOptOut.set(true);
    expect(PushOptOut.optedOut, isTrue);
    expect(box.get('keep'), 'mine');
    expect(box.containsKey('push_notifications_opt_out'), isFalse);
  });

  test('dynamic box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox(PushOptOut.boxName);
    await box.put('push_notifications_opt_out', false);

    await PushOptOut.init();
    expect(PushOptOut.optedOut, isFalse);

    await PushOptOut.set(true);
    expect(box.get('push_notifications_opt_out'), isTrue);
  });
}
