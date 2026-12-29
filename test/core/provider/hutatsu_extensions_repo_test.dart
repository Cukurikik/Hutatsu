import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

  test('parses all 14 hutatsu-extensions entries without error', () {
    expect(sources.length, 14);
    expect(repo.customName, 'Hutatsu Extension');
    expect(repo.displayName, 'Hutatsu Extension');

    final ids = sources.map((s) => s.id).toSet();
    expect(ids.length, 14, reason: 'duplicate provider id in manifest');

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
    expect(installable.length, 13);
    expect(skippedMusic.length, 1);
    expect(skippedMusic.first.id, EntityId('radio-browser'));
  });

  test('resolveFileUrl joins relative provider paths against manifest directory', () {
    final animestream = sources.firstWhere((s) => s.id == EntityId('animestream'));
    final resolved = _resolveFileUrlForTest(repo, animestream);
    expect(
      resolved,
      'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/providers/animestream.js',
    );
  });

  test('resolveLogoUrl preserves absolute favicon URLs', () {
    final animestream = sources.firstWhere((s) => s.id == EntityId('animestream'));
    expect(
      ProviderReposRegistry.resolveLogoUrl(repo, animestream),
      ImageUrl('https://anichin.my/favicon.ico'),
    );
  });
}

String _resolveFileUrlForTest(ProviderRepo repo, RepoSource source) {
  if (source.file.startsWith('http://') || source.file.startsWith('https://')) {
    return source.file;
  }
  final uri = Uri.parse(repo.url);
  final segs = List<String>.from(uri.pathSegments);
  if (segs.isNotEmpty) segs.removeLast();
  final dir = segs.isEmpty ? '' : '${segs.join('/')}/';
  return uri.replace(path: '/$dir${source.file}').toString();
}
