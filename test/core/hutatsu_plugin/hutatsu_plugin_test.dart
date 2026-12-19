import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);
const otherHash =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
final now = DateTime.utc(2026, 12, 18, 12);

Map<String, dynamic> manifestJson({
  String id = 'contoh.player',
  String name = 'Contoh Player',
  String version = '1.2.3',
  String kind = 'player',
  List<Object?> capabilities = const ['playbackProvide', 'networkFetch'],
  String entry = 'https://plugins.example.com/player/entry.json',
  String artifact = 'https://cdn.example.com/player.zip',
  String? sha256,
  Object? nsfw = false,
  String minAppVersion = '2.3.0',
  Map<String, dynamic> extra = const {},
  List<String> remove = const [],
}) {
  final map = <String, dynamic>{
    'schemaVersion': 1,
    'id': id,
    'name': name,
    'version': version,
    'kind': kind,
    'capabilities': capabilities,
    'entry': entry,
    'artifact': artifact,
    'sha256': sha256 ?? fixtureHash,
    'entrySha256': fixtureHash,
    'nsfw': nsfw,
    'minAppVersion': minAppVersion,
    ...extra,
  };
  for (final key in remove) {
    map.remove(key);
  }
  return map;
}

String manifestRaw([Map<String, dynamic>? map]) =>
    jsonEncode(map ?? manifestJson());

HutatsuPluginManifest manifest({
  bool nsfw = false,
  String entryUrl = 'https://plugins.example.com/player/entry.json',
  String artifactUrl = 'https://cdn.example.com/player.zip',
  String? homepageUrl,
  String sha256Value = '',
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.playbackProvide,
    HutatsuPluginCapability.networkFetch,
  ],
  HutatsuPluginKind kind = HutatsuPluginKind.player,
  String id = 'contoh.player',
  String version = '1.2.3',
  String minAppVersion = '2.3.0',
  String name = 'Contoh Player',
  String? author,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: name,
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: sha256Value.isEmpty ? fixtureHash : sha256Value,
    entrySha256: fixtureHash,
    nsfw: nsfw,
    minAppVersion: minAppVersion,
    author: author,
    homepageUrl: homepageUrl,
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  String currentAppVersion = '2.3.7',
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.networkFetch,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: currentAppVersion,
    approvedCapabilities: approved,
  );
}

HutatsuPluginGateRequest request({
  HutatsuPluginManifest? plugin,
  HutatsuPluginGateAction action = HutatsuPluginGateAction.install,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  List<int>? bytes,
  bool useBytes = true,
  bool warning = false,
  bool consent = false,
  String? sideloadHash,
  HutatsuPluginConsentBinding? binding,
  bool useBinding = true,
}) {
  final pluginManifest = plugin ?? manifest();
  final needsBinding =
      pluginManifest.sensitiveCapabilities.isNotEmpty ||
          action == HutatsuPluginGateAction.sideload ||
          source == HutatsuPluginSource.manualSideload;
  return HutatsuPluginGateRequest(
    manifest: pluginManifest,
    action: action,
    source: source,
    artifactBytes: useBytes ? (bytes ?? fixtureBytes) : null,
    consentBinding: useBinding
        ? (binding ??
            (needsBinding
                ? HutatsuPluginConsentBinding.fromManifest(
                    pluginManifest,
                  )
                : null))
        : null,
    sideloadWarningAcknowledged: warning,
    sideloadExplicitConsent: consent,
    sideloadExpectedSha256: sideloadHash,
  );
}

String indexRaw(
  List<Map<String, dynamic>> plugins, {
  String generatedAt = '2026-12-18T00:00:00Z',
  Map<String, dynamic> extra = const {},
  Object? schemaVersion = 1,
}) {
  return jsonEncode({
    'schemaVersion': schemaVersion,
    'generatedAt': generatedAt,
    'plugins': plugins,
    ...extra,
  });
}

void main() {
  group('manifest plugin', () {
    test('manifest sah lolos, URL dikanonikkan, opsional terbaca', () {
      final result = hutatsuPluginParseManifest(
        manifestRaw(manifestJson(extra: {
          'author': 'Tim Contoh',
          'homepage': 'https://EXAMPLE.com:443/plugin',
        })),
      );
      expect(result.isOk, isTrue, reason: '${result.reject}');
      final parsed = result.manifest!;
      expect(parsed.id, 'contoh.player');
      expect(parsed.kind, HutatsuPluginKind.player);
      expect(parsed.capabilities, [
        HutatsuPluginCapability.playbackProvide,
        HutatsuPluginCapability.networkFetch,
      ]);
      expect(parsed.homepageUrl, 'https://example.com/plugin');
      expect(parsed.author, 'Tim Contoh');
      expect(parsed.nsfw, isFalse);
      expect(parsed.sensitiveCapabilities,
          {HutatsuPluginCapability.networkFetch});
    });

    test('semua kind sah dengan kemampuan cocoknya', () {
      final cases = <String, List<String>>{
        'extension': ['catalogProvide', 'searchProvide', 'mediaResolve'],
        'player': ['playbackProvide', 'subtitleProvide'],
        'reader': ['chapterProvide', 'pageProvide'],
        'metadata': ['metadataProvide'],
        'sync': ['syncRead', 'syncWrite'],
      };
      cases.forEach((kind, capabilities) {
        final result = hutatsuPluginParseManifest(
          manifestRaw(manifestJson(kind: kind, capabilities: capabilities)),
        );
        expect(result.isOk, isTrue, reason: '$kind ${result.reject}');
      });
    });

    test('field tak dikenal, hilang, skema salah ditolak', () {
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(extra: {'surprise': true})),
        ).reject,
        HutatsuPluginManifestReject.unknownField,
      );
      for (final field in [
        'schemaVersion',
        'id',
        'name',
        'version',
        'kind',
        'capabilities',
        'entry',
        'artifact',
        'sha256',
        'nsfw',
        'minAppVersion',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(remove: [field])),
          ).reject,
          HutatsuPluginManifestReject.missingField,
          reason: field,
        );
      }
      for (final schema in [0, 3, '1', 1.0]) {
        final map = manifestJson()..['schemaVersion'] = schema;
        expect(
          hutatsuPluginParseManifest(manifestRaw(map)).reject,
          HutatsuPluginManifestReject.badSchemaVersion,
          reason: '$schema',
        );
      }
    });

    test('kunci duplikat termasuk ejaan escape ditolak', () {
      final raw = manifestRaw().replaceFirst(
        '"id":"contoh.player"',
        '"id":"contoh.player","\\u0069d":"jahat.player"',
      );
      expect(
        hutatsuPluginParseManifest(raw).reject,
        HutatsuPluginManifestReject.duplicateKey,
      );
    });

    test('field kredensial varian apa pun ditolak', () {
      for (final field in [
        'credential',
        'credentials',
        'token',
        'accessToken',
        'refresh_token',
        'password',
        'clientSecret',
        'apiKey',
        'api_key',
        'privateKey',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {field: 'x'})),
          ).reject,
          HutatsuPluginManifestReject.credentialField,
          reason: field,
        );
      }
    });

    test('id rusak ditolak', () {
      for (final id in [
        'ab',
        'Contoh.Player',
        '1contoh',
        '-contoh',
        'contoh-',
        'contoh..player',
        'contoh player',
        'contoh/player',
        'a' * 65,
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(id: id)))
              .reject,
          HutatsuPluginManifestReject.badId,
          reason: id,
        );
      }
    });

    test('semver version dan minAppVersion rusak ditolak', () {
      for (final version in [
        '1.2',
        'v1.2.3',
        '01.2.3',
        '1.2.3-',
        '1.2.x',
        '',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(version: version)),
          ).reject,
          HutatsuPluginManifestReject.badVersion,
          reason: version,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(minAppVersion: version)),
          ).reject,
          HutatsuPluginManifestReject.badMinAppVersion,
          reason: version,
        );
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(version: '1.0.0-beta.1+build.5')),
        ).isOk,
        isTrue,
      );
    });

    test('perbandingan semver termasuk prerelease', () {
      expect(hutatsuPluginCompareSemver('2.3.7', '2.3.0'), greaterThan(0));
      expect(hutatsuPluginCompareSemver('2.3.0', '2.3.0+99'), 0);
      expect(
        hutatsuPluginCompareSemver('2.0.0-beta', '2.0.0'),
        lessThan(0),
      );
      expect(
        hutatsuPluginCompareSemver('2.0.0-alpha.1', '2.0.0-alpha.beta'),
        lessThan(0),
      );
      expect(hutatsuPluginCompareSemver('rusak', '2.0.0'), isNull);
    });

    test('kind tak dikenal dan kemampuan rusak ditolak', () {
      expect(
        hutatsuPluginParseManifest(manifestRaw(manifestJson(kind: 'theme')))
            .reject,
        HutatsuPluginManifestReject.badKind,
      );
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(capabilities: [])),
        ).reject,
        HutatsuPluginManifestReject.emptyCapabilities,
      );
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            capabilities: ['playbackProvide', 'playbackProvide'],
          )),
        ).reject,
        HutatsuPluginManifestReject.duplicateCapability,
      );
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(capabilities: ['terbang'])),
        ).reject,
        HutatsuPluginManifestReject.unknownCapability,
      );
      for (final capability in [
        'credentialAccess',
        'tokenRead',
        'passwordVault',
        'secretStore',
        'apiKeyUse',
        'profileRawRead',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(capabilities: [capability])),
          ).reject,
          HutatsuPluginManifestReject.credentialCapability,
          reason: capability,
        );
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(capabilities: ['syncWrite'])),
        ).reject,
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            capabilities: List.filled(
              hutatsuPluginMaxCapabilities + 1,
              'ownStorage',
            ),
          )),
        ).reject,
        HutatsuPluginManifestReject.tooManyCapabilities,
      );
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(capabilities: [42])),
        ).reject,
        HutatsuPluginManifestReject.badCapabilities,
      );
    });

    test('entry/artifact/homepage wajib https tanpa userinfo', () {
      for (final url in [
        'http://cdn.example.com/player.zip',
        'https://user:pass@cdn.example.com/player.zip',
        '//cdn.example.com/player.zip',
        '/player.zip',
        'https://cdn.example.com/player.zip#fragmen',
        r'https://cdn.example.com\player.zip',
        'https://cdn.example.com/player.zip?token=abc',
        'https://cdn.example.com/player.zip?%74oken=abc',
        'https://cdn.example.com/player.zip?apiKey=abc',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': url})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: url,
        );
      }
    });

    test('blacklist domain+subdomain+varian dan privat ditolak', () {
      for (final url in [
        'https://animeindo.cloud/player.zip',
        'https://x.animeindo.cloud/player.zip',
        'https://myanimeku.com/player.zip',
        'https://cdn.myanimeku.com./player.zip',
        'https://ANIMEINDO。CLOUD/player.zip',
        'https://%61nimeindo.cloud/player.zip',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.blacklistedHost,
          reason: url,
        );
      }
      for (final url in [
        'https://127.0.0.1/player.zip',
        'https://localhost/player.zip',
        'https://192.168.1.5/player.zip',
        'https://[::1]/player.zip',
        'https://2130706433/player.zip',
        'https://plugin.local/player.zip',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.privateHost,
          reason: url,
        );
      }
      expect(hutatsuPluginBlacklistHosts,
          {'animeindo.cloud', 'myanimeku.com'});
      expect(hutatsuPluginIsBlacklistedHost('x.animeindo.cloud'), isTrue);
      expect(hutatsuPluginIsBlacklistedHost('example.com'), isFalse);
    });

    test('sha256, nsfw eksplisit, nama, author, ukuran ditolak rusak', () {
      for (final sha in ['', 'abc', 'A' * 64, 'g' * 64]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(sha256: sha)))
              .reject,
          HutatsuPluginManifestReject.badSha256,
          reason: sha,
        );
      }
      for (final nsfw in ['false', 0, null]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(nsfw: nsfw)))
              .reject,
          HutatsuPluginManifestReject.badNsfw,
          reason: '$nsfw',
        );
      }
      for (final name in ['', '  Contoh', 'Contoh\nPlayer', 'x' * 81]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(name: name)))
              .reject,
          HutatsuPluginManifestReject.badName,
          reason: name,
        );
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(extra: {'author': ''})),
        ).reject,
        HutatsuPluginManifestReject.badAuthor,
      );
      expect(
        hutatsuPluginParseManifest('x' * (64 * 1024 + 1)).reject,
        HutatsuPluginManifestReject.tooLarge,
      );
      expect(
        hutatsuPluginParseManifest('[1,2]').reject,
        HutatsuPluginManifestReject.notJsonObject,
      );
      expect(
        hutatsuPluginParseManifest('{rusak').reject,
        HutatsuPluginManifestReject.notJsonObject,
      );
    });

    test('pesan penolakan manifest semua terisi bahasa Indonesia', () {
      for (final reject in HutatsuPluginManifestReject.values) {
        expect(hutatsuPluginManifestRejectMessage(reject), isNotEmpty);
      }
    });
  });

  group('index plugin', () {
    test('index sah lolos dengan manifest utuh', () {
      final result = hutatsuPluginParseIndex(
        indexRaw([
          manifestJson(),
          manifestJson(
            id: 'contoh.reader',
            kind: 'reader',
            capabilities: ['chapterProvide'],
            entry: 'https://plugins.example.com/reader/entry.json',
            artifact: 'https://cdn.example.com/reader.zip',
            sha256: otherHash,
          ),
        ]),
        now: now,
      );
      expect(result.isOk, isTrue, reason: '${result.reject}');
      expect(result.index!.plugins, hasLength(2));
      expect(result.index!.generatedAt, DateTime.utc(2026, 12, 18));
    });

    test('generatedAt wajib zona waktu, tidak masa jauh, tidak basi', () {
      for (final generatedAt in [
        '2026-12-18T00:00:00',
        '2026-12-18 00:00:00Z',
        '2026-02-30T00:00:00Z',
        '2026-12-18T00:00:00+0700',
        'bukan-tanggal',
      ]) {
        expect(
          hutatsuPluginParseIndex(
            indexRaw([manifestJson()], generatedAt: generatedAt),
            now: now,
          ).reject,
          HutatsuPluginIndexReject.badGeneratedAt,
          reason: generatedAt,
        );
      }
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson()],
              generatedAt: '2026-12-20T00:00:00Z'),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.generatedAtTooFarFuture,
      );
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson()],
              generatedAt: '2026-11-01T00:00:00Z'),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.generatedAtStale,
      );
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson()],
              generatedAt: '2026-12-18T19:00:00+07:00'),
          now: now,
        ).isOk,
        isTrue,
      );
    });

    test('batas 1MiB/512, kosong, duplikat id ditolak', () {
      expect(
        hutatsuPluginParseIndex('x' * (1024 * 1024 + 1), now: now).reject,
        HutatsuPluginIndexReject.tooLarge,
      );
      expect(
        hutatsuPluginParseIndex(indexRaw([]), now: now).reject,
        HutatsuPluginIndexReject.emptyPlugins,
      );
      final many = List.generate(
        513,
        (i) => manifestJson(id: 'plugin-$i'),
      );
      expect(
        hutatsuPluginParseIndex(indexRaw(many), now: now).reject,
        HutatsuPluginIndexReject.tooManyPlugins,
      );
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson(), manifestJson()]),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.duplicateId,
      );
    });

    test('field tak dikenal/kredensial/duplikat kunci index ditolak', () {
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson()], extra: {'surprise': 1}),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.unknownField,
      );
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson()], extra: {'apiToken': 'x'}),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.credentialField,
      );
      expect(
        hutatsuPluginParseIndex(
          indexRaw([
            manifestJson(extra: {'password': 'x'}),
          ]),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.credentialField,
      );
      final dup = indexRaw([manifestJson()]).replaceFirst(
        '"generatedAt"',
        '"generatedAt":"2026-12-18T00:00:00Z","generatedAt"',
      );
      expect(
        hutatsuPluginParseIndex(dup, now: now).reject,
        HutatsuPluginIndexReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseIndex(
          indexRaw([manifestJson()], schemaVersion: 3),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.badSchemaVersion,
      );
    });

    test('manifest rusak di index membawa rincian penolakan', () {
      final result = hutatsuPluginParseIndex(
        indexRaw([
          manifestJson(artifact: 'https://x.myanimeku.com/p.zip'),
        ]),
        now: now,
      );
      expect(result.reject, HutatsuPluginIndexReject.badManifest);
      expect(
        result.manifestReject,
        HutatsuPluginManifestReject.blacklistedHost,
      );
      for (final reject in HutatsuPluginIndexReject.values) {
        expect(hutatsuPluginIndexRejectMessage(reject), isNotEmpty);
      }
    });
  });

  group('hash artefak plugin', () {
    test('cocok, tidak cocok, rusak, kosong', () {
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: fixtureBytes,
          expectedSha256: fixtureHash,
        ),
        HutatsuPluginHashVerdict.match,
      );
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: fixtureBytes,
          expectedSha256: otherHash,
        ),
        HutatsuPluginHashVerdict.mismatch,
      );
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: fixtureBytes,
          expectedSha256: 'rusak',
        ),
        HutatsuPluginHashVerdict.malformedExpected,
      );
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: const [],
          expectedSha256: hutatsuPluginSha256Hex(const []),
        ),
        HutatsuPluginHashVerdict.emptyArtifact,
      );
    });
  });

  group('gate plugin', () {
    test('pasang dan aktifkan sah diizinkan', () {
      expect(hutatsuPluginGate(context(), request()).isAllowed, isTrue);
      expect(
        hutatsuPluginGate(
          context(),
          request(action: HutatsuPluginGateAction.activate),
        ).isAllowed,
        isTrue,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(source: HutatsuPluginSource.communityVerified),
        ).isAllowed,
        isTrue,
      );
    });

    test('urutan: identitas, Kids, incognito di depan segalanya', () {
      final bad = manifest(
        nsfw: true,
        artifactUrl: 'http://animeindo.cloud/p.zip',
      );
      expect(
        hutatsuPluginGate(
          context(identityLoaded: false, isKids: true, isIncognito: true),
          request(plugin: bad),
        ).decision,
        HutatsuPluginGateDecision.identityNotLoaded,
      );
      expect(
        hutatsuPluginGate(
          context(isKids: true, isIncognito: true),
          request(plugin: bad),
        ).decision,
        HutatsuPluginGateDecision.kidsProfile,
      );
      expect(
        hutatsuPluginGate(
          context(isIncognito: true),
          request(plugin: bad),
        ).decision,
        HutatsuPluginGateDecision.incognito,
      );
    });

    test('manifest manual rusak dan versi aplikasi lama ditahan', () {
      final invalid = hutatsuPluginGate(
        context(),
        request(plugin: manifest(id: 'ID RUSAK')),
      );
      expect(invalid.decision, HutatsuPluginGateDecision.manifestInvalid);
      expect(invalid.manifestReject, HutatsuPluginManifestReject.badId);
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(capabilities: const [
              HutatsuPluginCapability.syncWrite,
            ]),
          ),
        ).decision,
        HutatsuPluginGateDecision.manifestInvalid,
      );
      expect(
        hutatsuPluginGate(
          context(currentAppVersion: '2.2.9'),
          request(),
        ).decision,
        HutatsuPluginGateDecision.appVersionTooOld,
      );
      expect(
        hutatsuPluginGate(
          context(currentAppVersion: 'rusak'),
          request(),
        ).decision,
        HutatsuPluginGateDecision.manifestInvalid,
      );
    });

    test('urutan sumber: non-https/userinfo/privat sebelum blacklist', () {
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              entryUrl: 'http://plugins.example.com/e.json',
              artifactUrl: 'https://animeindo.cloud/p.zip',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.nonHttpsUrl,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              artifactUrl: 'https://user@animeindo.cloud/p.zip',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.nonHttpsUrl,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              entryUrl: 'https://127.0.0.1/e.json',
              artifactUrl: 'https://myanimeku.com/p.zip',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.privateHost,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              artifactUrl: 'https://cdn.animeindo.cloud./p.zip',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.blacklistedHost,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              homepageUrl: 'https://x.myanimeku.com/',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.blacklistedHost,
      );
    });

    test('NSFW butuh toggle 18+, sesudah blacklist sebelum kemampuan', () {
      expect(
        hutatsuPluginGate(
          context(approved: const {}),
          request(plugin: manifest(nsfw: true)),
        ).decision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      expect(
        hutatsuPluginGate(
          context(adultToggle18: true),
          request(plugin: manifest(nsfw: true)),
        ).isAllowed,
        isTrue,
      );
    });

    test('kemampuan sensitif wajib persetujuan per kemampuan', () {
      final plugin = manifest(
        kind: HutatsuPluginKind.sync,
        capabilities: const [
          HutatsuPluginCapability.syncRead,
          HutatsuPluginCapability.syncWrite,
          HutatsuPluginCapability.ownStorage,
        ],
      );
      final partial = hutatsuPluginGate(
        context(approved: const {HutatsuPluginCapability.syncRead}),
        request(plugin: plugin),
      );
      expect(
        partial.decision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      expect(partial.missingCapabilities,
          {HutatsuPluginCapability.syncWrite});
      expect(
        hutatsuPluginGate(
          context(approved: const {
            HutatsuPluginCapability.syncRead,
            HutatsuPluginCapability.syncWrite,
          }),
          request(plugin: plugin),
        ).isAllowed,
        isTrue,
      );
      // Kemampuan non-sensitif tidak butuh persetujuan.
      expect(
        hutatsuPluginGate(
          context(approved: const {}),
          request(
            plugin: manifest(capabilities: const [
              HutatsuPluginCapability.playbackProvide,
              HutatsuPluginCapability.ownStorage,
            ]),
          ),
        ).isAllowed,
        isTrue,
      );
    });

    test('hash: belum, kosong, hilang, rusak, tidak cocok', () {
      expect(
        hutatsuPluginGate(context(), request(useBytes: false)).decision,
        HutatsuPluginGateDecision.artifactMissing,
      );
      expect(
        hutatsuPluginGate(context(), request(bytes: const [])).decision,
        HutatsuPluginGateDecision.artifactEmpty,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(plugin: manifest(sha256Value: ' ')),
        ).decision,
        HutatsuPluginGateDecision.hashMalformed,
      );
      final noHash = HutatsuPluginManifest(
        schemaVersion: 1,
        id: 'contoh.player',
        name: 'Contoh Player',
        version: '1.2.3',
        kind: HutatsuPluginKind.player,
        capabilities: const [HutatsuPluginCapability.playbackProvide],
        entryUrl: 'https://plugins.example.com/e.json',
        artifactUrl: 'https://cdn.example.com/p.zip',
        sha256: '',
        entrySha256: fixtureHash,
        nsfw: false,
        minAppVersion: '2.3.0',
      );
      expect(
        hutatsuPluginGate(context(), request(plugin: noHash)).decision,
        HutatsuPluginGateDecision.hashMissing,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(plugin: manifest(sha256Value: otherHash)),
        ).decision,
        HutatsuPluginGateDecision.hashMismatch,
      );
    });

    test('sideload wajib peringatan, persetujuan, dan hash eksplisit', () {
      HutatsuPluginGateRequest sideload({
        bool warning = true,
        bool consent = true,
        String? hash,
        bool withHash = true,
      }) {
        return request(
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
          warning: warning,
          consent: consent,
          sideloadHash: withHash ? (hash ?? fixtureHash) : null,
        );
      }

      expect(
        hutatsuPluginGate(context(), sideload()).isAllowed,
        isTrue,
      );
      expect(
        hutatsuPluginGate(context(), sideload(warning: false)).decision,
        HutatsuPluginGateDecision.sideloadWarningNotAcknowledged,
      );
      expect(
        hutatsuPluginGate(context(), sideload(consent: false)).decision,
        HutatsuPluginGateDecision.sideloadConsentMissing,
      );
      expect(
        hutatsuPluginGate(context(), sideload(withHash: false)).decision,
        HutatsuPluginGateDecision.sideloadHashMissing,
      );
      expect(
        hutatsuPluginGate(context(), sideload(hash: '')).decision,
        HutatsuPluginGateDecision.sideloadHashMissing,
      );
      expect(
        hutatsuPluginGate(context(), sideload(hash: 'rusak')).decision,
        HutatsuPluginGateDecision.sideloadHashMalformed,
      );
      expect(
        hutatsuPluginGate(context(), sideload(hash: otherHash)).decision,
        HutatsuPluginGateDecision.sideloadHashMismatch,
      );
      // Sumber manual tanpa aksi sideload (dan sebaliknya)
      // tidak bisa menyelundup melewati syarat sideload.
      expect(
        hutatsuPluginGate(
          context(),
          request(source: HutatsuPluginSource.manualSideload),
        ).decision,
        HutatsuPluginGateDecision.sideloadSourceMismatch,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(action: HutatsuPluginGateAction.sideload),
        ).decision,
        HutatsuPluginGateDecision.sideloadSourceMismatch,
      );
      // Kids/incognito tetap di depan sideload.
      expect(
        hutatsuPluginGate(context(isKids: true), sideload()).decision,
        HutatsuPluginGateDecision.kidsProfile,
      );
      expect(
        hutatsuPluginGate(context(isIncognito: true), sideload()).decision,
        HutatsuPluginGateDecision.incognito,
      );
    });

    test('pesan gate semua terisi; label kemampuan terisi', () {
      for (final decision in HutatsuPluginGateDecision.values) {
        expect(hutatsuPluginGateMessage(decision), isNotEmpty);
      }
      for (final capability in HutatsuPluginCapability.values) {
        expect(capability.labelId, isNotEmpty);
        expect(capability.allowedKinds, isNotEmpty);
        expect(
          hutatsuPluginIsCredentialName(capability.wireName),
          isFalse,
          reason: capability.wireName,
        );
      }
    });
  });

  group('regresi review fondasi plugin', () {
    test('H1 escape unicode rusak ditolak, tidak crash', () {
      for (final escape in [
        r'\u-123',
        r'\u+123',
        r'\u 123',
        r'\u123 ',
        r'\u12 3',
        r'\ud800\u-123',
        r'\ud800\u+123',
      ]) {
        final raw = manifestRaw().replaceFirst(
          '"Contoh Player"',
          '"$escape"',
        );
        expect(
          hutatsuPluginParseManifest(raw).reject,
          HutatsuPluginManifestReject.notJsonObject,
          reason: escape,
        );
        expect(
          hutatsuPluginScanJsonKeys('{"a":"$escape"}'),
          HutatsuPluginJsonKeyScan.malformed,
          reason: escape,
        );
      }
      // Escape sah tetap terbaca.
      expect(
        hutatsuPluginScanJsonKeys(r'{"a":"\u0062"}'),
        HutatsuPluginJsonKeyScan.ok,
      );
    });

    test('H2/M2 semver raksasa tidak crash dan urut benar', () {
      const huge = '99999999999999999999999999.0.0';
      expect(hutatsuPluginIsSemver(huge), isTrue);
      expect(hutatsuPluginCompareSemver(huge, '2.0.0'), greaterThan(0));
      expect(hutatsuPluginCompareSemver('2.0.0', huge), lessThan(0));
      expect(hutatsuPluginCompareSemver(huge, huge), 0);
      expect(
        hutatsuPluginCompareSemver(
          '1.0.0-99999999999999999999999999',
          '1.0.0-100000000000000000000000000',
        ),
        lessThan(0),
      );
      expect(
        hutatsuPluginCompareSemver(
          '1.0.0-100000000000000000000000000',
          '1.0.0-99999999999999999999999999',
        ),
        greaterThan(0),
      );
      // Manifest sah ber-minAppVersion raksasa: gate
      // menolak versi aplikasi lama, bukan crash.
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(minAppVersion: huge)),
        ).isOk,
        isTrue,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(plugin: manifest(minAppVersion: huge)),
        ).decision,
        HutatsuPluginGateDecision.appVersionTooOld,
      );
      expect(
        hutatsuPluginGate(
          context(currentAppVersion: huge),
          request(),
        ).isAllowed,
        isTrue,
      );
    });

    test('M1 query entry/artifact ditolak seluruhnya', () {
      for (final url in [
        'https://cdn.example.com/player.zip?lang=id',
        'https://cdn.example.com/player.zip?v=2',
        'https://cdn.example.com/player.zip?',
        'https://cdn.example.com/player.zip;v=2',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
      }
      // Homepage query non-kredensial tetap boleh.
      final homepage = hutatsuPluginParseManifest(
        manifestRaw(manifestJson(extra: {
          'homepage': 'https://example.com/plugin?lang=id',
        })),
      );
      expect(homepage.isOk, isTrue, reason: '${homepage.reject}');
      expect(
        homepage.manifest!.homepageUrl,
        'https://example.com/plugin?lang=id',
      );
    });

    test('M1 varian kredensial URL ditolak di semua peran', () {
      for (final url in [
        'https://cdn.example.com/player.zip?auth=abc',
        'https://cdn.example.com/player.zip?access_key=abc',
        'https://cdn.example.com/player.zip?X-Amz-Signature=abc',
        'https://cdn.example.com/player.zip?a=1;token=abc',
        'https://cdn.example.com/player.zip?a=1%3Btoken%3Dabc',
        'https://cdn.example.com/player.zip?sig=abc',
        'https://cdn.example.com/token/abc/player.zip',
        'https://cdn.example.com/auth/abc/player.zip',
        'https://cdn.example.com/access_key/abc/player.zip',
        'https://cdn.example.com/x-amz-signature/abc/player.zip',
        'https://cdn.example.com/player.zip;token=abc',
        'https://cdn.example.com/%74oken/abc/player.zip',
        'https://cdn.example.com/player.zip?authentication=abc',
        'https://cdn.example.com/oauth2/abc/player.zip',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': url})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: url,
        );
      }
      // Segmen jinak yang mirip jarum pendek tetap sah.
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            artifact: 'https://cdn.example.com/author/monkey.zip',
          )),
        ).isOk,
        isTrue,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              artifactUrl: 'https://cdn.example.com/p.zip?auth=abc',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.nonHttpsUrl,
      );
    });

    test('LOW gate wajib URL kanonik persis', () {
      for (final plugin in [
        manifest(entryUrl: 'https://PLUGINS.example.com/e.json'),
        manifest(entryUrl: 'https://plugins.example.com:443/e.json'),
        manifest(entryUrl: 'https://plugins.example.com./e.json'),
        manifest(entryUrl: 'HTTPS://plugins.example.com/e.json'),
        manifest(entryUrl: 'https://plugins.example.com/a/../e.json'),
        manifest(entryUrl: 'https://plugins.example.com'),
        manifest(artifactUrl: ' https://cdn.example.com/p.zip'),
        manifest(homepageUrl: 'https://EXAMPLE.com/plugin'),
      ]) {
        expect(
          hutatsuPluginGate(context(), request(plugin: plugin)).decision,
          HutatsuPluginGateDecision.nonCanonicalUrl,
          reason: plugin.entryUrl,
        );
      }
      // Blacklist trailing dot tetap kelas blacklist.
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              artifactUrl: 'https://cdn.animeindo.cloud./p.zip',
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.blacklistedHost,
      );
    });

    test('LOW cap ukuran artefak', () {
      final tooLarge = Uint8List(hutatsuPluginArtifactMaxBytes + 1);
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: tooLarge,
          expectedSha256: fixtureHash,
        ),
        HutatsuPluginHashVerdict.tooLarge,
      );
      expect(
        hutatsuPluginGate(context(), request(bytes: tooLarge)).decision,
        HutatsuPluginGateDecision.artifactTooLarge,
      );
      expect(hutatsuPluginArtifactMaxBytes, 64 * 1024 * 1024);
    });

    test('LOW namespace official dan bidi/ZWSP ditolak', () {
      for (final id in [
        'official',
        'official.player',
        'official_player',
        'hutatsu.official',
        'hutatsu.official.player',
        'contoh.official',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(id: id)))
              .reject,
          HutatsuPluginManifestReject.badId,
          reason: id,
        );
      }
      for (final name in [
        'Contoh\u200BPlayer',
        'Contoh\u202EPlayer',
        '\u2066Contoh',
        'Contoh\uFEFF',
        'Contoh\u00ADPlayer',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(name: name)),
          ).reject,
          HutatsuPluginManifestReject.badName,
          reason: name.codeUnits.toString(),
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'author': name})),
          ).reject,
          HutatsuPluginManifestReject.badAuthor,
          reason: name.codeUnits.toString(),
        );
      }
      expect(
        hutatsuPluginGate(
          context(),
          request(plugin: manifest(name: 'Contoh\u200BPlayer')),
        ).decision,
        HutatsuPluginGateDecision.manifestInvalid,
      );
    });

    test('LOW capabilities dan persetujuan defensif unmodifiable', () {
      final capabilities = [HutatsuPluginCapability.playbackProvide];
      final plugin = manifest(capabilities: capabilities);
      capabilities.add(HutatsuPluginCapability.networkFetch);
      expect(plugin.capabilities, [HutatsuPluginCapability.playbackProvide]);
      expect(
        () => plugin.capabilities
            .add(HutatsuPluginCapability.networkFetch),
        throwsUnsupportedError,
      );
      final approved = {HutatsuPluginCapability.networkFetch};
      final gateContext = HutatsuPluginGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultToggle18: false,
        currentAppVersion: '2.3.7',
        approvedCapabilities: approved,
      );
      approved.clear();
      expect(hutatsuPluginGate(gateContext, request()).isAllowed, isTrue);
      expect(
        () => gateContext.approvedCapabilities
            .add(HutatsuPluginCapability.syncWrite),
        throwsUnsupportedError,
      );
    });

    test('M3 binding wajib untuk sensitif dan cocok persis', () {
      expect(
        hutatsuPluginGate(context(), request(useBinding: false)).decision,
        HutatsuPluginGateDecision.consentBindingMissing,
      );
      for (final binding in [
        HutatsuPluginConsentBinding(
          pluginId: 'lain.player',
          version: '1.2.3',
          sha256: fixtureHash,
          entrySha256: fixtureHash,
          kind: HutatsuPluginKind.player,
          capabilities: const [
            HutatsuPluginCapability.playbackProvide,
            HutatsuPluginCapability.networkFetch,
          ],
          entryUrl: 'https://plugins.example.com/player/entry.json',
          artifactUrl: 'https://cdn.example.com/player.zip',
          homepageUrl: null,
          name: 'Contoh Player',
          author: null,
          minAppVersion: '2.3.0',
          nsfw: false,
        ),
        HutatsuPluginConsentBinding(
          pluginId: 'contoh.player',
          version: '9.9.9',
          sha256: fixtureHash,
          entrySha256: fixtureHash,
          kind: HutatsuPluginKind.player,
          capabilities: const [
            HutatsuPluginCapability.playbackProvide,
            HutatsuPluginCapability.networkFetch,
          ],
          entryUrl: 'https://plugins.example.com/player/entry.json',
          artifactUrl: 'https://cdn.example.com/player.zip',
          homepageUrl: null,
          name: 'Contoh Player',
          author: null,
          minAppVersion: '2.3.0',
          nsfw: false,
        ),
        HutatsuPluginConsentBinding(
          pluginId: 'contoh.player',
          version: '1.2.3',
          sha256: otherHash,
          entrySha256: fixtureHash,
          kind: HutatsuPluginKind.player,
          capabilities: const [
            HutatsuPluginCapability.playbackProvide,
            HutatsuPluginCapability.networkFetch,
          ],
          entryUrl: 'https://plugins.example.com/player/entry.json',
          artifactUrl: 'https://cdn.example.com/player.zip',
          homepageUrl: null,
          name: 'Contoh Player',
          author: null,
          minAppVersion: '2.3.0',
          nsfw: false,
        ),
      ]) {
        expect(
          hutatsuPluginGate(context(), request(binding: binding)).decision,
          HutatsuPluginGateDecision.consentBindingMismatch,
        );
      }
      // Persetujuan plugin A tidak bisa dipakai plugin B
      // walau kemampuannya sama.
      final pluginB = manifest(id: 'lain.player', version: '2.0.0');
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: pluginB,
            binding:
                HutatsuPluginConsentBinding.fromManifest(manifest()),
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
      expect(hutatsuPluginGate(context(), request()).isAllowed, isTrue);
    });

    test('M3 binding wajib sideload walau non-sensitif', () {
      final plugin = manifest(
        capabilities: const [HutatsuPluginCapability.playbackProvide],
      );
      HutatsuPluginGateRequest sideload({
        HutatsuPluginConsentBinding? binding,
        bool useBinding = true,
      }) {
        return request(
          plugin: plugin,
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
          warning: true,
          consent: true,
          sideloadHash: fixtureHash,
          binding: binding,
          useBinding: useBinding,
        );
      }

      expect(
        hutatsuPluginGate(context(approved: const {}), sideload()).isAllowed,
        isTrue,
      );
      expect(
        hutatsuPluginGate(
          context(approved: const {}),
          sideload(useBinding: false),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMissing,
      );
      expect(
        hutatsuPluginGate(
          context(approved: const {}),
          sideload(
            binding: HutatsuPluginConsentBinding(
              pluginId: plugin.id,
              version: plugin.version,
              sha256: otherHash,
              entrySha256: fixtureHash,
              kind: plugin.kind,
              capabilities: plugin.capabilities,
              entryUrl: plugin.entryUrl,
              artifactUrl: plugin.artifactUrl,
              homepageUrl: plugin.homepageUrl,
              name: plugin.name,
              author: plugin.author,
              minAppVersion: plugin.minAppVersion,
              nsfw: plugin.nsfw,
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
      // Non-sensitif non-sideload tanpa binding boleh,
      // tetapi binding salah tetap ditolak.
      expect(
        hutatsuPluginGate(
          context(approved: const {}),
          request(plugin: plugin, useBinding: false),
        ).isAllowed,
        isTrue,
      );
      expect(
        hutatsuPluginGate(
          context(approved: const {}),
          request(
            plugin: plugin,
            binding: HutatsuPluginConsentBinding(
              pluginId: 'lain.player',
              version: plugin.version,
              sha256: fixtureHash,
              entrySha256: fixtureHash,
              kind: plugin.kind,
              capabilities: plugin.capabilities,
              entryUrl: plugin.entryUrl,
              artifactUrl: plugin.artifactUrl,
              homepageUrl: plugin.homepageUrl,
              name: plugin.name,
              author: plugin.author,
              minAppVersion: plugin.minAppVersion,
              nsfw: plugin.nsfw,
            ),
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
    });
  });

  group('regresi re-review fondasi plugin', () {
    test('MEDIUM1 nama kredensial persis dan digit ekor', () {
      for (final name in [
        'pass',
        'authcode',
        'auth_code',
        'jwt',
        'otp',
        'pwd2',
        'key2',
        'pass2',
        'otp123',
        'authcode2',
        'jwt2',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isTrue, reason: name);
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {name: 'x'})),
          ).reject,
          HutatsuPluginManifestReject.credentialField,
          reason: name,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {
              'homepage': 'https://example.com/plugin?$name=abc',
            })),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: name,
        );
      }
      for (final segment in ['pass', 'otp', 'jwt', 'authcode']) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(
              entry: 'https://cdn.example.com/$segment/entry.json',
            )),
          ).reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: segment,
        );
      }
      // Nama jinak yang mengandung nama persis tetap sah.
      for (final name in [
        'compass',
        'passport',
        'author',
        'monkey',
        'compass2',
        'passport2',
        'monkey2',
        'author2',
        'passage',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isFalse, reason: name);
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            artifact: 'https://cdn.example.com/compass/passport.zip',
            extra: {
              'homepage': 'https://example.com/plugin'
                  '?compass=1&passport=2&author=x&monkey=1',
            },
          )),
        ).isOk,
        isTrue,
      );
    });

    test('MEDIUM1 double-encoding kredensial ditolak semua peran', () {
      for (final url in [
        'https://cdn.example.com/%2574oken/player.zip',
        'https://cdn.example.com/%252574oken/player.zip',
        'https://cdn.example.com/player.zip%253Btoken%253Dabc',
        'https://cdn.example.com/%2570ass/player.zip',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': url})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: url,
        );
      }
      for (final homepage in [
        'https://example.com/plugin?%2574oken=abc',
        'https://example.com/plugin?%252574oken=abc',
        'https://example.com/plugin?a=1%2526token%253Dabc',
        'https://example.com/plugin?%2570ass=abc',
        'https://example.com/plugin?%256ft%2570=abc',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': homepage})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: homepage,
        );
      }
      // Encoding berlapis melebihi batas dekode: tolak.
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            entry: 'https://cdn.example.com/'
                '${'%25' * 12}74oken/entry.json',
          )),
        ).reject,
        HutatsuPluginManifestReject.badEntryUrl,
      );
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(extra: {
            'homepage': 'https://example.com/plugin'
                '?${'%25' * 12}74oken=abc',
          })),
        ).reject,
        HutatsuPluginManifestReject.badHomepageUrl,
      );
      // Double-encoding jinak tetap sah.
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            entry: 'https://plugins.example.com/%2563ompass/entry.json',
            extra: {
              'homepage': 'https://example.com/plugin'
                  '?%2563ompass=1&q=100%2525',
            },
          )),
        ).isOk,
        isTrue,
      );
    });

    test('MEDIUM2 binding mengikat kind/caps/entry/nsfw persis', () {
      HutatsuPluginConsentBinding bindingWith({
        HutatsuPluginKind kind = HutatsuPluginKind.player,
        List<HutatsuPluginCapability> capabilities = const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        String entryUrl =
            'https://plugins.example.com/player/entry.json',
        String artifactUrl = 'https://cdn.example.com/player.zip',
        String? homepageUrl,
        String name = 'Contoh Player',
        String? author,
        String minAppVersion = '2.3.0',
        bool nsfw = false,
      }) {
        return HutatsuPluginConsentBinding(
          pluginId: 'contoh.player',
          version: '1.2.3',
          sha256: fixtureHash,
          entrySha256: fixtureHash,
          kind: kind,
          capabilities: capabilities,
          entryUrl: entryUrl,
          artifactUrl: artifactUrl,
          homepageUrl: homepageUrl,
          name: name,
          author: author,
          minAppVersion: minAppVersion,
          nsfw: nsfw,
        );
      }

      // Urutan caps tidak penting: binding tersortir nama.
      final reversed = bindingWith(capabilities: const [
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.playbackProvide,
      ]);
      expect(reversed.capabilities, [
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.playbackProvide,
      ]);
      expect(
        hutatsuPluginGate(context(), request(binding: reversed)).isAllowed,
        isTrue,
      );
      expect(
        () => reversed.capabilities
            .add(HutatsuPluginCapability.downloadWrite),
        throwsUnsupportedError,
      );
      final capsSource = [
        HutatsuPluginCapability.playbackProvide,
        HutatsuPluginCapability.networkFetch,
      ];
      final copied = bindingWith(capabilities: capsSource);
      capsSource.clear();
      expect(copied.capabilities, hasLength(2));

      // Id/versi/sha sama, satu field binding beda: tolak.
      for (final binding in [
        bindingWith(kind: HutatsuPluginKind.reader),
        bindingWith(capabilities: const [
          HutatsuPluginCapability.playbackProvide,
        ]),
        bindingWith(capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.downloadWrite,
        ]),
        bindingWith(
          entryUrl: 'https://plugins.example.com/player/lain.json',
        ),
        bindingWith(nsfw: true),
      ]) {
        expect(
          hutatsuPluginGate(context(), request(binding: binding)).decision,
          HutatsuPluginGateDecision.consentBindingMismatch,
        );
      }

      // Kemampuan yang disetujui untuk plugin A tidak
      // terbawa ke plugin B ber-id/versi/sha sama yang
      // caps/kind/entry/nsfw-nya beda.
      final bindingA = HutatsuPluginConsentBinding.fromManifest(manifest());
      final approvedAll = context(approved: const {
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.downloadWrite,
      });
      expect(
        hutatsuPluginGate(
          approvedAll,
          request(
            plugin: manifest(capabilities: const [
              HutatsuPluginCapability.playbackProvide,
              HutatsuPluginCapability.downloadWrite,
            ]),
            binding: bindingA,
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
      expect(
        hutatsuPluginGate(
          approvedAll,
          request(
            plugin: manifest(
              kind: HutatsuPluginKind.reader,
              capabilities: const [
                HutatsuPluginCapability.chapterProvide,
                HutatsuPluginCapability.networkFetch,
              ],
            ),
            binding: bindingA,
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
      expect(
        hutatsuPluginGate(
          approvedAll,
          request(
            plugin: manifest(
              entryUrl: 'https://plugins.example.com/player/lain.json',
            ),
            binding: bindingA,
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
      expect(
        hutatsuPluginGate(
          context(
            adultToggle18: true,
            approved: const {HutatsuPluginCapability.networkFetch},
          ),
          request(plugin: manifest(nsfw: true), binding: bindingA),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
    });

    test('LOW teks nama/author: 2028/2029/tag/variation/surrogate', () {
      for (final name in [
        'Contoh\u2028Player',
        'Contoh\u2029Player',
        'Contoh\u{E0061}Player',
        'Contoh\u{E0001}Player',
        'Contoh\uFE0FPlayer',
        'Contoh\u{E0100}Player',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(name: name)),
          ).reject,
          HutatsuPluginManifestReject.badName,
          reason: name.codeUnits.toString(),
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'author': name})),
          ).reject,
          HutatsuPluginManifestReject.badAuthor,
          reason: name.codeUnits.toString(),
        );
      }
      for (final unit in [0xd800, 0xdc00]) {
        final name = 'Contoh${String.fromCharCode(unit)}Player';
        expect(
          hutatsuPluginManifestFromMap(manifestJson(name: name)).reject,
          HutatsuPluginManifestReject.badName,
        );
        expect(
          hutatsuPluginManifestFromMap(
            manifestJson(extra: {'author': name}),
          ).reject,
          HutatsuPluginManifestReject.badAuthor,
        );
        expect(
          hutatsuPluginGate(context(), request(plugin: manifest(name: name)))
              .decision,
          HutatsuPluginGateDecision.manifestInvalid,
        );
      }
      // Pasangan surrogate sah (emoji) tetap boleh.
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(name: 'Contoh \u{1F600} Player')),
        ).isOk,
        isTrue,
      );
    });

    test('LOW namespace hutatsu dan klaim Hutatsu Official', () {
      for (final id in [
        'hutatsu',
        'hutatsu.player',
        'hutatsu_player',
        'hutatsu-player',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(id: id)))
              .reject,
          HutatsuPluginManifestReject.badId,
          reason: id,
        );
      }
      for (final id in ['hutatsux.player', 'contoh.hutatsu']) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(id: id)))
              .isOk,
          isTrue,
          reason: id,
        );
      }
      for (final name in [
        'Hutatsu Official',
        'HUTATSU  OFFICIAL Player',
        'Official Hutatsu',
        'HutatsuOfficial',
        'Hutatsu - Official Plugin',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(name: name)),
          ).reject,
          HutatsuPluginManifestReject.badName,
          reason: name,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'author': name})),
          ).reject,
          HutatsuPluginManifestReject.badAuthor,
          reason: name,
        );
      }
      expect(
        hutatsuPluginGate(
          context(),
          request(plugin: manifest(name: 'Hutatsu Official')),
        ).decision,
        HutatsuPluginGateDecision.manifestInvalid,
      );
      for (final name in [
        'Hutatsu Player',
        'Official Player',
        'Unofficial Hutatsu Fan',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(name: name)),
          ).isOk,
          isTrue,
          reason: name,
        );
      }
    });

    test('FIXER3 tokenisasi kredensial separator/camel/digit', () {
      for (final name in [
        'otpCode',
        'passPhrase',
        'myOtp',
        'x-otp',
        'pass[]',
        'data[pass]',
        'OTPCode',
        'myOTP',
        'otp123',
        'pin',
        'pinCode',
        'myPin',
        'x-pin',
        'data[pin]',
        'pin1234',
        'totp',
        'totpCode',
        'myTotp',
        'mfa',
        'mfaCode',
        'myMfa',
        'x-mfa',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isTrue, reason: name);
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {name: 'x'})),
          ).reject,
          HutatsuPluginManifestReject.credentialField,
          reason: name,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {
              'homepage': 'https://example.com/plugin?$name=abc',
            })),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: name,
        );
      }
      // Path entry/artifact/homepage: token yang sama.
      for (final segment in [
        'otpCode',
        'passPhrase',
        'myOtp',
        'x-otp',
        'pass[]',
        'data[pass]',
        'pin',
        'totpCode',
        'mfa',
      ]) {
        final url = 'https://cdn.example.com/$segment/entry.json';
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': url})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: url,
        );
      }
      // Plus-encoding query didekode selalu, walau tanpa %XX.
      for (final homepage in [
        'https://example.com/plugin?pass+word=abc',
        'https://example.com/plugin?p+ass=abc',
        'https://example.com/plugin?a=1&pass+word=abc',
        'https://example.com/plugin?otp+code=abc',
        'https://example.com/plugin?pass%2Bword=abc',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': homepage})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: homepage,
        );
      }
      // Nama jinak mirip unsur kredensial tetap sah di
      // field-name check, path, dan query homepage.
      for (final name in [
        'compass',
        'passport',
        'author',
        'monkey',
        'passage',
        'pinterest',
        'pinboard',
        'spinning',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isFalse, reason: name);
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            artifact: 'https://cdn.example.com/compass/passport.zip',
            extra: {
              'homepage': 'https://example.com/plugin'
                  '?compass=1&passport=2&author=x&monkey=1'
                  '&passage=1&pinterest=1&q=hello+world',
            },
          )),
        ).isOk,
        isTrue,
      );
    });

    test('FIXER3 invisible nama/author dan segmen id resmi', () {
      for (final rune in [0x034f, 0x115f, 0x1160, 0x2800, 0x3164, 0xffa0]) {
        final name = 'Contoh${String.fromCharCode(rune)}Player';
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(name: name)),
          ).reject,
          HutatsuPluginManifestReject.badName,
          reason: rune.toRadixString(16),
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'author': name})),
          ).reject,
          HutatsuPluginManifestReject.badAuthor,
          reason: rune.toRadixString(16),
        );
        expect(
          hutatsuPluginGate(context(), request(plugin: manifest(name: name)))
              .decision,
          HutatsuPluginGateDecision.manifestInvalid,
          reason: rune.toRadixString(16),
        );
        expect(
          hutatsuPluginGate(
            context(),
            request(plugin: manifest(author: name)),
          ).decision,
          HutatsuPluginGateDecision.manifestInvalid,
          reason: rune.toRadixString(16),
        );
      }
      for (final id in [
        'hutatsuofficial',
        'officialhutatsu',
        'hutatsuofficial.player',
        'officialhutatsu.player',
        'contoh.hutatsuofficial',
        'contoh.officialhutatsu',
        'hutatsuofficial_player',
        'contoh-officialhutatsu',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(id: id)))
              .reject,
          HutatsuPluginManifestReject.badId,
          reason: id,
        );
        expect(
          hutatsuPluginGate(context(), request(plugin: manifest(id: id)))
              .decision,
          HutatsuPluginGateDecision.manifestInvalid,
          reason: id,
        );
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(id: 'hutatsux.player')),
        ).isOk,
        isTrue,
      );
    });

    test('FIXER3 binding ikat artifactUrl/name/author/minAppVersion', () {
      final binding = HutatsuPluginConsentBinding.fromManifest(
        manifest(author: 'Tim Contoh'),
      );
      expect(binding.artifactUrl, 'https://cdn.example.com/player.zip');
      expect(binding.name, 'Contoh Player');
      expect(binding.author, 'Tim Contoh');
      expect(binding.minAppVersion, '2.3.0');
      expect(
        hutatsuPluginGate(
          context(),
          request(plugin: manifest(author: 'Tim Contoh'), binding: binding),
        ).isAllowed,
        isTrue,
      );
      // Id/versi/hash/kind/caps/entry/nsfw sama, satu
      // field binding baru beda: persetujuan tidak terbawa.
      for (final plugin in [
        manifest(
          author: 'Tim Contoh',
          artifactUrl: 'https://cdn.example.com/lain.zip',
        ),
        manifest(author: 'Tim Contoh', name: 'Nama Lain'),
        manifest(author: 'Tim Lain'),
        manifest(),
        manifest(author: 'Tim Contoh', minAppVersion: '2.3.7'),
      ]) {
        expect(
          hutatsuPluginGate(
            context(),
            request(plugin: plugin, binding: binding),
          ).decision,
          HutatsuPluginGateDecision.consentBindingMismatch,
          reason: '${plugin.name}/${plugin.author}/'
              '${plugin.artifactUrl}/${plugin.minAppVersion}',
        );
      }
    });

    test('FIXER4 senyawa kredensial persis ternormalisasi', () {
      for (final name in [
        'otpcode',
        'pincode',
        'totpcode',
        'mfacode',
        'myotp',
        'userpin',
        'otpvalue',
        'pinvalue',
        // Berpemisah/huruf besar/digit ekor: gabungan
        // ternormalisasi atau tokennya sama persis.
        'OTPCODE',
        'otp-code',
        'o-t-p-c-o-d-e',
        'my_otp',
        'user.pin',
        'otpcode2',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isTrue, reason: name);
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {name: 'x'})),
          ).reject,
          HutatsuPluginManifestReject.credentialField,
          reason: name,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {
              'homepage': 'https://example.com/plugin?$name=abc',
            })),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: name,
        );
      }
      // Path entry/artifact/homepage: senyawa yang sama.
      for (final segment in [
        'otpcode',
        'pincode',
        'totpcode',
        'mfacode',
        'myotp',
        'userpin',
        'otpvalue',
        'pinvalue',
      ]) {
        final url = 'https://cdn.example.com/$segment/entry.json';
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': url})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: url,
        );
      }
      // Jinak mirip tetap sah: bukan senyawa persis.
      for (final name in [
        'compass',
        'passport',
        'author',
        'monkey',
        'passage',
        'pinterest',
        'pinboard',
        'spinning',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isFalse, reason: name);
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            artifact: 'https://cdn.example.com/compass/passport.zip',
            extra: {
              'homepage': 'https://example.com/plugin'
                  '?compass=1&passport=2&author=x&monkey=1'
                  '&passage=1&pinterest=1&q=hello+world',
            },
          )),
        ).isOk,
        isTrue,
      );
    });

    test('FIXER5 dekomposisi senyawa kredensial ternormalisasi', () {
      // Awalan my/user/x/kosong + inti + akhiran
      // code/value/data/key/id/kosong: kombinasi apa
      // pun, bukan enumerasi senyawa satu-satu.
      for (final name in [
        'mypin',
        'userotp',
        'mytotp',
        'mymfa',
        'totpvalue',
        'mfavalue',
        'otpdata',
        'pindata',
        'myotpcode',
        'xotp',
        'xauthkey',
        'xmfadata',
        'userpasscode',
        'myjwtid',
        'authdata',
        'passkey',
        'sessiondata',
        'jwtvalue',
        // Berpemisah/huruf besar/digit ekor: gabungan
        // ternormalisasi atau tokennya terdekomposisi.
        'MYPIN',
        'my-pin',
        'my.otp.code',
        'user_otp',
        'mypin2',
        'myotpcode2',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isTrue, reason: name);
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {name: 'x'})),
          ).reject,
          HutatsuPluginManifestReject.credentialField,
          reason: name,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {
              'homepage': 'https://example.com/plugin?$name=abc',
            })),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: name,
        );
      }
      // Path entry/artifact/homepage: varian yang sama.
      for (final segment in [
        'mypin',
        'userotp',
        'mytotp',
        'mymfa',
        'totpvalue',
        'mfavalue',
        'otpdata',
        'pindata',
        'myotpcode',
      ]) {
        final url = 'https://cdn.example.com/$segment/entry.json';
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(entry: url)))
              .reject,
          HutatsuPluginManifestReject.badEntryUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(artifact: url)),
          ).reject,
          HutatsuPluginManifestReject.badArtifactUrl,
          reason: url,
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'homepage': url})),
          ).reject,
          HutatsuPluginManifestReject.badHomepageUrl,
          reason: url,
        );
      }
      // Jinak mirip tetap sah: tidak terdekomposisi
      // persis (bukan substring bebas), dan awalan/
      // akhiran tanpa inti bukan kredensial.
      for (final name in [
        'compass',
        'passport',
        'author',
        'monkey',
        'passage',
        'pinterest',
        'pinboard',
        'spinning',
        'hotpot',
        'userid',
        'username',
        'mydata',
        'userdata',
        'mycode',
        'xdata',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isFalse, reason: name);
      }
      expect(
        hutatsuPluginParseManifest(
          manifestRaw(manifestJson(
            entry: 'https://plugins.example.com/pinterest'
                '/pinboard/entry.json',
            artifact: 'https://cdn.example.com/compass'
                '/passport/hotpot.zip',
            extra: {
              'homepage': 'https://example.com/author/monkey'
                  '/passage?compass=1&passport=2&author=x'
                  '&monkey=1&passage=1&pinterest=1'
                  '&pinboard=1&spinning=1&hotpot=1'
                  '&q=hello+world',
            },
          )),
        ).isOk,
        isTrue,
      );
    });

    test('FIXER4 invisible 206A/180B/FFF9 dan substring id resmi', () {
      final runes = <int>[
        for (var rune = 0x206a; rune <= 0x206f; rune++) rune,
        for (var rune = 0x180b; rune <= 0x180d; rune++) rune,
        for (var rune = 0xfff9; rune <= 0xfffb; rune++) rune,
      ];
      expect(runes, hasLength(12));
      for (final rune in runes) {
        final name = 'Contoh${String.fromCharCode(rune)}Player';
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(name: name)),
          ).reject,
          HutatsuPluginManifestReject.badName,
          reason: rune.toRadixString(16),
        );
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(extra: {'author': name})),
          ).reject,
          HutatsuPluginManifestReject.badAuthor,
          reason: rune.toRadixString(16),
        );
        expect(
          hutatsuPluginGate(context(), request(plugin: manifest(name: name)))
              .decision,
          HutatsuPluginGateDecision.manifestInvalid,
          reason: rune.toRadixString(16),
        );
        expect(
          hutatsuPluginGate(
            context(),
            request(plugin: manifest(author: name)),
          ).decision,
          HutatsuPluginGateDecision.manifestInvalid,
          reason: rune.toRadixString(16),
        );
      }
      // Segmen mengandung substring menyatu resmi,
      // bukan hanya segmen yang sama persis.
      for (final id in [
        'xhutatsuofficial',
        'hutatsuofficialx',
        'contoh.xhutatsuofficialplayer',
        'contoh.officialhutatsux',
        'myofficialhutatsu.player',
        'contoh-hutatsuofficial2',
        'unofficialhutatsu.player',
      ]) {
        expect(
          hutatsuPluginParseManifest(manifestRaw(manifestJson(id: id)))
              .reject,
          HutatsuPluginManifestReject.badId,
          reason: id,
        );
        expect(
          hutatsuPluginGate(context(), request(plugin: manifest(id: id)))
              .decision,
          HutatsuPluginGateDecision.manifestInvalid,
          reason: id,
        );
      }
      // Jinak tetap sah.
      for (final id in [
        'hutatsux.player',
        'unofficial.player',
        'hutatsuunofficial.player',
      ]) {
        expect(
          hutatsuPluginParseManifest(
            manifestRaw(manifestJson(id: id)),
          ).isOk,
          isTrue,
          reason: id,
        );
      }
    });

    test('FIXER4 binding ikat homepageUrl persis', () {
      final binding = HutatsuPluginConsentBinding.fromManifest(
        manifest(homepageUrl: 'https://example.com/plugin'),
      );
      expect(binding.homepageUrl, 'https://example.com/plugin');
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(homepageUrl: 'https://example.com/plugin'),
            binding: binding,
          ),
        ).isAllowed,
        isTrue,
      );
      // Homepage diganti/dihapus sesudah persetujuan:
      // persetujuan tidak terbawa.
      for (final plugin in [
        manifest(homepageUrl: 'https://example.com/lain'),
        manifest(),
      ]) {
        expect(
          hutatsuPluginGate(
            context(),
            request(plugin: plugin, binding: binding),
          ).decision,
          HutatsuPluginGateDecision.consentBindingMismatch,
          reason: '${plugin.homepageUrl}',
        );
      }
      // Arah sebaliknya: binding tanpa homepage tidak
      // cocok manifest ber-homepage.
      final noHomepage = HutatsuPluginConsentBinding.fromManifest(manifest());
      expect(noHomepage.homepageUrl, isNull);
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(homepageUrl: 'https://example.com/plugin'),
            binding: noHomepage,
          ),
        ).decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
    });

    test('LOW index list defensif', () {
      final source = [manifest()];
      final index = HutatsuPluginIndex(generatedAt: now, plugins: source);
      source.clear();
      expect(index.plugins, hasLength(1));
      expect(() => index.plugins.add(manifest()), throwsUnsupportedError);
    });

    test('LOW artifactBytes byte sah dan salinan defensif', () {
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: const [256],
          expectedSha256: hutatsuPluginSha256Hex(const [0]),
        ),
        HutatsuPluginHashVerdict.invalidBytes,
      );
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: const [-1],
          expectedSha256: hutatsuPluginSha256Hex(const [255]),
        ),
        HutatsuPluginHashVerdict.invalidBytes,
      );
      expect(
        hutatsuPluginVerifyArtifact(
          bytes: const [0, 255],
          expectedSha256: hutatsuPluginSha256Hex(const [0, 255]),
        ),
        HutatsuPluginHashVerdict.match,
      );
      expect(
        () => hutatsuPluginSha256Hex(const [256]),
        throwsArgumentError,
      );
      expect(
        hutatsuPluginGate(
          context(),
          request(
            plugin: manifest(
              sha256Value: hutatsuPluginSha256Hex(const [0]),
            ),
            bytes: const [256],
          ),
        ).decision,
        HutatsuPluginGateDecision.artifactInvalidBytes,
      );
      final mutable = List<int>.of(fixtureBytes);
      final gateRequest = request(bytes: mutable);
      mutable[0] = 0;
      expect(hutatsuPluginGate(context(), gateRequest).isAllowed, isTrue);
      expect(
        () => gateRequest.artifactBytes!.add(1),
        throwsUnsupportedError,
      );
    });
  });
}
