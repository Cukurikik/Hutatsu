import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';

// Siklus114 RB5 box1: cs_repos terbuka Box<Object?> oleh
// jalur lain membuat semua reader dynamic/List/Map/String/
// int/bool/double/DateTime/num/Object mismatch HiveError
// lalu _safeRead senyap [] — csRepoUrls hilang dari backup
// walau nilai 'repos' terbaca, pola provider_settings
// Box<Object?> siklus113. Nilai List/Map/String bentuk
// alami terbaca; entri rusak tetap dilewati fail-closed.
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

  test('siklus114: cs_repos Box<Object?> tidak senyap di build', () async {
    final box = await Hive.openBox<Object?>('cs_repos');
    await box.put('repos', [
      {'url': 'https://cs114.example.com/repo.json'},
      {'url': 42},
      'rusak',
    ]);
    final backup = SourcesBackup(_Repos(), _Registry(), null);
    final data = backup.build();
    expect(data['csRepoUrls'], ['https://cs114.example.com/repo.json']);
  });
}
