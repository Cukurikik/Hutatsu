// Koleksi Cerdas v2: the facts builder carries the saved item's
// explicit release year and every twin identity the kids gate
// vetoes by, and fromStores fails closed with no profile store.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/features/home/smart_collection_facts.dart';

void main() {
  test('facts carry the item year and twin identity keys', () {
    final item = MediaItem(
      id: EntityId('mal:21'),
      title: 'Show',
      url: WebUrl('zm://anime/mal:21'),
      type: ProviderType.anime,
      sourceId: SourceId('zm'),
      malId: MalId(21),
      anilistId: AnilistId(99),
      tmdbId: TmdbId(5),
      imdbId: ImdbId(' TT1234567 '),
      releaseYear: 2020,
      isAdult: true,
    );
    final facts = SmartFactsBuilder(adultAllowed: false)
        .factsOf(MyListEntry(item, WatchStatus.planning));
    expect(facts.year, 2020);
    expect(facts.isAdult, isTrue);
    expect(facts.adultAllowed, isFalse);
    expect(facts.identityKeys, [
      'mk1:2:zm:6:mal:21',
      'mal:anime:21',
      'anilist:99',
      'tmdb:movie:5',
      'imdb:tt1234567',
    ]);
    expect(facts.orderAliases, ['zm::mal:21']);
  });

  test('TMDB identity uses the link namespace over the flag', () {
    // Saved series are known to carry tmdbIsTv false while their
    // link says zm://tv/... — the identity must say tv, or the
    // twin veto would key on the movie namespace.
    final item = MediaItem(
      id: EntityId('tmdb:5'),
      title: 'Series',
      url: WebUrl('zm://tv/tmdb:5'),
      type: ProviderType.movie,
      sourceId: SourceId('zm'),
      tmdbId: TmdbId(5),
      tmdbIsTv: false,
    );
    final facts = SmartFactsBuilder(adultAllowed: true)
        .factsOf(MyListEntry(item, null));
    expect(facts.identityKeys, contains('tmdb:tv:5'));
    expect(facts.identityKeys, isNot(contains('tmdb:movie:5')));
    // No year stated: unknown, never invented.
    expect(facts.year, isNull);
  });

  test('corrupt ids state no identity', () {
    final item = MediaItem(
      id: EntityId('x'),
      title: 'X',
      url: WebUrl('https://x.test'),
      type: ProviderType.anime,
      sourceId: SourceId('src'),
      malId: MalId(0),
      anilistId: AnilistId(-1),
      tmdbId: TmdbId(0),
      imdbId: ImdbId('  '),
    );
    final facts = SmartFactsBuilder(adultAllowed: true)
        .factsOf(MyListEntry(item, null));
    expect(facts.identityKeys, ['mk1:3:src:1:x']);
  });

  test('al: catalogue id derives the anilist twin key', () {
    // Saved before anilistId was persisted: only the al: id/url
    // states the identity. Field wins when both exist.
    final derived = MediaItem(
      id: EntityId('al:123'),
      title: 'AL only',
      url: WebUrl('zm://anime/al:123'),
      type: ProviderType.anime,
      sourceId: SourceId('zm'),
    );
    final facts = SmartFactsBuilder(adultAllowed: false)
        .factsOf(MyListEntry(derived, null));
    expect(facts.identityKeys, contains('anilist:123'));
    final fieldWins = MediaItem(
      id: EntityId('al:123'),
      title: 'AL only',
      url: WebUrl('zm://anime/al:123'),
      type: ProviderType.anime,
      sourceId: SourceId('zm'),
      anilistId: AnilistId(999),
    );
    final facts2 = SmartFactsBuilder(adultAllowed: false)
        .factsOf(MyListEntry(fieldWins, null));
    expect(facts2.identityKeys, contains('anilist:999'));
    expect(facts2.identityKeys, isNot(contains('anilist:123')));
  });

  test('MAL identity: novel+manga share mal:manga, anime separate', () {
    MediaItem item(String url, ProviderType type) => MediaItem(
      id: EntityId('mal:21'),
      title: 'T',
      url: WebUrl(url),
      type: type,
      sourceId: SourceId('zm'),
      malId: MalId(21),
    );
    final b = SmartFactsBuilder(adultAllowed: true);
    expect(
      b.factsOf(MyListEntry(item('zm://anime/mal:21', ProviderType.anime), null)).identityKeys,
      contains('mal:anime:21'),
    );
    expect(
      b.factsOf(MyListEntry(item('zm://manga/mal:21', ProviderType.manga), null)).identityKeys,
      contains('mal:manga:21'),
    );
    // MAL has one manga id space for manga + light novels: the
    // novel spelling folds into mal:manga, never its own twin
    // namespace the manga copy would miss.
    final novelKeys =
        b.factsOf(MyListEntry(item('zm://novel/mal:21', ProviderType.novel), null)).identityKeys;
    expect(novelKeys, contains('mal:manga:21'));
    expect(novelKeys, isNot(contains('mal:novel:21')));
    expect(novelKeys, isNot(contains('mal:anime:21')));
    // No zm link: the item type names the namespace.
    final source = MediaItem(
      id: EntityId('x'),
      title: 'T',
      url: WebUrl('https://x.test'),
      type: ProviderType.manga,
      sourceId: SourceId('src'),
      malId: MalId(21),
    );
    expect(
      b.factsOf(MyListEntry(source, null)).identityKeys,
      contains('mal:manga:21'),
    );
    // Novel type without a zm link folds the same way.
    final novelSource = MediaItem(
      id: EntityId('y'),
      title: 'T',
      url: WebUrl('https://x.test'),
      type: ProviderType.novel,
      sourceId: SourceId('src'),
      malId: MalId(21),
    );
    expect(
      b.factsOf(MyListEntry(novelSource, null)).identityKeys,
      contains('mal:manga:21'),
    );
  });

  test('member key cannot be forged with :: in either half', () {
    MediaItem item(String source, String id) => MediaItem(
      id: EntityId(id),
      title: 'T',
      url: WebUrl('https://x.test'),
      type: ProviderType.anime,
      sourceId: SourceId(source),
    );
    final a = SmartFactsBuilder.keyOf(MyListEntry(item('a::b', 'c'), null));
    final b = SmartFactsBuilder.keyOf(MyListEntry(item('a', 'b::c'), null));
    expect(a, isNot(b));
    // Blank half states no identity.
    expect(SmartFactsBuilder.keyOf(MyListEntry(item('', 'c'), null)), '');
    expect(SmartFactsBuilder.keyOf(MyListEntry(item('a', ' '), null)), '');
  });

  test('history join cannot be forged with :: in either half', () {
    MediaItem item(String source, String id) => MediaItem(
      id: EntityId(id),
      title: 'T',
      url: WebUrl('https://x.test'),
      type: ProviderType.anime,
      sourceId: SourceId(source),
    );
    final builder = SmartFactsBuilder(
      adultAllowed: true,
      watchHistory: [
        HistoryEntry(
          sourceId: SourceId('a::b'),
          showId: ShowId('c'),
          showTitle: 'A',
          showUrl: ShowUrl('https://x/a'),
          category: 'anime',
          episodeId: EpisodeId('e1'),
          episodeNumber: 1,
          episodeUrl: EpisodeUrl('https://x/a/1'),
          position: Duration.zero,
          duration: const Duration(minutes: 24),
          updatedAt: 1000,
        ),
      ],
      readHistory: [
        ReadEntry(
          sourceId: SourceId('a::b'),
          showId: ShowId('c'),
          title: 'A',
          chapterId: ChapterId('ch1'),
          chapterUrl: ChapterUrl('https://x/a/ch1'),
          pos: 1,
          total: 10,
          updatedMs: 2000,
          type: ProviderType.manga,
        ),
      ],
    );
    final a = builder.factsOf(MyListEntry(item('a::b', 'c'), null));
    final b = builder.factsOf(MyListEntry(item('a', 'b::c'), null));
    expect(a.hasHistory, isTrue);
    expect(a.lastActivityMs, 2000);
    // The forge twin shares the old sourceId::id join; its
    // history must not read as this title's.
    expect(b.hasHistory, isFalse);
    expect(b.lastActivityMs, isNull);
  });


  test('history malId <= 0 states no join identity', () {
    HistoryEntry history(int mal) => HistoryEntry(
          sourceId: SourceId('other'),
          showId: ShowId('elsewhere'),
          showTitle: 'Elsewhere',
          showUrl: ShowUrl('https://x/elsewhere'),
          category: 'anime',
          episodeId: EpisodeId('e1'),
          episodeNumber: 1,
          episodeUrl: EpisodeUrl('https://x/elsewhere/1'),
          position: Duration.zero,
          duration: const Duration(minutes: 24),
          updatedAt: 1000,
          malId: MalId(mal),
        );
    MediaItem item(int mal) => MediaItem(
          id: EntityId('mal:$mal'),
          title: 'T',
          url: WebUrl('zm://anime/mal:$mal'),
          type: ProviderType.anime,
          sourceId: SourceId('zm'),
          malId: MalId(mal),
        );
    for (final mal in [0, -3]) {
      final builder = SmartFactsBuilder(
        adultAllowed: true,
        watchHistory: [history(mal)],
      );
      final facts = builder.factsOf(MyListEntry(item(mal), null));
      expect(facts.hasHistory, isFalse, reason: 'malId $mal');
      expect(facts.lastActivityMs, isNull);
    }
    // Positive control: a real MAL id still joins.
    final builder = SmartFactsBuilder(
      adultAllowed: true,
      watchHistory: [history(21)],
    );
    expect(
      builder.factsOf(MyListEntry(item(21), null)).hasHistory,
      isTrue,
    );
  });

  test('fromStores with a not-yet-loaded profile store fails closed', () async {
    final store = ViewerProfileStore(currentUserId: () => 'user-1');
    // Registered but never loaded for this user: the active
    // profile may be a previous account's, so adult stays gated
    // even though the default profile is not a kids profile.
    expect(store.isLoadedForCurrentUser, isFalse);
    expect(store.adultMetadataAllowed, isTrue);
    sl.registerSingleton<ViewerProfileStore>(store);
    try {
      expect(SmartFactsBuilder.fromStores().adultAllowed, isFalse);
    } finally {
      await sl.unregister<ViewerProfileStore>();
    }
  });

  test('fromStores without a profile store fails closed', () {
    // No ViewerProfileStore is registered in this test: there is
    // no evidence the viewer may see adult titles.
    expect(SmartFactsBuilder.fromStores().adultAllowed, isFalse);
  });
}
