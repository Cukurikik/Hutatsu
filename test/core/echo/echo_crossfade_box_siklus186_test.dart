import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_crossfade.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('xf186'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  EchoCrossfadeStore store({bool incognito = false}) => EchoCrossfadeStore(
        currentIdentity: () => 'owner:p1',
        incognito: () => incognito,
      );
  test('foreign typed echo_library fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(EchoLibraryStore.boxName);
    await foreign.put(EchoCrossfadeStore.keyFor('owner:p1'), '5');
    expect(store().read(), 0);
    expect(await store().write(5, identity: 'owner:p1'), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get(EchoCrossfadeStore.keyFor('owner:p1')), '5');
  });
  test('mistyped crossfade default then overwritten, gates intact', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoCrossfadeStore.keyFor('owner:p1'), 'five');
    expect(store().read(), 0);
    expect(await store(incognito: true).write(5, identity: 'owner:p1'), isFalse);
    expect(await store().write(5, identity: 'owner:other'), isFalse);
    expect(store(incognito: true).read(), 0);
    expect(await store().write(5, identity: 'owner:p1'), isTrue);
    expect(store().read(), 5);
    expect(await store().write(0, identity: 'owner:p1'), isTrue);
    expect(store().read(), 0);
  });
  test('Object echo_library write read', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store().write(8, identity: 'owner:p1'), isTrue);
    expect(store().read(), 8);
  });
  test('Object? echo_library write read', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store().write(3, identity: 'owner:p1'), isTrue);
    expect(store().read(), 3);
  });
  test('closed echo_library reopened as before on write', () async {
    expect(store().read(), 0);
    expect(await store().write(12, identity: 'owner:p1'), isTrue);
    expect(store().read(), 12);
    await Hive.box<dynamic>(EchoLibraryStore.boxName).close();
    expect(store().read(), 0);
    expect(await store().write(5, identity: 'owner:p1'), isTrue);
    expect(store().read(), 5);
  });
}
