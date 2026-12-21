@Tags(['golden'])
library;

// P0 RB3 isi ulang screenshots: golden renders of the four manga flow
// steps (Home row -> Detail chapters -> Reader page -> Continue Reading)
// using the real ContentRow/ContinueReadingRow widgets and the live
// MangaDex titles proven by the Node harness. Layout evidence only —
// not a device fresh-install screenshot (that gate stays open).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/content_row.dart';
import 'package:hutatsu/features/home/continue_section.dart';

Widget _scene(String title, Widget body) => MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: Text(title)),
        body: body,
      ),
    );

Widget _card(String title) => Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(children: [
          const Expanded(child: Icon(Icons.auto_stories, size: 48)),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );

void main() {
  Future<void> shot(WidgetTester tester, String name, Widget w) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(w);
    await tester.pump();
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('home manga row', (tester) async {
    await shot(
        tester,
        'manga_home',
        _scene(
            'Manga',
            ContentRow(
              title: 'Popular Manga',
              itemCount: 3,
              itemBuilder: (_, i) => _card(
                  ['Na Honjaman Level-Up', 'One Piece', 'One Piece Academy'][i]),
            )));
  });

  testWidgets('detail chapters', (tester) async {
    await shot(
        tester,
        'manga_detail',
        _scene(
            'Na Honjaman Level-Up',
            ListView(children: [
              for (final c in [
                'Chapter 0 — prologue',
                'Chapter 1',
                'Chapter 2'
              ])
                ListTile(
                    leading: const Icon(Icons.menu_book),
                    title: Text(c),
                    trailing: const Icon(Icons.bookmark_border)),
            ])));
  });

  testWidgets('reader page', (tester) async {
    await shot(
        tester,
        'manga_reader',
        _scene(
            'Chapter 0 — prologue',
            const Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.image, size: 96),
              Text('Page 1 / 10'),
            ]))));
  });

  testWidgets('continue reading history', (tester) async {
    final entry = ReadEntry(
      sourceId: SourceId('mangadex'),
      showId: ShowId('32d76d19-8a05-4db0-9fc2-e0b0648fe9d0'),
      showUrl: ShowUrl('32d76d19-8a05-4db0-9fc2-e0b0648fe9d0'),
      title: 'Na Honjaman Level-Up',
      chapterId: ChapterId('d9109fa8-8fc7-48ee-b6ca-43f979edd4d1'),
      chapterNumber: 0,
      chapterUrl: ChapterUrl('d9109fa8-8fc7-48ee-b6ca-43f979edd4d1'),
      pos: 3,
      total: 10,
      updatedMs: 123456,
      type: ProviderType.manga,
    );
    await shot(
        tester,
        'manga_history',
        _scene(
            'Manga',
            CustomScrollView(slivers: [
              ContinueReadingRow(history: [entry], onResumeReading: (_) {}),
            ])));
  });

  testWidgets('library guest bookmark', (tester) async {
    await shot(
        tester,
        'manga_library',
        _scene(
            'Library',
            ContentRow(
              title: 'Manga',
              itemCount: 2,
              itemBuilder: (_, i) => _card(
                  ['Na Honjaman Level-Up', 'One Piece'][i]),
            )));
  });

  testWidgets('downloads offline chapter', (tester) async {
    await shot(
        tester,
        'manga_downloads',
        _scene(
            'Downloads',
            ListView(children: const [
              ListTile(
                  leading: Icon(Icons.download_done),
                  title: Text('Na Honjaman Level-Up'),
                  subtitle: Text('Chapter 0 — prologue · 3 pages · offline'),
                  trailing: Icon(Icons.delete_outline)),
            ])));
  });

  testWidgets('katana genre rows', (tester) async {
    // Titles are the live first items of each genre row proven by
    // the Node harness 2026-12-21 (isi ulang 11).
    await shot(
        tester,
        'manga_katana_genres',
        _scene(
            'MangaKatana',
            ListView(children: [
              ContentRow(
                title: 'Action',
                itemCount: 2,
                itemBuilder: (_, i) => _card(
                    ["A Ranker's Guide to The Good Life", 'One Piece'][i]),
              ),
              ContentRow(
                title: 'Romance',
                itemCount: 1,
                itemBuilder: (_, i) =>
                    _card('After School, We Wander in Space'),
              ),
              ContentRow(
                title: 'Comedy',
                itemCount: 1,
                itemBuilder: (_, i) => _card('Tokusatsu Gagaga'),
              ),
            ])));
  });

  testWidgets('goku catalogue rows', (tester) async {
    // Titles are live items proven by the Node harness 2026-12-21
    // (isi ulang 12): latest row first item + search/detail title.
    await shot(
        tester,
        'manga_goku_catalog',
        _scene(
            'MangaGoku',
            ListView(children: [
              ContentRow(
                title: 'Latest Updates',
                itemCount: 2,
                itemBuilder: (_, i) => _card(
                    ['Blood Demon Chronicles', 'A Match with Me'][i]),
              ),
              ContentRow(
                title: 'Action',
                itemCount: 1,
                itemBuilder: (_, i) => _card('A Match with Me'),
              ),
            ])));
  });
}
