// Redesign lanjutan (UI-OWNER-DESIGNS §1.11/§1.13/§1.14): Detail — tombol
// Putar pill putih, aksi lingkaran (My List/Bagikan/Web), tab
// Overview/Episode/Comments, dan seksi Relasi/Tag yang hanya muncul bila
// datanya ada.
//
// Harness is a trimmed copy of reading_detail_routing_test.dart's stubs:
// DetailScreen builds its own cubit internally, so the pump needs the same
// GetIt graph, minus the reading-routing extras.

import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_extras.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/trailer/trailer_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/detail/detail_a11y.dart';
import 'package:hutatsu/features/detail/detail_screen.dart';
import 'package:hutatsu/features/player/mpv_player_pool.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Minimal stubs — no Hive, no platform channels, no network ───────────────

class _StubSourceRepository implements SourceRepository {
  _StubSourceRepository(this._detail);
  final MediaDetail _detail;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  String baseUrlFor(SourceId sourceId) => '';

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async => _detail;

  @override
  Future<List<VideoSource>> sources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
    bool fast = false,
  }) async => const [
    VideoSource(url: WebUrl('https://test/video.m3u8'), quality: '1080p'),
  ];

  @override
  Future<({List<VideoSource> sources, bool done})> polledSources(
    EpisodeUrl episodeUrl, {
    SourceId? sourceId,
  }) async => (sources: const <VideoSource>[], done: true);

  @override
  void prefetch(EpisodeUrl url, {SourceId? sourceId}) {}

  @override
  Future<void> prefetchAndWait(EpisodeUrl url, {SourceId? sourceId}) async {}

  @override
  void cancelPrefetch(EpisodeUrl url, {SourceId? sourceId}) {}

  @override
  void forgetWarmedPages(ChapterUrl url, {SourceId? sourceId}) {}

  @override
  SourceId get sourceId => SourceId('test');

  @override
  bool hasSource(SourceId id) => false;

  @override
  String displayName(SourceId id) => id;

  @override
  List<({EntityId id, String name})> get loadedSources => const [];
}

class _FakeTitlePrefs extends TitlePrefsStore {
  @override
  String? category(String s, String u) => null;

  @override
  Future<void> setCategory(String s, String u, String c) async {}

  @override
  bool hasStremioPreference(EpisodeUrl episodeUrl, ShowUrl showUrl) => false;

  @override
  String? sourceLabel(String s, String u) => null;

  @override
  Future<void> setSourceLabel(String s, String u, String label) async {}
}

class _FakeMyListStore implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  bool contains(MediaItem m) => false;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

class _FakeListStatusStore implements ListStatusStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  WatchStatus? statusOf(MediaItem m) => null;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

class _FakeResumeStore implements ResumeStore {
  /// Marks by episode id, set by the accessibility tests; empty (the
  /// default) is the untouched title every other test pumps.
  static Map<String, ResumeMark> marks = const {};

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  ResumeMark? get(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      marks['$episodeId'];
}

class _FakeReadStore extends ReadStore {
  @override
  ({int pos, int total})? get(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
  ) => null;

  @override
  bool finished(SourceId sourceId, ShowId showId, ChapterId chapterId) => false;
}

class _FakeReadHistory extends ReadHistory {
  _FakeReadHistory() : super(SupabaseService(), () => null);

  @override
  ReadEntry? get(SourceId sourceId, ShowId showId) => null;
}

class _FakeProviderRegistry implements ProviderRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) => null;

  @override
  List<ProviderRegistryEntry> getAll() => const [];
}

class _FakeCloudStreamManager extends ChangeNotifier
    implements CloudStreamManager {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  BaseProvider? get(SourceId sourceId) => null;

  @override
  String? repoNameForSourceId(SourceId sourceId) => null;

  @override
  List<CloudStreamProvider> get enabled => const [];
}

class _FakeDownloadManager extends ChangeNotifier implements DownloadManager {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  DownloadRecord? recordFor(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      null;

  @override
  Future<DownloadRecord?> finishedForEpisode({
    required SourceId sourceId,
    required ShowId showId,
    required EpisodeId episodeId,
    EpisodeUrl? episodeUrl,
    MalId? malId,
    double? episodeNumber,
  }) async => null;
}

class _FakeTrailerService extends TrailerService {
  _FakeTrailerService() : super(Dio());

  /// Set by the scroll tests: a resolved trailer mounts the hero player
  /// and its full-hero tap overlay, exactly as on the owner's phone.
  static String? id;

  @override
  Future<String?> youtubeId({
    required String title,
    String? englishTitle,
    required ProviderType type,
    String? year,
  }) async => id;
}

class _FakePlaybackPrefs extends PlaybackPrefs {
  @override
  String get externalPlayerPackage => '';
  @override
  bool get styledSubtitles => false;

  @override
  bool get chooseLinkFirst => false;

  @override
  bool get autoAddToMyList => false;

  @override
  String get defaultCategory => 'sub';

  @override
  String get batchDownloadStyle => 'classic';
}

class _WarmupPool extends MpvPlayerPool {
  @override
  void warmUp({required bool libass}) {}
  @override
  Future<void> clear() async {}
}

class _FakeAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _FakeAuthCubit() : super(const AuthState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ── Test data ────────────────────────────────────────────────────────────────

const _animeItem = MediaItem(
  id: EntityId('test-anime'),
  title: 'Test Anime',
  url: WebUrl('http://test/anime'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);

const _animeDetail = MediaDetail(
  id: EntityId('test-anime'),
  title: 'Test Anime',
  url: WebUrl('http://test/anime'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  description: 'A test synopsis.',
  genres: ['Action', 'Fantasy'],
  year: '2026',
  status: MediaStatus.ongoing,
  score: 74,
  episodes: [
    Episode(id: EntityId('e1'), title: 'Episode 1', url: WebUrl('/e1'), number: 1),
    Episode(id: EntityId('e2'), title: 'Episode 2', url: WebUrl('/e2'), number: 2),
  ],
);

const _fullDetail = MediaDetail(
  id: EntityId('test-anime'),
  title: 'Test Anime',
  url: WebUrl('http://test/anime'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  description: 'A test synopsis.',
  genres: ['Action', 'Fantasy'],
  year: '2026',
  status: MediaStatus.ongoing,
  score: 74,
  episodes: [
    Episode(id: EntityId('e1'), title: 'Episode 1', url: WebUrl('/e1'), number: 1),
    Episode(id: EntityId('e2'), title: 'Episode 2', url: WebUrl('/e2'), number: 2),
  ],
  relations: [
    MediaRelation(title: 'Related Show', relation: 'Sequel'),
  ],
  tags: [MediaTag(name: 'Time Travel', rank: 92)],
);

void main() {
  late Directory readerPrefsDir;

  setUp(() async {
    _FakeResumeStore.marks = const {};
    _FakeTrailerService.id = null;
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp',
        );

    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<AuthCubit>(_FakeAuthCubit());
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<ListStatusStore>(_FakeListStatusStore());
    sl.registerSingleton<ResumeStore>(_FakeResumeStore());
    sl.registerSingleton<ProviderRegistry>(_FakeProviderRegistry());
    sl.registerSingleton<CloudStreamManager>(_FakeCloudStreamManager());
    sl.registerSingleton<DownloadManager>(_FakeDownloadManager());
    sl.registerSingleton<TitlePrefsStore>(_FakeTitlePrefs());
    sl.registerSingleton<PlaybackPrefs>(_FakePlaybackPrefs());
    sl.registerSingleton<TrailerService>(_FakeTrailerService());
    sl.registerSingleton<TrackerHub>(TrackerHub(const []));
    sl.registerSingleton<MpvPlayerPool>(_WarmupPool());
    readerPrefsDir = await Directory.systemTemp.createTemp('reader_prefs_test');
    Hive.init(readerPrefsDir.path);
    await ReaderPrefs.init();
    sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
    await ChapterDownloadStore.init();
    sl.registerSingleton<ChapterDownloadStore>(ChapterDownloadStore());
    sl.registerLazySingleton<ChapterDownloader>(
      () =>
          ChapterDownloader(sl<SourceRepository>(), sl<ChapterDownloadStore>()),
    );
    sl.registerSingleton<ReadStore>(_FakeReadStore());
    sl.registerSingleton<ReadHistory>(_FakeReadHistory());
    sl.registerSingleton<WatchHistory>(
      WatchHistory(SupabaseService(), () => null),
    );
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await sl.reset();
    await Hive.deleteFromDisk();
    if (await readerPrefsDir.exists()) {
      await readerPrefsDir.delete(recursive: true);
    }
  });

  Future<void> pumpDetail(
    WidgetTester tester, {
    MediaDetail detail = _animeDetail,
    Size? size,
    double textScale = 1,
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    final stub = _StubSourceRepository(detail);
    if (sl.isRegistered<SourceRepository>()) {
      await sl.unregister<SourceRepository>();
      await sl.unregister<CatalogueRepository>();
    }
    sl.registerSingleton<SourceRepository>(stub);
    sl.registerSingleton<CatalogueRepository>(stub);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('id'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: DetailScreen(item: _animeItem),
      ),
    );
    // The detail load and the cast/relations enrichment are async, and the
    // screen crossfades in from the loader — a fixed pump() + pump(1s) does
    // not guarantee the Overview data (score, relations, tags) has landed
    // before the expects run. Settle instead, as the sibling DetailScreen
    // tests (reading_detail_routing, zmode selector placement) do.
    await tester.pump();
    await tester.pumpAndSettle();
  }

  /// The 52dp circle behind an icon action: black 62% + white 35% border.
  ///
  /// The circle is a SIBLING of the label, not its ancestor — _IconAction
  /// lays out [circle, gap, label] in a Column — so find the label's Column
  /// first, then the circle inside it. An ancestor search from the label can
  /// never match the circle.
  Finder actionCircle(String label) => find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(Column)),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle &&
          (w.decoration as BoxDecoration).border is Border &&
          ((w.decoration as BoxDecoration).border as Border).top.color ==
              Colors.white.withValues(alpha: 0.35),
    ),
  );

  testWidgets('hero shows a white Putar pill', (tester) async {
    await pumpDetail(tester);

    expect(find.text('Putar'), findsOneWidget);
    final pill = find.ancestor(
      of: find.text('Putar'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Material &&
            w.color == Colors.white &&
            w.borderRadius == BorderRadius.circular(26),
      ),
    );
    expect(pill, findsOneWidget);
    final label = tester.widget<Text>(find.text('Putar'));
    expect(label.style?.color, Colors.black);
  });

  testWidgets('circle actions My List / Bagikan / Web render', (tester) async {
    await pumpDetail(tester);

    for (final label in ['My List', 'Bagikan', 'Web']) {
      expect(find.text(label), findsOneWidget);
      expect(actionCircle(label), findsOneWidget);
    }
    // "Beri tahu" is Android-only (Platform.isAndroid), so it cannot render
    // on the Linux/macOS test host — its presence is not asserted here.
  });

  testWidgets('tabs Overview / Episode / Comments render, Overview selected',
      (tester) async {
    await pumpDetail(tester);

    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Episode'), findsWidgets);
    expect(find.text('Comments'), findsOneWidget);
    // Selected tab: accent fill (darkened for white-text contrast)
    // behind the white label.
    final selected = find.ancestor(
      of: find.text('Overview'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color ==
                detailAccentFill(AppColors.accent),
      ),
    );
    expect(selected, findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Overview')).style?.color,
      Colors.white,
    );
  });

  testWidgets('rating star uses the gold token, never the red accent',
      (tester) async {
    await pumpDetail(tester);

    // The overview body sits below the hero inside the NestedScrollView,
    // so at rest the body sliver is offstage for finders; collapse the hero
    // to bring the body into view before asserting on it.
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    final star = tester.widget<Icon>(find.byIcon(Icons.star_rounded).first);
    expect(star.color, AppColors.star);
  });

  testWidgets('Relasi and Tag sections hide when the detail has no data',
      (tester) async {
    await pumpDetail(tester);

    expect(find.text('Relasi'), findsNothing);
    expect(find.byKey(const ValueKey('ov-relations')), findsNothing);
    expect(find.text('Tag'), findsNothing);
    expect(find.textContaining('Time Travel'), findsNothing);
  });

  testWidgets('Relasi and Tag sections show when the detail has data',
      (tester) async {
    await pumpDetail(tester, detail: _fullDetail);

    // The overview body sits below the hero inside the NestedScrollView,
    // so at rest the body sliver is offstage for finders; collapse the hero
    // to bring the body into view before asserting on it.
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.text('Relasi'), findsOneWidget);
    expect(find.byKey(const ValueKey('ov-relations')), findsOneWidget);
    expect(find.text('Related Show'), findsOneWidget);
    // Relation type reads as a black 60% poster badge, never coloured.
    expect(find.text('SEQUEL'), findsOneWidget);
    expect(find.text('Tag'), findsOneWidget);
    expect(find.textContaining('Time Travel'), findsOneWidget);
  });

  // ── Accessibility: spoken names, states and touch targets ──────────────

  testWidgets('main actions announce name, role and state once',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDetail(tester);

    // Title is one header/button node (the collapsed-bar copy is out of
    // the semantics tree while invisible), genres read in normal case.
    final title = tester.getSemantics(find.bySemanticsLabel('Test Anime'));
    expect(title.getSemanticsData().flagsCollection.isHeader, isTrue);
    expect(title.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(
      find.bySemanticsLabel(RegExp(r'Action, Fantasy')),
      findsOneWidget,
    );

    // Play: button role, enabled, full label.
    final play = tester.getSemantics(find.bySemanticsLabel('Putar'));
    expect(play.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(
      play.getSemanticsData().flagsCollection.isEnabled,
      Tristate.isTrue,
    );

    // Icon actions speak their tooltip, with the toggle state the
    // accent colour only implies.
    final myList = tester.getSemantics(
      find.bySemanticsLabel('Tambahkan ke My List'),
    );
    expect(myList.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(
      myList.getSemanticsData().flagsCollection.isToggled,
      Tristate.isFalse,
    );
    expect(find.bySemanticsLabel('Bagikan'), findsOneWidget);
    expect(find.bySemanticsLabel('Buka situs sumber'), findsOneWidget);

    // Tab chips: announced once, selected state, 48dp hit area.
    final overview = find.bySemanticsLabel('Overview');
    expect(overview, findsOneWidget);
    expect(
      tester
          .getSemantics(overview)
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    expect(tester.getSize(overview).height, greaterThanOrEqualTo(48));

    // Overview meta reads as one meaningful line, rating included.
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'2026.*Rating 7\.4')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('episode rows speak status; download stays reachable',
      (tester) async {
    _FakeResumeStore.marks = {
      'e1': ResumeMark(
        position: const Duration(minutes: 24),
        duration: const Duration(minutes: 24),
      ),
      'e2': ResumeMark(
        position: const Duration(seconds: 1080),
        duration: const Duration(seconds: 2400),
      ),
    };
    final handle = tester.ensureSemantics();
    await pumpDetail(tester);
    // First "Episode" label is the tab chip; the Overview facts
    // below also carry an Episode count row in the union layout.
    await tester.tap(find.bySemanticsLabel('Episode').first);
    await tester.pumpAndSettle();
    // Collapse the hero so the episode list is on stage.
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(RegExp(r'Sudah ditonton')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'45% ditonton, Lanjutkan')),
      findsOneWidget,
    );
    // The visual LANJUT badge is excluded from semantics: the row
    // status already says Lanjutkan, so it must not be announced
    // a second time from the badge text.
    final resumeRow = tester.getSemantics(
      find.bySemanticsLabel(RegExp(r'45% ditonton, Lanjutkan')),
    );
    expect(resumeRow.label, isNot(contains('LANJUT')));

    // Per-episode download is its own 48dp button, not swallowed by
    // the row's merged semantics.
    final downloads = find.bySemanticsLabel('Unduh episode');
    expect(downloads, findsNWidgets(2));
    final dlSize = tester.getSize(downloads.first);
    expect(dlSize.width, greaterThanOrEqualTo(48));
    expect(dlSize.height, greaterThanOrEqualTo(48));

    // Header circles and the overflow menu are 48dp targets.
    final gridToggle = find.bySemanticsLabel('Tampilan kisi');
    expect(tester.getSize(gridToggle), const Size(48, 48));
    expect(
      tester.getSize(find.bySemanticsLabel('Lainnya')),
      const Size(48, 48),
    );

    // Grid tiles speak number + status and clear 48dp tall.
    await tester.tap(gridToggle);
    await tester.pumpAndSettle();
    final tile = find.bySemanticsLabel(
      RegExp(r'Episode 1, Sudah ditonton'),
    );
    expect(tile, findsOneWidget);
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
    expect(
      find.bySemanticsLabel(RegExp(r'Episode 2, 45% ditonton')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('large text on a narrow phone does not overflow',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDetail(
      tester,
      size: const Size(360, 800),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Putar'), findsOneWidget);
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets(
      'hero facts and quick actions fit the first screen on a short phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpDetail(tester);

    // Rating/year/genres live on the hero now, not only in Overview.
    expect(find.byKey(const ValueKey('detail-hero-meta')), findsOneWidget);
    expect(find.text('7.4'), findsWidgets);
    expect(find.text('2026'), findsWidgets);
    expect(find.text('ACTION \u2022 FANTASY'), findsOneWidget);
    // Play, Download and the favourite (My List) action are all visible
    // without scrolling: their bottoms sit inside the 640dp viewport.
    expect(find.text('Putar'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    expect(find.text('My List'), findsOneWidget);
    for (final finder in [
      find.text('Putar'),
      find.byIcon(Icons.file_download_outlined),
      find.text('My List'),
    ]) {
      expect(finder, findsOneWidget);
      expect(tester.getBottomRight(finder).dy, lessThanOrEqualTo(640));
    }
    expect(tester.takeException(), isNull);
  });

  // ── Scroll: the header alone can fill a phone screen ─────────────────────
  // Owner report (28 Dec 2026, Detail Spirit Circle): hero + Putar +
  // Auto Resolve + actions + Galeri fill the screen, the tab bar sits
  // below the fold, and the page would not scroll. A vertical drag that
  // STARTS on the header (hero art, action row, gallery strip) must move
  // the outer scroll so the pinned tabs come into view — dragging only
  // the body below the fold is not reachable when the header is taller
  // than the viewport.
  const galleryDetail = MediaDetail(
    id: EntityId('test-anime'),
    title: 'Test Anime',
    url: WebUrl('http://test/anime'),
    type: ProviderType.anime,
    sourceId: SourceId('test'),
    description: 'A test synopsis.',
    genres: ['Action', 'Fantasy'],
    year: '2026',
    status: MediaStatus.ongoing,
    score: 74,
    cover: ImageUrl('https://test/poster.jpg'),
    banner: ImageUrl('https://test/backdrop.jpg'),
    episodes: [
      Episode(
        id: EntityId('e1'),
        title: 'Episode 1',
        url: WebUrl('/e1'),
        number: 1,
      ),
      Episode(
        id: EntityId('e2'),
        title: 'Episode 2',
        url: WebUrl('/e2'),
        number: 2,
      ),
    ],
  );

  Future<double> tabTopAfterDragFrom(
    WidgetTester tester,
    Offset start,
  ) async {
    await pumpDetail(
      tester,
      detail: galleryDetail,
      size: const Size(390, 700),
    );
    final before = tester.getTopLeft(find.text('Overview')).dy;
    await tester.dragFrom(start, const Offset(0, -320));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.text('Overview')).dy;
    // The drag must actually move the page: the tab bar travels up by a
    // large fraction of the drag and ends inside the 700dp viewport.
    expect(after, lessThan(before - 120),
        reason: 'drag from $start moved tab bar $before -> $after');
    expect(after, lessThan(700));
    expect(tester.takeException(), isNull);
    return after;
  }

  testWidgets('vertical drag starting on the hero scrolls the page',
      (tester) async {
    await tabTopAfterDragFrom(tester, const Offset(195, 140));
  });

  testWidgets('vertical drag starting on the action row scrolls the page',
      (tester) async {
    await pumpDetail(
      tester,
      detail: galleryDetail,
      size: const Size(390, 700),
    );
    final start = tester.getCenter(find.text('My List'));
    final before = tester.getTopLeft(find.text('Overview')).dy;
    await tester.dragFrom(start, const Offset(0, -320));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.text('Overview')).dy;
    expect(after, lessThan(before - 120),
        reason: 'drag from action row $start moved tab bar $before -> $after');
    expect(after, lessThan(700));
  });

  testWidgets('tab bar is on the first screen even with gallery art',
      (tester) async {
    // The gallery used to sit in the header, between the actions and
    // the tabs: hero + Putar + Auto Resolve + actions + Galeri filled
    // the phone and the tabs sat below the fold (owner screenshot,
    // Detail Spirit Circle). The gallery now lives in Overview, so the
    // pinned tabs are visible without scrolling on a phone.
    for (final size in [const Size(390, 700), const Size(360, 640)]) {
      await pumpDetail(tester, detail: galleryDetail, size: size);
      final tabBottom = tester.getBottomLeft(find.text('Overview')).dy;
      expect(tabBottom, lessThanOrEqualTo(size.height),
          reason: 'tab bar bottom $tabBottom at $size');
      // The gallery is still on the page, in Overview under the tabs.
      expect(
        find.byKey(const ValueKey('detail-gallery-poster'),
            skipOffstage: false),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('slow drag on hero scrolls on a short phone', (tester) async {
    await pumpDetail(
      tester,
      detail: galleryDetail,
      size: const Size(360, 640),
    );
    final before =
        tester.getTopLeft(find.text('Overview', skipOffstage: false)).dy;
    await tester.timedDragFrom(
      const Offset(180, 140),
      const Offset(0, -320),
      const Duration(milliseconds: 900),
    );
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.text('Overview')).dy;
    expect(after, lessThan(before - 120),
        reason: 'slow hero drag moved tab bar $before -> $after');
    expect(after, lessThan(640));
  });

  testWidgets('drag starting on Putar scrolls the page', (tester) async {
    await pumpDetail(
      tester,
      detail: galleryDetail,
      size: const Size(390, 700),
    );
    final before = tester.getTopLeft(find.text('Overview')).dy;
    await tester.dragFrom(
      tester.getCenter(find.text('Putar')),
      const Offset(0, -320),
    );
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.text('Overview')).dy;
    expect(after, lessThan(before - 120),
        reason: 'Putar drag moved tab bar $before -> $after');
  });

  testWidgets('Overview renders with provider boxes open as Box<Map>',
      (tester) async {
    // Boot opens both boxes typed; DetailSourceTransparency used to
    // Hive.box<dynamic> them in initState, throwing HiveError and
    // replacing Overview with the release ErrorWidget (owner HP
    // 29 Dec: Overview white/empty on every title).
    await tester.runAsync(() async {
      await Hive.openBox<Map>(ProviderRegistry.boxName);
      await Hive.openBox<Map>(ProviderReposRegistry.boxName);
    });
    await pumpDetail(tester, detail: galleryDetail, size: const Size(390, 700));
    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('Overview'), findsOneWidget);
  });

  testWidgets('action row fits a 360dp phone without sideways scroll',
      (tester) async {
    await pumpDetail(tester, detail: galleryDetail, size: const Size(360, 640));
    for (final label in ['My List', 'Bagikan', 'Web']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThanOrEqualTo(0), reason: label);
      expect(rect.right, lessThanOrEqualTo(360), reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('diagonal drag on action row scrolls page, stays Overview',
      (tester) async {
    await pumpDetail(tester, detail: galleryDetail, size: const Size(390, 700));
    final before = tester.getTopLeft(find.text('Overview')).dy;
    await tester.timedDragFrom(
      tester.getCenter(find.text('My List')),
      const Offset(-60, -320),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.text('Overview')).dy;
    expect(after, lessThan(before - 120),
        reason: 'diagonal drag moved tab bar $before -> $after');
    expect(tester.takeException(), isNull);
  });
}
