import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_launch_outcome.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/detail/detail_title_actions.dart';
import 'package:hutatsu/features/downloads/downloads_screen.dart';
import 'package:hutatsu/features/history/history_screen.dart';
import 'package:hutatsu/features/player/player_screen.dart';
import 'package:hutatsu/features/reader/novel_reader_screen.dart';

/// P0 isi ulang RB6 (lemon): full Library/Download/History flows.
/// - a finished download shows, opens offline (localOnly, file source,
///   no network resolver), and deleting it removes record + file;
/// - History resume opens the player at the saved episode/position and
///   the novel reader at the saved chapter;
/// - Detail's list sheet adds to and removes from the library and the
///   detail header state follows.
class _Manager extends ChangeNotifier implements DownloadManager {
  _Manager(this.records);
  final List<DownloadRecord> records;
  @override
  List<DownloadRecord> get all => records;
  @override
  Map<String, List<DownloadRecord>> get byShow {
    final groups = <String, List<DownloadRecord>>{};
    for (final r in records) {
      (groups[r.showId] ??= []).add(r);
    }
    return groups;
  }

  @override
  Future<void> pruneMissing() async {}
  @override
  Future<List<({String path, String label, bool removable})>>
  listDownloadVolumes() async => const [];
  @override
  Future<bool> filePresent(DownloadRecord record) async =>
      record.filePath != null && File(record.filePath!).existsSync();
  @override
  Future<void> delete(DownloadRecord record) async {
    if (record.filePath != null) {
      final f = File(record.filePath!);
      if (f.existsSync()) f.deleteSync();
    }
    records.remove(record);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _ChapterDownloader extends ChangeNotifier implements ChapterDownloader {
  @override
  Map<String, ChapterDownload> get inFlight => const {};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Watch implements WatchHistory {
  final entries = <HistoryEntry>[];
  @override
  List<HistoryEntry> all() => List.of(entries);
  @override
  bool hasMoreCloudPages({ProfileId? forProfileId}) => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Read implements ReadHistory {
  final entries = <ReadEntry>[];
  @override
  List<ReadEntry> all() => List.of(entries);
  @override
  bool hasMoreCloudPages(ProviderType type, {ProfileId? forProfileId}) =>
      false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Repo implements CatalogueRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MyList implements MyListStore {
  bool inList = false;
  @override
  bool contains(MediaItem m) => inList;
  @override
  Future<void> add(MediaItem m) async => inList = true;
  @override
  Future<void> remove(MediaItem m) async => inList = false;
  @override
  Future<void> pushStatus(MediaItem m) async {}
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _ListStatus implements ListStatusStore {
  WatchStatus? status;
  @override
  WatchStatus? statusOf(MediaItem m) => status;
  @override
  Future<void> setStatus(MediaItem m, WatchStatus s) async => status = s;
  @override
  Future<void> remove(MediaItem m) async => status = null;
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Auth extends Cubit<AuthState> implements AuthCubit {
  _Auth({bool signedIn = true})
    : super(
        signedIn
            ? const AuthState(
                status: AuthStatus.authenticated,
                user: AuthUser(
                  id: EntityId('test-user'),
                  name: 'Test user',
                  email: 'test@example.com',
                ),
              )
            : const AuthState(status: AuthStatus.unauthenticated),
      );
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;
  late File media;
  late DownloadRecord record;
  late _Manager manager;
  late _Watch watch;
  late _Read read;
  late _MyList myList;
  late _ListStatus listStatus;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('p0_lib_dl_');
    Hive.init(dir.path);
    await Hive.openBox(DownloadPrefs.boxName);
    await Hive.openBox<Map>(ChapterDownloadStore.boxName);
    await Hive.openBox<Map>(ResumeStore.boxName);
    media = File('${dir.path}/ep1.mp4');
    await media.writeAsBytes(List<int>.filled(2048, 7));
    record = DownloadRecord(
      id: const EntityId('show-e1'),
      sourceId: const SourceId('oploverz'),
      showId: const ShowId('show'),
      showTitle: 'Offline Show',
      showUrl: const ShowUrl('https://oploverz.xin/series/show'),
      episodeId: const EpisodeId('show:1'),
      episodeUrl: const EpisodeUrl(
        'https://oploverz.xin/series/show/episode/1',
      ),
      episodeNumber: 1,
      episodeTitle: 'Pilot',
      category: 'sub',
      quality: '720p',
      status: DownloadStatus.done,
      progress: 1,
      bytesTotal: 2048,
      filePath: media.path,
      createdAt: 1,
    );
    manager = _Manager([record]);
    watch = _Watch();
    read = _Read();
    myList = _MyList();
    listStatus = _ListStatus();
    final sl = GetIt.instance;
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<DownloadManager>(manager);
    sl.registerSingleton<DownloadPrefs>(DownloadPrefs());
    sl.registerSingleton<ChapterDownloadStore>(ChapterDownloadStore());
    sl.registerSingleton<ChapterDownloader>(_ChapterDownloader());
    sl.registerSingleton<ResumeStore>(ResumeStore());
    sl.registerSingleton<WatchHistory>(watch);
    sl.registerSingleton<ReadHistory>(read);
    sl.registerSingleton<CatalogueRepository>(_Repo());
    sl.registerSingleton<MyListStore>(myList);
    sl.registerSingleton<ListStatusStore>(listStatus);
    sl.registerSingleton<TrackerHub>(TrackerHub(const []));
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Route<dynamic>? intercept(RouteSettings settings) {
    if (settings.name == AppRoutes.player ||
        settings.name == AppRoutes.reader) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const Scaffold(body: Text('intercepted')),
      );
    }
    return null;
  }

  testWidgets('download shows, opens offline from file, delete removes both', (
    tester,
  ) async {
    phone(tester);
    PlayerRouteArgs? playerArgs;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.player) {
            playerArgs = settings.arguments as PlayerRouteArgs;
          }
          return intercept(settings) ?? AppRoutes.onGenerateRoute(settings);
        },
        home: const DownloadsScreen(showBack: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline Show'), findsWidgets);
    await expectLater(
      find.byType(DownloadsScreen),
      matchesGoldenFile('goldens/p0_downloads_offline_show.png'),
    );
    await tester.tap(find.text('Offline Show').first);
    await tester.pumpAndSettle();
    expect(find.byType(DownloadTile), findsOneWidget);

    // Open offline: tap the finished tile.
    await tester.tap(find.byType(DownloadTile));
    await tester.pumpAndSettle();
    expect(find.text('intercepted'), findsOneWidget);
    expect(playerArgs, isNotNull);
    final ctx = tester.element(find.text('intercepted'));
    final player = playerArgs!.builder(ctx) as PlayerScreen;
    expect(player.localOnly, isTrue, reason: 'downloads never go online');
    final local = await player.resolveDownloadedSources!(
      const EpisodeUrl('https://oploverz.xin/series/show/episode/1'),
    );
    expect(local, hasLength(1));
    expect(local!.single.url, media.path);
    final resolved = await player.resolveSources(
      const EpisodeUrl('https://oploverz.xin/series/show/episode/1'),
    );
    expect(resolved.single.url, media.path);

    // Back, then delete via the tile menu: record and file both go.
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>).last);
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsWidgets);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(manager.records, isEmpty);
    expect(media.existsSync(), isFalse);
    expect(find.byType(DownloadTile), findsNothing);
  });

  testWidgets('launchDownloadedEpisode success fires onLaunched', (
    tester,
  ) async {
    phone(tester);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: intercept,
        home: Builder(
          builder: (c) {
            context = c;
            return const Scaffold(body: Text('home'));
          },
        ),
      ),
    );
    var launched = 0;
    final future = launchDownloadedEpisode(
      context,
      record,
      onLaunched: () => launched++,
    );
    await tester.pumpAndSettle();
    expect(launched, 1);
    expect(find.text('intercepted'), findsOneWidget);
    Navigator.of(tester.element(find.text('intercepted'))).pop();
    await tester.pumpAndSettle();
    expect(await future, PlaybackLaunchOutcome.launched);
  });

  testWidgets('history resume opens player at saved episode and position', (
    tester,
  ) async {
    phone(tester);
    watch.entries.add(
      HistoryEntry(
        sourceId: const SourceId('oploverz'),
        showId: const ShowId('show'),
        showTitle: 'Resume Show',
        showUrl: const ShowUrl('https://oploverz.xin/series/show'),
        category: 'sub',
        episodeId: const EpisodeId('show:3'),
        episodeNumber: 3,
        episodeUrl: const EpisodeUrl(
          'https://oploverz.xin/series/show/episode/3',
        ),
        position: const Duration(minutes: 7, seconds: 30),
        duration: const Duration(minutes: 24),
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    PlayerRouteArgs? playerArgs;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.player) {
            playerArgs = settings.arguments as PlayerRouteArgs;
          }
          return intercept(settings);
        },
        home: const HistoryScreen(showBack: false),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume Show').first);
    await tester.pumpAndSettle();
    expect(playerArgs, isNotNull);
    final ctx = tester.element(find.text('intercepted'));
    final player = playerArgs!.builder(ctx) as PlayerScreen;
    expect(player.resumePosition, const Duration(minutes: 7, seconds: 30));
    expect(player.resumeEpisodeId, const EpisodeId('show:3'));
    expect(player.resumeEpisodeNumber, 3);
  });

  testWidgets('history novel resume opens reader at saved chapter', (
    tester,
  ) async {
    phone(tester);
    read.entries.add(
      ReadEntry(
        sourceId: const SourceId('novel-src'),
        showId: const ShowId('https://example.com/novel/show'),
        title: 'Resume Novel',
        chapterId: const ChapterId('ch7'),
        chapterNumber: 7,
        chapterUrl: const ChapterUrl('https://example.com/novel/show/7'),
        pos: 420,
        total: 1000,
        updatedMs: DateTime.now().millisecondsSinceEpoch,
        type: ProviderType.novel,
      ),
    );
    PageBuilderRouteArgs? readerArgs;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.reader) {
            readerArgs = settings.arguments as PageBuilderRouteArgs;
          }
          return intercept(settings);
        },
        home: const HistoryScreen(showBack: false, initialIndex: 2),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume Novel').first);
    await tester.pumpAndSettle();
    expect(readerArgs, isNotNull);
    final ctx = tester.element(find.text('intercepted'));
    final reader = readerArgs!.builder(ctx) as NovelReaderScreen;
    expect(reader.chapters.single.number, 7);
    expect(reader.startIndex, 0);
    expect(reader.showTitle, 'Resume Novel');
  });

  testWidgets('detail list sheet adds then removes library entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      id: EntityId('show'),
      title: 'Offline Show',
      url: WebUrl('https://oploverz.xin/series/show'),
      type: ProviderType.anime,
      sourceId: SourceId('oploverz'),
    );
    const detail = MediaDetail(
      id: EntityId('show'),
      title: 'Offline Show',
      url: WebUrl('https://oploverz.xin/series/show'),
      type: ProviderType.anime,
      sourceId: SourceId('oploverz'),
    );
    WatchStatus? status;
    var inMyList = false;
    late BuildContext ctx;
    final auth = _Auth();
    addTearDown(auth.close);
    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ctx = context;
                return const Text('detail');
              },
            ),
          ),
        ),
      ),
    );
    DetailTitleActions actions() => DetailTitleActions(
      contextOf: () => ctx,
      mountedOf: () => true,
      setState: (fn) => fn(),
      itemOf: () => item,
      myList: myList,
      listStatus: listStatus,
      status: () => status,
      setStatus: (s) => status = s,
      setInMyList: (v) => inMyList = v,
      trackerProgress: () => null,
      setTrackerProgress: (_) {},
      setTracked: (_) {},
      setNextAiringEpisode: (_) {},
      setNextAiringAt: (_) {},
      trackerFetchStarted: () => true,
      setTrackerFetchStarted: (_) {},
      subscribed: () => false,
      snack: (_) {},
    );

    final addFuture = actions().openListSheet(detail);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watching'));
    await tester.pumpAndSettle();
    await addFuture;
    expect(myList.inList, isTrue);
    expect(listStatus.status, WatchStatus.watching);
    expect(status, WatchStatus.watching);
    expect(inMyList, isTrue);

    final removeFuture = actions().openListSheet(detail);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from list'));
    await tester.pumpAndSettle();
    await removeFuture;
    expect(myList.inList, isFalse);
    expect(listStatus.status, isNull);
    expect(status, isNull);
    expect(inMyList, isFalse);
  });

  testWidgets('signed-out status pick without tracker asks to sign in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      id: EntityId('show'),
      title: 'Offline Show',
      url: WebUrl('https://oploverz.xin/series/show'),
      type: ProviderType.anime,
      sourceId: SourceId('oploverz'),
    );
    const detail = MediaDetail(
      id: EntityId('show'),
      title: 'Offline Show',
      url: WebUrl('https://oploverz.xin/series/show'),
      type: ProviderType.anime,
      sourceId: SourceId('oploverz'),
    );
    var inMyList = false;
    late BuildContext ctx;
    final auth = _Auth(signedIn: false);
    addTearDown(auth.close);
    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ctx = context;
                return const Text('detail');
              },
            ),
          ),
        ),
      ),
    );
    final actions = DetailTitleActions(
      contextOf: () => ctx,
      mountedOf: () => true,
      setState: (fn) => fn(),
      itemOf: () => item,
      myList: myList,
      listStatus: listStatus,
      status: () => null,
      setStatus: (_) {},
      setInMyList: (v) => inMyList = v,
      trackerProgress: () => null,
      setTrackerProgress: (_) {},
      setTracked: (_) {},
      setNextAiringEpisode: (_) {},
      setNextAiringAt: (_) {},
      trackerFetchStarted: () => true,
      setTrackerFetchStarted: (_) {},
      subscribed: () => false,
      snack: (_) {},
    );
    final future = actions.openListSheet(detail);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watching'));
    await tester.pumpAndSettle();
    await future;
    expect(myList.inList, isFalse);
    expect(inMyList, isFalse);
    expect(find.textContaining('Sign in'), findsWidgets);
    await tester.pump(const Duration(seconds: 5));
  });
}
