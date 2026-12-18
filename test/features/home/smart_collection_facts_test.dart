// Koleksi Cerdas v2: the facts builder carries the saved item's
// explicit release year and every twin identity the kids gate
// vetoes by, and fromStores fails closed with no profile store.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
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
      'zm::mal:21',
      'mal:21',
      'anilist:99',
      'tmdb:movie:5',
      'imdb:tt1234567',
    ]);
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
    expect(facts.identityKeys, ['src::x']);
  });

  test('fromStores without a profile store fails closed', () {
    // No ViewerProfileStore is registered in this test: there is
    // no evidence the viewer may see adult titles.
    expect(SmartFactsBuilder.fromStores().adultAllowed, isFalse);
  });
}
