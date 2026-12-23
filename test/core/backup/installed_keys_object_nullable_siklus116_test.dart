import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';

// Siklus116 RB5 box1: box installed (aniyomi_installed)
// terbuka Box<Object?> oleh jalur lain membuat semua
// reader dynamic/String/Map/List/int/bool/double/
// DateTime/num/Object mismatch HiveError lalu _safeRead
// senyap [] — aniyomiPkgs hilang dari backup walau keys
// terbaca, pola repo Box<Object?> siklus115.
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

  test('siklus116: installed box Box<Object?> tidak senyap di build',
      () async {
    final box = await Hive.openBox<Object?>('aniyomi_installed');
    await box.put('com.example.pkg116', null);
    final backup = SourcesBackup(_Repos(), _Registry(), null);
    final data = backup.build();
    expect(data['aniyomiPkgs'], ['com.example.pkg116']);
  });
}
