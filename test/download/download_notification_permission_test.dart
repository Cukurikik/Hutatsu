// AY11 just-in-time: the notification permission prompt
// belongs to a manual download the user just started. A
// smart/background enqueue must never prompt out of nowhere.
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/download/metered_download.dart';
import 'package:hutatsu/core/offline/offline_e2e.dart';
import 'package:hutatsu/core/download/smart_download.dart'
    show DownloadOrigin, NetworkGate, NetworkGateState;
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _EmptyCatalogue implements CatalogueRepository {
  @override
  noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #sources) {
      return Future.value(const <VideoSource>[]);
    }
    return super.noSuchMethod(invocation);
  }
}

class _TestDownloaderStorage implements PersistentStorage {
  @override
  Future<List<Task>> retrieveAllPausedTasks() async => const [];

  @override
  (String, int) get currentDatabaseVersion => ('test', 1);

  @override
  Future<(String, int)> get storedDatabaseVersion async =>
      currentDatabaseVersion;

  @override
  Future<void> initialize() async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGate implements NetworkGate {
  _FakeGate(this.value);
  NetworkGateState value;
  @override
  Future<NetworkGateState> state() async => value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late DownloadManager manager;
  var prompts = 0;
  var downloaderReady = false;

  setUp(() async {
    prompts = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    if (!downloaderReady) {
      FileDownloader(persistentStorage: _TestDownloaderStorage());
      downloaderReady = true;
    }
    hiveDir = await Directory.systemTemp.createTemp('download_notif_perm');
    hiveBoxDir = hiveDir.path;
    Hive.init(hiveDir.path);
    await DownloadManager.init();
    manager = DownloadManager(
      _EmptyCatalogue(),
      torrentSvc: TorrentDownloadService(
        privacy: TorrentPrivacy(profileId: () => 'test'),
      ),
      notificationPermissionRequester: () async {
        prompts++;
      },
    );
  });

  tearDown(() async {
    manager.dispose();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    hiveBoxDir = null;
    if (await hiveDir.exists()) await hiveDir.delete(recursive: true);
  });

  Future<void> enqueue(DownloadOrigin origin) =>
      manager.enqueueEpisodes(
        sourceId: SourceId('source'),
        showId: ShowId('show-${origin.name}'),
        showTitle: 'Show',
        showUrl: ShowUrl('https://example.com/show'),
        category: 'sub',
        quality: 'best',
        episodes: const [
          Episode(
            id: EntityId('episode'),
            title: 'Episode 1',
            url: WebUrl('https://example.com/1'),
          ),
        ],
        nowMs: 1,
        origin: origin,
        profileId: origin == DownloadOrigin.smart
            ? ProfileId('profile')
            : null,
      );

  test('manual enqueue asks just-in-time, once', () async {
    await enqueue(DownloadOrigin.manual);
    expect(prompts, 1);
  });

  test('smart enqueue never prompts', () async {
    await enqueue(DownloadOrigin.smart);
    expect(prompts, 0);
  });

  DownloadRecord failedRecord() => const DownloadRecord(
    id: EntityId('rec-retry'),
    sourceId: SourceId('source'),
    showId: ShowId('show-retry'),
    showTitle: 'Show',
    showUrl: ShowUrl('https://example.com/show'),
    episodeId: EpisodeId('episode'),
    episodeUrl: EpisodeUrl('https://example.com/1'),
    episodeTitle: 'Episode 1',
    category: 'sub',
    quality: 'best',
    status: DownloadStatus.failed,
    createdAt: 1,
    origin: DownloadOrigin.smart,
  );

  test('manual retry tap asks just-in-time, once', () async {
    // Retry is an explicit manual tap (manualRetryRecord makes
    // the record manual), so it carries the same just-in-time
    // prompt as a manual enqueue. A smart-origin record was
    // never prompted; without this its progress notification
    // is silently absent.
    await manager.retry(failedRecord());
    expect(prompts, 1);
  });

  test('retry no-op never prompts', () async {
    await manager.retry(
      failedRecord().copyWith(status: DownloadStatus.done),
    );
    expect(prompts, 0);
  });

  DownloadManager managerWith({
    MeteredDownloadGuard? guard,
    Future<void> Function()? requester,
  }) => DownloadManager(
    _EmptyCatalogue(),
    torrentSvc: TorrentDownloadService(
      privacy: TorrentPrivacy(profileId: () => 'test'),
    ),
    meteredGuard: guard,
    notificationPermissionRequester:
        requester ??
        () async {
          prompts++;
        },
  );

  MeteredDownloadGuard meteredGuard() => MeteredDownloadGuard(
    networkGate: _FakeGate(NetworkGateState.metered),
    scope: () => const OfflineScope(
      ownerKey: 'owner-a',
      profileId: 'p1',
      incognito: false,
      identityKnown: true,
    ),
    prefs: () => const MeteredDownloadPrefs(),
    store: InMemoryOfflineKvStore(),
    watchInterval: Duration.zero,
  );

  test('retry prompt throw is best-effort, retry still runs', () async {
    // Review42 needle #2b: a throwing notification prompt must
    // not cancel the explicit retry tap.
    final m = managerWith(
      requester: () async {
        prompts++;
        throw StateError('no permission seam');
      },
    );
    addTearDown(m.dispose);
    await m.retry(failedRecord());
    expect(prompts, 1);
    expect(m.all.map((r) => r.id), contains(const EntityId('rec-retry')));
  });

  test('retry deferred by metered gate never prompts', () async {
    // Review42 needle #2c: blocked/deferred retry starts
    // nothing now, so no just-in-time prompt.
    final guard = meteredGuard();
    addTearDown(guard.dispose);
    final m = managerWith(guard: guard);
    addTearDown(m.dispose);
    await m.retry(failedRecord());
    expect(prompts, 0);
    expect(m.all.single.deferredMetered, isTrue);
  });

  test('manual enqueue deferred by metered gate never prompts',
      () async {
    // Siklus43 audit: enqueue prompted at tap even when the
    // metered gate deferred everything; retry already only
    // prompts when something actually starts. Align enqueue.
    final guard = meteredGuard();
    addTearDown(guard.dispose);
    final m = managerWith(guard: guard);
    addTearDown(m.dispose);
    await m.enqueueEpisodes(
      sourceId: SourceId('source'),
      showId: ShowId('show-deferred'),
      showTitle: 'Show',
      showUrl: ShowUrl('https://example.com/show'),
      category: 'sub',
      quality: 'best',
      episodes: const [
        Episode(
          id: EntityId('episode'),
          title: 'Episode 1',
          url: WebUrl('https://example.com/1'),
        ),
      ],
      nowMs: 1,
    );
    expect(prompts, 0);
  });

  test('manual enqueue with nothing to start never prompts', () async {
    // Nothing pending (empty selection; same branch as a re-tap
    // where every episode is already done/active) starts
    // nothing, so a prompt would have no download to attach to.
    await manager.enqueueEpisodes(
      sourceId: SourceId('source'),
      showId: ShowId('show-empty'),
      showTitle: 'Show',
      showUrl: ShowUrl('https://example.com/show'),
      category: 'sub',
      quality: 'best',
      episodes: const [],
      nowMs: 1,
    );
    expect(prompts, 0);
  });
}
