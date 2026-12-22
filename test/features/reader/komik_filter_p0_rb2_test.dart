import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/reading_provider.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/reading/reader_settings.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';

/// P0 RB2 Helium isi ulang 27: segmented filter warna
/// sheet pengaturan reader komik (None/Grayscale/Invert/
/// Sepia, prefs global colorFilter) belum pernah diuji di
/// MangaReaderScreen nyata (background isi ulang 26, fit
/// 25, arah 24 sudah). Rantai: None bawaan tanpa
/// ColorFiltered -> Grayscale -> Invert -> Sepia ->
/// None, prefs + matriks ColorFiltered halaman berubah
/// tiap langkah. Jujur: halaman provider fake (egress
/// Helium terbatas), data nyata + perangkat = gerbang.
class _FakeReadingProvider implements BaseProvider, ReadingProvider {
  _FakeReadingProvider(this.sourceId, this.pagesByUrl);

  @override
  final SourceId sourceId;
  final Map<String, List<PageImage>> pagesByUrl;

  @override
  String get displayName => sourceId;

  @override
  Future<ProviderInfo> getInfo() => throw UnimplementedError();

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) =>
      throw UnimplementedError();

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) => throw UnimplementedError();

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) => throw UnimplementedError();

  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();

  @override
  Future<List<Episode>> getEpisodes(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) => throw UnimplementedError();

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) async =>
      pagesByUrl[chapterUrl] ?? const [];

  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) =>
      throw UnimplementedError();
}

/// Profil loaded bukan Kids, seperti sesi produksi sesudah boot.
class _LoadedProfileStore implements ViewerProfileStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier(0);

  @override
  final ValueNotifier<int> identityRevision = ValueNotifier(0);

  @override
  bool get isLoadedForCurrentUser => true;

  @override
  ViewerProfile get activeProfile => const ViewerProfile(
    id: EntityId('default'),
    name: 'Home',
    isKids: false,
  );

  @override
  ProfileId get dataProfileId => const ProfileId('default');

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  const sourceId = SourceId('ani:m');
  const showId = ShowId('m1');

  setUp(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp',
        );
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    dir = await Directory.systemTemp.createTemp('komik_filter_rb2');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    await ReadStore.init();
    await ReadHistory.init();
    await ReaderPrefs.init();
    await ReaderOverrideStore.init();
    sl.registerSingleton<ReadStore>(ReadStore());
    sl.registerSingleton<ReadHistory>(
      ReadHistory(SupabaseService(), () => null),
    );
    sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
    sl.registerSingleton<ReaderOverrideStore>(ReaderOverrideStore());
    sl.registerSingleton<ViewerProfileStore>(_LoadedProfileStore());
    final ani = AniyomiManager();
    ani.register(
      _FakeReadingProvider(sourceId, {
        'u1': [
          for (var i = 0; i < 5; i++)
            PageImage(url: WebUrl('https://example.com/c1p$i.jpg')),
        ],
        'u2': [
          for (var i = 0; i < 4; i++)
            PageImage(url: WebUrl('https://example.com/c2p$i.jpg')),
        ],
        'u3': [
          for (var i = 0; i < 3; i++)
            PageImage(url: WebUrl('https://example.com/c3p$i.jpg')),
        ],
      }),
    );
    sl.registerSingleton<SourceRepository>(
      SourceRepository(
        manager: ProviderManager(dio: Dio()),
        csManager: CloudStreamManager(),
        aniManager: ani,
        activeSource: ActiveSourceCubit(),
        prefs: PlaybackPrefs(),
      ),
    );
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await sl.reset();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Widget harness() => MaterialApp(
    home: MangaReaderScreen(
      sourceId: sourceId,
      showId: showId,
      showTitle: 'Komik Uji',
      cover: null,
      chapters: [
        Episode(
          id: const EntityId('c1'),
          title: 'Chapter 1',
          url: const WebUrl('u1'),
          number: 1,
        ),
        Episode(
          id: const EntityId('c2'),
          title: 'Chapter 2',
          url: const WebUrl('u2'),
          number: 2,
        ),
        Episode(
          id: const EntityId('c3'),
          title: 'Chapter 3',
          url: const WebUrl('u3'),
          number: 3,
        ),
      ],
      startIndex: 0,
    ),
  );

  Future<void> closeReader(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    // Drain flutter_cache_manager cleanup timers (pola
    // manga_reader_test disposeHarness).
    await tester.pump(const Duration(seconds: 11));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 11));
  }

  testWidgets(
    'sheet pengaturan: filter Grayscale/Invert/Sepia/None mengubah '
    'ColorFiltered halaman reader + prefs tersimpan',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));
      final prefs = sl<ReaderPrefs>();
      expect(prefs.colorFilter, 'none');
      expect(prefs.customColorFilter, isFalse);

      List<ColorFiltered> pageFilters() =>
          tester.widgetList<ColorFiltered>(find.byType(ColorFiltered)).toList();

      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(find.byType(PageView), findsOneWidget);
      expect(pageFilters(), isEmpty,
          reason: 'filter None: halaman tanpa ColorFiltered');

      Future<void> openSettings() async {
        for (var attempt = 0; attempt < 3; attempt++) {
          await tester.tapAt(const Offset(195, 422));
          await _settle(tester);
          final btn = find.byIcon(Icons.more_vert_rounded);
          if (btn.evaluate().isEmpty) continue;
          await tester.tap(btn.first, warnIfMissed: false);
          await _settle(tester);
          await tester.pump(const Duration(milliseconds: 400));
          await _settle(tester);
          final item = find.byKey(const ValueKey('reader-menu-settings'));
          if (item.evaluate().isEmpty) continue;
          await tester.tap(item.first);
          await _settle(tester);
          await tester.pump(const Duration(milliseconds: 400));
          await _settle(tester);
          if (find.text('Grayscale').evaluate().isNotEmpty) return;
        }
        fail('sheet pengaturan reader tidak terbuka');
      }

      Future<void> closeSheet() async {
        await tester.tapAt(const Offset(195, 40));
        await _settle(tester);
        await tester.pump(const Duration(milliseconds: 400));
        await _settle(tester);
      }

      Future<void> pickFilter(String label) async {
        await openSettings();
        await tester.ensureVisible(find.text(label));
        await _settle(tester);
        await tester.tap(find.text(label));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await _settle(tester);
      }

      await openSettings();
      await tester.ensureVisible(find.text('Grayscale'));
      await _settle(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/komik_filter_p0_rb2.png'),
      );
      await tester.tap(find.text('Grayscale'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(prefs.colorFilter, 'grayscale');
      await closeSheet();
      expect(pageFilters(), isNotEmpty,
          reason: 'filter Grayscale membungkus halaman');
      expect(
        pageFilters().first.colorFilter,
        readerColorFilter('grayscale'),
      );

      await pickFilter('Invert');
      expect(prefs.colorFilter, 'invert');
      await closeSheet();
      expect(pageFilters().first.colorFilter, readerColorFilter('invert'),
          reason: 'filter Invert mengubah matriks halaman');

      await pickFilter('Sepia');
      expect(prefs.colorFilter, 'sepia');
      await closeSheet();
      expect(pageFilters().first.colorFilter, readerColorFilter('sepia'),
          reason: 'filter Sepia mengubah matriks halaman');

      await pickFilter('None');
      expect(prefs.colorFilter, 'none');
      await closeSheet();
      expect(pageFilters(), isEmpty,
          reason: 'filter None melepas ColorFiltered halaman');
      expect(find.textContaining('ch 1'), findsWidgets);
      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
      });
    },
  );
}
