import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/provider/default_repo_seed.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late List<dynamic> rawEntries;
  late List<RepoSource> sources;
  late ProviderRepo repo;

  setUpAll(() {
    final file = File('test/fixtures/hutatsu_extensions_index.json');
    expect(file.existsSync(), isTrue, reason: 'EXT index.json fixture missing');
    final decoded = jsonDecode(file.readAsStringSync());
    expect(decoded, isA<List<dynamic>>(), reason: 'EXT index.json must be a bare array');
    rawEntries = decoded as List<dynamic>;
    sources = rawEntries
        .whereType<Map>()
        .map((m) => RepoSource.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    repo = ProviderRepo(
      url: WebUrl(kSecondDefaultRepoUrl),
      name: kSecondDefaultRepoLabel,
      description: '',
      sources: sources,
      lastSyncedAt: DateTime.utc(2026, 12, 29),
      customName: kSecondDefaultRepoLabel,
    );
  });

  test('parses all 35 hutatsu-extensions entries without error', () {
    expect(sources.length, 35);
    expect(repo.customName, 'Hutatsu Extension');
    expect(repo.displayName, 'Hutatsu Extension');

    final ids = sources.map((s) => s.id).toSet();
    expect(ids.length, 35, reason: 'duplicate provider id in manifest');

    for (final s in sources) {
      expect(s.id.isNotEmpty, isTrue);
      expect(s.name.isNotEmpty, isTrue);
      expect(s.version.isNotEmpty, isTrue);
      expect(s.file.startsWith('providers/'), isTrue);
    }
    final installable = sources
        .where((s) => kSecondDefaultRepoInstallTypes.contains(s.type))
        .toList();
    final skippedMusic = sources.where((s) => s.type == 'music').toList();
    expect(installable.length, 34);
    expect(skippedMusic.length, 1);
    expect(skippedMusic.first.id, EntityId('radio-browser'));
  });

  test('resolveFileUrl joins relative provider paths against manifest directory', () async {
    final dir = await Directory.systemTemp.createTemp('hutatsu-ext-repo-test');
    try {
      Hive.init(dir.path);
      final repos = ProviderReposRegistry(
        dio: Dio(),
        indexCache: IndexCache(boxName: 'index_cache_ext_repo_test'),
      );
      final animestream = sources.firstWhere((s) => s.id == EntityId('animestream'));
      expect(
        repos.resolveFileUrl(repo, animestream),
        const DownloadUrl(
          'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/providers/animestream.js',
        ),
      );
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });

  test('resolveLogoUrl preserves absolute favicon URLs', () {
    final animestream = sources.firstWhere((s) => s.id == EntityId('animestream'));
    expect(
      ProviderReposRegistry.resolveLogoUrl(repo, animestream),
      ImageUrl('https://anichin.co/favicon.ico'),
    );
  });
}
