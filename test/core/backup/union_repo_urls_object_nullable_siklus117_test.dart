import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';

// Siklus117 RB5 box1: box repos (aniyomi_repos) terbuka
// Box<Object?> oleh jalur lain — baca _repoBoxValues
// sudah Object? siklus115, tapi writer _unionRepoUrls
// berhenti Box<Object> siklus105 sehingga semua writer
// String/dynamic/List/Map/int/bool/double/DateTime/num/
// Object mismatch HiveError, restore mencatat failure
// Aniyomi repos dan url baru tidak masuk.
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

  test('siklus117: union repo Box<Object?> tidak failure di merge',
      () async {
    await Hive.openBox<Object?>('aniyomi_repos');
    final backup = SourcesBackup(_Repos(), _Registry(), null);
    final failures = await backup.merge({
      'aniyomiRepoUrls': ['https://ani117.example.com/index.json'],
    });
    expect(failures, isNot(contains('Aniyomi repos')));
    final data = backup.build();
    expect(data['aniyomiRepoUrls'],
        contains('https://ani117.example.com/index.json'));
  });
}
