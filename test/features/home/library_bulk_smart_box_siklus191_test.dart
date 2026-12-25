import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/home/library_bulk_smart.dart';
void main() {
  late Directory dir;
  var gate = true;
  var identity = 'owner:p1';
  SmartListStore store() =>
      SmartListStore(identity: () => identity, gateOpen: () => gate);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sl191');
    Hive.init(dir.path);
    gate = true;
    identity = 'owner:p1';
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed smart box fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SmartListStore.boxName);
    await foreign.put('other', 'x');
    final s = store();
    expect(s.all(), isEmpty);
    expect(await s.create('Aksi', const SmartListRule()), isNull);
    expect(await s.delete('abc'), isFalse);
    await s.forgetIdentity('owner:p1');
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });
  test('mistyped smart value defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(SmartListStore.boxName);
    await box.put(SmartListStore.keyForIdentity(identity), 'bukan-list');
    final s = store();
    expect(s.all(), isEmpty);
    final made = await s.create('Aksi', const SmartListRule(genre: 'Action'));
    expect(made, isNotNull);
    expect(s.all().single.name, 'Aksi');
    expect(box.get(SmartListStore.keyForIdentity(identity)), isA<List>());
  });
  test('Object smart box write read delete forget', () async {
    final box = await Hive.openBox<Object>(SmartListStore.boxName);
    final s = store();
    final made = await s.create('Drama', const SmartListRule());
    expect(made, isNotNull);
    expect(s.all().single.id, made!.id);
    expect(await s.delete(made.id), isTrue);
    expect(s.all(), isEmpty);
    await s.create('Lagi', const SmartListRule());
    expect(box.length, 1);
    await s.forgetIdentity(identity);
    expect(box.length, 0);
    expect(s.all(), isEmpty);
  });
  test('Object? smart box gate and identity stay separate', () async {
    final box = await Hive.openBox<Object?>(SmartListStore.boxName);
    gate = false;
    final s = store();
    expect(await s.create('Sembunyi', const SmartListRule()), isNull);
    expect(box.length, 0);
    gate = true;
    await s.create('Punya P1', const SmartListRule());
    identity = 'owner:p2';
    expect(s.all(), isEmpty);
    identity = 'owner:p1';
    expect(s.all().single.name, 'Punya P1');
  });
  test('closed smart box init opens as before', () async {
    expect(Hive.isBoxOpen(SmartListStore.boxName), isFalse);
    await SmartListStore.init();
    expect(Hive.isBoxOpen(SmartListStore.boxName), isTrue);
    final s = store();
    await s.create('Baru', const SmartListRule());
    expect(s.all().single.name, 'Baru');
  });
}
