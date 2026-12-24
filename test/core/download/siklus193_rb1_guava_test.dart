// siklus193: marker completion background dengan field
// mistyped tidak boleh terhapus sebelum record diterapkan;
// field non-String fail-closed ke null/default existing,
// nilai sah dipertahankan persis.
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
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

  @override
  Stream<TorrentDownloadProgress> events() =>
      const Stream<TorrentDownloadProgress>.empty();
}

DownloadRecord _record(String id) {
  return DownloadRecord(
    id: EntityId(id),
    sourceId: const SourceId('src'),
    showId: const ShowId('show'),
    showTitle: 'Show',
    showUrl: const ShowUrl('https://example.com/show'),
    episodeId: const EpisodeId('ep1'),
    episodeUrl: const EpisodeUrl('https://example.com/1'),
    episodeTitle: 'Episode 1',
    category: 'sub',
    quality: 'best',
    status: DownloadStatus.downloading,
    createdAt: 1,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory dir;
  late DownloadManager manager;
  var downloaderReady = false;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    if (!downloaderReady) {
      FileDownloader(persistentStorage: _TestDownloaderStorage());
      downloaderReady = true;
    }
    dir = await Directory.systemTemp.createTemp('siklus193');
    hiveBoxDir = dir.path;
    Hive.init(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (_) async => dir.path);
    final box = await Hive.openBox<dynamic>(DownloadManager.boxName);
    for (final id in ['rec1', 'rec2', 'rec3', 'rec4']) {
      await box.put(id, _record(id).toMap());
    }
    manager = DownloadManager(
      _EmptyCatalogue(),
      torrentSvc: _FakeTorrentSvc(),
    );
    manager.setup();
    expect(manager.all, hasLength(4));
  });

  tearDown(() async {
    manager.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    hiveBoxDir = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('siklus193 event live mistyped diterapkan, sah dipertahankan',
      () async {
    // Progress sah lalu mistyped: nilai sah dipertahankan persis.
    await manager.applyBackgroundServiceEventForTest(
        'progress', {'id': 'rec1', 'progress': 0.5});
    await manager.applyBackgroundServiceEventForTest(
        'progress', {'id': 'rec1', 'progress': '50'});
    // Id mistyped: no-op persis id null, tidak throw.
    await manager.applyBackgroundServiceEventForTest(
        'progress', {'id': 42, 'progress': 0.9});
    // Done mistyped: tetap done, path null persis jalur live.
    await manager.applyBackgroundServiceEventForTest('done', {
      'id': 'rec2',
      'filePath': 42,
      'customUri': 7,
      'sharedSubDir': true,
      'needsFinalize': true,
    });
    // Failed mistyped: default existing.
    await manager.applyBackgroundServiceEventForTest(
        'failed', {'id': 'rec3', 'error': 42});
    // Paused sah dipertahankan.
    await manager.applyBackgroundServiceEventForTest(
        'paused', {'id': 'rec4'});

    final byId = {for (final r in manager.all) r.id.value: r};
    expect(byId['rec1']!.status, DownloadStatus.downloading);
    expect(byId['rec1']!.progress, 0.5);
    expect(byId['rec2']!.status, DownloadStatus.done);
    expect(byId['rec2']!.progress, 1);
    expect(byId['rec2']!.filePath, isNull);
    expect(byId['rec3']!.status, DownloadStatus.failed);
    expect(byId['rec3']!.error, 'Download failed');
    expect(byId['rec4']!.status, DownloadStatus.paused);
  });
}
