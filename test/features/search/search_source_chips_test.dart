import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(SourceId sourceId, ProviderType type) => MediaItem(
  id: EntityId('$sourceId-${type.name}'),
  title: 'Result',
  url: WebUrl('https://example.com/$sourceId'),
  type: type,
  sourceId: SourceId(sourceId),
);

SourceResultGroup _group(SourceId sourceId, List<ProviderType> types) =>
    SourceResultGroup(
      sourceId: SourceId(sourceId),
      sourceName: sourceId,
      items: [for (final t in types) _item(sourceId, t)],
    );

void main() {
  group('sourceChipGroups (drives the filter chip row)', () {
    test('ignores the content filter so the chip row survives an empty view',
        () {
      // Two sources, each with only movies. With the "Anime" content filter,
      // visibleGroups goes empty — but sourceChipGroups must keep both so the
      // chips (and the selected one) stay on screen.
      final state = SearchState(
        status: SearchStatus.success,
        query: 'x',
        contentFilter: SearchContentFilter.anime,
        groups: [
          _group(SourceId('cs:A'), [ProviderType.movie]),
          _group(SourceId('cs:B'), [ProviderType.movie]),
        ],
      );
      expect(state.visibleGroups, isEmpty); // nothing matches the filter
      expect(state.sourceChipGroups.map((g) => g.sourceId),
          ['cs:A', 'cs:B']); // chips still there
    });

    test('drops sources that returned nothing', () {
      final state = SearchState(
        status: SearchStatus.success,
        query: 'x',
        groups: [
          _group(SourceId('cs:A'), [ProviderType.anime]),
          _group(SourceId('cs:B'), const []), // returned no results
        ],
      );
      expect(state.sourceChipGroups.map((g) => g.sourceId), ['cs:A']);
    });

    test('narrows to the active ecosystem tab', () {
      final state = SearchState(
        status: SearchStatus.success,
        query: 'x',
        ecosystem: SearchEcosystem.aniyomi,
        groups: [
          _group(SourceId('ani:1'), [ProviderType.anime]),
          _group(SourceId('cs:B'), [ProviderType.anime]),
        ],
      );
      // Only the Aniyomi source's chip shows on the Aniyomi tab.
      expect(state.sourceChipGroups.map((g) => g.sourceId), ['ani:1']);
    });
  });
}
