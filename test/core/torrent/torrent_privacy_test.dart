// Ronde 58: per-profile P2P privacy consent gate. Without
// consent, streaming and download entry points throw before
// any native call — zero peer/tracker/DHT contact. The method
// channels are mocked; no torrent or magnet is real.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/torrent/torrent_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _magnet =
    'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  var profile = 'a';
  final calls = <MethodCall>[];
  var persistedIds = <String>[];

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('torrent_privacy');
    Hive.init(tempDir.path);
    await TorrentPrivacy.init();
    await ProfileSources.init();
    await DownloadManager.init();
    await DownloadPrefs.init();
    await TorrentPrefs.init();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    profile = 'a';
    calls.clear();
    persistedIds = [];
    await Hive.box<Map>(DownloadManager.boxName).clear();
    await Hive.box<dynamic>(TorrentPrivacy.boxName).clear();
    await Hive.box<dynamic>(ProfileSources.boxName).clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'com.spyou.watch_app/torrent',
      'com.spyou.watch_app/torrent_download',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        calls.add(call);
        if (call.method == 'startStream') {
          return {'id': 't1', 'localUrl': 'http://127.0.0.1:9/stream'};
        }
        if (call.method == 'resumePersisted') return persistedIds;
        return null;
      });
    }
  });

  TorrentPrivacy privacy() => TorrentPrivacy(profileId: () => profile);

  test('default is no consent; stream throws, zero native calls', () async {
    final service = TorrentService(privacy: privacy());
    expect(privacy().consented, isFalse);
    await expectLater(
      service.startStream(const ResourceUri(_magnet)),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
    expect(calls, isEmpty);
  });

  test('download enqueue throws without consent, zero native calls',
      () async {
    final downloads = TorrentDownloadService(privacy: privacy());
    await expectLater(
      downloads.enqueue(
        const EntityId('d1'),
        const ResourceUri(_magnet),
        allowMobileData: false,
        episode: 7,
      ),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
    expect(calls, isEmpty);
  });

  test('consent is per profile and forwards episode/fileIndex', () async {
    await privacy().setConsented(true);
    final service = TorrentService(privacy: privacy());
    final started = await service.startStream(
      const ResourceUri(_magnet),
      fileIndex: 3,
      episode: 7,
    );
    expect(started.localUrl.toString(), contains('127.0.0.1'));
    final start = calls.singleWhere((c) => c.method == 'startStream');
    expect((start.arguments as Map)['fileIndex'], 3);
    expect((start.arguments as Map)['episode'], 7);

    // Another profile has not consented: blocked again.
    profile = 'b';
    expect(privacy().consented, isFalse);
    await expectLater(
      service.startStream(const ResourceUri(_magnet)),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );

    // Revoking stops consent immediately.
    profile = 'a';
    await privacy().setConsented(false);
    await expectLater(
      service.startStream(const ResourceUri(_magnet)),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
  });

  test('clearCache reaches native clear', () async {
    final service = TorrentService(privacy: privacy());
    await service.clearCache();
    expect(calls.map((c) => c.method), contains('clearCache'));
  });

  // ── Ronde 58 review HIGH 1/2 regressions ─────────────────────

  test('resume throws without consent, zero native calls', () async {
    final downloads = TorrentDownloadService(privacy: privacy());
    await expectLater(
      downloads.resume(const EntityId('d1')),
      throwsA(isA<TorrentPrivacyConsentRequired>()),
    );
    expect(calls, isEmpty);
  });

  test('resume with consent forwards the profile id', () async {
    await privacy().setConsented(true);
    final downloads = TorrentDownloadService(privacy: privacy());
    await downloads.resume(const EntityId('d1'));
    final call = calls.singleWhere((c) => c.method == 'resume');
    expect((call.arguments as Map)['profileId'], 'a');
  });

  test('boot resume without consent makes zero native calls', () async {
    final downloads = TorrentDownloadService(privacy: privacy());
    expect(await downloads.resumePersisted(), isEmpty);
    expect(calls, isEmpty);
  });

  test('boot resume with consent returns native running ids', () async {
    await privacy().setConsented(true);
    persistedIds = ['d1', 'd2'];
    final downloads = TorrentDownloadService(privacy: privacy());
    expect(await downloads.resumePersisted(), [
      const EntityId('d1'),
      const EntityId('d2'),
    ]);
    final call = calls.singleWhere((c) => c.method == 'resumePersisted');
    expect((call.arguments as Map)['profileId'], 'a');
  });

  test('pauseAll forwards the revoke/profile reason', () async {
    final downloads = TorrentDownloadService(privacy: privacy());
    await downloads.pauseAll(reason: 'revoke');
    await downloads.pauseAll(reason: 'profile');
    final reasons = [
      for (final c in calls.where((c) => c.method == 'pauseAll'))
        (c.arguments as Map)['reason'],
    ];
    expect(reasons, ['revoke', 'profile']);
  });

  DownloadManager manager() => DownloadManager(
    _EmptyCatalogue(),
    torrentSvc: TorrentDownloadService(privacy: privacy()),
  );

  Future<void> enqueueTorrent(DownloadManager mgr, String episodeId) =>
      mgr.enqueueSource(
        sourceId: const SourceId('hayase:test/ext'),
        showId: const ShowId('show1'),
        showTitle: 'Fixture Series',
        showUrl: const ShowUrl('https://example.test/show'),
        category: 'sub',
        episode: Episode(
          id: EntityId(episodeId),
          title: 'Episode 1',
          number: 1,
          url: const WebUrl('https://example.test/ep1'),
        ),
        source: const VideoSource(
          url: WebUrl(_magnet),
          container: SourceContainer.torrent,
        ),
        qualityLabel: '1080p',
        nowMs: 1,
      );

  test(
    'production wiring: manager download without consent never '
    'reaches native (HIGH 1)',
    () async {
      final mgr = manager();
      // The manager holds the gated service instance it was given.
      expect(mgr.torrentSvcForTest.privacyForTest.profileId, 'a');
      await enqueueTorrent(mgr, 'ep1');
      expect(
        calls.where((c) => c.method == 'enqueue'),
        isEmpty,
        reason: 'no native enqueue without consent',
      );
      final rec = mgr.all.single;
      expect(rec.status, DownloadStatus.failed);
      expect(rec.error, contains('Peer-to-peer is off'));
    },
  );

  test('injector passes the gated singleton to DownloadManager', () {
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    expect(
      injector.contains('torrentSvc: sl<TorrentDownloadService>()'),
      isTrue,
      reason: 'DownloadManager must receive the gated singleton',
    );
    // Revoking consent in Settings stops downloads too, and
    // profile switches park/resume through the manager.
    final settings = File(
      'lib/features/settings/torrent_settings_screen.dart',
    ).readAsStringSync();
    expect(settings.contains("pauseAllTorrents("), isTrue);
    expect(settings.contains("reason: 'revoke'"), isTrue);
    expect(
      injector.contains('onProfileContextChanged'),
      isTrue,
      reason: 'profile switch must park the previous profile downloads',
    );
    expect(
      injector.contains('resumePersistedTorrents'),
      isTrue,
      reason: 'boot resume must go through the Dart consent gate',
    );
    // Consent is keyed by the ACTUAL profile id, never the
    // source bucket (re-review HIGH 1): a profile reading the
    // primary's sources must not inherit its consent.
    expect(
      injector.contains('sl<ViewerProfileStore>().dataProfileId'),
      isTrue,
      reason: 'TorrentPrivacy must read the actual profile id',
    );
    expect(
      injector.contains("sl<ProfileSources>().effective()"),
      isFalse,
      reason: 'consent must not use the effective() source bucket',
    );
    // Profile switch stops the torrent stream too (MEDIUM 4),
    // and flipping usesPrimary bumps the profile context.
    expect(
      injector.contains('sl<TorrentService>().clearCache()'),
      isTrue,
      reason: 'profile context change must stop torrent streaming',
    );
    expect(
      injector.contains('onContextChanged:'),
      isTrue,
      reason: 'setUsesPrimary flip must bump contextRevision',
    );
    // No ungated construction anywhere in production code.
    for (final entity in Directory(
      'lib',
    ).listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      expect(
        source.contains('TorrentDownloadService()'),
        isFalse,
        reason: '${entity.path} constructs an ungated download service',
      );
      expect(
        source.contains('TorrentService()'),
        isFalse,
        reason: '${entity.path} constructs an ungated stream service',
      );
    }
  });

  test('manager resume after revoke stays paused, zero native', () async {
    await privacy().setConsented(true);
    final mgr = manager();
    await enqueueTorrent(mgr, 'ep1');
    expect(mgr.all.single.status, DownloadStatus.downloading);
    calls.clear();
    await privacy().setConsented(false);
    await mgr.resume(mgr.all.single);
    expect(calls.where((c) => c.method == 'resume'), isEmpty);
    expect(mgr.all.single.status, DownloadStatus.paused);
    expect(mgr.all.single.error, contains('Peer-to-peer is off'));
  });

  test('pauseAllTorrents stops records and calls native pauseAll', () async {
    await privacy().setConsented(true);
    final mgr = manager();
    await enqueueTorrent(mgr, 'ep1');
    calls.clear();
    await mgr.pauseAllTorrents(reason: 'revoke');
    expect(calls.map((c) => c.method), contains('pauseAll'));
    expect(mgr.all.single.status, DownloadStatus.paused);
  });

  test(
    'boot reconcile: only native-resumed downloads stay downloading',
    () async {
      await privacy().setConsented(true);
      final mgr = manager();
      await enqueueTorrent(mgr, 'ep1');
      await enqueueTorrent(mgr, 'ep2');
      final ids = mgr.all.map((r) => r.id).toList();
      persistedIds = [ids.first];
      await mgr.resumePersistedTorrents();
      final byId = {for (final r in mgr.all) r.id: r};
      expect(byId[ids.first]!.status, DownloadStatus.downloading);
      expect(byId[ids.last]!.status, DownloadStatus.paused);
    },
  );

  test('boot reconcile without consent parks everything, no native',
      () async {
    await privacy().setConsented(true);
    final mgr = manager();
    await enqueueTorrent(mgr, 'ep1');
    await privacy().setConsented(false);
    calls.clear();
    await mgr.resumePersistedTorrents();
    expect(calls, isEmpty);
    expect(mgr.all.single.status, DownloadStatus.paused);
  });

  // ── Ronde 58 re-review HIGH 1: actual profile, not bucket ──

  test(
    'new/kids/guest profile does not inherit primary consent '
    'through the usesPrimary bucket',
    () async {
      var active = 'default';
      final sources = ProfileSources(activeProfileId: () => active);
      // Production wiring shape: privacy reads the actual id.
      final gated = TorrentPrivacy(profileId: () => active);
      await gated.setConsented(true);
      expect(gated.consented, isTrue);

      // A brand-new profile defaults to usesPrimary, so its
      // source bucket IS the primary's — consent must not be.
      active = 'kids1';
      expect(sources.effective(), 'default');
      expect(sources.usesPrimary(const ProfileId('kids1')), isTrue);
      expect(gated.consented, isFalse);
      expect(gated.profileId, 'kids1');
      final downloads = TorrentDownloadService(privacy: gated);
      await expectLater(
        downloads.enqueue(
          const EntityId('d1'),
          const ResourceUri(_magnet),
          allowMobileData: false,
        ),
        throwsA(isA<TorrentPrivacyConsentRequired>()),
      );
      // Boot/profile-return resume under kids revives nothing
      // and makes zero native calls: the primary's downloads
      // stay parked under their own profile tag.
      expect(await downloads.resumePersisted(), isEmpty);
      expect(calls, isEmpty);

      // Guest likewise has its own consent, not the primary's.
      active = kGuestProfileId;
      expect(sources.effective(), 'default');
      expect(gated.consented, isFalse);

      // Back on the primary, consent and resume work again and
      // are tagged with the primary's own id.
      active = 'default';
      expect(gated.consented, isTrue);
      persistedIds = ['d1'];
      expect(await downloads.resumePersisted(), [const EntityId('d1')]);
      final call = calls.singleWhere((c) => c.method == 'resumePersisted');
      expect((call.arguments as Map)['profileId'], 'default');
    },
  );

  test('setUsesPrimary flip bumps context only for the active profile',
      () async {
    var active = 'p2';
    var bumps = 0;
    final sources = ProfileSources(
      activeProfileId: () => active,
      onContextChanged: () => bumps++,
    );
    await sources.setUsesPrimary(const ProfileId('p2'), false);
    expect(bumps, 1, reason: 'active profile bucket flip is a context change');
    await sources.setUsesPrimary(const ProfileId('p2'), false);
    expect(bumps, 1, reason: 'no flip, no bump');
    await sources.setUsesPrimary(const ProfileId('p3'), false);
    expect(bumps, 1, reason: 'another profile flip must not park active');
    await sources.setUsesPrimary(const ProfileId('p2'), true);
    expect(bumps, 2);
    active = 'default';
    await sources.setUsesPrimary(const ProfileId('default'), false);
    expect(bumps, 2, reason: 'default profile has no bucket to flip');
  });

  test('stale progress event does not revive a paused record (LOW 8)',
      () async {
    await privacy().setConsented(true);
    final mgr = manager();
    await enqueueTorrent(mgr, 'ep1');
    expect(mgr.all.single.status, DownloadStatus.downloading);
    await mgr.pauseAllTorrents(reason: 'revoke');
    expect(mgr.all.single.status, DownloadStatus.paused);
    final id = mgr.all.single.id;
    for (final status in ['downloading', 'copying', 'queued']) {
      await mgr.applyTorrentProgress(
        TorrentDownloadProgress(
          id: id,
          status: status,
          progress: 0.5,
          peers: 3,
          downSpeedBps: 10,
        ),
      );
      expect(
        mgr.all.single.status,
        DownloadStatus.paused,
        reason: 'stale $status must not revive a paused record',
      );
    }
  });
}

class _EmptyCatalogue implements CatalogueRepository {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
