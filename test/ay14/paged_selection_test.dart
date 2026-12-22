// AY14 RB1: paged (book) mode novel selection + translate.
// AY12 made scroll mode selectable; paged mode stayed plain
// Text.rich, so book-mode readers could only translate the
// whole chapter. These tests pin: long-press selection with
// the translate toolbar action in paged mode, tap-zone chrome
// toggle exactly once, and swipe page-turn still working.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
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
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/reading_provider.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/novel_reader_screen.dart';
import 'package:hutatsu/features/reader/novel_selection_translate.dart';
import 'package:hutatsu/features/reader/reader_chrome.dart';

class _FakeReadingProvider implements BaseProvider, ReadingProvider {
  _FakeReadingProvider(this.sourceId, this.text);

  @override
  final SourceId sourceId;
  final String text;

  @override
  String get displayName => sourceId;

  @override
  Future<ProviderInfo> getInfo() => throw UnimplementedError();

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) =>
      throw UnimplementedError();

  @override
  Future<List<MediaItem>> popular({String category = 'sub', int dateRange = 7, int page = 1}) =>
      throw UnimplementedError();

  @override
  Future<List<MediaItem>> search(String query, int page, {String category = ''}) =>
      throw UnimplementedError();

  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();

  @override
  Future<List<Episode>> getEpisodes(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();

  @override
  Future<List<VideoSource>> getVideoSources(EpisodeUrl episodeUrl, {bool fast = false}) =>
      throw UnimplementedError();

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) =>
      throw UnimplementedError();

  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) async =>
      ChapterText(html: text);
}

void main() {
  group('AY14 paged novel selection', () {
    late Directory dir;
    late AniyomiManager ani;

    final longText = List.generate(
      120,
      (i) => '<p>Alpha bravo charlie delta echo foxtrot golf hotel '
          'india juliet kilo lima mike november oscar papa quebec '
          'romeo sierra tango uniform victor whiskey xray yankee '
          'zulu paragraph $i with enough words to fill a page.</p>',
    ).join();

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay14_paged_test');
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
      ani = AniyomiManager();
      ani.register(_FakeReadingProvider(SourceId('ani:n'), longText));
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
      await sl.reset();
      await Hive.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<void> pumpPaged(WidgetTester tester) async {
      await tester.runAsync(
        () => sl<ReaderPrefs>().setNovelPaginated(true),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: NovelReaderScreen(
            sourceId: SourceId('ani:n'),
            showId: ShowId('b1'),
            showTitle: 'Book',
            cover: null,
            chapters: [
              Episode(
                id: EntityId('c1'),
                title: 'c1',
                url: WebUrl('u1'),
              ),
            ],
            startIndex: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PageView), findsOneWidget);
    }

    Future<void> teardownReader(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
    }

    testWidgets('long-press page opens selection sheet, translate door',
        (tester) async {
      await pumpPaged(tester);
      // No inline SelectionArea in the pager: its horizontal
      // drag recognizer would steal the page swipe.
      expect(find.byType(NovelSelectionTranslateArea), findsNothing);

      await tester.longPressAt(const Offset(140, 140));
      await tester.pumpAndSettle();
      // Selection sheet over the current page's plain text.
      expect(find.text('Translate selection'), findsOneWidget);
      expect(find.byType(NovelSelectionTranslateArea), findsOneWidget);
      final sheetText = find.descendant(
        of: find.byType(NovelSelectionTranslateArea),
        matching: find.textContaining('Alpha bravo'),
      );
      expect(sheetText, findsOneWidget);

      // Long-press a visible word near the top of the sheet
      // text (its center can sit below the sheet fold).
      await tester.longPressAt(
        tester.getTopLeft(sheetText) + const Offset(60, 10),
      );
      await tester.pumpAndSettle();
      // Sheet title + toolbar action share the label.
      expect(find.text('Translate selection'), findsNWidgets(2));

      await tester.tap(find.text('Translate selection').last);
      await tester.pumpAndSettle();
      // Same sheet door as scroll mode; no target language is
      // set in this harness, so it refuses by name (AY13)
      // instead of touching the network. The selection sheet
      // is gone (only the translation sheet remains).
      expect(find.text('Novel translation'), findsOneWidget);
      expect(
        find.text('Choose a target language in translation settings first.'),
        findsOneWidget,
      );
      expect(find.byType(NovelSelectionTranslateArea), findsNothing);
      await teardownReader(tester);
    });

    testWidgets('center tap toggles chrome exactly once in paged mode',
        (tester) async {
      await pumpPaged(tester);
      double chromeOpacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.byType(ReaderTitlePill),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      expect(chromeOpacity(), 0);

      final center = tester.getCenter(find.byType(PageView));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(chromeOpacity(), 1);

      // dispatchTap dedupes within 80ms of real time; wait it
      // out so the second tap is a genuine second tap.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(chromeOpacity(), 0);
      await teardownReader(tester);
    });

    testWidgets('swipe still turns the page with selection present',
        (tester) async {
      await pumpPaged(tester);
      final controller =
          tester.widget<PageView>(find.byType(PageView)).controller!;
      expect(controller.page, closeTo(0, 0.01));

      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(controller.page, closeTo(1, 0.01));
      await teardownReader(tester);
    });
  });
}
