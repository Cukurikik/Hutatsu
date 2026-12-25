import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/provider/cf_clearance_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cf-clearance222');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('222 Object?/Object box terbaca-tertulis, forget bersih', () async {
    await Hive.openBox<Object?>(CfClearanceStore.boxName);
    final store = CfClearanceStore();
    store.remember(HostName('a.example'), 'cookie-1', 'ua-1');
    await Future<void>.delayed(Duration.zero);
    expect(store.restore()['a.example']?.cookie, 'cookie-1');
    store.forget(HostName('a.example'));
    await Future<void>.delayed(Duration.zero);
    expect(store.restore(), isEmpty);
    await Hive.box<Object?>(CfClearanceStore.boxName).close();
    await Hive.openBox<Object>(CfClearanceStore.boxName);
    store.remember(HostName('b.example'), 'cookie-2', null);
    await Future<void>.delayed(Duration.zero);
    expect(store.restore()['b.example']?.cookie, 'cookie-2');
  });

  test('222 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(CfClearanceStore.boxName);
    await foreign.put('keep', 7);
    final store = CfClearanceStore();
    expect(store.restore(), isEmpty);
    store.remember(HostName('a.example'), 'cookie-1', 'ua-1');
    store.forget(HostName('keep'));
    await Future<void>.delayed(Duration.zero);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(CfClearanceStore.boxName), isTrue);
  });

  test('222 tertutup inert tanpa reopen', () async {
    final store = CfClearanceStore();
    expect(store.restore(), isEmpty);
    store.remember(HostName('a.example'), 'cookie-1', null);
    store.forget(HostName('a.example'));
    expect(Hive.isBoxOpen(CfClearanceStore.boxName), isFalse);
  });
}
