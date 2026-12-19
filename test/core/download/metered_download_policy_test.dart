import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/download/metered_download_policy.dart';
import 'package:hutatsu/core/download/smart_download.dart'
    show DownloadOrigin, NetworkGateState;
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DownloadRecord video({
  DownloadStatus status = DownloadStatus.done,
  String? filePath = '/tmp/x.mp4',
  int bytesTotal = 100,
  DownloadOrigin origin = DownloadOrigin.manual,
  String? profileId,
  List<OfflineSubtitle> subtitles = const [],
}) => DownloadRecord(
  id: EntityId('v1'),
  sourceId: SourceId('s'),
  showId: ShowId('show'),
  showTitle: 'Show',
  showUrl: ShowUrl('https://example.invalid/show'),
  episodeId: EpisodeId('e1'),
  episodeUrl: EpisodeUrl('https://example.invalid/e1'),
  episodeTitle: 'E1',
  category: 'sub',
  quality: 'best',
  status: status,
  bytesTotal: bytesTotal,
  filePath: filePath,
  subtitles: subtitles,
  createdAt: 1,
  origin: origin,
  profileId: profileId == null ? null : ProfileId(profileId),
);

ChapterDownload chapter({
  ChapterDownloadStatus status = ChapterDownloadStatus.done,
  int pageCount = 2,
  int pagesDone = 2,
  List<String> pagePaths = const ['/tmp/1.jpg', '/tmp/2.jpg'],
  String? archivePath,
  int bytes = 50,
  DownloadOrigin origin = DownloadOrigin.manual,
  String? profileId,
}) => ChapterDownload(
  id: EntityId('c1'),
  sourceId: SourceId('s'),
  showId: ShowId('show'),
  showTitle: 'Show',
  chapterId: ChapterId('ch1'),
  chapterUrl: ChapterUrl('https://example.invalid/ch1'),
  chapterTitle: 'Ch 1',
  mode: ContentMode.manga,
  status: status,
  pageCount: pageCount,
  pagesDone: pagesDone,
  bytes: bytes,
  pagePaths: pagePaths,
  archivePath: archivePath,
  origin: origin,
  profileId: profileId == null ? null : ProfileId(profileId),
);

void main() {
  group('decideDownloadStart', () {
    test('unmetered always allows', () {
      for (final policy in MeteredPolicy.values) {
        for (final automatic in [true, false]) {
          expect(
            decideDownloadStart(
              policy: policy,
              network: DownloadNetwork.unmetered,
              automatic: automatic,
            ),
            DownloadStartVerdict.allow,
          );
        }
      }
    });

    test('automatic defers on metered/unknown unless policy allows', () {
      for (final network in [
        DownloadNetwork.metered,
        DownloadNetwork.unknown,
      ]) {
        expect(
          decideDownloadStart(
            policy: MeteredPolicy.warn,
            network: network,
            automatic: true,
          ),
          DownloadStartVerdict.deferWifi,
        );
        expect(
          decideDownloadStart(
            policy: MeteredPolicy.wifiOnly,
            network: network,
            automatic: true,
            explicitOverride: true,
          ),
          DownloadStartVerdict.deferWifi,
          reason: 'automatic work never overrides',
        );
        expect(
          decideDownloadStart(
            policy: MeteredPolicy.allow,
            network: network,
            automatic: true,
          ),
          DownloadStartVerdict.allow,
        );
      }
    });

    test('roaming defers automatic under every policy, warns manual', () {
      for (final policy in MeteredPolicy.values) {
        expect(
          decideDownloadStart(
            policy: policy,
            network: DownloadNetwork.roaming,
            automatic: true,
            explicitOverride: true,
          ),
          DownloadStartVerdict.deferWifi,
        );
        expect(
          decideDownloadStart(
            policy: policy,
            network: DownloadNetwork.roaming,
            automatic: false,
          ),
          DownloadStartVerdict.warn,
        );
        expect(
          decideDownloadStart(
            policy: policy,
            network: DownloadNetwork.roaming,
            automatic: false,
            explicitOverride: true,
          ),
          DownloadStartVerdict.allow,
        );
      }
    });

    test('manual metered follows policy, override wins', () {
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.warn,
          network: DownloadNetwork.metered,
          automatic: false,
        ),
        DownloadStartVerdict.warn,
      );
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.wifiOnly,
          network: DownloadNetwork.metered,
          automatic: false,
        ),
        DownloadStartVerdict.deferWifi,
      );
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.wifiOnly,
          network: DownloadNetwork.unknown,
          automatic: false,
          explicitOverride: true,
        ),
        DownloadStartVerdict.allow,
      );
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.allow,
          network: DownloadNetwork.metered,
          automatic: false,
        ),
        DownloadStartVerdict.allow,
      );
      // Unknown (no platform signal): warn proceeds, wifiOnly defers.
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.warn,
          network: DownloadNetwork.unknown,
          automatic: false,
        ),
        DownloadStartVerdict.allow,
      );
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.wifiOnly,
          network: DownloadNetwork.unknown,
          automatic: false,
        ),
        DownloadStartVerdict.deferWifi,
      );
    });

    test('offline defers automatic, warns manual', () {
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.allow,
          network: DownloadNetwork.offline,
          automatic: true,
        ),
        DownloadStartVerdict.deferOffline,
      );
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.allow,
          network: DownloadNetwork.offline,
          automatic: false,
        ),
        DownloadStartVerdict.warn,
      );
    });

    test('blocked gate beats everything, override included', () {
      expect(
        decideDownloadStart(
          policy: MeteredPolicy.allow,
          network: DownloadNetwork.unmetered,
          automatic: false,
          explicitOverride: true,
          gateBlocked: true,
        ),
        DownloadStartVerdict.blocked,
      );
    });
  });

  group('network facts', () {
    test('roaming outranks metered; missing facts stay unknown', () {
      expect(
        downloadNetworkFromFacts(
          satisfied: true,
          expensive: false,
          roaming: true,
        ),
        DownloadNetwork.roaming,
      );
      expect(
        downloadNetworkFromFacts(satisfied: true, expensive: null),
        DownloadNetwork.unknown,
      );
      expect(
        downloadNetworkFromFacts(satisfied: null, expensive: false),
        DownloadNetwork.unknown,
      );
      expect(
        downloadNetworkFromFacts(satisfied: false, expensive: false),
        DownloadNetwork.offline,
      );
      expect(
        downloadNetworkFromFacts(
          satisfied: true,
          expensive: false,
          constrained: true,
        ),
        DownloadNetwork.metered,
      );
      expect(
        downloadNetworkFromGate(NetworkGateState.wifi),
        DownloadNetwork.unmetered,
      );
      expect(MeteredPolicy.fromName('junk'), MeteredPolicy.warn);
      expect(MeteredPolicy.fromName(null), MeteredPolicy.warn);
    });
  });

  group('offline report', () {
    test('video ready requires done + verified file', () {
      expect(
        videoOfflineReport(video(), filePresent: true).readiness,
        OfflineReadiness.ready,
      );
      expect(
        videoOfflineReport(video(), filePresent: null).readiness,
        OfflineReadiness.unverified,
      );
      expect(
        videoOfflineReport(video(), filePresent: false).readiness,
        OfflineReadiness.missingFile,
      );
      expect(
        videoOfflineReport(video(filePath: null), filePresent: true)
            .readiness,
        OfflineReadiness.missingFile,
      );
      expect(
        videoOfflineReport(video(bytesTotal: 0), filePresent: true)
            .readiness,
        OfflineReadiness.readyUnknownSize,
      );
      expect(
        videoOfflineReport(
          video(status: DownloadStatus.paused),
          filePresent: true,
        ).readiness,
        OfflineReadiness.active,
      );
    });

    test('chapter ready requires complete payload', () {
      expect(
        chapterOfflineReport(chapter(), filePresent: true).readiness,
        OfflineReadiness.ready,
      );
      expect(
        chapterOfflineReport(chapter(pagesDone: 1), filePresent: true)
            .readiness,
        OfflineReadiness.partial,
      );
      expect(
        chapterOfflineReport(
          chapter(pagePaths: const [], archivePath: '/tmp/x.cbz'),
          filePresent: true,
        ).readiness,
        OfflineReadiness.ready,
      );
      expect(
        chapterOfflineReport(chapter(), filePresent: null).readiness,
        OfflineReadiness.unverified,
      );
    });

    test('profile report excludes other profiles smart, counts shared', () {
      final report = OfflineProfileReport.build(
        activeProfileId: 'p1',
        reports: [
          videoOfflineReport(
            video(origin: DownloadOrigin.smart, profileId: 'p1'),
            filePresent: true,
          ),
          videoOfflineReport(
            video(origin: DownloadOrigin.smart, profileId: 'p2'),
            filePresent: true,
          ),
          chapterOfflineReport(chapter(), filePresent: true),
          videoOfflineReport(video(bytesTotal: 0), filePresent: true),
        ],
      );
      expect(report.items.length, 3);
      expect(report.sharedManualCount, 2);
      expect(report.readyCount, 3);
      expect(report.readyKnownBytes, 150);
      expect(report.readyUnknownSizeCount, 1);
      expect(report.needsAttentionCount, 0);
    });

    test('blocked gate yields empty blocked report', () {
      final report = OfflineProfileReport.build(
        activeProfileId: 'p1',
        gateBlocked: true,
        reports: [videoOfflineReport(video(), filePresent: true)],
      );
      expect(report.blocked, isTrue);
      expect(report.items, isEmpty);
      expect(report.readyCount, 0);
    });
  });

  group('prefs', () {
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

    test('identity not loaded reads warn, never allow', () async {
      final p = DownloadPrefs(ownerId: () => '');
      await p.setMeteredPolicy(MeteredPolicy.allow);
      expect(p.meteredPolicy, MeteredPolicy.warn);
    });

    test('policy is owner+profile scoped and purgeable', () async {
      var owner = 'a';
      var profile = ProfileId('p1');
      final p = DownloadPrefs(
        ownerId: () => owner,
        currentProfileId: () => profile,
      );
      expect(p.meteredPolicy, MeteredPolicy.warn);
      await p.setMeteredPolicy(MeteredPolicy.allow);
      expect(p.meteredPolicy, MeteredPolicy.allow);
      profile = ProfileId('p2');
      expect(p.meteredPolicy, MeteredPolicy.warn);
      profile = ProfileId('p1');
      owner = 'b';
      expect(p.meteredPolicy, MeteredPolicy.warn);
      owner = 'a';
      await p.clearMeteredPolicy();
      expect(p.meteredPolicy, MeteredPolicy.warn);
    });
  });
}
