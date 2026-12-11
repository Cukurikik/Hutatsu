import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/tracker/tracker_item_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _stub({
  MalId? malId,
  AnilistId? anilistId,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  ProviderType type = ProviderType.anime,
}) => MediaItem(
  id: EntityId('tracker:x'),
  title: 'One Piece',
  cover: ImageUrl('https://img/c.jpg'),
  url: WebUrl(''),
  type: type,
  sourceId: SourceId(''),
  malId: MalId.fromNullable(malId),
  anilistId: AnilistId.fromNullable(anilistId),
  tmdbId: TmdbId.fromNullable(tmdbId),
  tmdbIsTv: tmdbIsTv,
);

void main() {
  test(
    'a MAL id is the anime/manga/novel identity, keyed by provider type',
    () {
      expect(trackerCanonical(_stub(malId: MalId(21))), isNotNull);
      expect(trackerCanonical(_stub(malId: MalId(21)))!.key, 'anime:mal:21');
      expect(
        trackerCanonical(_stub(malId: MalId(13), type: ProviderType.manga))!.key,
        'manga:mal:13',
      );
      expect(
        trackerCanonical(_stub(malId: MalId(9), type: ProviderType.novel))!.key,
        'novel:mal:9',
      );
    },
  );

  test('a TMDB id (Simkl) keys by show/movie, honouring tmdbIsTv', () {
    expect(
      trackerCanonical(_stub(tmdbId: TmdbId(1399), tmdbIsTv: true))!.key,
      'tv:tmdb:1399',
    );
    expect(trackerCanonical(_stub(tmdbId: TmdbId(438631)))!.key, 'movie:tmdb:438631');
  });

  // The case that sent people to a search: a lot of manga on AniList have no
  // MAL id at all, and the catalogue resolves `al:` perfectly well.
  test('an AniList id stands in when there is no MAL one', () {
    expect(
      trackerCanonical(_stub(anilistId: AnilistId(30013), type: ProviderType.manga))!.key,
      'manga:al:30013',
    );
    final p = playableTrackerItem(
      _stub(anilistId: AnilistId(30013), type: ProviderType.manga),
      savedFrom: 'AniList',
    );
    expect(p, isNotNull);
    expect(p!.url, 'zm://manga/al:30013');
    expect(p.anilistId, 30013);
  });

  test('a MAL id wins over an AniList one when both are present', () {
    expect(
      trackerCanonical(_stub(malId: MalId(13), anilistId: AnilistId(30013)))!.key,
      'anime:mal:13',
    );
  });

  test(
    'trackerIdsFromItem reads mal/tmdb/al from a zm url when fields are stripped',
    () {
      final mal = MediaItem(
        id: EntityId('mal:21'),
        title: 'One Piece',
        url: WebUrl('zm://anime/mal:21'),
        type: ProviderType.anime,
        sourceId: SourceId('zm'),
      );
      expect(trackerIdsFromItem(mal).malId, 21);

      final tmdb = MediaItem(
        id: EntityId('tmdb:1399'),
        title: 'Show',
        url: WebUrl('zm://tv/tmdb:1399'),
        type: ProviderType.movie,
        sourceId: SourceId('zm'),
      );
      final ids = trackerIdsFromItem(tmdb);
      expect(ids.tmdbId, 1399);
      expect(ids.tmdbIsTv, isTrue);

      final al = MediaItem(
        id: EntityId('al:30013'),
        title: 'Manga',
        url: WebUrl('zm://manga/al:30013'),
        type: ProviderType.manga,
        sourceId: SourceId('zm'),
      );
      expect(trackerIdsFromItem(al).anilistId, 30013);
    },
  );

  test('trackerIdsFromItem keeps explicit fields over the url', () {
    final item = MediaItem(
      id: EntityId('mal:21'),
      title: 'One Piece',
      url: WebUrl('zm://anime/mal:21'),
      type: ProviderType.anime,
      sourceId: SourceId('zm'),
      malId: MalId(99),
    );
    expect(trackerIdsFromItem(item).malId, 99);
  });

  test('a stub with no ids has no identity and no playable form', () {
    final bare = _stub();
    expect(trackerCanonical(bare), isNull);
    expect(playableTrackerItem(bare), isNull);
  });

  test('playableTrackerItem re-keys the stub onto a zm:// url', () {
    final p = playableTrackerItem(_stub(malId: MalId(21)), savedFrom: 'AniList');
    expect(p, isNotNull);
    expect(p!.id, 'mal:21');
    expect(p.url, 'zm://anime/mal:21');
    expect(p.sourceId, 'zm');
    expect(p.title, 'One Piece');
    expect(p.malId, 21);
    expect(p.savedFrom, 'AniList');
  });
}
