// Alur penyimpanan lokal ujung-ke-ujung (P0 RB5): file unduhan
// ditulis terverifikasi -> record done terbaca manager ->
// finishedForEpisode menemukannya untuk putar offline -> bytes
// di disk persis -> delete menghapus file + record, ruang kembali.
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/download/offline_file_store.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late DownloadManager manager;
  var downloaderReady = false;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    if (!downloaderReady) {
      FileDownloader(persistentStorage: _TestDownloaderStorage());
      downloaderReady = true;
    }
    dir = await Directory.systemTemp.createTemp('download_offline_flow');
    hiveBoxDir = dir.path;
    Hive.init(dir.path);
    await DownloadManager.init();
    await DownloadPrefs.init();
    manager =
        DownloadManager(_EmptyCatalogue(), torrentSvc: _FakeTorrentSvc());
  });

  tearDown(() async {
    manager.dispose();
    await Hive.close();
    debugDefaultTargetPlatformOverride = null;
    hiveBoxDir = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('unduh tersimpan -> putar offline -> hapus terbukti', () async {
    // 1. Unduhan selesai: bytes ditulis terverifikasi ke disk.
    final media = File('${dir.path}/Hutatsu/Show/ep1.mp4');
    final bytes = List<int>.generate(65537, (i) => i % 251);
    expect(await writeOfflineFileVerified(media, bytes), bytes.length);

    final rec = DownloadRecord(
      id: const EntityId('src_show_ep1'),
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
      progress: 1,
      bytesTotal: bytes.length,
      filePath: media.path,
      createdAt: 1,
    );
    await Hive.box<Map>(DownloadManager.boxName).put(rec.id, rec.toMap());
    manager.setup();

    // 2. Putar offline: manager menemukan file selesai ini dan
    //    bytes di disk persis yang ditulis (tanpa jaringan).
    final found = await manager.finishedForEpisode(
      sourceId: const SourceId('src'),
      showId: const ShowId('show'),
      episodeId: const EpisodeId('ep1'),
    );
    expect(found, isNotNull);
    expect(found!.filePath, media.path);
    expect(await manager.filePresent(found), isTrue);
    expect(await File(found.filePath!).readAsBytes(), bytes);
    expect(await offlineFileBytes(media), bytes.length);

    // 3. Hapus: file + record hilang, tidak lagi bisa diputar.
    await manager.delete(found);
    expect(await media.exists(), isFalse);
    expect(manager.all, isEmpty);
    expect(Hive.box<Map>(DownloadManager.boxName).containsKey(rec.id),
        isFalse);
    expect(
      await manager.finishedForEpisode(
        sourceId: const SourceId('src'),
        showId: const ShowId('show'),
        episodeId: const EpisodeId('ep1'),
      ),
      isNull,
    );
  });
}
