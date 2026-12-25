import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_eq_preset.dart';
import 'package:hutatsu/core/echo/echo_library.dart';

void main() {
  late Directory dir;
  var incognito = false;
  String? identity = 'user1:default';

  EchoEqStore store() => EchoEqStore(
    currentIdentity: () => identity,
    incognito: () => incognito,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('eq199');
    Hive.init(dir.path);
    incognito = false;
    identity = 'user1:default';
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed echo_library fails closed zero-write', () async {
    final box = await Hive.openBox<int>(EchoLibraryStore.boxName);
    await box.put('other', 7);
    final s = store();
    expect(s.read(), isNull);
    expect(
      await s.write(EchoEqPreset.bass, identity: 'user1:default'),
      isFalse,
    );
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped entry defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoEqStore.keyFor('user1:default'), 42);
    final s = store();
    expect(s.read(), isNull);
    expect(
      await s.write(EchoEqPreset.vocal, identity: 'user1:default'),
      isTrue,
    );
    expect(s.read(), EchoEqPreset.vocal);
  });

  test('Object echo_library read write', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    final s = store();
    expect(
      await s.write(EchoEqPreset.bass, identity: 'user1:default'),
      isTrue,
    );
    expect(s.read(), EchoEqPreset.bass);
  });

  test('Object? echo_library read write', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    final s = store();
    expect(
      await s.write(EchoEqPreset.night, identity: 'user1:default'),
      isTrue,
    );
    expect(s.read(), EchoEqPreset.night);
  });

  test('closed box reopened and gate stays closed', () async {
    final s = store();
    expect(s.read(), isNull);
    expect(
      await s.write(EchoEqPreset.bright, identity: 'user1:default'),
      isTrue,
    );
    expect(s.read(), EchoEqPreset.bright);
    incognito = true;
    expect(s.read(), isNull);
    expect(
      await s.write(EchoEqPreset.flat, identity: 'user1:default'),
      isFalse,
    );
    incognito = false;
    expect(s.read(), EchoEqPreset.bright);
    identity = null;
    expect(s.read(), isNull);
    expect(
      await s.write(EchoEqPreset.flat, identity: 'user1:default'),
      isFalse,
    );
    identity = 'user1:default';
    expect(s.read(), EchoEqPreset.bright);
  });
}
