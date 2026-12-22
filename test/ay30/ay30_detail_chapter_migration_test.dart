import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/source_migration.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/chapter_list_prefs.dart';
import 'package:hutatsu/features/detail/detail_episode_rows.dart';
import 'package:hutatsu/features/detail/detail_share_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ay30');
    Hive.init(dir.path);
    await ReadStore.init();
    await ChapterListPrefsStore.init();
    IncognitoMode.notifier.value = false;
  });
  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('AY30 chapter list prefs persist per title and profile', () async {
    var profile = 'first';
    final store = ChapterListPrefsStore(currentProfileId: () => profile);
    const prefs = ChapterListPrefs(
      reverse: true,
      bookmarkedOnly: true,
      unfinishedOnly: true,
      scanlator: 'Group A',
    );
    await store.save(SourceId('js:m'), ShowId('show1'), prefs);
    expect(store.load(SourceId('js:m'), ShowId('show1')), prefs);
    expect(store.load(SourceId('js:m'), ShowId('show2')), isNull);
    profile = 'second';
    expect(store.load(SourceId('js:m'), ShowId('show1')), isNull);
    profile = 'first';
    // Incognito neither reads nor writes per-title prefs.
    IncognitoMode.notifier.value = true;
    expect(store.load(SourceId('js:m'), ShowId('show1')), isNull);
    await store.save(
      SourceId('js:m'),
      ShowId('show1'),
      const ChapterListPrefs(reverse: false),
    );
    IncognitoMode.notifier.value = false;
    expect(store.load(SourceId('js:m'), ShowId('show1')), prefs);
    // Blank identity never writes.
    await store.save(SourceId(' '), ShowId('show1'), prefs);
    expect(store.load(SourceId(' '), ShowId('show1')), isNull);
  });

  test('AY30 source migration moves progress/bookmark/category, '
      'origin deleted only after success', () async {
    final read = ReadStore();
    await read.setRead(SourceId('a'), ShowId('old'), ChapterId('a1'),
        read: true);
    await read.setRead(SourceId('a'), ShowId('old'), ChapterId('a2'),
        read: true);
    await read.setBookmarked(SourceId('a'), ShowId('old'), ChapterId('a3'),
        bookmarked: true);
    var categoryMoved = false;
    var originDeleted = false;
    final result = await SourceMigration(read).migrate(
      fromSource: SourceId('a'),
      fromShow: ShowId('old'),
      toSource: SourceId('b'),
      toShow: ShowId('new'),
      fromChapters: const [
        MigrationChapter(id: 'a1', number: 1),
        MigrationChapter(id: 'a2', number: 2),
        MigrationChapter(id: 'a3', number: 3),
      ],
      toChapters: const [
        MigrationChapter(id: 'b1', number: 1),
        MigrationChapter(id: 'b2', number: 2),
        MigrationChapter(id: 'b3', number: 3),
        MigrationChapter(id: 'b4', number: 4),
      ],
      moveCategory: () async {
        categoryMoved = true;
        return true;
      },
      deleteOrigin: () async => originDeleted = true,
      identityIntact: () => true,
    );
    expect(result.success, isTrue);
    expect(result.originDeleted, isTrue);
    expect(categoryMoved, isTrue);
    expect(originDeleted, isTrue);
    expect(read.finished(SourceId('b'), ShowId('new'), ChapterId('b2')),
        isTrue);
    expect(read.finished(SourceId('b'), ShowId('new'), ChapterId('b3')),
        isFalse);
    expect(read.isBookmarked(SourceId('b'), ShowId('new'), ChapterId('b3')),
        isTrue);
  });

  test('AY30 failed migration keeps origin and rolls back target',
      () async {
    final read = ReadStore();
    await read.setRead(SourceId('a'), ShowId('old'), ChapterId('a1'),
        read: true);
    var originDeleted = false;
    final result = await SourceMigration(read).migrate(
      fromSource: SourceId('a'),
      fromShow: ShowId('old'),
      toSource: SourceId('b'),
      toShow: ShowId('new'),
      fromChapters: const [MigrationChapter(id: 'a1', number: 1)],
      toChapters: const [MigrationChapter(id: 'b1', number: 1)],
      moveCategory: () async => false,
      deleteOrigin: () async => originDeleted = true,
      identityIntact: () => true,
    );
    expect(result.success, isFalse);
    expect(result.originDeleted, isFalse);
    expect(originDeleted, isFalse);
    expect(read.finished(SourceId('a'), ShowId('old'), ChapterId('a1')),
        isTrue);
    expect(read.finished(SourceId('b'), ShowId('new'), ChapterId('b1')),
        isFalse);
    // Incognito blocks migration entirely.
    IncognitoMode.notifier.value = true;
    final blocked = await SourceMigration(read).migrate(
      fromSource: SourceId('a'),
      fromShow: ShowId('old'),
      toSource: SourceId('b'),
      toShow: ShowId('new'),
      fromChapters: const [MigrationChapter(id: 'a1', number: 1)],
      toChapters: const [MigrationChapter(id: 'b1', number: 1)],
      identityIntact: () => true,
    );
    expect(blocked.success, isFalse);
  });

  testWidgets('AY30 share pin defaults off and incognito is stated',
      (t) async {
    IncognitoMode.notifier.value = true;
    final item = MediaItem(
      id: EntityId('https://example.com/frieren'),
      title: 'Frieren',
      url: WebUrl('https://example.com/frieren'),
      type: ProviderType.anime,
      sourceId: SourceId('cs:Example'),
    );
    final ep = Episode(
      id: EntityId('ep-42'),
      title: 'Episode 7',
      number: 7,
      season: 2,
      url: WebUrl('https://example.com/ep-42'),
    );
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showDetailShareSheet(
                ctx,
                item: item,
                adult: false,
                season: 2,
                episode: ep,
                snack: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    // Resume progress is not pinned (leaked) by default.
    expect(find.text('Scan to open this title in Hutatsu'), findsOneWidget);
    expect(
      find.textContaining('Incognito is on'),
      findsOneWidget,
    );
  });

  testWidgets('AY30 chapter marker renders only when bookmarked', (t) async {
    Widget tile(bool bookmarked) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: EpisodeGridTile(
              number: 3,
              isWatched: false,
              isInProgress: false,
              isResume: false,
              isFiller: false,
              highlight: false,
              fraction: 0,
              bookmarked: bookmarked,
              onTap: () {},
            ),
          ),
        );
    await t.pumpWidget(tile(true));
    expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
    await t.pumpWidget(tile(false));
    expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
  });
}
