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
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/reading_provider.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/reading/volume_keys.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';
import 'package:hutatsu/features/reader/reader_pull_chapter.dart';

/// P0 RB2 Helium siklus33 gelombang A (card owner 22 Des
/// 00:08:50 JST): toggle overscrollChapter + volumeKeyPaging
/// yang nol test (perilaku ON/OFF + prefs Hive tersimpan +
/// bertahan buka ulang chapter) dan scroll resume vertikal
/// (posisi halaman tersimpan saat tutup, dipulihkan saat
/// buka ulang; offset piksel persis TIDAK disimpan - anchor
/// halaman aproksimasi proporsional, cabang sebagian).
/// Jujur cakupan: halaman provider fake berbentuk sumber
/// komik; volume_keys lewat channel produksi platform
/// Android disuntik (host test bukan Android,
/// syncVolumeKeys private); tombol fisik = gerbang perangkat.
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
  for (var i = 0; i < 12; i++) {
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
          for (var i = 0; i < 12; i++)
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
    'overscrollChapter ON/OFF: perilaku pull, prefs tersimpan, '
    'bertahan buka ulang chapter',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final prefs = sl<ReaderPrefs>();
      // Default ON (belum pernah diset).
      expect(prefs.overscrollChapter, isTrue);

      Future<List<int>> pullBeyondEnd(bool enabled) async {
        final deltas = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            home: ReaderPullChapter(
              enabled: enabled,
              hasPrev: false,
              hasNext: true,
              nextLabel: 'Chapter 2',
              onChangeChapter: deltas.add,
              child: ListView(
                children: const [SizedBox(height: 100)],
              ),
            ),
          ),
        );
        await _settle(tester);
        await tester.drag(find.byType(ListView), const Offset(0, -320));
        await _settle(tester);
        return deltas;
      }

      // ON: tarik melewati akhir -> pindah chapter (+1).
      expect(
        await pullBeyondEnd(prefs.overscrollChapter),
        [1],
        reason: 'overscroll ON harus memicu pindah chapter',
      );

      // Matikan seperti switch settings sheet.
      await tester.runAsync(() => prefs.setOverscrollChapter(false));
      expect(prefs.overscrollChapter, isFalse);
      expect(
        Hive.box(ReaderPrefs.boxName).get('overscrollChapter'),
        isFalse,
        reason: 'prefs overscrollChapter tersimpan di Hive',
      );
      expect(ReaderPrefs().overscrollChapter, isFalse);

      // OFF: tarikan sama tidak memicu apa pun.
      expect(
        await pullBeyondEnd(prefs.overscrollChapter),
        isEmpty,
        reason: 'overscroll OFF tidak boleh memicu pindah chapter',
      );

      // Buka chapter: reader nyata membaca prefs OFF.
      await tester.runAsync(() => prefs.setDirection('ltr'));
      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(
        tester
            .widget<ReaderPullChapter>(find.byType(ReaderPullChapter))
            .enabled,
        isFalse,
        reason: 'reader dibuka dengan overscroll OFF dari prefs',
      );
      await closeReader(tester);

      // Nyalakan lagi, tutup/buka ulang: ON bertahan.
      await tester.runAsync(() => prefs.setOverscrollChapter(true));
      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(
        tester
            .widget<ReaderPullChapter>(find.byType(ReaderPullChapter))
            .enabled,
        isTrue,
        reason: 'overscroll ON bertahan sesudah buka ulang chapter',
      );
      await closeReader(tester);
    },
  );

  testWidgets(
    'volumeKeyPaging ON/OFF: channel volume_keys, prefs tersimpan, '
    'bertahan buka ulang chapter',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final prefs = sl<ReaderPrefs>();
      // Default OFF (opt-in, menelan tombol volume).
      expect(prefs.volumeKeyPaging, isFalse);

      final channelCalls = <bool>[];
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('hutatsu/volume_keys'),
            (call) async {
              if (call.method == 'setEnabled') {
                channelCalls.add(
                  (call.arguments as Map)['enabled'] as bool,
                );
              }
              return null;
            },
          );
      addTearDown(() {
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('hutatsu/volume_keys'),
              null,
            );
      });

      // Cermin syncVolumeKeys() reader (private, gerbang Android):
      // prefs ON -> VolumeKeys.enable, OFF -> disable. Platform
      // Android disuntik karena host test bukan Android; jalur
      // channel + callback yang diuji adalah produksi persis.
      final keys = <bool>[];
      Future<void> syncFromPrefs() async {
        if (prefs.volumeKeyPaging) {
          await VolumeKeys.enable(
            keys.add,
            platform: const PlatformInfo.android(),
          );
        } else {
          await VolumeKeys.disable(
            platform: const PlatformInfo.android(),
          );
        }
      }

      Future<void> sendVolumeKey(String arg) async {
        await TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              'hutatsu/volume_keys',
              const StandardMethodCodec().encodeMethodCall(
                MethodCall('volumeKey', arg),
              ),
              (_) {},
            );
      }

      // OFF: channel dimatikan, tombol volume tidak sampai callback.
      await tester.runAsync(syncFromPrefs);
      expect(channelCalls, [false]);
      await tester.runAsync(() => sendVolumeKey('down'));
      expect(keys, isEmpty, reason: 'volumeKey OFF tidak menelan tombol');

      // Nyalakan seperti switch settings sheet.
      await tester.runAsync(() => prefs.setVolumeKeyPaging(true));
      expect(prefs.volumeKeyPaging, isTrue);
      expect(
        Hive.box(ReaderPrefs.boxName).get('volumeKeyPaging'),
        isTrue,
        reason: 'prefs volumeKeyPaging tersimpan di Hive',
      );
      expect(ReaderPrefs().volumeKeyPaging, isTrue);

      // ON: channel dihidupkan, down/up sampai callback.
      await tester.runAsync(syncFromPrefs);
      expect(channelCalls, [false, true]);
      await tester.runAsync(() => sendVolumeKey('down'));
      await tester.runAsync(() => sendVolumeKey('up'));
      expect(keys, [false, true], reason: 'volumeKey ON meneruskan tombol');

      // Buka chapter dengan ON, tutup (dispose melepas tombol),
      // buka lagi: prefs ON tetap terbaca reader baru.
      await tester.runAsync(() => prefs.setDirection('ltr'));
      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(find.byType(PageView), findsOneWidget);
      expect(prefs.volumeKeyPaging, isTrue);
      await closeReader(tester);
      await tester.pumpWidget(harness());
      await _settle(tester);
      expect(
        ReaderPrefs().volumeKeyPaging,
        isTrue,
        reason: 'volumeKeyPaging ON bertahan sesudah buka ulang chapter',
      );
      await closeReader(tester);

      // Matikan lagi: channel mati, callback dilepas.
      await tester.runAsync(() => prefs.setVolumeKeyPaging(false));
      await tester.runAsync(syncFromPrefs);
      expect(channelCalls.last, isFalse);
      keys.clear();
      await tester.runAsync(() => sendVolumeKey('down'));
      expect(keys, isEmpty);
    },
  );

  testWidgets(
    'scroll resume vertikal: posisi halaman tersimpan saat tutup '
    'dan dipulihkan saat buka ulang',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => sl<ReaderPrefs>().setDirection('vertical'));

      await tester.pumpWidget(harness());
      await _settle(tester);
      final controller = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      expect(controller.offset, closeTo(0, 1));

      // Scroll jauh ke bawah strip (12 halaman).
      await tester.runAsync(() async {
        final max = controller.position.maxScrollExtent;
        controller.jumpTo(max * 0.6);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await _settle(tester);
      // VisibilityDetector memperbarui peta halaman terlihat
      // pada intervalnya; beri waktu + picu scroll kecil supaya
      // indeks halaman mengikuti posisi strip nyata.
      await tester.pump(const Duration(seconds: 2));
      await tester.drag(
        find.byType(CustomScrollView),
        const Offset(0, -60),
      );
      await tester.pump(const Duration(seconds: 2));
      await _settle(tester);
      expect(controller.offset, greaterThan(100));

      // Tutup: posisi halaman (indeks, bukan offset piksel persis)
      // tersimpan di ReadStore.
      await closeReader(tester);
      final saved = sl<ReadStore>().get(
        sourceId,
        showId,
        const ChapterId('c1'),
      );
      expect(saved, isNotNull);
      expect(saved!.total, 12);
      expect(
        saved.pos,
        greaterThan(2),
        reason: 'scroll vertikal menyimpan posisi halaman > awal',
      );
      expect(saved.pos, lessThan(11));

      // Buka ulang: strip dipulihkan jauh dari atas, mendekati
      // posisi tersimpan (anchor halaman, aproksimasi proporsional).
      await tester.pumpWidget(harness());
      await _settle(tester);
      final reopened = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      // Strip anchor-tengah: offset 0 = halaman anchor tersimpan,
      // halaman-halaman di atasnya hidup di extent negatif.
      expect(
        reopened.position.minScrollExtent,
        lessThan(-100),
        reason: 'buka ulang memulihkan anchor halaman tersimpan, '
            'bukan awal chapter',
      );
      await closeReader(tester);
      final savedAgain = sl<ReadStore>().get(
        sourceId,
        showId,
        const ChapterId('c1'),
      );
      expect(
        (savedAgain!.pos - saved.pos).abs(),
        lessThanOrEqualTo(2),
        reason: 'posisi resume stabil sesudah tutup kedua',
      );
    },
  );
}
