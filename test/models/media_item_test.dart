import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('MediaItem parses a search row and injects sourceId', () {
    final item = MediaItem.fromJson({
      'id': 'one-piece',
      'title': 'One Piece',
      'cover': 'https://cdn.test/op.jpg',
      'coverHeaders': {'Referer': 'https://example.test/'},
      'url': 'https://example.test/anime/one-piece',
      'type': 'anime',
      'sourceId': 'example',
    });
    expect(item.id, 'one-piece');
    expect(item.type, ProviderType.anime);
    expect(item.coverHeaders!['Referer'], 'https://example.test/');
    expect(item.sourceId, 'example');
  });

  test('MediaItem tolerates a missing cover', () {
    final item = MediaItem.fromJson({
      'id': 'x', 'title': 'X', 'url': 'https://x.test',
      'type': 'anime', 'sourceId': 'example',
    });
    expect(item.cover, isNull);
    expect(item.englishTitle, isNull);
    // Non-Z-Mode sources never set a hero banner — only AniList/TMDB do.
    expect(item.banner, isNull);
  });

  group('identityKey (canonical dedupe identity)', () {
    MediaItem item({
      String id = '21',
      String url = 'https://x.test/21',
      String sourceId = 'ani:1',
      String title = 'Show',
      ProviderType type = ProviderType.anime,
      int? score,
    }) => MediaItem(
      id: EntityId(id),
      title: title,
      url: WebUrl(url),
      type: type,
      sourceId: SourceId(sourceId),
      score: score,
    );

    test('true duplicate: same source+id, changed url/title/score', () {
      final a = item();
      final b = item(
        url: 'https://x.test/21?token=new',
        title: 'Show (renamed)',
        score: 90,
      );
      expect(a.identityKey, b.identityKey);
      expect(dedupeBy([a, b], (m) => m.identityKey), [a]);
    });

    test('same id from another source is a different title', () {
      final a = item(sourceId: 'ani:1');
      final b = item(sourceId: 'mihon:x');
      expect(a.identityKey, isNot(b.identityKey));
      expect(dedupeBy([a, b], (m) => m.identityKey).length, 2);
    });

    test('same url with a different id is a different edition', () {
      final a = item(id: '21');
      final b = item(id: '22');
      expect(a.identityKey, isNot(b.identityKey));
      expect(dedupeBy([a, b], (m) => m.identityKey).length, 2);
    });

    test('empty id falls back to url, still scoped by source', () {
      final a = item(id: '', url: 'https://x.test/a');
      final b = item(id: '', url: 'https://x.test/a');
      final c = item(id: '', url: 'https://x.test/b');
      final d = item(id: '', url: 'https://x.test/a', sourceId: 'other');
      expect(a.identityKey, b.identityKey);
      expect(a.identityKey, isNot(c.identityKey));
      expect(a.identityKey, isNot(d.identityKey));
    });

    test('id branch and url branch are tagged apart', () {
      final byId = item(id: 'https://x.test/a', url: 'https://x.test/other');
      final byUrl = item(id: '', url: 'https://x.test/a');
      expect(byId.identityKey, isNot(byUrl.identityKey));
      expect(dedupeBy([byId, byUrl], (m) => m.identityKey).length, 2);
    });

    test('separator inside source/id cannot forge a collision', () {
      final a = item(sourceId: 'a|b', id: 'c');
      final b = item(sourceId: 'a', id: 'b|c');
      expect(a.identityKey, isNot(b.identityKey));
    });

    test('zm catalogue kind separates TMDB movie/TV and MAL anime/manga', () {
      final movie = item(
        id: 'tmdb:123',
        url: 'zm://movie/tmdb:123',
        sourceId: 'zm',
        type: ProviderType.movie,
      );
      final tv = item(
        id: 'tmdb:123',
        url: 'zm://tv/tmdb:123',
        sourceId: 'zm',
        type: ProviderType.movie,
      );
      final malAnime = item(
        id: 'mal:21',
        url: 'zm://anime/mal:21',
        sourceId: 'zm',
      );
      final malManga = item(
        id: 'mal:21',
        url: 'zm://manga/mal:21',
        sourceId: 'zm',
        type: ProviderType.manga,
      );
      expect(movie.identityKey, isNot(tv.identityKey));
      expect(malAnime.identityKey, isNot(malManga.identityKey));
      expect(
        dedupeBy([movie, tv, malAnime, malManga], (m) => m.identityKey)
            .length,
        4,
      );
      // Same kind + id under zm is still one title.
      final movieAgain = item(
        id: 'tmdb:123',
        url: 'zm://movie/tmdb:123',
        sourceId: 'zm',
        type: ProviderType.movie,
        title: 'Again',
      );
      expect(movie.identityKey, movieAgain.identityKey);
    });

    test('type reclassification on a real source keeps identity', () {
      final a = item(type: ProviderType.anime);
      final b = item(type: ProviderType.movie);
      expect(a.identityKey, b.identityKey);
    });

    test('no normalisation of id or url', () {
      expect(item(id: ' x ').identityKey, isNot(item(id: 'x').identityKey));
      expect(
        item(id: '', url: 'https://x.test/a/').identityKey,
        isNot(item(id: '', url: 'https://x.test/a').identityKey),
      );
      expect(
        item(id: '', url: 'https://x.test/a?utm=1').identityKey,
        isNot(item(id: '', url: 'https://x.test/a').identityKey),
      );
      expect(item(id: 'X').identityKey, isNot(item(id: 'x').identityKey));
    });

    test('no id and no url means no identity, never collapsed', () {
      final a = item(id: '', url: '', sourceId: '');
      final b = item(id: '', url: '', sourceId: '', title: 'Other');
      expect(a.identityKey, isNull);
      expect(b.identityKey, isNull);
      expect(dedupeBy([a, b], (m) => m.identityKey).length, 2);
    });

    test('equal keys hash equal and collapse in a Set', () {
      final keys = {item().identityKey, item(title: 'Other').identityKey};
      expect(keys.length, 1);
    });
  });
}
