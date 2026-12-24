import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/models/media_item.dart";
import "package:hutatsu/core/models/provider_info.dart";
import "package:hutatsu/core/types/id_url_types.dart";
import "package:hutatsu/core/ui/motion_system.dart";

void main() {
  MediaItem item(String id, String source) => MediaItem(
        id: EntityId(id),
        title: 'T',
        url: const WebUrl(''),
        sourceId: SourceId(source),
        type: ProviderType.anime,
      );

  test("siklus140 blank item identity gets no hero tag", () {
    expect(posterHeroTagForItem(item('  ', 'anilist')), isNull);
    expect(posterHeroTagForItem(item('42', '  ')), isNull);
    expect(posterHeroTagForItem(item('42', '')), isNull);
    expect(posterHeroTagForItem(item('', 'anilist')), isNull);
    expect(posterHeroTagForItem(null), isNull);
  });

  test("siklus140 padded item identity matches plain tag", () {
    expect(posterHeroTagForItem(item('42', 'anilist')), 'poster:anilist:42');
    expect(
      posterHeroTagForItem(item(' 42 ', ' anilist ')),
      'poster:anilist:42',
    );
  });
}
