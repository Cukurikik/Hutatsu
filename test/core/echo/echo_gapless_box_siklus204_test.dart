import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_gapless.dart';
import 'package:hutatsu/core/echo/echo_library.dart';

void main() {
  late Directory dir;
  var identity = 'owner:default';
  var incognito = false;
  EchoGaplessStore store() => EchoGaplessStore(
        currentIdentity: () => identity,
        incognito: () => incognito,
      );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gapless204');
    Hive.init(dir.path);
    identity = 'owner:default';
    incognito = false;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign box type fail-closed zero-write', () async {
    final foreign =
        await Hive.openBox<String>(EchoLibraryStore.boxName);
    await foreign.put('sentinel', 'keep');
    expect(store().read(), isFalse);
    expect(await store().write(true, identity: identity), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('sentinel'), 'keep');
  });

  test('Object? box readable writable', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store().write(true, identity: identity), isTrue);
    expect(store().read(), isTrue);
    expect(await store().write(false, identity: identity), isTrue);
    expect(store().read(), isFalse);
  });

  test('Object box readable writable', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store().write(true, identity: identity), isTrue);
    expect(store().read(), isTrue);
  });

  test('mistyped value default false then overwritten', () async {
    final box =
        await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoGaplessStore.keyFor(identity), 'yes');
    expect(store().read(), isFalse);
    expect(await store().write(true, identity: identity), isTrue);
    expect(store().read(), isTrue);
  });

  test('closed box read false, write reopens, gates hold',
      () async {
    expect(store().read(), isFalse);
    incognito = true;
    expect(await store().write(true, identity: identity), isFalse);
    incognito = false;
    expect(
      await store().write(true, identity: 'owner:other'),
      isFalse,
    );
    expect(await store().write(true, identity: identity), isTrue);
    expect(store().read(), isTrue);
    incognito = true;
    expect(store().read(), isFalse);
  });
}
