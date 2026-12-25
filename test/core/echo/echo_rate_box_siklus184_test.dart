import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_rate_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('er184'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  EchoRateStore store({bool incognito = false}) => EchoRateStore(
        currentIdentity: () => 'owner:p1',
        incognito: () => incognito,
      );
  test('foreign typed echo_library fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(EchoLibraryStore.boxName);
    await foreign.put(EchoRateStore.keyFor('owner:p1'), 'x');
    expect(store().read(), isNull);
    expect(await store().write(1.5, identity: 'owner:p1'), isFalse);
    await store().forgetProfile('owner', 'p1');
    expect(foreign.length, 1);
    expect(foreign.get(EchoRateStore.keyFor('owner:p1')), 'x');
  });
  test('mistyped rate default then overwritten, gates intact', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoRateStore.keyFor('owner:p1'), 'fast');
    expect(store().read(), isNull);
    expect(await store(incognito: true).write(1.5, identity: 'owner:p1'), isFalse);
    expect(await store().write(1.5, identity: 'owner:other'), isFalse);
    expect(store(incognito: true).read(), isNull);
    expect(await store().write(1.5, identity: 'owner:p1'), isTrue);
    expect(store().read(), 1.5);
  });
  test('Object echo_library write read forget', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store().write(0.75, identity: 'owner:p1'), isTrue);
    expect(store().read(), 0.75);
    await store().forgetProfile('owner', 'p1');
    expect(store().read(), isNull);
  });
  test('Object? echo_library write read', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store().write(2.0, identity: 'owner:p1'), isTrue);
    expect(store().read(), 2.0);
  });
  test('closed echo_library reopened as before on write', () async {
    expect(store().read(), isNull);
    await store().forgetProfile('owner', 'p1');
    expect(await store().write(1.25, identity: 'owner:p1'), isTrue);
    expect(store().read(), 1.25);
    await Hive.box<dynamic>(EchoLibraryStore.boxName).close();
    expect(store().read(), isNull);
    expect(await store().write(1.5, identity: 'owner:p1'), isTrue);
    expect(store().read(), 1.5);
  });
}
