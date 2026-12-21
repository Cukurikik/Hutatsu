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
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';

/// P0 RB2 Helium (isi ulang 4, gerbang dibuka owner): bookmark UI
/// reader komik benar-benar di-tap di layar reader penuh +
/// posisi baca resume sesudah reader ditutup dan dibuka lagi.
///
/// Sebelumnya: store bookmark terbukti (komik_offline_chain),
/// scrubber terbukti sendiri (reader_scrubber_marks), resume
/// halaman terbukti dari posisi pra-seed (manga_reader_test) —
/// tapi tap bookmark di MangaReaderScreen nyata dan rantai
/// baca→bookmark→tutup→buka lagi→posisi+bookmark utuh belum
/// pernah dibuktikan. Gate UX16 fail-closed: tanpa
/// ViewerProfileStore terdaftar/identity loaded, tombol bookmark
/// disembunyikan (blocked) — test ini mendaftarkan profil loaded
/// seperti produksi.
///
/// Jujur cakupan: egress Helium 000 (api.mangadex.org tidak
/// terjangkau dari Daytona), halaman dari provider fake
/// berbentuk sumber komik; data nyata MangaDex + perangkat =
/// gerbang merge/perangkat.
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
    dir = await Directory.systemTemp.createTemp('komik_bookmark_rb2');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    await ReadStore.init();
    await ReadHistory.init();
    await ReaderPrefs.init();
    sl.registerSingleton<ReadStore>(ReadStore());
    sl.registerSingleton<ReadHistory>(
      ReadHistory(SupabaseService(), () => null),
    );
    sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
    sl.registerSingleton<ViewerProfileStore>(_LoadedProfileStore());
    final ani = AniyomiManager();
    ani.register(
      _FakeReadingProvider(sourceId, {
        'u1': [
          for (var i = 0; i < 5; i++)
            PageImage(url: WebUrl('https://example.com/p$i.jpg')),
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
    'bookmark di-tap di reader komik + tutup/buka resume posisi & bookmark',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

      // Buka reader: halaman 1 dari 5.
      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(find.byType(PageView), findsOneWidget);

      // Pindah ke halaman 3 (indeks 2) lewat PageView, seperti
      // geser pengguna; posisi tersimpan ReadStore.
      final pv = tester.widget<PageView>(find.byType(PageView));
      await tester.runAsync(() async {
        pv.controller!.jumpToPage(2);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await _settle(tester);
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        closeTo(2, 0.01),
      );

      // Tampilkan chrome (ketuk zona tengah), tap bookmark.
      await tester.tapAt(const Offset(195, 422));
      await _settle(tester);
      final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
      expect(
        toggle,
        findsOneWidget,
        reason: 'tombol bookmark tampil di chrome reader (profil loaded)',
      );
      await tester.tap(toggle);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await _settle(tester);

      // Bookmark halaman 3 persisten di store (profil default).
      final marks = PageMarkStore(
        currentProfileId: () => 'default',
      ).marksFor(sourceId, showId, const ChapterId('c1'));
      expect(marks, hasLength(1));
      expect(marks.single.page, 2);
      expect(marks.single.bookmarked, isTrue);
      // Ikon berubah jadi bookmark terisi.
      expect(find.byIcon(Icons.bookmark_rounded), findsWidgets);
      await expectLater(
        find.byType(MangaReaderScreen),
        matchesGoldenFile('goldens/komik_bookmark_resume_p0_rb2.png'),
      );

      // Tutup reader: posisi baca tersimpan.
      await closeReader(tester);
      final saved = sl<ReadStore>().get(sourceId, showId, const ChapterId('c1'));
      expect(saved, isNotNull);
      expect(saved!.pos, 2, reason: 'posisi halaman 3 tersimpan saat tutup');
      expect(saved.total, 5);

      // Buka lagi: resume tepat di halaman 3, bookmark utuh.
      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        closeTo(2, 0.01),
        reason: 'reader dibuka lagi resume di halaman terakhir',
      );
      await tester.tapAt(const Offset(195, 422));
      await _settle(tester);
      expect(
        find.byKey(const ValueKey('page-bookmark-toggle')),
        findsOneWidget,
      );
      expect(
        find.byIcon(Icons.bookmark_rounded),
        findsWidgets,
        reason: 'bookmark halaman resume tampil terisi sesudah buka lagi',
      );

      // Tap lagi melepas bookmark (toggle dua arah dari UI).
      await tester.tap(find.byKey(const ValueKey('page-bookmark-toggle')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await _settle(tester);
      expect(
        PageMarkStore(
          currentProfileId: () => 'default',
        ).marksFor(sourceId, showId, const ChapterId('c1')),
        isEmpty,
        reason: 'tap kedua melepas bookmark dari store',
      );

      await closeReader(tester);
    },
  );
}
