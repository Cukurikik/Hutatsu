import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-audit42');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);
final entryHash = hutatsuPluginSha256Hex(utf8.encode('entry-audit42'));

Map<String, dynamic> manifestJson({
  String id = 'contoh.player',
  String version = '1.2.3',
  bool nsfw = false,
  Map<String, dynamic> extra = const {},
}) {
  return <String, dynamic>{
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh Player',
    'version': version,
    'kind': 'player',
    'capabilities': ['playbackProvide', 'networkFetch'],
    'entry': 'https://plugins.example.com/player/entry.json',
    'artifact': 'https://cdn.example.com/player.zip',
    'sha256': fixtureHash,
    'entrySha256': entryHash,
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
    ...extra,
  };
}

HutatsuPluginManifest manifest({
  bool nsfw = false,
  String version = '1.2.3',
  String? entrySha256,
  String entryUrl = 'https://plugins.example.com/player/entry.json',
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.player',
    name: 'Contoh Player',
    version: version,
    kind: HutatsuPluginKind.player,
    capabilities: const [
      HutatsuPluginCapability.playbackProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: entryUrl,
    artifactUrl: 'https://cdn.example.com/player.zip',
    sha256: fixtureHash,
    entrySha256: entrySha256 ?? entryHash,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool adultToggle18 = false,
  String? installedVersion,
  String? installedSha256,
  bool allowRollback = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: true,
    isKids: false,
    isIncognito: false,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: const {HutatsuPluginCapability.networkFetch},
    installedVersion: installedVersion,
    installedSha256: installedSha256,
    allowRollback: allowRollback,
  );
}

HutatsuPluginGateResult gate(
  HutatsuPluginManifest plugin,
  HutatsuPluginGateContext ctx,
) {
  return hutatsuPluginGate(
    ctx,
    HutatsuPluginGateRequest(
      manifest: plugin,
      action: HutatsuPluginGateAction.install,
      artifactBytes: fixtureBytes,
      consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
    ),
  );
}

void main() {
  group('audit 4.2 URL', () {
    test('port eksplisit non-443 ditolak semua peran', () {
      for (final url in [
        'https://cdn.example.com:8443/entry.json',
        'https://cdn.example.com:22/entry.json',
        'https://cdn.example.com:0/entry.json',
      ]) {
        expect(
          hutatsuPluginClassifyUrl(url),
          HutatsuPluginUrlClass.nonHttpsOrUserinfo,
          reason: url,
        );
        expect(
          hutatsuPluginClassifyUrl(
            url,
            role: HutatsuPluginUrlRole.homepage,
          ),
          HutatsuPluginUrlClass.nonHttpsOrUserinfo,
          reason: url,
        );
      }
      // :443 tetap terklasifikasi ok lalu dikanonikkan hilang.
      expect(
        hutatsuPluginCanonicalHttpsUrl(
          'https://cdn.example.com:443/entry.json',
        ),
        'https://cdn.example.com/entry.json',
      );
    });

    test('bidi/zero-width/surrogate tunggal mentah dan ter-encode '
        'ditolak tanpa crash', () {
      for (final url in [
        'https://cdn.example.com/entry\u202Ejson',
        'https://cdn.example.com/entry\u200B.json',
        'https://cdn.example.com/\uD800entry.json',
        'https://cdn.example.com/%E2%80%AEentry.json',
        'https://cdn.example.com/%252525E2%25252580%252525AE.json',
        'https://cdn.example.com/%ED%A0%80.json',
      ]) {
        expect(
          hutatsuPluginClassifyUrl(url),
          HutatsuPluginUrlClass.nonHttpsOrUserinfo,
          reason: url.codeUnits.toString(),
        );
      }
      // Unicode sah di path tetap boleh.
      expect(
        hutatsuPluginClassifyUrl('https://cdn.example.com/café.json'),
        HutatsuPluginUrlClass.ok,
      );
    });

    test('manifest entry surrogate tunggal ditolak jujur', () {
      final raw = jsonEncode(manifestJson()).replaceAll(
        'entry.json',
        r'\ud800.json',
      );
      expect(
        hutatsuPluginParseManifest(raw).reject,
        HutatsuPluginManifestReject.badEntryUrl,
      );
    });

    test('kredensial csrf/xsrf/nonce/verificationCode tertangkap', () {
      for (final name in [
        'csrf',
        'xsrf',
        'csrfToken',
        'myXsrf',
        'nonce',
        'verificationCode',
      ]) {
        expect(hutatsuPluginIsCredentialName(name), isTrue, reason: name);
      }
      expect(
        hutatsuPluginClassifyUrl(
          'https://example.com/?csrf=abc',
          role: HutatsuPluginUrlRole.homepage,
        ),
        HutatsuPluginUrlClass.nonHttpsOrUserinfo,
      );
      expect(
        hutatsuPluginClassifyUrl(
          'https://example.com/csrf/abc',
          role: HutatsuPluginUrlRole.homepage,
        ),
        HutatsuPluginUrlClass.nonHttpsOrUserinfo,
      );
    });
  });

  group('audit 4.2 entrySha256 pin', () {
    test('pin sah tertransportasi, rusak ditolak', () {
      final ok = hutatsuPluginParseManifest(
        jsonEncode(manifestJson(extra: {'entrySha256': entryHash})),
      );
      expect(ok.isOk, isTrue);
      expect(ok.manifest!.entrySha256, entryHash);
      for (final bad in ['xyz', entryHash.toUpperCase(), 42, null]) {
        expect(
          hutatsuPluginParseManifest(
            jsonEncode(manifestJson(extra: {'entrySha256': bad})),
          ).reject,
          HutatsuPluginManifestReject.badEntrySha256,
          reason: '$bad',
        );
      }
    });

    test('pin terikat persetujuan gate', () {
      final pinned = manifest(entrySha256: entryHash);
      expect(gate(pinned, context()).isAllowed, isTrue);
      // Binding dengan pin entry berbeda tidak cocok manifest
      // ber-pin (entrySha256 wajib non-null, fail-closed).
      final unpinnedBinding = HutatsuPluginConsentBinding.fromManifest(
        manifest(
          entrySha256: hutatsuPluginSha256Hex(utf8.encode('entry-lain')),
        ),
      );
      final result = hutatsuPluginGate(
        context(),
        HutatsuPluginGateRequest(
          manifest: pinned,
          action: HutatsuPluginGateAction.install,
          artifactBytes: fixtureBytes,
          consentBinding: unpinnedBinding,
        ),
      );
      expect(
        result.decision,
        HutatsuPluginGateDecision.consentBindingMismatch,
      );
      // Pin manual rusak: struktur gate menolak.
      expect(
        gate(manifest(entrySha256: 'rusak'), context()).decision,
        HutatsuPluginGateDecision.entryHashMalformed,
      );
    });
  });

  group('audit 4.2 index + gate urutan/downgrade', () {
    test('index duplikat entry/artefak/hash antar-id ditolak', () {
      final now = DateTime.utc(2026, 12, 19, 1);
      Map<String, dynamic> indexOf(List<Map<String, dynamic>> plugins) => {
        'schemaVersion': 1,
        'generatedAt': '2026-12-19T00:00:00Z',
        'plugins': plugins,
      };
      final a = manifestJson();
      final sameArtifact = manifestJson(id: 'lain.player');
      expect(
        hutatsuPluginParseIndex(
          jsonEncode(indexOf([a, sameArtifact])),
          now: now,
        ).reject,
        HutatsuPluginIndexReject.duplicateArtifact,
      );
      final distinct = manifestJson(
        id: 'lain.player',
        extra: {
          'entry': 'https://plugins.example.com/lain/entry.json',
          'artifact': 'https://cdn.example.com/lain.zip',
          'sha256': entryHash,
        },
      );
      expect(
        hutatsuPluginParseIndex(
          jsonEncode(indexOf([a, distinct])),
          now: now,
        ).isOk,
        isTrue,
      );
    });

    test('NSFW diputuskan sebelum URL ditafsirkan', () {
      final plugin = manifest(
        nsfw: true,
        entryUrl: 'https://cdn.animeindo.cloud/entry.json',
      );
      expect(
        gate(plugin, context()).decision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
    });

    test('downgrade ditolak, rollback eksplisit boleh, '
        'versi sama hash beda ditolak', () {
      expect(
        gate(manifest(), context(installedVersion: '2.0.0')).decision,
        HutatsuPluginGateDecision.downgradeRejected,
      );
      expect(
        gate(
          manifest(),
          context(installedVersion: '2.0.0', allowRollback: true),
        ).isAllowed,
        isTrue,
      );
      expect(
        gate(
          manifest(),
          context(
            installedVersion: '1.2.3',
            installedSha256: entryHash,
          ),
        ).decision,
        HutatsuPluginGateDecision.sameVersionHashChanged,
      );
      expect(
        gate(
          manifest(version: '1.2.4'),
          context(
            installedVersion: '1.2.3',
            installedSha256: entryHash,
          ),
        ).isAllowed,
        isTrue,
      );
    });
  });

  group('audit 4.2 strict json rekursi', () {
    test('map siklik dan sangat dalam fail-closed tanpa hang', () {
      final cyclic = <String, dynamic>{};
      cyclic['self'] = cyclic;
      expect(hutatsuPluginHasCredentialField(cyclic), isTrue);
      Object? deep = <String, dynamic>{'token': 'x'};
      for (var i = 0; i < 200; i++) {
        deep = <String, dynamic>{'a': deep};
      }
      expect(hutatsuPluginHasCredentialField(deep), isTrue);
      // Sub-struktur bersama (DAG) bukan siklus.
      final shared = <String, dynamic>{'name': 'x'};
      expect(
        hutatsuPluginHasCredentialField({'a': shared, 'b': shared}),
        isFalse,
      );
    });
  });

  group('audit 4.2 fuzz mutasi deterministik', () {
    test('mutasi manifest/index seed tetap tidak crash/hang', () {
      final rng = Random(42);
      final manifestSeed = jsonEncode(
        manifestJson(extra: {'entrySha256': entryHash}),
      );
      final indexSeed = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-19T00:00:00Z',
        'plugins': [manifestJson()],
      });
      final inserts = [
        r'\ud800',
        '\u202E',
        '%ED%A0%80',
        ':8443',
        '"token":1,',
        '{{{{',
        ']]]]',
        '\u0000',
        '9' * 40,
        'e999',
      ];
      String mutate(String seed) {
        var s = seed;
        final ops = 1 + rng.nextInt(3);
        for (var i = 0; i < ops; i++) {
          final pos = rng.nextInt(s.length + 1);
          switch (rng.nextInt(4)) {
            case 0:
              s = s.replaceRange(
                pos,
                pos,
                inserts[rng.nextInt(inserts.length)],
              );
            case 1:
              if (s.isNotEmpty) {
                final end = min(s.length, pos + 1 + rng.nextInt(8));
                s = s.replaceRange(min(pos, s.length - 1), end, '');
              }
            case 2:
              if (s.isNotEmpty) {
                final at = rng.nextInt(s.length);
                s = s.replaceRange(
                  at,
                  at + 1,
                  String.fromCharCode(32 + rng.nextInt(95)),
                );
              }
            default:
              s = s.substring(0, rng.nextInt(s.length + 1));
          }
        }
        return s;
      }

      for (var i = 0; i < 600; i++) {
        final rawManifest = mutate(manifestSeed);
        final result = hutatsuPluginParseManifest(rawManifest);
        expect(result.isOk || result.reject != null, isTrue);
        final rawIndex = mutate(indexSeed);
        final indexResult = hutatsuPluginParseIndex(
          rawIndex,
          now: DateTime.utc(2026, 12, 19, 1),
        );
        expect(indexResult.isOk || indexResult.reject != null, isTrue);
        hutatsuPluginScanJsonKeys(rawManifest);
      }
    });

    test('input rusak klasik ditolak jujur', () {
      for (final raw in [
        '{"a":truely}',
        '{"a":01}',
        '{"a":+1}',
        '[1,2,]',
        '{"a":1} garbage',
        '[' * 100 + ']' * 100,
        '',
        'null',
        '42',
      ]) {
        expect(hutatsuPluginParseManifest(raw).isOk, isFalse, reason: raw);
      }
    });
  });
}
