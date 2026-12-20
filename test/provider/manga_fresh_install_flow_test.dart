import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// P0 RB3 isi ulang: the full zero-input manga path at the seams a fresh
/// install actually crosses — bundled seed visible in Manga mode, Home
/// rows parse, Detail chapters parse, chapter bookmark + reading history
/// persist locally with no account, My List persists for a signed-in user.
/// Live MangaDex data itself is proven by the Node harness in the report;
/// this pins the app-side wiring with the provider's exact JSON shape.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('manga_flow_test');
    Hive.init(tempDir.path);
    await ReadStore.init();
    await ReadHistory.init();
    await MyListStore.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  final itemJson = <String, dynamic>{
    'id': 'a96676e5-8ae2-425e-b549-7f15c3b6de16',
    'title': 'Na Honjaman Level-Up',
    'cover': 'https://uploads.mangadex.org/covers/x/y.256.jpg',
    'url': 'a96676e5-8ae2-425e-b549-7f15c3b6de16',
    'type': 'manga',
    'sourceId': 'mangadex',
    'status': 'completed',
    'releaseYear': 2018,
    'genres': ['Action'],
  };

  test('home rows parse as manga items owned by mangadex', () {
    final sections = JsProvider.homeSectionsFromJson([
      {
        'id': 'popular',
        'title': 'Popular Manga',
        'items': [itemJson],
      },
      {
        'id': 'latest',
        'title': 'Latest Updates',
        'items': [itemJson],
      },
    ], SourceId('mangadex'));
    expect(sections.map((s) => s.title),
        ['Popular Manga', 'Latest Updates']);
    final item = sections.first.items.single;
    expect(item.type, ProviderType.manga);
    expect(item.sourceId, 'mangadex');
    expect(item.id, itemJson['id']);
    expect(sourceIdMatchesContentMode(item.sourceId, ContentMode.manga),
        isTrue);
  });

  test('detail parses chapters as readable episodes', () {
    final detail = MediaDetail.fromJson({
      ...itemJson,
      'description': 'desc',
      'episodes': [
        {
          'id': 'ch-1',
          'title': 'Chapter 0 — prologue',
          'number': 0,
          'url': 'ch-1',
        },
        {'id': 'ch-2', 'title': 'Chapter 1', 'number': 1, 'url': 'ch-2'},
      ],
    });
    expect(detail.type, ProviderType.manga);
    expect(detail.episodes.length, 2);
    expect(detail.episodes.first.url, 'ch-1');
  });

  test('chapter bookmark and history persist with no account', () async {
    final store = ReadStore();
    await store.setBookmarked(
      SourceId('mangadex'),
      ShowId(itemJson['id'] as String),
      ChapterId('ch-1'),
      bookmarked: true,
    );
    expect(
        store.isBookmarked(SourceId('mangadex'),
            ShowId(itemJson['id'] as String), ChapterId('ch-1')),
        isTrue);

    final history = ReadHistory(SupabaseService(), () => null);
    await history.save(ReadEntry(
      sourceId: SourceId('mangadex'),
      showId: ShowId(itemJson['id'] as String),
      showUrl: ShowUrl(itemJson['id'] as String),
      title: 'Na Honjaman Level-Up',
      chapterId: ChapterId('ch-1'),
      chapterNumber: 0,
      chapterUrl: ChapterUrl('ch-1'),
      pos: 3,
      total: 10,
      updatedMs: 123456,
      type: ProviderType.manga,
    ));
    final recent = history.recent(type: ProviderType.manga);
    expect(recent.single.title, 'Na Honjaman Level-Up');
    expect(recent.single.type, ProviderType.manga);
    expect(recent.single.pos, 3);
    expect(recent.single.detailUrl, itemJson['id']);
  });

  test('my list bookmark persists signed-in; guest add is a known no-op',
      () async {
    final item = MediaItem.fromJson(itemJson);
    final guest = MyListStore(SupabaseService(), () => null);
    await guest.add(item);
    // Pinned product behaviour (my_list_supabase_test): My List is an
    // account list; a guest tap saves nothing. Chapter bookmarks and
    // reading history above are the local guest path.
    expect(guest.contains(item), isFalse);

    final signedIn = MyListStore(SupabaseService(), () => 'user1');
    await signedIn.add(item);
    expect(signedIn.contains(item), isTrue);
    expect(signedIn.all().single.type, ProviderType.manga);
  });
}
