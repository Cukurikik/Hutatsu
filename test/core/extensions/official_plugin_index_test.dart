import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extensions/official_plugin_index.dart';

void main() {
  final seedDir = Directory('plugins/official');
  final registryBytes = File('${seedDir.path}/registry.json').readAsBytesSync();
  final artifactBytes =
      File('${seedDir.path}/metadata-basic/1.0.0/artifact.json')
          .readAsBytesSync();
  final entryBytes =
      File('${seedDir.path}/metadata-basic/1.0.0/entry.json').readAsBytesSync();
  final generatedAt = DateTime.utc(2026, 12, 18, 16);

  Map<String, Object?> build({DateTime? at}) => buildOfficialPluginIndex(
        registryBytes: registryBytes,
        artifactBytesByPath: {
          'metadata-basic/1.0.0/artifact.json': artifactBytes,
        },
        entryBytesByPath: {'metadata-basic/1.0.0/entry.json': entryBytes},
        generatedAt: at ?? generatedAt,
      );

  List<int> encode(Map<String, Object?> doc) =>
      encodeOfficialPluginIndex(doc);

  Map<String, Object?> deepCopy(Map<String, Object?> doc) =>
      jsonDecode(jsonEncode(doc)) as Map<String, Object?>;

  group('official plugin index v2 seed + generator core', () {
    test('seed builds v2 index with entrySha256 bound to entry bytes', () {
      final doc = build();
      expect(doc['schemaVersion'], 2);
      final index = parseOfficialPluginIndex(encode(doc), now: generatedAt);
      expect(index.entries, hasLength(1));
      final entry = index.entries.single;
      expect(entry.id, 'app.hutatsu.metadata.basic');
      expect(entry.sha256, officialPluginSha256Hex(artifactBytes));
      expect(entry.entrySha256, officialPluginSha256Hex(entryBytes));
      expect(entry.entryUrl, startsWith(hutatsuOfficialPluginBaseUrl));
      expect(
        verifyOfficialPluginEntryBytes(entry, entryBytes),
        ['metadataProvide'],
      );
      verifyOfficialPluginArtifactBytes(entry, artifactBytes);
    });

    test('committed index.json matches registry + seed hashes', () {
      final committed =
          File('${seedDir.path}/index.json').readAsBytesSync();
      final raw = jsonDecode(utf8.decode(committed)) as Map;
      final at = DateTime.parse(raw['generatedAt'] as String);
      expect(encode(build(at: at)), committed);
      final index = parseOfficialPluginIndex(committed, now: at);
      expect(index.entries.single.entrySha256,
          officialPluginSha256Hex(entryBytes));
    });

    test('republish due at 21 days, hard expiry at 30 days', () {
      final index = parseOfficialPluginIndex(encode(build()), now: generatedAt);
      expect(index.republishDue(generatedAt.add(const Duration(days: 20))),
          isFalse);
      expect(index.republishDue(generatedAt.add(const Duration(days: 21))),
          isTrue);
      expect(index.expiresAt, generatedAt.add(const Duration(days: 30)));
    });
  });

  group('fail-closed parsing', () {
    void expectReject(List<int> bytes, OfficialPluginIndexReject reject,
        {DateTime? now}) {
      expect(
        () => parseOfficialPluginIndex(bytes, now: now ?? generatedAt),
        throwsA(isA<OfficialPluginIndexException>()
            .having((e) => e.reject, 'reject', reject)),
      );
    }

    test('v1 index without entrySha256 is refused', () {
      final doc = deepCopy(build());
      doc['schemaVersion'] = 1;
      final plugin = (doc['plugins'] as List).single as Map;
      plugin['schemaVersion'] = 1;
      plugin.remove('entrySha256');
      expectReject(encode(doc), OfficialPluginIndexReject.badSchemaVersion);
    });

    test('missing entrySha256 in v2 manifest is refused', () {
      final doc = deepCopy(build());
      ((doc['plugins'] as List).single as Map).remove('entrySha256');
      expectReject(encode(doc), OfficialPluginIndexReject.missingField);
    });

    test('malformed entrySha256 is refused', () {
      final doc = deepCopy(build());
      ((doc['plugins'] as List).single as Map)['entrySha256'] =
          'XYZ'.padRight(64, '0');
      expectReject(encode(doc), OfficialPluginIndexReject.badEntrySha256);
    });

    test('unknown field and credential field are refused', () {
      final doc = deepCopy(build());
      ((doc['plugins'] as List).single as Map)['surprise'] = true;
      expectReject(encode(doc), OfficialPluginIndexReject.unknownField);

      final doc2 = deepCopy(build());
      ((doc2['plugins'] as List).single as Map)['apiKey'] = 'x';
      expectReject(encode(doc2), OfficialPluginIndexReject.credentialField);
    });

    test('duplicate JSON keys, including nested, are refused', () {
      final text = utf8.decode(encode(build()));
      final dupTop = text.replaceFirst(
        '"schemaVersion": 2,',
        '"schemaVersion": 2, "schemaVersion": 2,',
      );
      expectReject(
          utf8.encode(dupTop), OfficialPluginIndexReject.duplicateKey);
      final dupNested = text.replaceFirst(
        '"entrySha256":',
        '"id": "app.hutatsu.metadata.basic", "entrySha256":',
      );
      expectReject(
          utf8.encode(dupNested), OfficialPluginIndexReject.duplicateKey);
    });

    test('stale and future indexes are refused', () {
      expectReject(
        encode(build()),
        OfficialPluginIndexReject.staleIndex,
        now: generatedAt.add(const Duration(days: 31)),
      );
      expectReject(
        encode(build()),
        OfficialPluginIndexReject.futureIndex,
        now: generatedAt.subtract(const Duration(days: 1)),
      );
    });

    test('official entry URL outside the official prefix is refused', () {
      final doc = deepCopy(build());
      ((doc['plugins'] as List).single as Map)['entry'] =
          'https://example.com/ext-index/plugins/metadata-basic/1.0.0/entry.json';
      expectReject(encode(doc), OfficialPluginIndexReject.badUrl);
    });

    test('duplicate plugin id is refused', () {
      final doc = deepCopy(build());
      final plugins = doc['plugins'] as List;
      final clone = jsonDecode(jsonEncode(plugins.single)) as Map;
      clone['entry'] =
          '${hutatsuOfficialPluginBaseUrl}other/1.0.0/entry.json';
      clone['artifact'] =
          '${hutatsuOfficialPluginBaseUrl}other/1.0.0/artifact.json';
      plugins.add(clone);
      expectReject(encode(doc), OfficialPluginIndexReject.duplicateId);
    });

    test('oversized index is refused before parsing', () {
      expectReject(
        List.filled(officialPluginIndexMaxBytes + 1, 0x20),
        OfficialPluginIndexReject.tooLarge,
      );
    });
  });

  group('byte binding', () {
    test('tampered entry bytes fail entrySha256 before interpretation', () {
      final index = parseOfficialPluginIndex(encode(build()), now: generatedAt);
      final tampered = [...entryBytes];
      tampered[tampered.length - 2] ^= 0x01;
      expect(
        () => verifyOfficialPluginEntryBytes(index.entries.single, tampered),
        throwsA(isA<OfficialPluginIndexException>().having(
            (e) => e.reject, 'reject',
            OfficialPluginIndexReject.entryHashMismatch)),
      );
    });

    test('tampered artifact bytes fail sha256', () {
      final index = parseOfficialPluginIndex(encode(build()), now: generatedAt);
      final tampered = [...artifactBytes];
      tampered[10] ^= 0x01;
      expect(
        () =>
            verifyOfficialPluginArtifactBytes(index.entries.single, tampered),
        throwsA(isA<OfficialPluginIndexException>().having((e) => e.reject,
            'reject', OfficialPluginIndexReject.hashMismatch)),
      );
    });

    test('generator refuses registry baseUrl redirection', () {
      final registry = jsonDecode(utf8.decode(registryBytes)) as Map;
      registry['baseUrl'] = 'https://example.com/ext-index/plugins/';
      expect(
        () => buildOfficialPluginIndex(
          registryBytes: utf8.encode(jsonEncode(registry)),
          artifactBytesByPath: {
            'metadata-basic/1.0.0/artifact.json': artifactBytes,
          },
          entryBytesByPath: {'metadata-basic/1.0.0/entry.json': entryBytes},
          generatedAt: generatedAt,
        ),
        throwsA(isA<OfficialPluginIndexException>().having((e) => e.reject,
            'reject', OfficialPluginIndexReject.badBaseUrl)),
      );
    });

    test('generator refuses traversal seed paths', () {
      final registry = jsonDecode(utf8.decode(registryBytes)) as Map;
      ((registry['plugins'] as List).single as Map)['entryPath'] =
          '../entry.json';
      expect(
        () => buildOfficialPluginIndex(
          registryBytes: utf8.encode(jsonEncode(registry)),
          artifactBytesByPath: {
            'metadata-basic/1.0.0/artifact.json': artifactBytes,
          },
          entryBytesByPath: {'../entry.json': entryBytes},
          generatedAt: generatedAt,
        ),
        throwsA(isA<OfficialPluginIndexException>().having((e) => e.reject,
            'reject', OfficialPluginIndexReject.badPath)),
      );
    });

    test('generator refuses entry hooks outside capabilities', () {
      final badEntry = utf8.encode(jsonEncode({
        'schemaVersion': 1,
        'id': 'app.hutatsu.metadata.basic',
        'entrypoint': 'declarative',
        'hooks': ['playerProvide'],
      }));
      expect(
        () => buildOfficialPluginIndex(
          registryBytes: registryBytes,
          artifactBytesByPath: {
            'metadata-basic/1.0.0/artifact.json': artifactBytes,
          },
          entryBytesByPath: {'metadata-basic/1.0.0/entry.json': badEntry},
          generatedAt: generatedAt,
        ),
        throwsA(isA<OfficialPluginIndexException>().having((e) => e.reject,
            'reject', OfficialPluginIndexReject.hookNotInCapabilities)),
      );
    });
  });
}
