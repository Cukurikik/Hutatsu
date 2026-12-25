import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
SmartCollection _draft() => SmartCollection(id: '', name: 'Aksi', position: 0, kind: 'anime', operator: SmartOperator.all, rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])]);
void main() {
  late Directory dir;
  late SmartCollectionStore store;
  setUp(() async { dir = await Directory.systemTemp.createTemp('sc174'); Hive.init(dir.path); store = SmartCollectionStore(currentProfileId: () => 'default'); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign int box defaults unreadable zero-write', () async {
    final foreign = await Hive.openBox<int>(SmartCollectionStore.boxName);
    await foreign.put('k', 7);
    final rev = store.revision.value;
    expect(store.all(), isEmpty);
    expect(store.hasUnreadablePayload, isTrue);
    expect(await store.save(_draft()), isNull);
    expect(await store.delete('x'), isFalse);
    await store.reorder(const ['x']);
    await store.forgetProfile(const ProfileId('kid-1'));
    expect(foreign.length, 1); expect(foreign.get('k'), 7);
    expect(store.revision.value, rev);
  });
  test('mistyped dynamic payload unreadable, save refused', () async {
    final box = await Hive.openBox<dynamic>(SmartCollectionStore.boxName);
    await box.put(SmartCollectionStore.payloadKey, 'junk');
    expect(store.all(), isEmpty);
    expect(store.hasUnreadablePayload, isTrue);
    expect(await store.save(_draft()), isNull);
    expect(box.get(SmartCollectionStore.payloadKey), 'junk');
  });
  test('dynamic box save round-trip', () async {
    await Hive.openBox<dynamic>(SmartCollectionStore.boxName);
    final saved = await store.save(_draft());
    expect(saved, isNotNull);
    expect(store.all().single.name, 'Aksi');
  });
  test('Object box save round-trip', () async {
    final box = await Hive.openBox<Object>(SmartCollectionStore.boxName);
    final saved = await store.save(_draft());
    expect(saved, isNotNull);
    expect(box.get(SmartCollectionStore.payloadKey), isA<Map>());
    expect(store.all().single.name, 'Aksi');
  });
  test('Object? box save round-trip', () async {
    final box = await Hive.openBox<Object?>(SmartCollectionStore.boxName);
    final saved = await store.save(_draft());
    expect(saved, isNotNull);
    expect(box.get(SmartCollectionStore.payloadKey), isA<Map>());
    expect(store.all().single.name, 'Aksi');
  });
  test('closed box defaults, save refused', () async {
    expect(store.all(), isEmpty);
    expect(await store.save(_draft()), isNull);
  });
}
