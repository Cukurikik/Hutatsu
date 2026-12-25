import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_crossfade.dart';
import 'package:hutatsu/core/echo/echo_library.dart';

void main() {
  late Directory dir;
  late EchoCrossfadeStore store;
  var identity = 'owner:default';
  var incognito = false;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('crossfade203');
    Hive.init(dir.path);
    identity = 'owner:default';
    incognito = false;
    store = EchoCrossfadeStore(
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
    expect(store.read(), 0);
    expect(await store.write(5, identity: identity), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('other'), 7);
  });

  test('mistyped crossfade defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoCrossfadeStore.keyFor(identity), 'lima');
    expect(store.read(), 0);
    expect(await store.write(5, identity: identity), isTrue);
    expect(store.read(), 5);
  });

  test('Object echo_library write read, identity and incognito gates',
      () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store.write(8, identity: 'owner:lain'), isFalse);
    expect(store.read(), 0);
    expect(await store.write(8, identity: identity), isTrue);
    expect(store.read(), 8);
    identity = 'owner:lain';
    expect(store.read(), 0);
    identity = 'owner:default';
    incognito = true;
    expect(store.read(), 0);
    expect(await store.write(3, identity: identity), isFalse);
    incognito = false;
    expect(store.read(), 8);
  });

  test('Object? echo_library write read overwrite off', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store.write(12, identity: identity), isTrue);
    expect(store.read(), 12);
    expect(await store.write(0, identity: identity), isTrue);
    expect(store.read(), 0);
  });

  test('closed echo_library reopened on write and persists', () async {
    expect(store.read(), 0);
    expect(await store.write(5, identity: identity), isTrue);
    expect(Hive.isBoxOpen(EchoLibraryStore.boxName), isTrue);
    expect(store.read(), 5);
    await Hive.box<dynamic>(EchoLibraryStore.boxName).close();
    expect(store.read(), 0);
    await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    expect(store.read(), 5);
  });
}
