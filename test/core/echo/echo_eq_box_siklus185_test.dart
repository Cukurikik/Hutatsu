import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_eq_preset.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('eq185'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  EchoEqStore store({bool incognito = false}) => EchoEqStore(
        currentIdentity: () => 'owner:p1',
        incognito: () => incognito,
      );
  test('foreign typed echo_library fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(EchoLibraryStore.boxName);
    await foreign.put(EchoEqStore.keyFor('owner:p1'), 'bass');
    expect(store().read(), isNull);
    expect(await store().write(EchoEqPreset.vocal, identity: 'owner:p1'), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get(EchoEqStore.keyFor('owner:p1')), 'bass');
  });
  test('mistyped preset default then overwritten, gates intact', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoEqStore.keyFor('owner:p1'), 42);
    expect(store().read(), isNull);
    expect(await store(incognito: true).write(EchoEqPreset.bass, identity: 'owner:p1'), isFalse);
    expect(await store().write(EchoEqPreset.bass, identity: 'owner:other'), isFalse);
    expect(store(incognito: true).read(), isNull);
    expect(await store().write(EchoEqPreset.bass, identity: 'owner:p1'), isTrue);
    expect(store().read(), EchoEqPreset.bass);
  });
  test('Object echo_library write read', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    expect(await store().write(EchoEqPreset.night, identity: 'owner:p1'), isTrue);
    expect(store().read(), EchoEqPreset.night);
  });
  test('Object? echo_library write read', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    expect(await store().write(EchoEqPreset.bright, identity: 'owner:p1'), isTrue);
    expect(store().read(), EchoEqPreset.bright);
  });
  test('closed echo_library reopened as before on write', () async {
    expect(store().read(), isNull);
    expect(await store().write(EchoEqPreset.podcast, identity: 'owner:p1'), isTrue);
    expect(store().read(), EchoEqPreset.podcast);
    await Hive.box<dynamic>(EchoLibraryStore.boxName).close();
    expect(store().read(), isNull);
    expect(await store().write(EchoEqPreset.vocal, identity: 'owner:p1'), isTrue);
    expect(store().read(), EchoEqPreset.vocal);
  });
}
