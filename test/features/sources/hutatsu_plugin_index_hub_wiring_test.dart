import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_artifact.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import 'package:hutatsu/core/hutatsu_plugin/install/hutatsu_plugin_install_wiring.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_cache.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub.dart';

String _indexJson(DateTime generatedAt) {
  return jsonEncode({
    'schemaVersion': 1,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'plugins': [
      {
        'schemaVersion': 1,
        'id': 'resmi.satu',
        'name': 'Resmi Satu',
        'version': '1.0.0',
        'kind': 'player',
        'capabilities': ['playbackProvide'],
        'entry': 'https://example.com/resmi/entry.json',
        'artifact': 'https://example.com/resmi/artifact.zip',
        'sha256': 'a' * 64,
        'entrySha256': 'b' * 64,
        'nsfw': false,
        'minAppVersion': '2.0.0',
      },
    ],
  });
}

void main() {
  test(
    'hub load memakai konteks segar + cache bersama, purge '
    'menghapus cache instance yang sama',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'hubui_cache_',
      );
      addTearDown(() => dir.delete(recursive: true));
      final now = DateTime.utc(2026, 12, 19, 6);
      final cache = HutatsuPluginIndexDeviceCache(
        directoryProvider: () async => dir,
        now: () => now,
      );
      var transportCalls = 0;
      var kids = false;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: Uri.parse(
            'https://assets.example.com/ext-index/plugins/index.json',
          ),
        ),
        transport: (url, headers) async {
          transportCalls++;
          return HutatsuPluginIndexHttpResponse(
            statusCode: 200,
            body: Stream.value(utf8.encode(_indexJson(now))),
          );
        },
        cacheRead: cache.read,
        cacheWrite: cache.write,
        cacheFloorRead: cache.floor,
        now: () => now,
      );
      final hub = HutatsuPluginIndexHub(
        fetcher: fetcher,
        cache: cache,
        contextProvider: () => HutatsuPluginGateContext(
          identityLoaded: true,
          isKids: kids,
          isIncognito: false,
          adultToggle18: false,
          currentAppVersion: '2.3.7',
        ),
      );

      final first = await hub.load();
      expect(first.isOk, isTrue);
      expect(first.source, HutatsuPluginIndexSource.primary);
      expect(transportCalls, 1);
      expect(await cache.read(), isNotNull);

      // Flip Kids: konteks segar memblokir sebelum transport
      // maupun cache disentuh.
      kids = true;
      final blocked = await hub.load();
      expect(
        blocked.status,
        HutatsuPluginIndexFetchStatus.gateBlocked,
      );
      expect(transportCalls, 1);

      await hub.purgeCache();
      expect(await cache.read(), isNull);
    },
  );

  test('tanpa contextProvider: fail-closed Kids', () async {
    final dir = await Directory.systemTemp.createTemp(
      'hubui_fc_',
    );
    addTearDown(() => dir.delete(recursive: true));
    final hub = HutatsuPluginIndexHub(
      cache: HutatsuPluginIndexDeviceCache(
        directoryProvider: () async => dir,
      ),
    );
    final result = await hub.load();
    expect(
      result.status,
      HutatsuPluginIndexFetchStatus.gateBlocked,
    );
  });

  test(
    'komunitas hub: loader/installer null sebelum '
    'terdaftar, sesudah registrasi katalog + pasang '
    'eksplisit lewat hub bersama',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'hubui_community_',
      );
      addTearDown(() => dir.delete(recursive: true));
      final hub = HutatsuPluginIndexHub(
        cache: HutatsuPluginIndexDeviceCache(
          directoryProvider: () async => dir,
        ),
        contextProvider: () => HutatsuPluginGateContext(
          identityLoaded: true,
          isKids: false,
          isIncognito: false,
          adultToggle18: false,
          currentAppVersion: '2.3.7',
        ),
      );
      // Belum ada sumber/fetcher: jujur belum terhubung.
      expect(hub.communityLoader, isNull);
      expect(hub.communityInstaller, isNull);

      final artifactBytes = utf8.encode(
        'artefak-hub-komunitas',
      );
      final entryBytes = utf8.encode(
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'id': 'komunitas.hub',
          'version': '1.0.0',
          'kind': 'extension',
          'runtime': 'declarative',
          'hooks': const ['catalogProvide'],
        }),
      );
      final entry = HutatsuCommunityHubEntry(
        candidate: HutatsuPluginCatalogCandidate(
          manifest: HutatsuPluginManifest(
            schemaVersion: 1,
            id: 'komunitas.hub',
            name: 'Komunitas Hub',
            version: '1.0.0',
            kind: HutatsuPluginKind.extension,
            capabilities: const [
              HutatsuPluginCapability.catalogProvide,
            ],
            entryUrl:
                'https://example.com/komunitas.hub/entry.json',
            artifactUrl:
                'https://example.com/komunitas.hub/a.zip',
            sha256: hutatsuPluginSha256Hex(artifactBytes),
            entrySha256: hutatsuPluginSha256Hex(artifactBytes),
            nsfw: false,
            minAppVersion: '2.0.0',
          ),
          source: HutatsuPluginSource.communityVerified,
          entrySha256Pin: hutatsuPluginSha256Hex(
            entryBytes,
          ),
        ),
        ecosystem: HutatsuCommunityEcosystem.cloudStream,
        signerStatus:
            HutatsuCommunitySignerStatus.consistent,
        signerFingerprint: 'AA:BB:CC',
        scanStatus: HutatsuCommunityScanStatus.passed,
        nsfwDeclaration:
            HutatsuCommunityNsfwDeclaration.declaredSafe,
      );
      var fetches = 0;
      expect(
        hub.registerCommunitySource(
          HutatsuCommunityEcosystem.cloudStream,
          () async => [entry],
        ),
        isTrue,
      );
      expect(hub.communityLoader, isNotNull);
      expect(hub.communityInstaller, isNull);
      expect(
        hub.registerCommunityBytesFetcher(
          (candidate) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: artifactBytes,
              entryBytes: entryBytes,
            );
          },
        ),
        isTrue,
      );
      expect(hub.communityInstaller, isNotNull);

      final entries = await hub.communityLoader!();
      expect(entries.map((e) => e.id), ['komunitas.hub']);
      expect(fetches, 0);
      final result = await hub.communityInstaller!(
        entry.candidate,
        HutatsuPluginInstallConfirmation
            .fromDisplayedCandidate(
              entry.candidate,
              unverifiedAcknowledged: true,
            ),
      );
      expect(result.isInstalled, isTrue);
      expect(result.startsDisabled, isTrue);
      expect(fetches, 1);
    },
  );
}
