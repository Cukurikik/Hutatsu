import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/default_repo_seed.dart';
import 'package:hutatsu/core/provider/repo_extractor.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('parseExtractorsManifest parses valid extractors.json array', () {
    final body = jsonEncode([
      {
        'id': 'idmuvi',
        'name': 'idmuvi player',
        'version': '1.0.0',
        'file': 'extractors/idmuvi.js',
        'hosts': ['www.KlikXXI.stream', 'idlix.casa'],
      },
    ]);
    final list = parseExtractorsManifest(body);
    expect(list.length, 1);
    expect(list.first.id, EntityId('idmuvi'));
    expect(list.first.hosts, ['klikxxi.stream', 'idlix.casa']);
    expect(list.first.toJson()['id'], 'idmuvi');
  });

  test('parseExtractorsManifest rejects invalid entries', () {
    expect(() => parseExtractorsManifest('{}'), throwsFormatException);
    expect(
      () => parseExtractorsManifest(jsonEncode([
        {'name': 'NoId', 'file': 'x.js', 'hosts': ['a.com']},
      ])),
      throwsFormatException,
    );
    expect(
      () => parseExtractorsManifest(jsonEncode([
        {'id': 'empty', 'name': 'Empty', 'file': 'x.js', 'hosts': []},
      ])),
      throwsFormatException,
    );
  });

  test('resolves sibling extractors.json and extractor file URLs', () {
    final idx = resolveExtractorIndexUrl(const WebUrl(kSecondDefaultRepoUrl));
    expect(
      idx,
      const WebUrl(
        'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/extractors.json',
      ),
    );
    const ex = RepoExtractor(
      id: EntityId('idmuvi'),
      name: 'idmuvi player',
      version: '1.0.0',
      file: 'extractors/idmuvi.js',
      hosts: ['klikxxi.stream'],
    );
    expect(
      resolveExtractorFileUrl(const WebUrl(kSecondDefaultRepoUrl), ex),
      const DownloadUrl(
        'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/extractors/idmuvi.js',
      ),
    );
  });
}
