import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

/// Index resmi ter-commit di plugins/official/ wajib
/// selalu lolos parser aplikasi, hash manifest wajib
/// cocok byte artefak di repo, dan URL-nya wajib persis
/// konstanta bawaan berprovenance official. generatedAt
/// dipakai sebagai `now` index itu sendiri supaya test
/// tidak time-bomb sesudah gate kebasian 30 hari;
/// kebasian publik adalah urusan republish (runbook
/// plugins/official/README.md), bukan test ini.
void main() {
  final indexFile = File('plugins/official/index.json');
  final registryFile = File('plugins/official/registry.json');

  test('index resmi parse OK, seed metadata dasar utuh', () {
    final raw = indexFile.readAsStringSync();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final generatedAt = hutatsuPluginParseStrictDateTime(
      decoded['generatedAt'] as String,
    );
    expect(generatedAt, isNotNull);
    final result = hutatsuPluginParseIndex(raw, now: generatedAt);
    expect(result.isOk, isTrue, reason: '${result.reject}');
    final plugins = result.index!.plugins;
    expect(plugins, hasLength(1));
    final seed = plugins.single;
    expect(seed.id, 'app.hutatsu.metadata.basic');
    expect(seed.name, 'Metadata Dasar Hutatsu');
    expect(seed.version, '1.0.0');
    expect(seed.kind, HutatsuPluginKind.metadata);
    expect(seed.capabilities, [
      HutatsuPluginCapability.metadataProvide,
    ]);
    expect(seed.nsfw, isFalse);
    expect(seed.minAppVersion, '2.3.7');
    expect(seed.author, 'Hutatsu');
    expect(seed.homepageUrl, 'https://hutatsu.vercel.app/');
  });

  test('sha256 seed cocok byte artefak, URL persis baseUrl resmi', () {
    final registry =
        jsonDecode(registryFile.readAsStringSync())
            as Map<String, dynamic>;
    final baseUrl = registry['baseUrl'] as String;
    expect(
      baseUrl,
      'https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins',
    );
    // Konstanta bawaan aplikasi menunjuk index hasil
    // generate dari registry ini, bukan URL lain.
    expect(hutatsuPluginOfficialIndexUrl, '$baseUrl/index.json');
    expect(hutatsuPluginOfficialIndexUrls, {
      hutatsuPluginOfficialIndexUrl,
    });

    final registryPlugin =
        (registry['plugins'] as List).single as Map<String, dynamic>;
    // Registry tidak menyimpan hash: generator yang
    // menghitung dari byte artefak.
    expect(registryPlugin.containsKey('sha256'), isFalse);

    final raw = indexFile.readAsStringSync();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final generatedAt = hutatsuPluginParseStrictDateTime(
      decoded['generatedAt'] as String,
    );
    final seed = hutatsuPluginParseIndex(
      raw,
      now: generatedAt,
    ).index!.plugins.single;
    expect(
      seed.artifactUrl,
      '$baseUrl/${registryPlugin['artifactPath']}',
    );
    expect(seed.entryUrl, '$baseUrl/${registryPlugin['entryPath']}');
    expect(
      seed.artifactUrl,
      'https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins'
      '/metadata-basic/1.0.0/artifact.json',
    );
    expect(
      seed.entryUrl,
      'https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins'
      '/metadata-basic/1.0.0/entry.json',
    );

    final artifactBytes = File(
      'plugins/official/${registryPlugin['artifactPath']}',
    ).readAsBytesSync();
    expect(seed.sha256, hutatsuPluginSha256Hex(artifactBytes));
    expect(
      hutatsuPluginVerifyArtifact(
        bytes: artifactBytes,
        expectedSha256: seed.sha256,
      ),
      HutatsuPluginHashVerdict.match,
    );

    // Artefak/entry deklaratif jujur: identitas cocok,
    // tanpa field kredensial/network.
    final artifact =
        jsonDecode(utf8.decode(artifactBytes)) as Map<String, dynamic>;
    expect(artifact['id'], seed.id);
    expect(artifact['kind'], 'metadata');
    expect(artifact['runtime'], 'declarative');
    expect(artifact['provides'], [
      'poster',
      'rating',
      'lyrics',
      'recommendations',
    ]);
    expect(hutatsuPluginHasCredentialField(artifact), isFalse);
    final entry =
        jsonDecode(
              File(
                'plugins/official/${registryPlugin['entryPath']}',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    expect(entry['id'], seed.id);
    expect(entry['entrypoint'], 'declarative');
    expect(entry['hooks'], ['metadataProvide']);
    expect(hutatsuPluginHasCredentialField(entry), isFalse);
  });
}
