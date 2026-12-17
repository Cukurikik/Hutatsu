import 'dart:convert';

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
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Player',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: sha256Value.isEmpty ? fixtureHash : sha256Value,
    nsfw: nsfw,
    minAppVersion: minAppVersion,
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
}) {
  return HutatsuPluginGateRequest(
    manifest: plugin ?? manifest(),
    action: action,
    source: source,
    artifactBytes: useBytes ? (bytes ?? fixtureBytes) : null,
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
      for (final schema in [0, 2, '1', 1.0]) {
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
            capabilities: List.filled(15, 'ownStorage'),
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
          manifestJson(id: 'contoh.reader', kind: 'reader', capabilities: [
            'chapterProvide',
          ]),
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
          indexRaw([manifestJson()], schemaVersion: 2),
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
}
