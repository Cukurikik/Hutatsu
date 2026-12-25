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
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home-cache221');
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
  List<HomeSection> rows() => [HomeSection(title: 'Popular', items: [
        MediaItem(id: EntityId('1'), title: 'T', url: WebUrl('zm://anime/mal:1'),
            type: ProviderType.anime, sourceId: SourceId('zm'))])];

  test('221 Object?/Object box terbaca-tertulis, purgeAll bersih', () async {
    await Hive.openBox<Object?>(HomeCache.boxName);
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNotNull);
    await HomeCache.purgeAll();
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    await Hive.box<Object?>(HomeCache.boxName).close();
    await Hive.openBox<Object>(HomeCache.boxName);
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNotNull);
  });

  test('221 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(HomeCache.boxName);
    await foreign.put('keep', 7);
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    await HomeCache.clearSource(SourceId('zm'));
    // Purge stays honest (siklus193/main): foreign box throws
    // instead of claiming clean, foreign box untouched.
    await expectLater(HomeCache.purgeAll(), throwsA(anything));
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(HomeCache.boxName), isTrue);
  });

  test('221 tertutup inert tanpa reopen', () async {
    expect(HomeCache.read(SourceId('zm'), 'anime'), isNull);
    await HomeCache.write(SourceId('zm'), 'anime', rows());
    await HomeCache.purgeAll();
    expect(Hive.isBoxOpen(HomeCache.boxName), isFalse);
  });
}
