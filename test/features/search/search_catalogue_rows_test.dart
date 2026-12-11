import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/features/search/search_target.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A result group for [sourceId] that arrived [arrival]th.
SourceResultGroup _group(SourceId sourceId, {required int arrival}) =>
    SourceResultGroup(
      sourceId: SourceId(sourceId),
      sourceName: sourceId,
      items: [
        MediaItem(
          id: EntityId('id-$sourceId'),
          title: 'Frieren',
          url: WebUrl('https://example.com/$sourceId'),
          type: ProviderType.anime,
          sourceId: SourceId(sourceId),
        ),
      ],
      arrivalIndex: arrival,
    );

void main() {
  test('catalogue rows lead a mixed search, sources keep their order', () {
    final state = SearchState().copyWith(
      groups: [
        _group(SourceId('allanime'), arrival: 0),
        _group(SourceId(catalogueGroupId(PreferredProvider.tmdb)), arrival: 2),
        _group(SourceId('cs:AnimePahe'), arrival: 1),
        _group(SourceId(catalogueGroupId(PreferredProvider.anilist)), arrival: 3),
      ],
    );
    expect(state.sortedVisibleGroups.map((g) => g.sourceId), [
      'meta:tmdb',
      'meta:anilist',
      'allanime',
      'cs:AnimePahe',
    ]);
  });

  test('a catalogue group id names its provider', () {
    expect(
      catalogueOfGroupId(EntityId(catalogueGroupId(PreferredProvider.anilist))),
      PreferredProvider.anilist,
    );
    expect(catalogueOfGroupId(EntityId('allanime')), isNull);
  });
}
