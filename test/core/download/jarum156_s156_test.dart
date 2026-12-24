// jarum156: DownloadManager atas box downloads yang
// terbuka tipe asing/tertutup tidak boleh throw HiveError
// mentah. Satu box buruk tidak boleh menggagalkan boot;
// tulis/hapus ke box asing/tertutup zero-write, utuh.
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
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

DownloadRecord _record() {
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
    status: DownloadStatus.done,
    createdAt: 1,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late _FakeTorrentSvc torrentSvc;
  late DownloadManager manager;
  var downloaderReady = false;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    if (!downloaderReady) {
      FileDownloader(persistentStorage: _TestDownloaderStorage());
      downloaderReady = true;
    }
    hiveDir = await Directory.systemTemp.createTemp('jarum156');
    hiveBoxDir = hiveDir.path;
    Hive.init(hiveDir.path);
    torrentSvc = _FakeTorrentSvc();
    manager = DownloadManager(_EmptyCatalogue(), torrentSvc: torrentSvc);
  });

  tearDown(() async {
    manager.dispose();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    hiveBoxDir = null;
    if (await hiveDir.exists()) await hiveDir.delete(recursive: true);
  });

  group('jarum156 downloads box tipe asing fail-closed', () {
    test('Box<dynamic> sah: setup terbaca, junk disaring, '
        'tulis pin terpersist', () async {
      final box = await Hive.openBox<dynamic>(DownloadManager.boxName);
      await box.put('rec1', _record().toMap());
      await box.put('junk', 'bukan-map');
      await box.put('junkmap', <String, dynamic>{'tanpa': 'id'});
      manager.setup();
      expect(manager.all, hasLength(1));
      expect(manager.all.single.id, const EntityId('rec1'));
      manager.setPinned(manager.all.single, true);
      final raw = box.get('rec1') as Map;
      expect(raw['pinned'], isTrue);
      expect(box.get('junk'), 'bukan-map');
    });

    test('Box<String> asing: init+delete zero-write utuh',
        () async {
      final foreign =
          await Hive.openBox<String>(DownloadManager.boxName);
      await foreign.put('foreign', 'keep');
      await DownloadManager.init();
      await manager.delete(_record());
      expect(manager.all, isEmpty);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('tertutup: delete selesai tanpa throw', () async {
      await manager.delete(_record());
      expect(manager.all, isEmpty);
    });

    test('Box<Object?> sah: delete menghapus record', () async {
      final box =
          await Hive.openBox<Object?>(DownloadManager.boxName);
      await box.put('rec1', _record().toMap());
      await manager.delete(_record());
      expect(box.get('rec1'), isNull);
    });

    test('Box<Map> sah (init): delete menghapus record',
        () async {
      await DownloadManager.init();
      final box = Hive.box<Map>(DownloadManager.boxName);
      await box.put('rec1', _record().toMap());
      await manager.delete(_record());
      expect(box.get('rec1'), isNull);
    });
  });
}
