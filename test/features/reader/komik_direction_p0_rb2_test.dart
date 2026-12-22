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

/// P0 RB2 Helium isi ulang 24: switch arah baca sheet
/// pengaturan reader komik (Default/LTR/RTL/Vertical,
/// override per seri) belum pernah diuji di
/// MangaReaderScreen nyata. Rantai: LTR PageView ->
/// Vertical strip CustomScrollView -> RTL PageView
/// reverse -> Default override bersih kembali LTR.
/// ReaderOverrideStore didaftarkan seperti injector
/// produksi. Jujur: halaman provider fake (egress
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
    dir = await Directory.systemTemp.createTemp('komik_direction_rb2');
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
    'sheet pengaturan: arah Vertical/RTL/Default mengubah '
    'body reader + override tersimpan',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));
      final overrides = sl<ReaderOverrideStore>();
      expect(overrides.modeOverride(sourceId, showId), isNull);

      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(find.byType(PageView), findsOneWidget);
      expect(tester.widget<PageView>(find.byType(PageView)).reverse,
          isFalse);

      Future<void> openSettings() async {
        // Chrome tampil lewat ketuk tengah, more_vert membuka
        // menu, item reader-menu-settings membuka sheet.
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
          if (find.text('Vertical').evaluate().isNotEmpty) return;
        }
        fail('sheet pengaturan reader tidak terbuka');
      }

      Future<void> closeSheet() async {
        await tester.tapAt(const Offset(195, 40));
        await _settle(tester);
        await tester.pump(const Duration(milliseconds: 400));
        await _settle(tester);
      }

      // Vertical: body jadi strip vertikal, override tersimpan.
      await openSettings();
      expect(find.text('Left to right'), findsOneWidget);
      expect(find.text('Right to left'), findsOneWidget);
      await tester.ensureVisible(find.text('Vertical'));
      await _settle(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/komik_direction_p0_rb2.png'),
      );
      await tester.tap(find.text('Vertical'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(overrides.modeOverride(sourceId, showId), 'vertical');
      await closeSheet();
      expect(find.byType(PageView), findsNothing,
          reason: 'arah Vertical mengganti PageView strip vertikal');
      expect(find.byType(CustomScrollView), findsWidgets);

      // RTL: kembali PageView terbalik.
      await openSettings();
      await tester.ensureVisible(find.text('Right to left'));
      await _settle(tester);
      await tester.tap(find.text('Right to left'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(overrides.modeOverride(sourceId, showId), 'rtl');
      await closeSheet();
      expect(find.byType(PageView), findsOneWidget);
      expect(tester.widget<PageView>(find.byType(PageView)).reverse,
          isTrue,
          reason: 'arah RTL membalik PageView');
      expect(find.textContaining('ch 1'), findsWidgets);

      // Default: override dibersihkan, kembali prefs LTR.
      await openSettings();
      await tester.ensureVisible(find.text('Default').first);
      await _settle(tester);
      await tester.tap(find.text('Default').first);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(overrides.modeOverride(sourceId, showId), isNull,
          reason: 'Default menghapus override per seri');
      await closeSheet();
      expect(find.byType(PageView), findsOneWidget);
      expect(tester.widget<PageView>(find.byType(PageView)).reverse,
          isFalse);
      await closeReader(tester);
      // Tulis override Hive dimulai dari zona fake-async sheet;
      // flush/close di zona nyata supaya tearDown Hive.close
      // tidak menunggu tulis yang tak pernah selesai.
      await tester.runAsync(() async {
        await Hive.box(ReaderOverrideStore.boxName).flush();
      });
    },
  );
}
