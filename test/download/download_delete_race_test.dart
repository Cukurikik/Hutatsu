import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late DownloadManager manager;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    FileDownloader(persistentStorage: _TestDownloaderStorage());
    hiveDir = await Directory.systemTemp.createTemp('download_delete_race');
    hiveBoxDir = hiveDir.path;
    Hive.init(hiveDir.path);
    await DownloadManager.init();
    manager = DownloadManager(
      _EmptyCatalogue(),
      torrentSvc: TorrentDownloadService(
        privacy: TorrentPrivacy(profileId: () => 'test'),
      ),
    );
  });

  tearDown(() async {
    manager.dispose();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    hiveBoxDir = null;
    if (await hiveDir.exists()) await hiveDir.delete(recursive: true);
  });

  test(
    'delete marks the record canceled before asynchronous cleanup',
    () async {
      await manager.enqueueEpisodes(
        sourceId: SourceId('source'),
        showId: ShowId('show'),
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
      final record = manager.all.single;
      expect(record.status, DownloadStatus.unsupported);

      DownloadStatus? statusAtFirstNotification;
      manager.addListener(() {
        final records = manager.all;
        statusAtFirstNotification = records.isEmpty
            ? null
            : records.first.status;
      });

      final deletion = manager.delete(record);

      expect(statusAtFirstNotification, DownloadStatus.canceled);
      await deletion;
      expect(manager.all, isEmpty);
    },
  );
}
