import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';

// Siklus115 RB5 box1: box repos (aniyomi_repos) terbuka
// Box<Object?> oleh jalur lain membuat semua reader
// String/dynamic/List/Map/int/bool/double/DateTime/num/
// Object mismatch HiveError lalu _safeRead senyap [] —
// aniyomiRepoUrls hilang dari backup walau keys url
// terbaca, pola cs_repos Box<Object?> siklus114. Key
// bukan-url tetap dilewati fail-closed.
class _Repos implements ProviderReposRegistry {
  @override
  List<ProviderRepo> getAll() => const [];
  @override
  List<ProviderRepo> getAllRaw() => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Registry implements ProviderRegistry {
  @override
  List<ProviderRegistryEntry> getAll() => const [];
  @override
  List<ProviderRegistryEntry> getAllInstalled() => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('siklus115: repo box Box<Object?> tidak senyap di build', () async {
    final box = await Hive.openBox<Object?>('aniyomi_repos');
    await box.put('https://ani115.example.com/index.json', null);
    await box.put('bukan-url', 1);
    await box.put(42, 'rusak');
    final backup = SourcesBackup(_Repos(), _Registry(), null);
    final data = backup.build();
    expect(data['aniyomiRepoUrls'], [
      'https://ani115.example.com/index.json',
    ]);
  });
}
