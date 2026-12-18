import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/cache/profile_cache_purge.dart';
import 'package:hutatsu/features/home/cubit/home_cache.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  String? scope;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home-cache-test');
    Hive.init(dir.path);
    await HomeCache.init();
    scope = 'owner-a:default:false';
    HomeCache.setScopeProvider(() => scope);
    ProfileCachePurge.shared.resetForTest();
  });

  tearDown(() async {
    HomeCache.setScopeProvider(null);
    ProfileCachePurge.shared.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  List<HomeSection> rows() => [
    HomeSection(
      title: 'Popular',
      items: [
        MediaItem(
          id: EntityId('1'),
          title: 'Title',
          url: WebUrl('zm://anime/mal:1'),
          type: ProviderType.anime,
          sourceId: SourceId('zm'),
        ),
      ],
    ),
  ];

  test('rows never cross profile scope; unloaded reads/writes nothing',
      () async {
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNotNull);

    scope = 'owner-a:kids-profile:true';
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    scope = 'owner-b:default:false';
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);

    scope = null;
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    await HomeCache.write(SourceId('zm'), 'kids-kind', rows());
    scope = 'owner-a:default:false';
    expect(HomeCache.read(SourceId('zm'), 'kids-kind'), isNull);
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNotNull);
  });

  test('pending or failed purge blocks reads; purgeAll removes all',
      () async {
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    final token = ProfileCachePurge.shared.gate.begin();
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    ProfileCachePurge.shared.gate.complete(token, clean: false);
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull,
        reason: 'failed purge must not reopen the old rows');
    await HomeCache.purgeAll();
    ProfileCachePurge.shared.resetForTest();
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
  });

  test('clears only cached homes belonging to the selected source', () async {
    final rows = [
      HomeSection(
        title: 'Popular',
        items: [
          MediaItem(
            id: EntityId('1'),
            title: 'Title',
            url: WebUrl('zm://anime/mal:1'),
            type: ProviderType.anime,
            sourceId: SourceId('zm'),
          ),
        ],
      ),
    ];
    await HomeCache.write(SourceId('zm'), 'anime', rows);
    await HomeCache.write(SourceId('other-source'), 'all', rows);

    await HomeCache.clearSource(SourceId('zm'));

    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    expect(HomeCache.read(SourceId('other-source'), 'all'), isNotNull);
  });

  test(
    'preserves paging descriptor and lazy fallback across a cold read',
    () async {
      final rows = [
        HomeSection(
          title: 'Paged',
          items: [
            MediaItem(
              id: EntityId('1'),
              title: 'Title',
              url: WebUrl('https://x.test/1'),
              type: ProviderType.anime,
              sourceId: SourceId('js:1'),
            ),
          ],
          more: const BrowseMore(
            sourceId: SourceId('js:1'),
            kind: 'js_home',
            categoryId: CategoryId('row-a'),
          ),
        ),
        HomeSection(
          title: 'Lazy only',
          items: [
            MediaItem(
              id: EntityId('2'),
              title: 'Other',
              url: WebUrl('https://x.test/2'),
              type: ProviderType.anime,
              sourceId: SourceId('js:1'),
            ),
          ],
          lazyFallback: true,
        ),
      ];
      await HomeCache.write(SourceId('js:1'), 'all', rows);

      final cached = HomeCache.read(SourceId('js:1'), 'all');
      expect(cached, isNotNull);
      expect(cached![0].more?.kind, 'js_home');
      expect(cached[0].more?.categoryId, 'row-a');
      expect(cached[1].lazyFallback, isTrue);
    },
  );
}
