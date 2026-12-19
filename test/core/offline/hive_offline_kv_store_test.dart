import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/offline/hive_offline_kv_store.dart';
import 'package:hutatsu/core/offline/offline_e2e.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('offline_kv_test');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Hive store: roundtrip, isolasi scope, clearScope selektif',
      () async {
    final store = HiveOfflineKvStore();
    await store.write('scope-a', 'catalog:home', 'a1');
    await store.write('scope-a', 'search:q', 'a2');
    await store.write('scope-b', 'catalog:home', 'b1');
    expect(await store.readAll('scope-a'), {
      'catalog:home': 'a1',
      'search:q': 'a2',
    });
    await store.delete('scope-a', 'search:q');
    expect(await store.readAll('scope-a'), {'catalog:home': 'a1'});
    await store.clearScope('scope-a');
    expect(await store.readAll('scope-a'), isEmpty);
    expect(await store.readAll('scope-b'), {'catalog:home': 'b1'});
  });

  test('cache katalog bertahan lewat Hive antar-instans', () async {
    const scope = OfflineScope(
      ownerKey: 'owner-a',
      profileId: 'p1',
      isKids: false,
      incognito: false,
      identityKnown: true,
    );
    final first = OfflineCatalogCache(HiveOfflineKvStore());
    await first.put(scope, OfflineCacheKind.catalog, 'home', 'persisten');
    final second = OfflineCatalogCache(HiveOfflineKvStore());
    final hit = await second.get(scope, OfflineCacheKind.catalog, 'home');
    expect(hit?.entry.payload, 'persisten');
  });
}
