// Siklus125: box downloads terbuka Box<dynamic> jalur lain
// tetap terbaca, nilai bukan Map dilewati.
import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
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
  _FakeTorrentSvc(this.controller)
    : super(privacy: TorrentPrivacy(profileId: () => 'test'));
  final StreamController<TorrentDownloadProgress> controller;
  @override
  Stream<TorrentDownloadProgress> events() => controller.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('siklus125 box dynamic terbaca junk dilewati', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    FileDownloader(persistentStorage: _TestDownloaderStorage());
    final dir = await Directory.systemTemp.createTemp('dl_dyn125');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(DownloadManager.boxName);
    await dyn.put('junk', 'bukan-map');
    final rec = DownloadRecord(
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
      status: DownloadStatus.done,
      createdAt: 1,
    );
    await dyn.put(rec.id, rec.toMap());
    await DownloadPrefs.init();
    final controller =
        StreamController<TorrentDownloadProgress>.broadcast();
    final torrentSvc = _FakeTorrentSvc(controller);
    final manager = DownloadManager(_EmptyCatalogue(), torrentSvc: torrentSvc);
    manager.setup();
    expect(manager.all, hasLength(1));
    expect(manager.all.single.id, rec.id);
    expect(dyn.get('junk'), 'bukan-map');
    manager.dispose();
    await controller.close();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    await dir.delete(recursive: true);
  });
}
