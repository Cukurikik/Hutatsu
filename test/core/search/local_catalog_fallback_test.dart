import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/search/local_catalog_fallback.dart';

MediaItem _item(String id, String title,
        {String? english, List<String> genres = const []}) =>
    MediaItem(
      id: EntityId(id),
      title: title,
      englishTitle: english,
      url: WebUrl('https://example.test/$id'),
      type: ProviderType.anime,
      sourceId: const SourceId('local'),
      genres: genres,
    );

void main() {
  final items = [
    _item('1', 'Frieren: Beyond Journey'),
    _item('2', 'Beyond the Boundary'),
    _item('3', 'Sousou no Frieren', english: 'Frieren'),
    _item('4', 'Action Hero', genres: ['Action']),
    _item('1', 'Frieren: Beyond Journey'),
  ];

  test('MB2 fallback: semua token wajib cocok, peringkat judul dulu', () {
    final hits = localCatalogFallback('frieren beyond', items);
    expect(hits.map((i) => i.id.value), ['1']);
  });

  test('MB2 fallback: dedupe + english title + genre', () {
    expect(localCatalogFallback('frieren', items).map((i) => i.id.value),
        ['1', '3']);
    expect(localCatalogFallback('action', items).map((i) => i.id.value),
        ['4']);
  });

  test('MB2 fallback: query pendek/kosong nol hasil', () {
    expect(localCatalogFallback('f', items), isEmpty);
    expect(localCatalogFallback('   ', items), isEmpty);
    expect(localCatalogFallback('frieren', items, limit: 0), isEmpty);
  });
}
