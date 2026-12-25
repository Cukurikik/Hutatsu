import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/profile_cache_purge.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/home_cache.dart';

void main() {
  late Directory dir;
  String? scope;
  List<HomeSection> rows() => [
        HomeSection(
          title: 'Popular',
          items: [
            MediaItem(
              id: const EntityId('1'),
              title: 'Title',
              url: const WebUrl('https://x.test/1'),
              type: ProviderType.anime,
              sourceId: const SourceId('src'),
            ),
          ],
        ),
      ];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home193');
    Hive.init(dir.path);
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

  test('foreign typed home box fails closed zero-write purge honest',
      () async {
    final foreign = await Hive.openBox<String>(HomeCache.boxName);
    await foreign.put('other', 'x');
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNull);
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    await HomeCache.clearSource(const SourceId('src'));
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
    await expectLater(HomeCache.purgeAll(), throwsA(anything));
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });

  test('mistyped home value defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(HomeCache.boxName);
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNotNull);
    for (final k in box.keys.toList()) {
      await box.put(k, 'bukan-map');
    }
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNull);
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNotNull);
  });

  test('Object home box write read clear and scope gate', () async {
    final box = await Hive.openBox<Object>(HomeCache.boxName);
    scope = null;
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    expect(box.length, 0);
    scope = 'owner-a:default:false';
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNotNull);
    scope = 'owner-b:default:false';
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNull);
    scope = 'owner-a:default:false';
    await HomeCache.clearSource(const SourceId('src'));
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNull);
    expect(box.length, 0);
  });

  test('Object? home box write read purge', () async {
    final box = await Hive.openBox<Object?>(HomeCache.boxName);
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNotNull);
    await HomeCache.purgeAll();
    expect(box.length, 0);
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNull);
  });

  test('closed home box init opens as before', () async {
    expect(Hive.isBoxOpen(HomeCache.boxName), isFalse);
    await HomeCache.init();
    expect(Hive.isBoxOpen(HomeCache.boxName), isTrue);
    await HomeCache.write(const SourceId('src'), 'anime', rows());
    expect(HomeCache.read(const SourceId('src'), 'anime'), isNotNull);
  });
}
