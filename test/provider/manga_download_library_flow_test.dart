import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// P0 RB3 isi ulang 2: the manga flow after opening a chapter on a fresh
/// install — download the chapter, read it back offline from disk, delete
/// it; and bookmark/history with NO account showing in Library (My List)
/// and History. Live MangaDex pages were proven by the Node harness in
/// the previous round; here the provider page URLs keep that exact shape
/// (mangadex.network data URLs) and the bytes come from a fake adapter.
class _FakePagesRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  Future<List<PageImage>> pages(ChapterUrl chapterUrl,
          {SourceId? sourceId}) async =>
      [
        for (var i = 1; i <= 3; i++)
          PageImage(
            url: WebUrl(
                'https://uploads.mangadex.network/data/hash/page$i.jpg'),
          ),
      ];
}

class _PageAdapter implements HttpClientAdapter {
  final requested = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    requested.add(o.uri.toString());
    return ResponseBody.fromBytes(
        Uint8List.fromList(List<int>.filled(64, 7)), 200);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeRemote extends MyListRemote {
  final rows = <Map<String, dynamic>>[];

  @override
  Future<void> upsert(Map<String, dynamic> row) async => rows.add(row);

  @override
  Future<void> deleteRow(String userKey, SourceId sourceId, ItemId itemId,
      {ProfileId? profileId}) async {}

  @override
  Future<List<Map<String, dynamic>>> listFor(String userKey,
          {ProfileId? profileId}) async =>
      rows;

  @override
  Future<int> currentVersion(String userKey, {ProfileId? profileId}) async =>
      0;

  @override
  Future<List<Map<String, dynamic>>> changesFor(String userKey,
          {ProfileId? profileId,
          required int afterVersion,
          required int throughVersion}) async =>
      const [];

  @override
  Future<Set<String>> deletedKeysFor(String userKey,
          {ProfileId? profileId}) async =>
      const {};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ChapterDownloadStore store;
  late _PageAdapter adapter;
  late ChapterDownloader downloader;

  const showId = 'a96676e5-8ae2-425e-b549-7f15c3b6de16';
  const chapterId = 'd9109fa8-8fc7-48ee-b6ca-43f979edd4d1';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('manga_dl_flow');
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await ChapterDownloadStore.init();
    await DownloadPrefs.init();
    await DownloadPrefs()
        .setLocation(ResourceUri('${dir.path}/drive'), 'Test drive');
    if (!sl.isRegistered<DownloadPrefs>()) {
      sl.registerSingleton<DownloadPrefs>(DownloadPrefs());
    }
    await MyListStore.init();
    await ReadHistory.init();
    store = ChapterDownloadStore();
    adapter = _PageAdapter();
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 2)));
    dio.httpClientAdapter = adapter;
    downloader = ChapterDownloader(_FakePagesRepo(), store, dio: dio);
  });

  tearDown(() async {
    if (sl.isRegistered<DownloadPrefs>()) {
      sl.unregister<DownloadPrefs>();
    }
    await Hive.deleteFromDisk();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('download chapter -> offline on disk -> delete removes all',
      () async {
    final chapter = Episode(
      id: EntityId(chapterId),
      title: 'Chapter 0 — prologue',
      number: 0,
      url: WebUrl(chapterId),
    );
    await downloader.enqueue(
      chapter: chapter,
      sourceId: SourceId('mangadex'),
      showId: ShowId(showId),
      showTitle: 'Na Honjaman Level-Up',
      mode: ContentMode.manga,
    );
    final id = EntityId(
        ChapterDownload.idFor(SourceId('mangadex'), ChapterUrl(chapterId)));
    for (var i = 0; i < 600 && downloader.isBusy(id); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(downloader.isBusy(id), isFalse);
    expect(adapter.requested, hasLength(3));
    expect(
        store.isDownloaded(SourceId('mangadex'), ChapterUrl(chapterId)),
        isTrue);

    final rec = store.get(id)!;
    expect(rec.status, ChapterDownloadStatus.done);
    expect(rec.mode, ContentMode.manga);
    expect(rec.pageCount, 3);
    expect(rec.pagesDone, 3);
    expect(rec.bytes, greaterThan(0));

    // Offline: the readable artifact is on disk with no network involved.
    final offlinePaths = <String>[
      if (rec.archivePath != null) rec.archivePath!,
      ...rec.pagePaths,
    ];
    expect(offlinePaths, isNotEmpty);
    for (final path in offlinePaths) {
      final file = File(path);
      expect(await file.exists(), isTrue, reason: path);
      expect(await file.length(), greaterThan(0), reason: path);
    }
    // Downloads screen lists it under the manga show.
    expect(store.all().map((d) => d.showTitle),
        contains('Na Honjaman Level-Up'));

    // Delete: record and files both go.
    await store.remove(id);
    expect(store.get(id), isNull);
    expect(
        store.isDownloaded(SourceId('mangadex'), ChapterUrl(chapterId)),
        isFalse);
    for (final path in offlinePaths) {
      expect(await File(path).exists(), isFalse, reason: path);
    }
  });

  test('guest bookmark + history show in Library/History, sync after login',
      () async {
    final item = MediaItem.fromJson({
      'id': showId,
      'title': 'Na Honjaman Level-Up',
      'cover': 'https://uploads.mangadex.org/covers/x/y.256.jpg',
      'url': showId,
      'type': 'manga',
      'sourceId': 'mangadex',
    });
    final remote = _FakeRemote();
    final guest =
        MyListStore(SupabaseService(), () => null, remote: remote);
    await guest.add(item);
    // Library (My List) on a fresh install with no account.
    expect(guest.contains(item), isTrue);
    expect(guest.all().single.type, ProviderType.manga);
    expect(guest.all().single.sourceId, 'mangadex');
    // Pending: shielded from a destructive pull, pushed after sign-in.
    expect(guest.pendingKeys(), isNotEmpty);
    expect(remote.rows, isEmpty);

    final history = ReadHistory(SupabaseService(), () => null);
    await history.save(ReadEntry(
      sourceId: SourceId('mangadex'),
      showId: ShowId(showId),
      showUrl: ShowUrl(showId),
      title: 'Na Honjaman Level-Up',
      chapterId: ChapterId(chapterId),
      chapterNumber: 0,
      chapterUrl: ChapterUrl(chapterId),
      pos: 3,
      total: 10,
      updatedMs: 123456,
      type: ProviderType.manga,
    ));
    expect(history.recent(type: ProviderType.manga).single.title,
        'Na Honjaman Level-Up');

    // Sign in: the guest bookmark pushes up, nothing is lost.
    final signedIn =
        MyListStore(SupabaseService(), () => 'user1', remote: remote);
    await signedIn.retryPending();
    expect(remote.rows, hasLength(1));
    expect(remote.rows.single['source_id'], 'mangadex');
    expect(signedIn.pendingKeys(), isEmpty);
    expect(signedIn.contains(item), isTrue);

    // Guest remove after that stays local-only (no pending delete).
    await guest.remove(item);
    expect(guest.contains(item), isFalse);
    expect(guest.pendingDeleteKeys(), isEmpty);
    expect(remote.rows, hasLength(1));
  });
}
