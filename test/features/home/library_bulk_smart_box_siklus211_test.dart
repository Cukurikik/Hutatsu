import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/home/library_bulk_smart.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart211');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  SmartListStore store({bool gate = true, String? identity = 'user'}) =>
      SmartListStore(identity: () => identity, gateOpen: () => gate);

  test('foreign typed smart box fails closed, zero writes', () async {
    final foreign = await Hive.openBox<String>(SmartListStore.boxName);
    await foreign.put('k', 'v');
    final s = store();
    expect(s.all(), isEmpty);
    expect(await s.create('Gym', const SmartListRule()), isNull);
    expect(await s.delete('x'), isFalse);
    await s.forgetIdentity('user');
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('closed smart box reads empty, writes never throw', () async {
    final s = store();
    expect(s.all(), isEmpty);
    expect(await s.create('Gym', const SmartListRule()), isNull);
    expect(await s.delete('x'), isFalse);
    await s.forgetIdentity('user');
    expect(Hive.isBoxOpen(SmartListStore.boxName), isFalse);
  });

  test('mistyped smart value defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(SmartListStore.boxName);
    final s = store();
    final made = await s.create('Gym', const SmartListRule());
    expect(made, isNotNull);
    for (final k in box.keys.toList()) {
      await box.put(k, 'bukan-list');
    }
    expect(s.all(), isEmpty);
    expect(await s.create('Baru', const SmartListRule()), isNotNull);
    expect(s.all().single.name, 'Baru');
  });

  test('Object smart box is read written and deleted', () async {
    await Hive.openBox<Object>(SmartListStore.boxName);
    final s = store();
    final made = (await s.create('Gym', const SmartListRule()))!;
    expect(s.all().single.name, 'Gym');
    expect(await s.delete(made.id), isTrue);
    expect(s.all(), isEmpty);
  });

  test('Object? smart box gate and identity stay separate', () async {
    await Hive.openBox<Object?>(SmartListStore.boxName);
    var gate = true;
    var identity = 'first';
    final s = SmartListStore(
        identity: () => identity, gateOpen: () => gate);
    await s.create('Gym', const SmartListRule());
    expect(s.all().single.name, 'Gym');
    identity = 'second';
    expect(s.all(), isEmpty);
    identity = 'first';
    gate = false;
    expect(s.all(), isEmpty);
    expect(await s.create('Lain', const SmartListRule()), isNull);
    gate = true;
    expect(s.all().single.name, 'Gym');
    await s.forgetIdentity('first');
    expect(s.all(), isEmpty);
  });
}
