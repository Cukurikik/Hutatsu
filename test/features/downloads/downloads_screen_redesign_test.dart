// Redesign lanjutan (UI-OWNER-DESIGNS §1.3 + §4.4): Downloads — tab pill
// Episode/Manga/Novel (aktif flat aksen), empty state + tombol "Cari episode".

import 'dart:io';

import 'package:flutter/material.dart';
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
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/downloads/downloads_screen.dart';

/// Empty download manager — every record list is empty, so the screen shows
/// its empty states instead of the poster grid.
class _EmptyManager extends ChangeNotifier implements DownloadManager {
  @override
  List<DownloadRecord> get all => const [];

  @override
  Map<String, List<DownloadRecord>> get byShow => const {};

  // DownloadsScreen.initState prunes missing files via _prune(); without
  // this the fake's noSuchMethod throws NoSuchMethodError during build and
  // the whole tree never mounts (CI #17: every finder in this file found
  // 0 widgets for that reason, not because the labels were absent).
  @override
  Future<void> pruneMissing() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ChapterDownloader extends ChangeNotifier implements ChapterDownloader {
  @override
  Map<String, ChapterDownload> get inFlight => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<Route<dynamic>> pushed = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('downloads_redesign');
    Hive.init(directory.path);
    await Hive.openBox(DownloadPrefs.boxName);
    await Hive.openBox<Map>(ChapterDownloadStore.boxName);
    await Hive.openBox<Map>(ResumeStore.boxName);
    final sl = GetIt.instance;
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<DownloadManager>(_EmptyManager());
    sl.registerSingleton<DownloadPrefs>(DownloadPrefs());
    sl.registerSingleton<ChapterDownloadStore>(ChapterDownloadStore());
    sl.registerSingleton<ChapterDownloader>(_ChapterDownloader());
    sl.registerSingleton<ResumeStore>(ResumeStore());
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<void> pumpDownloads(
    WidgetTester tester, {
    VoidCallback? onBrowseSelected,
    NavigatorObserver? observer,
  }) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        navigatorObservers: observer == null ? const [] : [observer],
        home: DownloadsScreen(
          showBack: false,
          onBrowseSelected: onBrowseSelected,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Episodes/Manga/Novels tabs render with a flat-accent active pill',
      (tester) async {
    await pumpDownloads(tester);

    // Production labels are the plural l10n keys (episodes/novels), same as
    // the pre-redesign screen — not the singular forms.
    expect(find.text('Episodes'), findsOneWidget);
    expect(find.text('Manga'), findsOneWidget);
    expect(find.text('Novels'), findsOneWidget);
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(
      tabBar.indicator,
      BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
    );
    expect(tabBar.labelColor, Colors.white);
    expect(tabBar.unselectedLabelColor, AppColors.textSecondary);
  });

  testWidgets('empty episodes tab shows the message + outline Cari episode',
      (tester) async {
    await pumpDownloads(tester);

    expect(find.text('Episodes you download appear here'), findsOneWidget);
    expect(find.text('Find episode'), findsOneWidget);
    final action = find.ancestor(
      of: find.text('Find episode'),
      matching: find.byType(OutlinedButton),
    );
    expect(action, findsOneWidget);
  });

  testWidgets('Cari episode invokes the shell browse hook', (tester) async {
    var browsed = false;
    await pumpDownloads(tester, onBrowseSelected: () => browsed = true);

    await tester.tap(find.text('Find episode'));
    await tester.pumpAndSettle();
    expect(browsed, isTrue);
  });

  testWidgets('without the hook, Cari episode pushes the browse screen',
      (tester) async {
    final observer = _RecordingNavigatorObserver();
    await pumpDownloads(tester, observer: observer);

    // The initial "/" route ALSO reports didPush when the Navigator first
    // builds, so the observer already holds one entry before anything is
    // tapped (CI run #18: 2 routes, "/" + the browse push). Clear it so
    // this test asserts exactly the push the tap causes.
    observer.pushed.clear();

    // didPush fires synchronously inside Navigator.push, before any rebuild
    // — asserting here never mounts SearchScreen's own DI graph.
    await tester.tap(find.text('Find episode'));
    expect(observer.pushed, hasLength(1));
    expect(observer.pushed.single, isA<MaterialPageRoute<void>>());
  });

  testWidgets('switching to the Manga tab keeps the screen mounted',
      (tester) async {
    await pumpDownloads(tester);

    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The tab bar stays mounted on every tab; its label is the plural
    // l10n key "Episodes".
    expect(find.text('Episodes'), findsOneWidget);
  });
}
