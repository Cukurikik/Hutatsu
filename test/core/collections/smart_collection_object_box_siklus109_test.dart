import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_box109');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('siklus109 smart_collections Box<Object>: payload Map terbaca+tertulis',
      () async {
    // Jalur lain membuka smart_collections bertipe Object: box
    // itu bisa membawa payload Map bentuk alami, tapi adapter
    // siklus93 hanya mencoba dynamic/Map/String sehingga null
    // dan payload unreadable palsu, save ditolak (pola
    // provider_settings/list_categories Box<Object>
    // siklus107/108).
    await Hive.openBox<Object>(SmartCollectionStore.boxName);
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    expect(store.hasUnreadablePayload, isFalse);
    final saved = await store.save(
      SmartCollection(
        id: 'smart-1',
        name: 'Aksi',
        position: 0,
        kind: 'anime',
        operator: SmartOperator.all,
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      ),
    );
    expect(saved, isNotNull);
    expect(store.all().map((c) => c.id), ['smart-1']);
  });
}
