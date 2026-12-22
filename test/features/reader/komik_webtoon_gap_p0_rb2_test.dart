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
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';

/// P0 RB2 Helium isi ulang 28: slider webtoon page gap sheet pengaturan reader komik (prefs webtoonPageGap 0-48, Padding bawah halaman strip vertikal) belum pernah diuji di MangaReaderScreen nyata (filter 27, background 26, fit 25, arah 24). Rantai gap 0 tanpa Padding, geser slider naik, mentok kiri kembali 0. Halaman provider fake, data nyata + perangkat = gerbang.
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
    dir = await Directory.systemTemp.createTemp('komik_webtoon_gap_rb2');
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
    'sheet pengaturan: slider webtoon page gap mengubah prefs + '
    'Padding bawah halaman strip vertikal, kembali 0 melepasnya',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => sl<ReaderPrefs>().setDirection('vertical'));
      final prefs = sl<ReaderPrefs>();
      expect(prefs.webtoonPageGap, 0);

      List<Padding> gapPaddings() => tester
          .widgetList<Padding>(find.byType(Padding))
          .where(
            (p) =>
                p.padding is EdgeInsets &&
                (p.padding as EdgeInsets).bottom > 0 &&
                (p.padding as EdgeInsets).top == 0 &&
                (p.padding as EdgeInsets).left == 0 &&
                (p.padding as EdgeInsets).right == 0,
          )
          .toList();

      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(find.byType(CustomScrollView), findsWidgets,
          reason: 'arah vertical: strip vertikal');
      expect(gapPaddings(), isEmpty,
          reason: 'gap 0: halaman tanpa Padding bawah gap');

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
          if (find
              .byKey(const ValueKey('reader-webtoon-page-gap'))
              .evaluate()
              .isNotEmpty) {
            return;
          }
        }
        fail('sheet pengaturan reader tidak terbuka');
      }

      Future<void> closeSheet() async {
        await tester.tapAt(const Offset(195, 40));
        await _settle(tester);
        await tester.pump(const Duration(milliseconds: 400));
        await _settle(tester);
      }

      await openSettings();
      final slider = find.byKey(const ValueKey('reader-webtoon-page-gap'));
      await tester.ensureVisible(slider);
      await _settle(tester);
      expect(find.text('Webtoon page gap'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/komik_webtoon_gap_p0_rb2.png'),
      );

      // Geser slider ke kanan: gap naik, prefs tersimpan.
      await tester.drag(slider, const Offset(120, 0));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(prefs.webtoonPageGap, greaterThan(0),
          reason: 'slider gap menyimpan prefs > 0');
      expect(prefs.webtoonPageGap, lessThanOrEqualTo(48));
      final gap = prefs.webtoonPageGap;
      await closeSheet();
      expect(gapPaddings(), isNotEmpty,
          reason: 'gap > 0 membungkus halaman strip Padding bawah');
      expect(
        (gapPaddings().first.padding as EdgeInsets).bottom,
        gap,
        reason: 'Padding bawah halaman = gap prefs persis',
      );

      // Geser kembali mentok kiri: gap 0, Padding lepas.
      await openSettings();
      await tester.ensureVisible(slider);
      await _settle(tester);
      await tester.drag(slider, const Offset(-400, 0));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(prefs.webtoonPageGap, 0,
          reason: 'slider mentok kiri mengembalikan gap 0');
      await closeSheet();
      expect(gapPaddings(), isEmpty,
          reason: 'gap 0 melepas Padding bawah halaman');
      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
      });
    },
  );
}
