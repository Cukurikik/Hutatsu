import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_gapless.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('gap186'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  EchoGaplessStore store({bool incognito = false}) => EchoGaplessStore(
        currentIdentity: () => 'owner:p1',
        incognito: () => incognito,
      );
  test('foreign typed echo_library fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(EchoLibraryStore.boxName);
    await foreign.put(EchoGaplessStore.keyFor('owner:p1'), 'on');
    expect(store().read(), isFalse);
    expect(await store().write(true, identity: 'owner:p1'), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get(EchoGaplessStore.keyFor('owner:p1')), 'on');
  });
  test('mistyped gapless default then overwritten, gates intact', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoGaplessStore.keyFor('owner:p1'), 'yes');
    expect(store().read(), isFalse);
    expect(await store(incognito: true).write(true, identity: 'owner:p1'), isFalse);
    expect(await store().write(true, identity: 'owner:other'), isFalse);
    expect(store(incognito: true).read(), isFalse);
    expect(await store().write(true, identity: 'owner:p1'), isTrue);
    expect(store().read(), isTrue);
    expect(await store().write(false, identity: 'owner:p1'), isTrue);
    expect(store().read(), isFalse);
  });
  test('Object echo_library write read', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store().write(true, identity: 'owner:p1'), isTrue);
    expect(store().read(), isTrue);
  });
  test('Object? echo_library write read', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store().write(true, identity: 'owner:p1'), isTrue);
    expect(store().read(), isTrue);
  });
  test('closed echo_library reopened as before on write', () async {
    expect(store().read(), isFalse);
    expect(await store().write(true, identity: 'owner:p1'), isTrue);
    expect(store().read(), isTrue);
    await Hive.box<dynamic>(EchoLibraryStore.boxName).close();
    expect(store().read(), isFalse);
    expect(await store().write(false, identity: 'owner:p1'), isTrue);
    expect(store().read(), isFalse);
    expect(await store().write(true, identity: 'owner:p1'), isTrue);
    expect(store().read(), isTrue);
  });
}
