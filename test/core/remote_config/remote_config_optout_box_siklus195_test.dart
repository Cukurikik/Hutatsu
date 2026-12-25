import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/remote_config/remote_config_service.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('optout195');
    Hive.init(dir.path);
    RemoteConfigOptOut.notifier.value = false;
  });
  tearDown(() async {
    RemoteConfigOptOut.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed privacy_prefs fails closed zero-write', () async {
    final box = await Hive.openBox<int>(RemoteConfigOptOut.boxName);
    await box.put('other', 7);
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);
    await RemoteConfigOptOut.set(false);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped opt-out defaults closed then overwritten', () async {
    final box = await Hive.openBox<dynamic>(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', 'yes');
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);
    await RemoteConfigOptOut.set(false);
    expect(box.get('remote_config_opt_out'), isFalse);
  });

  test('Object privacy_prefs stored false reads and writes', () async {
    final box = await Hive.openBox<Object>(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', false);
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);
    await RemoteConfigOptOut.set(true);
    expect(box.get('remote_config_opt_out'), isTrue);
  });

  test('Object? privacy_prefs stored false reads and writes', () async {
    final box = await Hive.openBox<Object?>(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', false);
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);
    await RemoteConfigOptOut.set(true);
    expect(box.get('remote_config_opt_out'), isTrue);
  });

  test('closed privacy_prefs opens as before and persists', () async {
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);
    await RemoteConfigOptOut.set(true);
    await Hive.box(RemoteConfigOptOut.boxName).close();
    RemoteConfigOptOut.notifier.value = false;
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);
  });
}
