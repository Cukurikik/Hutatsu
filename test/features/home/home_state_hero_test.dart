import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


/// The hero banner is a Trending spotlight — it must keep showing Trending
/// even when Trending isn't the opening row (recently released leads the
/// rows now). Sources with no Trending row (CloudStream feeds, Aniyomi/
/// Mihon Popular) keep the old behaviour: whatever loaded first.
void main() {
  HomeSection section(String title, EntityNumericId id) => HomeSection(
    title: title,
    items: [
      MediaItem(
        id: EntityId('a$id'),
        title: 'Item $id',
        url: WebUrl('zm://anime/mal:$id'),
        type: ProviderType.anime,
        sourceId: SourceId('zm'),
      ),
    ],
  );

  test('the banner takes the Trending section, not the opening row', () {
    final state = HomeLoaded(
      sections: [
        section('Recently released', EntityNumericId(1)),
        section('Trending', EntityNumericId(2)),
        section('Popular', EntityNumericId(3)),
      ],
    );
    expect(state.heroItems.single.title, 'Item 2');
  });

  test("Simkl's prefixed Trending titles count as Trending", () {
    final state = HomeLoaded(
      sections: [section('Anticipated', EntityNumericId(1)), section('Trending series', EntityNumericId(2))],
    );
    expect(state.heroItems.single.title, 'Item 2');
  });

  test('a source with no Trending row falls back to the first section', () {
    final state = HomeLoaded(
      sections: [section('Latest', EntityNumericId(1)), section('Popular', EntityNumericId(2))],
    );
    expect(state.heroItems.single.title, 'Item 1');
  });

  test('nothing loaded, nothing to show', () {
    expect(const HomeInitial().heroItems, isEmpty);
    expect(const HomeLoaded(sections: []).heroItems, isEmpty);
  });
}
