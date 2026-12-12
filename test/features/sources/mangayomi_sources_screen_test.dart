import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/mangayomi/mangayomi_manager.dart';
import 'package:hutatsu/core/prefs/source_lang_prefs.dart';
import 'package:hutatsu/features/sources/mangayomi_sources_screen.dart';
import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MangayomiSource source(
  Uri repository,
  EntityNumericId id,
  String name,
  int type, {
  bool nsfw = false,
}) => MangayomiSource(
  repository: repository,
  key: 'mg:${repository.host}:$id',
  id: id,
  name: name,
  baseUrl: Uri.parse('https://$name.example'),
  codeUrl: Uri.parse('https://cdn.example/$name.js'),
  version: '1.0.0',
  contentType: MangayomiContentType.values[type],
  codeLanguage: MangayomiCodeLanguage.javascript,
  language: 'en',
  isNsfw: nsfw,
);

class FakeMangayomiExtensionService extends MangayomiExtensionService {
  FakeMangayomiExtensionService(this.catalogues) : super(Directory('/unused'));

  final Map<Uri, List<MangayomiSource>> catalogues;
  final List<Uri> _repositories = [];
  final List<Uri> refreshed = [];

  List<MangayomiSource>? _catalogueFor(Uri url) {
    return catalogues[url];
  }

  @override
  Future<List<Uri>> repositories() async =>
      List.unmodifiable(_repositories.toSet());

  @override
  Future<List<InstalledMangayomiSource>> installed() async => const [];

  @override
  Future<List<MangayomiSource>> addRepository(Uri url) async {
    _repositories.add(url);
    return _catalogueFor(url)!;
  }

  @override
  Future<List<MangayomiSource>> refreshRepository(Uri url) async {
    refreshed.add(url);
    return _catalogueFor(url)!;
  }
}

class NoLanguagesPrefs extends MangayomiLangPrefs {
  @override
  Set<String> get enabled => {};
}

void main() {
  late MangayomiManager manager;
  late Directory tempDir;
  late PlaybackPrefs prefs;

  setUp(() async {
    await sl.reset();
    tempDir = await Directory.systemTemp.createTemp('mangayomi_screen_');
    Hive.init(tempDir.path);
    await PlaybackPrefs.init();
    prefs = PlaybackPrefs();
    // Ronde 45: NSFW catalogue entries are filtered by default; this
    // suite's add-flow fixture is an NSFW source, so opt in explicitly
    // (the default-hidden behaviour has its own test below).
    await prefs.setNsfwSources(true);
    sl.registerSingleton<PlaybackPrefs>(prefs);
    final anime = Uri.parse('https://anime.example/anime_index.json');
    final mixed = Uri.parse('https://mixed.example/repository/');
    final newAnime = Uri.parse('https://new.example/anime_index.json');
    final newNovel = Uri.parse('https://new.example/novel_index.json');
    final swakshan = Uri.parse(
      'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/anime_index.json',
    );
    manager = MangayomiManager(
      FakeMangayomiExtensionService({
        anime: [source(anime, EntityNumericId(1), 'StreamingOnly', 1)],
        newAnime: [source(newAnime, EntityNumericId(4), 'NewStreaming', 1, nsfw: true)],
        newNovel: [source(newNovel, EntityNumericId(5), 'NewNovel', 2)],
        mixed: [
          source(mixed, EntityNumericId(2), 'MangaSource', 0),
          source(mixed, EntityNumericId(3), 'NovelSource', 2),
        ],
        swakshan: [source(swakshan, EntityNumericId(6), 'SwakSource', 1)],
      }),
    );
    await manager.init();
    await manager.addRepository(anime);
    await manager.addRepository(mixed);
    sl.registerSingleton<MangayomiManager>(manager);
  });

  tearDown(() async {
    manager.dispose();
    await sl.reset(dispose: true);
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  testWidgets('typed tab hides repositories that hold no matching sources', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();

    // A streaming-only repo must not leak into the Manga tab.
    expect(find.text('anime.example'), findsNothing);
    expect(find.text('mixed.example'), findsOneWidget);
    expect(find.text('MangaSource'), findsOneWidget);
    expect(find.text('Manga · en'), findsOneWidget);
    expect(find.text('NovelSource'), findsNothing);

    await tester.tap(find.text('Novel'));
    await tester.pumpAndSettle();

    expect(find.text('anime.example'), findsNothing);
    expect(find.text('MangaSource'), findsNothing);
    expect(find.text('mixed.example'), findsOneWidget);
    expect(find.text('NovelSource'), findsOneWidget);

    await tester.tap(find.text('Streaming'));
    await tester.pumpAndSettle();

    // Back to Streaming: the mixed repo has no streaming sources either.
    expect(find.text('anime.example'), findsOneWidget);
    expect(find.text('StreamingOnly'), findsOneWidget);
    expect(find.text('mixed.example'), findsNothing);
  });

  testWidgets('adding an anime repository reveals its streaming sources', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add repository'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anime'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'https://new.example/anime_index.json',
    );
    // FilledButton: the suggested tiles also carry an "Add" label now.
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('new.example'), findsOneWidget);
    expect(find.text('NewStreaming'), findsOneWidget);
    expect(find.text('NSFW'), findsOneWidget);
  });

  testWidgets('one-tap suggested anime repo adds through the same path', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add repository'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anime'));
    await tester.pumpAndSettle();
    expect(find.text('SUGGESTED REPOSITORIES'), findsOneWidget);
    expect(find.text('Swakshan (anime)'), findsOneWidget);
    // Manga suggestions do not leak into the anime dialog.
    expect(find.text('Swakshan (manga)'), findsNothing);

    await tester.tap(find.text('Swakshan (anime)'));
    await tester.pumpAndSettle();

    expect(
      manager.repositories.map((u) => '$u'),
      contains(
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/anime_index.json',
      ),
    );
    expect(find.text('SwakSource'), findsOneWidget);
  });

  testWidgets('NSFW catalogue entries hide by default, show on opt-in', (
    tester,
  ) async {
    await tester.runAsync(() => prefs.setNsfwSources(false));
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add repository'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anime'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'https://new.example/anime_index.json',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    // Repo added, but its only (NSFW) source is filtered from the catalogue.
    expect(find.text('NewStreaming'), findsNothing);

    await tester.runAsync(() => prefs.setNsfwSources(true));
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();
    expect(find.text('NewStreaming'), findsOneWidget);
  });

  testWidgets('adding a novel index opens only the Novel repository tab', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add repository'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novel').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'https://new.example/novel_index.json',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('NewNovel'), findsOneWidget);
    expect(find.text('NewStreaming'), findsNothing);
  });

  testWidgets('globe filter can hide every repository on All', (tester) async {
    sl.registerSingleton<MangayomiLangPrefs>(NoLanguagesPrefs());
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();

    expect(
      find.text('No repositories match the selected languages.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('checking one repository refreshes only that repository', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MangayomiSourcesScreen()));
    await tester.pumpAndSettle();
    final service = manager.service as FakeMangayomiExtensionService;
    service.refreshed.clear();
    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Repository actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();

    expect(service.refreshed, [
      Uri.parse('https://anime.example/anime_index.json'),
    ]);
  });
}
