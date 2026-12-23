import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

SmartCollection draft(String name) => SmartCollection(
  id: '',
  name: name,
  position: 0,
  kind: 'anime',
  operator: SmartOperator.all,
  rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_box93');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('siklus93 smart_collections Box<Map> tetap terbaca+tertulis',
      () async {
    // Jalur lain membuka box bertipe Map: Hive.box polos lama throw
    // HiveError di _read dan seluruh smart collections crash.
    final box = await Hive.openBox<Map>(SmartCollectionStore.boxName);
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    expect(store.all(), isEmpty);
    final saved = await store.save(draft('Aksi'));
    expect(saved, isNotNull);
    expect(store.all().map((c) => c.name), ['Aksi']);
    expect(box.get(SmartCollectionStore.payloadKey), isA<Map>());
    expect(await store.delete(saved!.id), isTrue);
    expect(store.all(), isEmpty);
  });

  test('siklus93 smart_collections Box<String> fail-closed tanpa throw',
      () async {
    final box = await Hive.openBox<String>(SmartCollectionStore.boxName);
    await box.put(SmartCollectionStore.payloadKey, 'bukan payload');
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    expect(store.all(), isEmpty);
    expect(store.hasUnreadablePayload, isTrue);
    expect(await store.save(draft('Aksi')), isNull);
    // Payload asing tidak ditimpa diam-diam.
    expect(box.get(SmartCollectionStore.payloadKey), 'bukan payload');
  });
}
