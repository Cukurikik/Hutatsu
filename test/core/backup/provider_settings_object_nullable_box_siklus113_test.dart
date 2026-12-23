import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';

// Siklus113 RB5 box1: provider_settings terbuka
// Box<Object?> oleh jalur lain membuat semua reader
// Map/dynamic/String/List/int/bool/double/DateTime/num/
// Object mismatch HiveError lalu _safeRead senyap {}
// settings hilang dari backup, dan merge Map/dynamic/
// Object mismatch tercatat failures Provider settings
// palsu — pola settings_backup Box<Object?> siklus112.
// Box<Object?> bisa menampung Map bentuk alami; tipe
// skalar/String/List tetap gagal tercatat jujur.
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

  test('siklus113: provider_settings Box<Object?> terbaca+tertulis',
      () async {
    final box = await Hive.openBox<Object?>('provider_settings');
    await box.put('repo::src', {'quality': '720p', 'subs': true});
    final backup = SourcesBackup(_Repos(), _Registry(), null);

    final data = backup.build();
    expect(data['settings'], {
      'repo::src': {'quality': '720p', 'subs': true},
    });

    await box.clear();
    final failures = await backup.merge({
      'settings': {
        'repo::src': {'quality': '1080p'},
      },
    });
    expect(failures, isNot(contains('Provider settings')));
    expect(box.get('repo::src'), {'quality': '1080p'});
  });
}
