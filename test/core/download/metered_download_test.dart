import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/download/metered_download.dart';
import 'package:hutatsu/core/download/smart_download.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/offline/offline_e2e.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

OfflineScope scope({
  String owner = 'owner-a',
  String profile = 'p1',
  bool kids = false,
  bool incognito = false,
  bool known = true,
}) => OfflineScope(
  ownerKey: owner,
  profileId: profile,
  isKids: kids,
  incognito: incognito,
  identityKnown: known,
);

class FakeGate implements NetworkGate {
  FakeGate(this.value);
  NetworkGateState value;
  @override
  Future<NetworkGateState> state() async => value;
}

void main() {
  group('MeteredDownloadPolicy', () {
    MeteredDecision decide({
      OfflineScope? s,
      NetworkGateState network = NetworkGateState.metered,
      MeteredDownloadPrefs prefs = const MeteredDownloadPrefs(),
      int? estimatedBytes,
      int used = 0,
      bool override = false,
    }) => MeteredDownloadPolicy.decide(
      scope: s ?? scope(),
      network: network,
      prefs: prefs,
      estimatedBytes: estimatedBytes,
      meteredBytesUsedThisConnection: used,
      explicitOverride: override,
    );

    test('wifi allows, metered defers by default, override allows', () {
      expect(
        decide(network: NetworkGateState.wifi).reason,
        MeteredDecisionReason.allowedUnmetered,
      );
      expect(decide().reason, MeteredDecisionReason.deferredMetered);
      expect(
        decide(override: true).reason,
        MeteredDecisionReason.allowedExplicitOverride,
      );
    });

    test('no network defers even with override', () {
      expect(
        decide(network: NetworkGateState.none, override: true).reason,
        MeteredDecisionReason.deferredNoNetwork,
      );
    });

    test('unknown network allowed but labeled, strict holds', () {
      expect(
        decide(network: NetworkGateState.unknown).reason,
        MeteredDecisionReason.allowedUnknownNetwork,
      );
      expect(
        decide(
          network: NetworkGateState.unknown,
          prefs: const MeteredDownloadPrefs(holdOnUnknown: true),
        ).reason,
        MeteredDecisionReason.deferredUnknownNetwork,
      );
    });

    test('capped mode: unknown size defers, cap is cumulative', () {
      const prefs = MeteredDownloadPrefs(
        mode: MeteredDownloadMode.cappedMetered,
        meteredCapBytes: 1000,
      );
      expect(
        decide(prefs: prefs).reason,
        MeteredDecisionReason.deferredUnknownSize,
      );
      expect(
        decide(prefs: prefs, estimatedBytes: 600).reason,
        MeteredDecisionReason.allowedMeteredCap,
      );
      expect(
        decide(prefs: prefs, estimatedBytes: 600, used: 500).reason,
        MeteredDecisionReason.deferredOverCap,
      );
      expect(
        decide(prefs: prefs, estimatedBytes: 1000).allowed,
        isTrue,
      );
    });

    test('allowMetered mode allows metered', () {
      expect(
        decide(
          prefs: const MeteredDownloadPrefs(
            mode: MeteredDownloadMode.allowMetered,
          ),
        ).reason,
        MeteredDecisionReason.allowedMeteredMode,
      );
    });

    test('identity unknown fail-closed even on wifi', () {
      expect(
        decide(s: scope(known: false), network: NetworkGateState.wifi)
            .reason,
        MeteredDecisionReason.deferredIdentityUnknown,
      );
      expect(
        decide(s: scope(owner: ''), network: NetworkGateState.wifi)
            .allowed,
        isFalse,
      );
    });

    test('no age gate: kids scope downloads and overrides freely', () {
      // Gate umur dihapus total (owner 20 Des 2026): scope Kids
      // tidak lagi memblokir unduhan apa pun dan override
      // metered berlaku seperti profil lain.
      expect(
        decide(s: scope(kids: true), network: NetworkGateState.wifi)
            .allowed,
        isTrue,
      );
      expect(
        decide(s: scope(kids: true), override: true).reason,
        MeteredDecisionReason.allowedExplicitOverride,
      );
      expect(decide(s: scope(kids: true)).blocked, isFalse);
    });
  });

  group('MeteredDownloadGuard', () {
    late FakeGate gate;
    late InMemoryOfflineKvStore store;
    late OfflineScope current;
    late MeteredDownloadGuard guard;
    late List<Set<String>> resumedCalls;

    setUp(() {
      gate = FakeGate(NetworkGateState.metered);
      store = InMemoryOfflineKvStore();
      current = scope();
      resumedCalls = [];
      guard = MeteredDownloadGuard(
        networkGate: gate,
        scope: () => current,
        prefs: () => const MeteredDownloadPrefs(),
        store: store,
        watchInterval: Duration.zero,
      );
      guard.registerResumer(DeferredDownloadKind.video, (hashes) async {
        resumedCalls.add(hashes);
        return hashes;
      });
    });
    tearDown(() => guard.dispose());

    test('defer persists hash only, wifi resumes automatically',
        () async {
      const recordId = 'src|https://example.invalid/ep?token=secret';
      await guard.defer(
        recordId: recordId,
        kind: DeferredDownloadKind.video,
      );
      final raw = await store.readAll('metered:${current.scopeKey}');
      expect(raw.length, 1);
      expect(raw.values.single, isNot(contains('example.invalid')));
      expect(raw.values.single, isNot(contains('secret')));
      expect(raw.keys.single, isNot(contains('example')));
      // Still metered: no resume.
      expect(await guard.checkNow(), 0);
      expect(resumedCalls, isEmpty);
      gate.value = NetworkGateState.wifi;
      expect(await guard.checkNow(), 1);
      expect(
        resumedCalls.single,
        {DeferredDownload.hashOf(recordId)},
      );
      expect(await guard.deferredForCurrentScope(), isEmpty);
    });

    test('other profile entries never resume under wrong scope',
        () async {
      await guard.defer(
        recordId: 'a',
        kind: DeferredDownloadKind.video,
      );
      current = scope(profile: 'p2');
      gate.value = NetworkGateState.wifi;
      expect(await guard.checkNow(), 0);
      expect(resumedCalls, isEmpty);
      current = scope();
      expect(await guard.checkNow(), 1);
    });

    test('incognito defer is session-only, purge removes it',
        () async {
      current = scope(incognito: true);
      await guard.defer(
        recordId: 'x',
        kind: DeferredDownloadKind.chapter,
      );
      expect(
        await store.readAll('metered:${current.scopeKey}'),
        isEmpty,
      );
      expect((await guard.deferredForCurrentScope()).length, 1);
      expect(await guard.purgeScope(current), 1);
      expect(await guard.deferredForCurrentScope(), isEmpty);
    });

    test('purge per profile leaves other profile intact', () async {
      await guard.defer(
        recordId: 'a',
        kind: DeferredDownloadKind.video,
      );
      final other = scope(profile: 'p2');
      current = other;
      await guard.defer(
        recordId: 'b',
        kind: DeferredDownloadKind.video,
      );
      expect(await guard.purgeScope(other), 1);
      current = scope();
      expect((await guard.deferredForCurrentScope()).length, 1);
    });

    test('identity unknown defer and report are fail-closed',
        () async {
      current = scope(known: false);
      await guard.defer(
        recordId: 'a',
        kind: DeferredDownloadKind.video,
      );
      expect(await guard.deferredForCurrentScope(), isEmpty);
      expect(
        await store.readAll('metered:${current.scopeKey}'),
        isEmpty,
      );
    });

    test('capped resume respects cumulative cap across queue',
        () async {
      final capped = MeteredDownloadGuard(
        networkGate: gate,
        scope: () => current,
        prefs: () => const MeteredDownloadPrefs(
          mode: MeteredDownloadMode.cappedMetered,
          meteredCapBytes: 1000,
        ),
        store: store,
        watchInterval: Duration.zero,
      );
      addTearDown(capped.dispose);
      capped.registerResumer(DeferredDownloadKind.video, (h) async => h);
      await capped.defer(
        recordId: 'a',
        kind: DeferredDownloadKind.video,
        estimatedBytes: 600,
      );
      await capped.defer(
        recordId: 'b',
        kind: DeferredDownloadKind.video,
        estimatedBytes: 600,
      );
      // Metered: only first fits the per-connection cap.
      expect(await capped.checkNow(), 1);
      expect((await capped.deferredForCurrentScope()).length, 1);
      gate.value = NetworkGateState.wifi;
      expect(await capped.checkNow(), 1);
    });
  });

  group('offline readiness report', () {
    test('honest counts: missing, unknown size, deferred separate',
        () {
      final report = buildOfflineReadinessReport(
        scope: scope(),
        items: const [
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.ready,
            bytes: 500,
          ),
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.ready,
          ),
          OfflineReadyItem(
            kind: OfflineReadyKind.chapter,
            status: OfflineReadyStatus.missingFile,
          ),
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.deferred,
          ),
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.ready,
            bytes: 999,
            profileId: 'other',
          ),
        ],
      );
      expect(report.readyCount, 2);
      expect(report.readyBytesKnown, 500);
      expect(report.readyUnknownSizeCount, 1);
      expect(report.missingFileCount, 1);
      expect(report.deferredCount, 1);
      expect(
        report.notes,
        containsAll([
          OfflineReadinessNote.unknownSizes,
          OfflineReadinessNote.missingFiles,
          OfflineReadinessNote.deferredWaiting,
        ]),
      );
    });

    test('identity unknown leaks no counts; no age gate in report', () {
      final unknown = buildOfflineReadinessReport(
        scope: scope(known: false),
        items: const [
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.ready,
            bytes: 1,
          ),
        ],
      );
      expect(unknown.readyCount, 0);
      expect(unknown.notes, [OfflineReadinessNote.identityUnknown]);

      final kids = buildOfflineReadinessReport(
        scope: scope(kids: true),
        items: const [
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.ready,
            isAdult: true,
          ),
          OfflineReadyItem(
            kind: OfflineReadyKind.video,
            status: OfflineReadyStatus.ready,
            isAdult: false,
          ),
        ],
      );
      expect(kids.readyCount, 2);
    });

    test('adapters: done without file is missing, deferred flagged',
        () {
      final done = DownloadRecord(
        id: const EntityId('v1'),
        sourceId: const SourceId('s'),
        showId: const ShowId('sh'),
        showTitle: 'T',
        showUrl: const ShowUrl('u'),
        episodeId: const EpisodeId('e'),
        episodeUrl: const EpisodeUrl('u'),
        episodeTitle: 'E',
        category: 'sub',
        quality: '720p',
        status: DownloadStatus.done,
        bytesTotal: 123,
        createdAt: 1,
      );
      final deferred = done.copyWith(
        status: DownloadStatus.queued,
        deferredMetered: true,
      );
      final items = videoOfflineItems(
        [done, deferred],
        presentIds: const {},
      );
      expect(items[0].status, OfflineReadyStatus.missingFile);
      expect(items[1].status, OfflineReadyStatus.deferred);
      final present = videoOfflineItems(
        [done],
        presentIds: const {'v1'},
      );
      expect(present.single.status, OfflineReadyStatus.ready);
      expect(present.single.bytes, 123);

      final chapter = ChapterDownload(
        id: const EntityId('c1'),
        sourceId: const SourceId('s'),
        showId: const ShowId('sh'),
        showTitle: 'T',
        chapterId: const ChapterId('ch'),
        chapterUrl: const ChapterUrl('u'),
        chapterTitle: 'C',
        mode: ContentMode.manga,
        status: ChapterDownloadStatus.done,
        bytes: 42,
      );
      expect(
        chapterOfflineItems([chapter]).single.status,
        OfflineReadyStatus.missingFile,
      );
      final withFile = chapter.copyWith(archivePath: '/x.cbz');
      expect(
        chapterOfflineItems([withFile]).single.status,
        OfflineReadyStatus.ready,
      );
      // deferredMetered survives chapter JSON round-trip.
      final roundTrip = ChapterDownload.fromJson(
        chapter.copyWith(deferredMetered: true).toJson(),
      );
      expect(roundTrip?.deferredMetered, isTrue);
      final videoRoundTrip = DownloadRecord.fromMap(
        deferred.toMap(),
      );
      expect(videoRoundTrip.deferredMetered, isTrue);
    });
  });

  group('DownloadPrefs metered', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp();
      Hive.init(dir.path);
      await Hive.openBox(DownloadPrefs.boxName);
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('owner+profile scoped, identity unknown reads safe default',
        () async {
      var owner = 'owner-a';
      var profile = const ProfileId('p1');
      final prefs = DownloadPrefs(
        currentProfileId: () => profile,
        ownerId: () => owner,
      );
      expect(prefs.metered.mode, MeteredDownloadMode.wifiOnly);
      expect(
        await prefs.setMetered(
          const MeteredDownloadPrefs(
            mode: MeteredDownloadMode.cappedMetered,
            meteredCapBytes: 2048,
            holdOnUnknown: true,
          ),
        ),
        isTrue,
      );
      expect(prefs.metered.mode, MeteredDownloadMode.cappedMetered);
      expect(prefs.metered.meteredCapBytes, 2048);
      // Other profile and other owner do not inherit.
      profile = const ProfileId('p2');
      expect(prefs.metered.mode, MeteredDownloadMode.wifiOnly);
      profile = const ProfileId('p1');
      owner = 'owner-b';
      expect(prefs.metered.mode, MeteredDownloadMode.wifiOnly);
      // Identity unknown: safe default, writes refused.
      owner = '';
      expect(prefs.metered.mode, MeteredDownloadMode.wifiOnly);
      expect(
        await prefs.setMetered(
          const MeteredDownloadPrefs(
            mode: MeteredDownloadMode.allowMetered,
          ),
        ),
        isFalse,
      );
    });
  });
}
