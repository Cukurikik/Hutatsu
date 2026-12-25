import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/profile_cache_purge.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/home_cache.dart';

// Siklus238: the home_cache box opened under a foreign value type.
// Box<Map> is the cache's own value shape and Box<Object?> is a
// benign widening, yet a plain Hive.box<dynamic> throws on both:
// reads/writes die silently and purgeAll throws by accident even
// though the contents are purgeable. A truly foreign box
// (String/int) must stay fail-closed for read/write/clear, and
// purgeAll must keep throwing honestly instead of claiming clean.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home-cache-box238');
    Hive.init(dir.path);
    HomeCache.setScopeProvider(() => 'owner-a:default:false');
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

  test('Box<Map> round-trips and purgeAll clears it', () async {
    await Hive.openBox<Map>(HomeCache.boxName);
    await HomeCache.init();
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    final cached = HomeCache.read(SourceId('zm'), 'anime');
    expect(cached, isNotNull);
    expect(cached!.single.title, 'Popular');
    await HomeCache.purgeAll();
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    expect(Hive.box<Map>(HomeCache.boxName).isEmpty, isTrue);
  });

  test('Box<Object?> round-trips', () async {
    await Hive.openBox<Object?>(HomeCache.boxName);
    await HomeCache.init();
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNotNull);
    await HomeCache.clearSource(SourceId('zm'));
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
  });

  test('foreign Box<String> fail-closed, purge throws, box intact',
      () async {
    final foreign = await Hive.openBox<String>(HomeCache.boxName);
    await foreign.put('keep', 'me');
    await HomeCache.init();
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    await HomeCache.clearSource(SourceId('zm'));
    expect(foreign.get('keep'), 'me');
    await expectLater(HomeCache.purgeAll(), throwsA(anything));
    expect(foreign.get('keep'), 'me');
  });
}
