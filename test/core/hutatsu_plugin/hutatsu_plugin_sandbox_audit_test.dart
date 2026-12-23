import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

/// Audit adversarial 4.3 sandbox deklaratif: fuzz
/// manifest/entry buatan sendiri (nol unduh/eksekusi
/// ekstensi nyata), regresi celah yang ditemukan audit.
HutatsuPluginManifest manifest({
  String entryUrl = 'https://plugins.example.com/ext/entry.json',
  String artifactUrl = 'https://cdn.example.com/ext.zip',
  String? homepageUrl,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.ekstensi',
    name: 'Contoh Ekstensi',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.ownStorage,
    ],
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: hutatsuPluginSha256Hex(utf8.encode('artefak')),
    entrySha256: 'b' * 64,
    nsfw: false,
    minAppVersion: '2.3.0',
    homepageUrl: homepageUrl,
  );
}

HutatsuPluginGateContext context({bool isKids = false}) {
  return HutatsuPluginGateContext(
    identityLoaded: true,
    isKids: isKids,
    isIncognito: false,
    adultToggle18: false,
    currentAppVersion: '2.3.7',
    approvedCapabilities: const {
      HutatsuPluginCapability.networkFetch,
    },
  );
}

String entryRaw({
  String schema = '1',
  String runtime = '"declarative"',
  String provides = '{"catalog":true}',
  String hooks = '["catalogProvide","networkFetch","ownStorage"]',
}) {
  return '{"schemaVersion":$schema,"id":"contoh.ekstensi",'
      '"version":"1.0.0","kind":"extension","runtime":$runtime,'
      '"hooks":$hooks,"provides":$provides}';
}

HutatsuPluginSandboxOpenResult openRaw(
  String raw, {
  HutatsuPluginManifest? plugin,
  HutatsuPluginGateContext? ctx,
}) {
  final bytes = utf8.encode(raw);
  return HutatsuPluginSandbox.open(
    context: ctx ?? context(),
    manifest: plugin ?? manifest(),
    entryBytes: bytes,
    entrySha256: hutatsuPluginSha256Hex(bytes),
    enabledForProfile: true,
  );
}

void main() {
  group('audit sandbox 4.3', () {
    test('schemaVersion entry wajib int persis: 1.0/1e0 '
        'double ditolak, konteks umur tidak memblokir parse', () {
      for (final schema in ['1.0', '1e0', '"1"', 'true', '2', '0']) {
        expect(
          openRaw(entryRaw(schema: schema)).decision,
          HutatsuPluginSandboxOpenDecision.entryInvalid,
          reason: schema,
        );
      }
      expect(openRaw(entryRaw()).isOpened, isTrue);
      expect(
        openRaw(
          entryRaw(schema: '1.0'),
          ctx: context(isKids: true),
        ).decision,
        HutatsuPluginSandboxOpenDecision.entryInvalid,
      );
      expect(
        openRaw(entryRaw(), ctx: context(isKids: true)).isOpened,
        isTrue,
      );
    });

    test('homepage manifest manual wajib kanonik: '
        'blacklist/loopback/query kredensial ditolak', () {
      for (final homepage in [
        'https://animeindo.cloud/x',
        'https://sub.myanimeku.com/x',
        'https://127.0.0.1/x',
        'https://example.com/?token=abc',
        'https://EXAMPLE.com/plugin',
        'http://example.com/plugin',
      ]) {
        expect(
          openRaw(
            entryRaw(),
            plugin: manifest(homepageUrl: homepage),
          ).decision,
          HutatsuPluginSandboxOpenDecision.manifestInvalid,
          reason: homepage,
        );
      }
      expect(
        openRaw(
          entryRaw(),
          plugin: manifest(
            homepageUrl: 'https://example.com/plugin?lang=id',
          ),
        ).isOpened,
        isTrue,
      );
    });

    test('port eksplisit non-443 URL entry/artefak '
        'manifest menolak sesi', () {
      expect(
        openRaw(
          entryRaw(),
          plugin: manifest(
            entryUrl:
                'https://plugins.example.com:8443/ext/entry.json',
          ),
        ).decision,
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
      expect(
        openRaw(
          entryRaw(),
          plugin: manifest(
            artifactUrl: 'https://cdn.example.com:8443/ext.zip',
          ),
        ).decision,
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
    });

    test('parameter + provides kunci kontrol host senyawa '
        'ditolak, kunci jinak tetap sah', () {
      final session = openRaw(entryRaw()).session!;
      for (final key in [
        'fetchUrl',
        'targetUrl',
        'redirect',
        'redirectUri',
        'callback_url',
        'endpoint',
        'downloadUrl',
        'proxy',
        'webhook',
        'body',
        'referer',
        'origin',
        'port',
        'scheme',
        'href',
        'catalogUrl2',
        'urlValue',
        'URL',
        'hostName',
      ]) {
        expect(
          session
              .invoke(
                context: context(),
                hook: HutatsuPluginCapability.catalogProvide,
                parameters: {key: 'x'},
              )
              .decision,
          HutatsuPluginSandboxInvokeDecision.parametersInvalid,
          reason: key,
        );
      }
      for (final key in ['query', 'page', 'nextPage', 'prefetch']) {
        expect(
          session
              .invoke(
                context: context(),
                hook: HutatsuPluginCapability.catalogProvide,
                parameters: {key: 'x'},
              )
              .isAllowed,
          isTrue,
          reason: key,
        );
      }
      for (final provides in [
        '{"url":true}',
        '{"fetchUrl":true}',
        '{"redirect":false}',
      ]) {
        expect(
          openRaw(entryRaw(provides: provides)).isOpened,
          isFalse,
          reason: provides,
        );
      }
    });

    test('fetch query redirect/kontrol host ditolak, '
        'query pencarian sah tetap boleh', () {
      final session = openRaw(entryRaw()).session!;
      HutatsuPluginSandboxInvokeDecision fetch(String url) =>
          session
              .invoke(
                context: context(),
                hook: HutatsuPluginCapability.networkFetch,
                fetchUrl: url,
              )
              .decision;
      for (final url in [
        'https://plugins.example.com/api?next=https://evil.example.com/',
        'https://plugins.example.com/api?redirect=https://evil.example.com/',
        'https://plugins.example.com/api?url=https://evil.example.com/',
        'https://plugins.example.com/api?callback=https://evil.example.com/',
        'https://plugins.example.com/api?returnTo=/admin',
        'https://plugins.example.com/api?%6eext=https://evil.example.com/',
        'https://plugins.example.com/api?target=https://evil.example.com/',
      ]) {
        expect(
          fetch(url),
          HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
          reason: url,
        );
      }
      expect(
        fetch('https://plugins.example.com/api?q=naruto&page=2'),
        HutatsuPluginSandboxInvokeDecision.allowed,
      );
    });

    test('fuzz manifest/entry: duplikat, kedalaman, cap '
        'byte, runtime non-deklaratif fail-closed', () {
      // Manifest: duplikat termasuk escape, cap 64 KiB.
      expect(
        hutatsuPluginParseManifest('{"a":1,"a":2}').reject,
        HutatsuPluginManifestReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseManifest(
          '{"a":{"b":1,"\\u0062":2}}',
        ).reject,
        HutatsuPluginManifestReject.duplicateKey,
      );
      expect(
        hutatsuPluginParseManifest('x' * (64 * 1024 + 1)).reject,
        HutatsuPluginManifestReject.tooLarge,
      );
      expect(
        hutatsuPluginParseManifest(
          '{"schemaVersion":1,}',
        ).reject,
        HutatsuPluginManifestReject.notJsonObject,
      );
      // Entry: duplikat provides via escape, nesting dalam,
      // runtime varian apa pun selain persis declarative.
      expect(
        openRaw(
          entryRaw(
            provides: '{"catalog":true,"\\u0063atalog":false}',
          ),
        ).decision,
        HutatsuPluginSandboxOpenDecision.duplicateKey,
      );
      expect(
        openRaw(
          entryRaw(
            provides:
                '{"catalog":${'[' * 80}true${']' * 80}}',
          ),
        ).decision,
        HutatsuPluginSandboxOpenDecision.entryInvalid,
      );
      for (final runtime in [
        '"js"',
        '"dart"',
        '"native"',
        '"Declarative"',
        '"declarative "',
        'null',
        '1',
      ]) {
        expect(
          openRaw(entryRaw(runtime: runtime)).isOpened,
          isFalse,
          reason: runtime,
        );
      }
      // Entry melebihi cap 1 MiB ditolak sebelum parse
      // (pin hash cocok pun tidak membuka).
      final big = entryRaw(
        provides: '{"catalog":true,"pad${'x' * (1024 * 1024)}":true}',
      );
      expect(openRaw(big).isOpened, isFalse);
    });

    test('fuzz fetch: subdomain/loopback/blacklist/'
        'user-info/port ditolak', () {
      final session = openRaw(entryRaw()).session!;
      for (final url in [
        'https://sub.plugins.example.com/api',
        'https://plugins.example.com.evil.com/api',
        'https://127.0.0.1/api',
        'https://animeindo.cloud/api',
        'https://user@plugins.example.com/api',
        'https://plugins.example.com:8443/api',
        'https://plugins.example.com:0443/api',
        'http://plugins.example.com/api',
        'https://plugins.example.com/api?token=abc',
        'https://plugins.example.com/api#fragmen',
      ]) {
        expect(
          session
              .invoke(
                context: context(),
                hook: HutatsuPluginCapability.networkFetch,
                fetchUrl: url,
              )
              .decision,
          HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
          reason: url,
        );
      }
    });
  });
}
