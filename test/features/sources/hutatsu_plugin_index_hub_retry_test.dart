import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_artifact.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_cache.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_retry.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub_screen.dart';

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

class _FakeTimer {
  _FakeTimer(this.delay, this.fire);
  final Duration delay;
  final void Function() fire;
  bool cancelled = false;
}

class _HubHarness {
  _HubHarness({
    required this.transport,
    required Directory dir,
  }) {
    final cache = HutatsuPluginIndexDeviceCache(
      directoryProvider: () async => dir,
      now: () => now,
    );
    final fetcher = HutatsuPluginIndexFetcher(
      config: HutatsuPluginIndexFetchConfig(
        primaryUrl: Uri.parse(
          'https://assets.example.com/ext-index/plugins/index.json',
        ),
      ),
      transport: transport,
      cacheRead: cache.read,
      cacheWrite: cache.write,
      cacheFloorRead: cache.floor,
      now: () => now,
    );
    hub = HutatsuPluginIndexHub(
      fetcher: fetcher,
      cache: cache,
      contextProvider: () => HutatsuPluginGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isIncognito: isIncognito,
        adultToggle18: false,
        currentAppVersion: '2.3.7',
      ),
      now: () => now,
      retryTimerFactory: (delay, fire) {
        final timer = _FakeTimer(delay, fire);
        timers.add(timer);
        return HutatsuPluginIndexRetryTimer(
          () => timer.cancelled = true,
        );
      },
    );
  }

  final HutatsuPluginIndexTransport transport;
  late final HutatsuPluginIndexHub hub;
  final List<_FakeTimer> timers = [];
  DateTime now = DateTime.utc(2026, 12, 19, 8);
  bool identityLoaded = true;
  bool isKids = false;
  bool isIncognito = false;

  Future<void> fireLast() async {
    timers.last.fire();
    // Retry menyentuh cache file nyata: tunggu fase
    // running selesai, bukan jumlah microtask tetap.
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(
        const Duration(milliseconds: 10),
      );
      if (hub.retryState.phase !=
          HutatsuPluginIndexRetryPhase.running) {
        break;
      }
    }
  }
}

void main() {
  test(
    'hub: 429 menjadwalkan retry, muat manual selama '
    'cooldown tidak menghantam jaringan, retry latar '
    'menyajikan index segar',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'hub_retry_',
      );
      addTearDown(() => dir.delete(recursive: true));
      var calls = 0;
      late _HubHarness h;
      h = _HubHarness(
        dir: dir,
        transport: (url, headers) async {
          calls++;
          if (calls == 1) {
            return HutatsuPluginIndexHttpResponse(
              statusCode: 429,
              headers: const {'retry-after': '1800'},
              body: const Stream.empty(),
            );
          }
          return HutatsuPluginIndexHttpResponse(
            statusCode: 200,
            body: Stream.value(
              utf8.encode(_indexJson(h.now)),
            ),
          );
        },
      );
      addTearDown(h.hub.dispose);

      final first = await h.hub.load();
      expect(
        first.status,
        HutatsuPluginIndexFetchStatus.rateLimited,
      );
      expect(
        first.retryAt,
        h.now.add(const Duration(minutes: 30)),
      );
      expect(
        h.hub.retryState.phase,
        HutatsuPluginIndexRetryPhase.scheduled,
      );
      expect(h.timers.single.delay,
          const Duration(minutes: 30));

      // Membuka ulang layar selama cooldown: hasil jujur
      // yang sama, nol fetch baru.
      final second = await h.hub.load();
      expect(
        second.status,
        HutatsuPluginIndexFetchStatus.rateLimited,
      );
      expect(calls, 1);

      final results = <HutatsuPluginIndexFetchResult>[];
      final sub = h.hub.retryResults.listen(results.add);
      addTearDown(sub.cancel);
      h.now = h.now.add(const Duration(minutes: 30));
      await h.fireLast();
      expect(calls, 2);
      expect(results.single.isOk, isTrue);
      expect(
        results.single.source,
        HutatsuPluginIndexSource.primary,
      );
      expect(
        h.hub.retryState.phase,
        HutatsuPluginIndexRetryPhase.idle,
      );
    },
  );

  test(
    'hub: flip Kids sebelum timer menyala = nol fetch '
    'retry; sesudah gate terbuka muat manual melanjutkan',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'hub_retry_kids_',
      );
      addTearDown(() => dir.delete(recursive: true));
      var calls = 0;
      late _HubHarness h;
      h = _HubHarness(
        dir: dir,
        transport: (url, headers) async {
          calls++;
          if (calls == 1) {
            return HutatsuPluginIndexHttpResponse(
              statusCode: 429,
              headers: const {'retry-after': '60'},
              body: const Stream.empty(),
            );
          }
          return HutatsuPluginIndexHttpResponse(
            statusCode: 200,
            body: Stream.value(
              utf8.encode(_indexJson(h.now)),
            ),
          );
        },
      );
      addTearDown(h.hub.dispose);

      await h.hub.load();
      expect(calls, 1);
      h.isKids = true;
      h.now = h.now.add(const Duration(minutes: 1));
      await h.fireLast();
      // Gate segar saat timer menyala: jaringan tidak
      // disentuh untuk profil Kids.
      expect(calls, 1);
      expect(
        h.hub.retryState.phase,
        HutatsuPluginIndexRetryPhase.gateBlocked,
      );
      final blocked = await h.hub.load();
      expect(
        blocked.status,
        HutatsuPluginIndexFetchStatus.gateBlocked,
      );
      expect(calls, 1);

      h.isKids = false;
      final resumed = await h.hub.load();
      expect(resumed.isOk, isTrue);
      expect(calls, 2);
    },
  );

  test(
    'hub: purge membatalkan timer, cooldown tetap '
    'ditegakkan tanpa index profil lama, retry '
    'dipersenjatai ulang',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'hub_retry_purge_',
      );
      addTearDown(() => dir.delete(recursive: true));
      var calls = 0;
      late _HubHarness h;
      h = _HubHarness(
        dir: dir,
        transport: (url, headers) async {
          calls++;
          if (calls == 1) {
            return HutatsuPluginIndexHttpResponse(
              statusCode: 429,
              headers: const {'retry-after': '300'},
              body: const Stream.empty(),
            );
          }
          return HutatsuPluginIndexHttpResponse(
            statusCode: 200,
            body: Stream.value(
              utf8.encode(_indexJson(h.now)),
            ),
          );
        },
      );
      addTearDown(h.hub.dispose);

      await h.hub.load();
      expect(calls, 1);
      await h.hub.purgeCache();
      expect(h.timers.single.cancelled, isTrue);

      final cooldown = await h.hub.load();
      expect(
        cooldown.status,
        HutatsuPluginIndexFetchStatus.rateLimited,
      );
      expect(cooldown.index, isNull);
      expect(calls, 1);
      // Timer dipersenjatai ulang untuk sisa cooldown.
      expect(h.timers.length, 2);
      expect(
        h.timers.last.delay,
        const Duration(minutes: 5),
      );

      h.now = h.now.add(const Duration(minutes: 5));
      await h.fireLast();
      expect(calls, 2);
      expect(
        h.hub.retryState.phase,
        HutatsuPluginIndexRetryPhase.idle,
      );
    },
  );

  testWidgets(
    'layar hub: status 429 jujur lalu hasil retry latar '
    'memperbarui daftar tanpa muat manual',
    (tester) async {
      final retryResults =
          StreamController<HutatsuPluginIndexFetchResult>();
      addTearDown(retryResults.close);
      final now = DateTime.utc(2026, 12, 19, 8);
      await tester.pumpWidget(
        MaterialApp(
          home: HutatsuPluginIndexHubScreen(
            loader: () async => HutatsuPluginIndexFetchResult(
              status:
                  HutatsuPluginIndexFetchStatus.rateLimited,
              retryAt: now.add(const Duration(minutes: 30)),
            ),
            retryResults: retryResults.stream,
            contextProvider: () => HutatsuPluginGateContext(
              identityLoaded: true,
              isKids: false,
              isIncognito: false,
              adultToggle18: false,
              currentAppVersion: '2.3.7',
            ),
            now: () => now,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('membatasi permintaan'),
        findsOneWidget,
      );
      expect(find.text('Resmi Satu'), findsNothing);

      retryResults.add(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
          source: HutatsuPluginIndexSource.primary,
          index: HutatsuPluginIndex(
            generatedAt: now,
            plugins: [
              HutatsuPluginManifest(
                schemaVersion: 1,
                id: 'resmi.satu',
                name: 'Resmi Satu',
                version: '1.0.0',
                kind: HutatsuPluginKind.player,
                capabilities: const [
                  HutatsuPluginCapability.playbackProvide,
                ],
                entryUrl:
                    'https://example.com/resmi/entry.json',
                artifactUrl:
                    'https://example.com/resmi/artifact.zip',
                sha256: hutatsuPluginSha256Hex(
                  utf8.encode('resmi.satu-artefak'),
                ),
                entrySha256: hutatsuPluginSha256Hex(
                  utf8.encode('resmi.satu-entry'),
                ),
                nsfw: false,
                minAppVersion: '2.0.0',
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(
        find.textContaining('membatasi permintaan'),
        findsNothing,
      );
    },
  );
}
