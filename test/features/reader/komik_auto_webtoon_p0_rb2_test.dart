import 'dart:convert';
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

/// P0 RB2 Helium siklus 30: toggle autoWebtoon mati untuk chapter
/// berjalan. detectWebtoon mengukur aspek halaman pertama tapi
/// pulang sebelum menyet _looksLikeWebtoon bila pref mati saat
/// chapter dibuka, dan _measuredFirstPage menghalangi deteksi
/// ulang saat toggle ON di sheet — arah tetap prefs.direction
/// sampai chapter berikut. Nol test autoWebtoon sebelumnya.
/// Halaman tall 2x64 (aspek 32) via channel aniyomi getImage,
/// pola manga_reader_test. Data nyata + perangkat = gerbang.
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
    dir = await Directory.systemTemp.createTemp('komik_auto_webtoon_rb2');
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
            PageImage(
              url: WebUrl('https://example.com/tall$i.png'),
              headers: const {'x-ani-src': '7'},
            ),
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/aniyomi'), null);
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
    await tester.pump(const Duration(seconds: 11));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 11));
  }

  // Siklus 32 jarum review31 #3: cakupan autoWebtoon yang belum
  // ada — ON->OFF tengah chapter tall, toggle ON chapter non-tall,
  // dan interaksi ReaderOverrideStore (override mode seri
  // mengalahkan autoWebtoon, effectiveDirection navigation).
  const tallPageB64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAABACAIAAAC/RDEUAAAAGUlEQVR4nGP8//8/AwMDEwMYMI1STEMrCACm0QN9cILuRwAAAABJRU5ErkJggg==';
  // 8x12 aspek 1,5 (halaman cetak), di bawah ambang webtoon 2,5.
  const printPageB64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAMCAIAAADQ/GvKAAAAEElEQVR4nGNowAEYRiXQAQBmGJABnvSD7QAAAABJRU5ErkJggg==';

  void mockPageBytes(String b64) {
    final bytes = base64Decode(b64);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/aniyomi'), (
          call,
        ) async {
          if (call.method != 'getImage') return null;
          return bytes;
        });
  }

  Future<void> pumpReader(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(harness());
    await _settle(tester);
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await _settle(tester);
  }

  Future<void> openSettings32(WidgetTester tester) async {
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
          .byKey(const ValueKey('reader-auto-webtoon'))
          .evaluate()
          .isNotEmpty) {
        return;
      }
    }
    fail('sheet pengaturan reader tidak terbuka');
  }

  Future<void> tapAutoToggle32(WidgetTester tester) async {
    final toggle = find.byKey(const ValueKey('reader-auto-webtoon'));
    await tester.ensureVisible(toggle);
    await _settle(tester);
    await tester.tap(toggle);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await _settle(tester);
  }

  Future<void> closeSheet32(WidgetTester tester) async {
    await tester.tapAt(const Offset(195, 40));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
  }

  void expectPaged32(String reason) {
    expect(
      find.byKey(const ValueKey('manga-pageview')),
      findsOneWidget,
      reason: reason,
    );
  }

  void expectStrip32(String reason) {
    expect(
      find.byKey(const ValueKey('manga-pageview')),
      findsNothing,
      reason: reason,
    );
    expect(
      find.byKey(const ValueKey('manga-listview')),
      findsOneWidget,
      reason: reason,
    );
  }

  testWidgets(
    'autoWebtoon mati saat buka chapter tall: toggle ON di sheet '
    'mengubah paged jadi strip vertikal chapter yang sama',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Halaman tall 2x64 untuk setiap getImage aniyomi.
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAABACAIAAAC/RDEUAAAAGUlEQVR4nGP8//8/AwMDEwMYMI1STEMrCACm0QN9cILuRwAAAABJRU5ErkJggg==',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('hutatsu/aniyomi'), (
            call,
          ) async {
            if (call.method != 'getImage') return null;
            return bytes;
          });

      final prefs = sl<ReaderPrefs>();
      await tester.runAsync(() async {
        await prefs.setDirection('ltr');
        await prefs.setAutoWebtoon(false);
      });
      expect(prefs.autoWebtoon, isFalse);

      await tester.pumpWidget(harness());
      await _settle(tester);
      // Beri waktu decode halaman pertama (pengukuran aspek).
      await tester.runAsync(() async {
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      await _settle(tester);
      expect(
        find.byKey(const ValueKey('manga-pageview')),
        findsOneWidget,
        reason: 'autoWebtoon mati: chapter tall tetap paged ltr',
      );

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
              .byKey(const ValueKey('reader-auto-webtoon'))
              .evaluate()
              .isNotEmpty) {
            return;
          }
        }
        fail('sheet pengaturan reader tidak terbuka');
      }

      await openSettings();
      final toggle = find.byKey(const ValueKey('reader-auto-webtoon'));
      await tester.ensureVisible(toggle);
      await _settle(tester);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await tester.tap(toggle);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await _settle(tester);
      expect(prefs.autoWebtoon, isTrue, reason: 'toggle menyimpan prefs');
      expect(tester.widget<Switch>(toggle).value, isTrue);

      // Tutup sheet: strip vertikal harus sudah aktif chapter ini.
      await tester.tapAt(const Offset(195, 40));
      await _settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await _settle(tester);
      expect(
        find.byKey(const ValueKey('manga-pageview')),
        findsNothing,
        reason: 'toggle ON: paged lepas di chapter yang sama',
      );
      expect(
        find.byKey(const ValueKey('manga-listview')),
        findsOneWidget,
        reason: 'toggle ON: strip vertikal webtoon aktif',
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/komik_auto_webtoon_p0_rb2.png'),
      );

      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
      });
    },
  );

  testWidgets(
    'autoWebtoon hidup saat buka chapter tall: toggle OFF di sheet '
    'mengembalikan strip vertikal jadi paged chapter yang sama',
    (tester) async {
      mockPageBytes(tallPageB64);
      final prefs = sl<ReaderPrefs>();
      await tester.runAsync(() async {
        await prefs.setDirection('ltr');
        await prefs.setAutoWebtoon(true);
      });

      await pumpReader(tester);
      expectStrip32('autoWebtoon hidup + tall: strip vertikal sejak buka');

      await openSettings32(tester);
      final toggle = find.byKey(const ValueKey('reader-auto-webtoon'));
      await tester.ensureVisible(toggle);
      await _settle(tester);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tapAutoToggle32(tester);
      expect(prefs.autoWebtoon, isFalse, reason: 'toggle menyimpan prefs');
      expect(tester.widget<Switch>(toggle).value, isFalse);

      await closeSheet32(tester);
      expectPaged32('toggle OFF tengah chapter tall: kembali paged ltr');

      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
      });
    },
  );

  testWidgets(
    'toggle ON autoWebtoon chapter non-tall tetap paged '
    'chapter yang sama',
    (tester) async {
      mockPageBytes(printPageB64);
      final prefs = sl<ReaderPrefs>();
      await tester.runAsync(() async {
        await prefs.setDirection('ltr');
        await prefs.setAutoWebtoon(false);
      });

      await pumpReader(tester);
      expectPaged32('autoWebtoon mati + non-tall: paged ltr');

      await openSettings32(tester);
      await tapAutoToggle32(tester);
      expect(prefs.autoWebtoon, isTrue, reason: 'toggle menyimpan prefs');

      await closeSheet32(tester);
      expectPaged32(
        'toggle ON tapi halaman non-tall (aspek 1,5 < 2,5): tetap paged',
      );

      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
      });
    },
  );

  testWidgets(
    'override mode seri mengalahkan autoWebtoon: override ltr '
    'chapter tall tetap paged, override dibersihkan strip kembali',
    (tester) async {
      mockPageBytes(tallPageB64);
      final prefs = sl<ReaderPrefs>();
      final overrides = sl<ReaderOverrideStore>();
      await tester.runAsync(() async {
        await prefs.setDirection('ltr');
        await prefs.setAutoWebtoon(true);
        await overrides.setModeOverride(sourceId, showId, 'ltr');
      });
      expect(overrides.modeOverride(sourceId, showId), 'ltr');

      await pumpReader(tester);
      expectPaged32(
        'override ltr menang atas autoWebtoon hidup + chapter tall',
      );

      // Toggle autoWebtoon OFF di sheet: tetap paged karena override
      // ltr; ON hanya sesudah override dibersihkan di bawah.
      await openSettings32(tester);
      await tapAutoToggle32(tester);
      expect(prefs.autoWebtoon, isFalse);
      await closeSheet32(tester);
      expectPaged32('override ltr + autoWebtoon mati: tetap paged');

      // Bersihkan override, hidupkan lagi autoWebtoon di sheet:
      // strip vertikal harus kembali di chapter yang sama.
      await tester.runAsync(() async {
        await overrides.setModeOverride(sourceId, showId, null);
      });
      expect(overrides.modeOverride(sourceId, showId), isNull);
      await openSettings32(tester);
      await tapAutoToggle32(tester);
      expect(prefs.autoWebtoon, isTrue);
      await closeSheet32(tester);
      expectStrip32(
        'override bersih + autoWebtoon hidup + tall: strip kembali',
      );

      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
        await Hive.box(ReaderOverrideStore.boxName).flush();
      });
    },
  );
  testWidgets(
    'prefs rtl + autoWebtoon mati chapter tall tetap paged',
    (tester) async {
      mockPageBytes(tallPageB64);
      final prefs = sl<ReaderPrefs>();
      final overrides = sl<ReaderOverrideStore>();
      await tester.runAsync(() async {
        await prefs.setDirection('rtl');
        await prefs.setAutoWebtoon(false);
        await overrides.setModeOverride(sourceId, showId, null);
      });
      await pumpReader(tester);
      expectPaged32('rtl + autoWebtoon mati + tall: paged rtl');
      expect(
        find.byKey(const ValueKey('manga-listview')),
        findsNothing,
        reason: 'rtl tanpa autoWebtoon: strip absen',
      );
      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
      });
    },
  );

  testWidgets(
    'override vertical mengalahkan autoWebtoon mati: strip aktif',
    (tester) async {
      mockPageBytes(printPageB64);
      final prefs = sl<ReaderPrefs>();
      final overrides = sl<ReaderOverrideStore>();
      await tester.runAsync(() async {
        await prefs.setDirection('ltr');
        await prefs.setAutoWebtoon(false);
        await overrides.setModeOverride(sourceId, showId, 'vertical');
      });
      expect(overrides.modeOverride(sourceId, showId), 'vertical');
      await pumpReader(tester);
      expectStrip32(
        'override vertical + autoWebtoon mati + non-tall: strip',
      );
      await tester.runAsync(() async {
        await overrides.setModeOverride(sourceId, showId, null);
      });
      await closeReader(tester);
      await tester.runAsync(() async {
        await Hive.box(ReaderPrefs.boxName).flush();
        await Hive.box(ReaderOverrideStore.boxName).flush();
      });
    },
  );
}
