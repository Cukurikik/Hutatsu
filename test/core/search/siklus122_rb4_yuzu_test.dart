// Siklus122 RB4 yuzu pin: season/format facet spelling must not
// split or hide rows the way genre spelling already does not, and
// one row carrying the same genre in several spellings counts once.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(
  String title, {
  String? season,
  String? format,
  List<String> genres = const [],
}) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('https://example.com/$title'),
  type: ProviderType.anime,
  sourceId: const SourceId('src-a'),
  season: season,
  format: format,
  genres: genres,
);

void main() {
  test('season spelling variants are offered and match as one', () {
    final a = _item('Alpha', season: 'Spring', format: 'TV');
    final b = _item('Beta', season: ' SPRING ', format: 'tv');
    final av = deriveAvailableFacets(
      [(sourceId: 'src-a', sourceName: 'A', items: [a, b])],
      adultAllowed: true,
    );
    expect(av.seasons.map((o) => (o.value, o.count)), [('spring', 2)]);
    expect(av.formats.map((o) => (o.value, o.count)), [('tv', 2)]);
    expect(const SearchFacets(seasons: {'spring'}).matches(a), isTrue);
    expect(const SearchFacets(seasons: {'spring'}).matches(b), isTrue);
    expect(const SearchFacets(formats: {'tv'}).matches(a), isTrue);
    expect(const SearchFacets().toggleSeason('Spring').seasons, {'spring'});
    expect(const SearchFacets().toggleFormat(' TV ').formats, {'tv'});
    expect(
      const SearchFacets().toggleSeason('Spring').toggleSeason('SPRING').seasons,
      isEmpty,
    );
  });

  test('one row with genre spelling duplicates counts once', () {
    final a = _item('Alpha', genres: const ['Action', 'action', ' Action ']);
    final b = _item('Beta', genres: const ['ACTION']);
    final av = deriveAvailableFacets(
      [(sourceId: 'src-a', sourceName: 'A', items: [a, b])],
      adultAllowed: true,
    );
    expect(av.genres.map((o) => (o.value, o.count)), [('Action', 2)]);
  });

  test('plain lowercase values keep exact old behaviour', () {
    final a = _item('Alpha', season: 'fall', format: 'movie');
    final b = _item('Beta', season: 'winter', format: 'ova');
    expect(const SearchFacets(seasons: {'fall'}).matches(a), isTrue);
    expect(const SearchFacets(seasons: {'fall'}).matches(b), isFalse);
    expect(const SearchFacets(formats: {'movie'}).matches(a), isTrue);
    expect(const SearchFacets(formats: {'movie'}).matches(b), isFalse);
    final av = deriveAvailableFacets(
      [(sourceId: 'src-a', sourceName: 'A', items: [a, b])],
      adultAllowed: true,
    );
    expect(av.seasons.map((o) => o.value), ['winter', 'fall']);
    expect(av.formats.map((o) => o.value), containsAll(['movie', 'ova']));
  });
}
