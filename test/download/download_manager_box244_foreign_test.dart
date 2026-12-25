// Siklus244: box downloads terbuka tipe lain jalur lain tetap
// terbaca/inert, bukan throw Hive.box<Map> polos. Satu setup
// per file (stream FileDownloader single-subscription).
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

  test('siklus244 box asing String inert utuh', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    FileDownloader(persistentStorage: _TestDownloaderStorage());
    final dir = await Directory.systemTemp.createTemp('dl244');
    Hive.init(dir.path);
    late Box<String> foreign;
    foreign = await Hive.openBox<String>(DownloadManager.boxName);
    await foreign.put('asing', 'tetap');
    await DownloadPrefs.init();
    final controller =
        StreamController<TorrentDownloadProgress>.broadcast();
    final manager = DownloadManager(
      _EmptyCatalogue(),
      torrentSvc: _FakeTorrentSvc(controller),
    );
    manager.setup();
    expect(manager.all, isEmpty);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    manager.dispose();
    await controller.close();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    await dir.delete(recursive: true);
  });
}
