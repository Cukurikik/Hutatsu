import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/remote_config/remote_config_service.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rc_opt_out209');
    Hive.init(dir.path);
    RemoteConfigOptOut.notifier.value = false;
  });
  tearDown(() async {
    RemoteConfigOptOut.notifier.value = false;
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign typed box fails closed and writes are zero-write', () async {
    final foreign = await Hive.openBox<String>(RemoteConfigOptOut.boxName);
    await foreign.put('asing', 'tetap');
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);
    await RemoteConfigOptOut.set(false);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.containsKey('remote_config_opt_out'), isFalse);
  });

  test('Object? and Object boxes stay readable and writable', () async {
    final nullable = await Hive.openBox<Object?>(RemoteConfigOptOut.boxName);
    await nullable.put('remote_config_opt_out', false);
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);
    await RemoteConfigOptOut.set(true);
    expect(nullable.get('remote_config_opt_out'), isTrue);
    await nullable.close();
    RemoteConfigOptOut.notifier.value = false;
    final object = await Hive.openBox<Object>(RemoteConfigOptOut.boxName);
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);
    await RemoteConfigOptOut.set(false);
    expect(object.get('remote_config_opt_out'), isFalse);
  });

  test('mistyped stored value fails closed then write overwrites', () async {
    final box = await Hive.openBox<dynamic>(RemoteConfigOptOut.boxName);
    await box.put('remote_config_opt_out', 'yes');
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isTrue);
    await RemoteConfigOptOut.set(false);
    expect(box.get('remote_config_opt_out'), isFalse);
    RemoteConfigOptOut.notifier.value = true;
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);
  });

  test('lawful dynamic box round-trips the opt-out', () async {
    final box = await Hive.openBox<dynamic>(RemoteConfigOptOut.boxName);
    await RemoteConfigOptOut.init();
    expect(RemoteConfigOptOut.optedOut, isFalse);
    await RemoteConfigOptOut.set(true);
    expect(box.get('remote_config_opt_out'), isTrue);
  });
}
