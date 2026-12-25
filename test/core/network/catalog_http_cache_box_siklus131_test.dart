// Siklus131: box catalog_http_cache terbuka tipe lain jalur
// lain tidak boleh abort purgeScope/purgeAll; tipe asing
// fail-closed utuh, Box<Object?> berisi Map tetap terbaca
// + terhapus per scope, junk bukan Map dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/network/catalog_http_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cat131');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('siklus131 catalog box String fail-closed utuh', () async {
    final foreign = await Hive.openBox<String>('catalog_s131_asing');
    await foreign.put('asing', 'tetap');
    final cache = CatalogHttpCache(
      scope: () => 'scope1',
      boxName: 'catalog_s131_asing',
    );
    await cache.purgeScope('scope1');
    await cache.purgeAll();
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
  });

  test('siklus131 catalog box Object terbaca junk dilewati', () async {
    final box = await Hive.openBox<Object?>('catalog_s131_obj');
    await box.put('junk', 'bukan-map');
    await box.put('entry', {
      's': CatalogHttpCache.scopeHash('scope1'),
      't': 1000,
      'ttl': 60,
      'b': '{"ok":true}',
    });
    final cache = CatalogHttpCache(
      scope: () => 'scope1',
      boxName: 'catalog_s131_obj',
    );
    await cache.purgeScope('scope1');
    expect(box.containsKey('entry'), isFalse);
    expect(box.get('junk'), 'bukan-map');
  });
}
