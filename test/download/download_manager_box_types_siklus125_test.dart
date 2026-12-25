// Siklus125: box downloads terbuka tipe asing jalur lain
// tidak boleh abort DownloadManager.setup HiveError.
import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';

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

  test('siklus125 box String asing setup fail-closed utuh', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    FileDownloader(persistentStorage: _TestDownloaderStorage());
    final dir = await Directory.systemTemp.createTemp('dl_box125');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(DownloadManager.boxName);
    await foreign.put('k', 'v');
    await DownloadPrefs.init();
    final controller =
        StreamController<TorrentDownloadProgress>.broadcast();
    final torrentSvc = _FakeTorrentSvc(controller);
    final manager = DownloadManager(_EmptyCatalogue(), torrentSvc: torrentSvc);
    manager.setup();
    expect(manager.all, isEmpty);
    expect(foreign.get('k'), 'v');
    manager.dispose();
    await controller.close();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    await dir.delete(recursive: true);
  });
}
