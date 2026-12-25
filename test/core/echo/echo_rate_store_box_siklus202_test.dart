import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_rate_store.dart';

void main() {
  late Directory dir;
  late EchoRateStore store;
  var identity = 'owner:default';
  var incognito = false;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rate202');
    Hive.init(dir.path);
    identity = 'owner:default';
    incognito = false;
    store = EchoRateStore(
      currentIdentity: () => identity,
      incognito: () => incognito,
    );
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed echo_library fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(EchoLibraryStore.boxName);
    await foreign.put('other', 7);
    expect(store.read(), isNull);
    expect(await store.write(1.5, identity: identity), isFalse);
    await store.forgetProfile('owner', 'default');
    expect(foreign.length, 1);
    expect(foreign.get('other'), 7);
  });

  test('mistyped rate defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoRateStore.keyFor(identity), 'cepat');
    expect(store.read(), isNull);
    expect(await store.write(1.5, identity: identity), isTrue);
    expect(store.read(), 1.5);
  });

  test('Object echo_library write read, identity and incognito gates',
      () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store.write(1.25, identity: 'owner:lain'), isFalse);
    expect(store.read(), isNull);
    expect(await store.write(1.25, identity: identity), isTrue);
    expect(store.read(), 1.25);
    identity = 'owner:lain';
    expect(store.read(), isNull);
    identity = 'owner:default';
    incognito = true;
    expect(store.read(), isNull);
    expect(await store.write(2.0, identity: identity), isFalse);
    incognito = false;
    expect(store.read(), 1.25);
  });

  test('Object? echo_library write read forgetProfile', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store.write(0.75, identity: identity), isTrue);
    expect(store.read(), 0.75);
    await store.forgetProfile('owner', 'default');
    expect(store.read(), isNull);
  });

  test('closed echo_library reopened on write and persists', () async {
    expect(store.read(), isNull);
    expect(await store.write(1.5, identity: identity), isTrue);
    expect(Hive.isBoxOpen(EchoLibraryStore.boxName), isTrue);
    expect(store.read(), 1.5);
    await Hive.box<dynamic>(EchoLibraryStore.boxName).close();
    expect(store.read(), isNull);
    await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    expect(store.read(), 1.5);
  });
}
