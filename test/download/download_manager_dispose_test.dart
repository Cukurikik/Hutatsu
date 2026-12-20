// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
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

class _FakeTorrentSvc extends TorrentDownloadService {
  _FakeTorrentSvc()
    : super(privacy: TorrentPrivacy(profileId: () => 'test'));

  final controller = StreamController<TorrentDownloadProgress>.broadcast();

  @override
  Stream<TorrentDownloadProgress> events() => controller.stream;
}

DownloadRecord _record({DownloadStatus status = DownloadStatus.downloading}) {
  return DownloadRecord(
    id: const EntityId('rec1'),
    sourceId: const SourceId('src'),
    showId: const ShowId('show'),
    showTitle: 'Show',
    showUrl: const ShowUrl('https://example.com/show'),
    episodeId: const EpisodeId('ep1'),
    episodeUrl: const EpisodeUrl('https://example.com/1'),
    episodeTitle: 'Episode 1',
    category: 'sub',
    quality: 'best',
    status: status,
    createdAt: 1,
  );
}

// One manager lifecycle per file: background_downloader's
// updates stream is single-subscription, so a second manager
// setup() in the same isolate cannot listen again (plugin
// limit; production manager is an app-lifetime singleton).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late _FakeTorrentSvc torrentSvc;
  late DownloadManager manager;
  var disposed = false;
  var downloaderReady = false;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    // FileDownloader is a singleton: persistentStorage may only
    // be supplied on the very first construction in this isolate.
    if (!downloaderReady) {
      FileDownloader(persistentStorage: _TestDownloaderStorage());
      downloaderReady = true;
    }
    hiveDir = await Directory.systemTemp.createTemp('download_dispose');
    hiveBoxDir = hiveDir.path;
    Hive.init(hiveDir.path);
    await DownloadManager.init();
    await DownloadPrefs.init();
    torrentSvc = _FakeTorrentSvc();
    manager = DownloadManager(_EmptyCatalogue(), torrentSvc: torrentSvc);
    disposed = false;
  });

  tearDown(() async {
    if (!disposed) manager.dispose();
    await torrentSvc.controller.close();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    hiveBoxDir = null;
    if (await hiveDir.exists()) await hiveDir.delete(recursive: true);
  });

  Future<void> seed(DownloadRecord rec) async {
    await Hive.box<Map>(DownloadManager.boxName).put(rec.id, rec.toMap());
  }

  test('setup twice is a no-op, a throwing update is contained, '
      'and dispose stops torrent progress updates', () async {
    await seed(_record());
    manager.setup();
    manager.setup();

    var notifications = 0;
    manager.addListener(() => notifications++);

    torrentSvc.controller.add(
      const TorrentDownloadProgress(
        id: EntityId('rec1'),
        status: 'downloading',
        progress: 0.5,
        peers: 1,
        downSpeedBps: 10,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(notifications, 1);
    expect(manager.all.single.progress, 0.5);

    // No path_provider mock: task.filePath() throws, and the
    // final `path ??= await task.filePath()` in _finish is
    // unguarded, so the update handler must contain it.
    final task = DownloadTask(
      taskId: 'rec1',
      url: 'https://example.com/video.mp4',
      filename: 'video.mp4',
      directory: 'Hutatsu/Show',
      baseDirectory: BaseDirectory.applicationDocuments,
      updates: Updates.statusAndProgress,
    );
    await manager.onUpdateForTest(
      TaskStatusUpdate(task, TaskStatus.complete),
    );
    expect(manager.all.single.status, isNot(DownloadStatus.done));

    manager.dispose();
    disposed = true;
    // Idempotent: a second dispose must not throw.
    manager.dispose();

    torrentSvc.controller.add(
      const TorrentDownloadProgress(
        id: EntityId('rec1'),
        status: 'downloading',
        progress: 0.9,
        peers: 1,
        downSpeedBps: 10,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(notifications, 1);
    expect(manager.all.single.progress, 0.5);
  });

}
