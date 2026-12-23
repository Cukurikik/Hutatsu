// P0 RB4 fresh-install Home shelf verification (yuzu).
//
// Seeded/built-in sources (manga, anime, film, echo catalogues) feed Home
// through HomeCubit. A source whose per-shelf query fails can hand back
// named-but-empty sections; before this round Home rendered those as
// empty shelf headers, read the hero off the empty first section, and —
// because `sections.isEmpty` stayed false — never showed the honest
// empty view with Retry. These tests pin the chokepoint: only shelves
// with items paint, and an all-empty load lands empty (empty view path).
//
// Item titles are real AniList trending titles fetched live from yuzu on
// 21 Des 2026 (graphql.anilist.co, ANIME/MANGA sort TRENDING_DESC), not
// invented fixtures; the transport here is a fake repository because the
// behaviour under test is Home's, not the network's.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';

class _Repo implements CatalogueRepository {
  _Repo(this.sections);
  final List<HomeSection> sections;
  @override
  SourceId get sourceId => SourceId('seed:test');
  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => sections;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

MediaItem _item(String title, ProviderType type) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('seed://$title'),
  type: type,
  sourceId: SourceId('seed:test'),
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_fresh_shelf_test');
    Hive.init(dir.path);
    await ZModePrefs.init();
    await HomeRowsPrefs.init();
  });
  tearDown(() async {
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<HomeCubit> loaded(List<HomeSection> sections) async {
    final cubit = HomeCubit(_Repo(sections));
    addTearDown(cubit.close);
    await cubit.load();
    return cubit;
  }

  test('mixed empty + real shelves: only real shelves paint, hero is real',
      () async {
    final cubit = await loaded([
      // First shelf empty: hero must not read off it.
      const HomeSection(title: 'Trending Anime', items: []),
      HomeSection(
        title: 'Popular Manga',
        items: [
          _item('ONE PIECE', ProviderType.manga),
          _item('Kagurabachi', ProviderType.manga),
        ],
      ),
      const HomeSection(title: 'Trending Movies', items: []),
      HomeSection(
        title: 'Seasonal Anime',
        items: [_item('Black Clover 2nd Season', ProviderType.anime)],
      ),
    ]);
    final state = cubit.state as HomeLoaded;
    expect(state.sections.map((s) => s.title),
        ['Popular Manga', 'Seasonal Anime']);
    expect(state.heroItems.map((i) => i.title),
        ['ONE PIECE', 'Kagurabachi']);
    final providerRows =
        (state.rows ?? []).whereType<ProviderHomeRow>().toList();
    // Phone drops the first (hero) section from the rows for a
    // non-repeating source; the remaining real shelf still paints.
    expect(providerRows.map((r) => r.section.title), ['Seasonal Anime']);
    expect(
      providerRows.every((r) => r.section.items.isNotEmpty),
      isTrue,
    );
  });

  test('all shelves empty (source dead): lands empty for empty view + Retry',
      () async {
    final cubit = await loaded([
      const HomeSection(title: 'Trending Anime', items: []),
      const HomeSection(title: 'Popular Manga', items: []),
      const HomeSection(title: 'Trending Movies', items: []),
    ]);
    final state = cubit.state as HomeLoaded;
    // sections.isEmpty is what home_screen's loadedEmpty branches on to
    // show HomeLoadedEmptyView (honest empty + Retry) instead of shelves.
    expect(state.sections, isEmpty);
    expect(state.heroItems, isEmpty);
    expect((state.rows ?? []).whereType<ProviderHomeRow>(), isEmpty);
    expect(state.offline, isFalse);
  });

  test('remembered stream-kind rows are normalized the same way', () async {
    final cubit = HomeCubit(_Repo(const []));
    addTearDown(cubit.close);
    cubit.rememberStreamKindRows(StreamKind.movie, [
      const HomeSection(title: 'Trending Movies', items: []),
    ]);
    expect(cubit.sectionsFor(StreamKind.movie), isNull);
    cubit.rememberStreamKindRows(StreamKind.anime, [
      const HomeSection(title: 'Trending Anime', items: []),
      HomeSection(
        title: 'Seasonal Anime',
        items: [_item('Dandadan Movie', ProviderType.anime)],
      ),
    ]);
    expect(cubit.sectionsFor(StreamKind.anime)?.map((s) => s.title),
        ['Seasonal Anime']);
  });
}
