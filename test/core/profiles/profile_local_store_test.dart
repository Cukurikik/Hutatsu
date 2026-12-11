import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('profile_local_store');
    Hive.init(directory.path);
    await ResumeStore.init();
    await ReadStore.init();
    await ListStatusStore.init();
    await CategoryStore.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('episode and chapter marks are separate per profile', () async {
    var activeProfileId = 'default';
    final resume = ResumeStore(currentProfileId: () => activeProfileId);
    final read = ReadStore(currentProfileId: () => activeProfileId);

    await resume.save(
      SourceId('src'),
      ShowId('show'),
      EpisodeId('ep'),
      const Duration(seconds: 20),
      const Duration(minutes: 20),
    );
    await read.save(SourceId('src'), ShowId('manga'), ChapterId('chapter'), pos: 4, total: 20);
    activeProfileId = 'kid';
    expect(resume.get(SourceId('src'), ShowId('show'), EpisodeId('ep')), isNull);
    expect(read.get(SourceId('src'), ShowId('manga'), ChapterId('chapter')), isNull);

    await resume.save(
      SourceId('src'),
      ShowId('show'),
      EpisodeId('ep'),
      const Duration(seconds: 70),
      const Duration(minutes: 20),
    );
    await read.save(SourceId('src'), ShowId('manga'), ChapterId('chapter'), pos: 12, total: 20);
    activeProfileId = 'default';
    expect(resume.get(SourceId('src'), ShowId('show'), EpisodeId('ep'))!.position.inSeconds, 20);
    expect(read.get(SourceId('src'), ShowId('manga'), ChapterId('chapter'))!.pos, 4);
  });

  test('statuses and custom categories are separate per profile', () async {
    var activeProfileId = 'default';
    final status = ListStatusStore(currentProfileId: () => activeProfileId);
    final categories = CategoryStore(currentProfileId: () => activeProfileId);
    final item = MediaItem(
      id: EntityId('show'),
      sourceId: SourceId('src'),
      title: 'Show',
      cover: ImageUrl(''),
      url: WebUrl('/show'),
      type: ProviderType.anime,
    );

    await status.setStatus(item, WatchStatus.watching);
    await categories.create('Family');
    activeProfileId = 'kid';
    expect(status.statusOf(item), isNull);
    expect(categories.all(), isEmpty);
    await status.setStatus(item, WatchStatus.planning);
    await categories.create('Kids');

    activeProfileId = 'default';
    expect(status.statusOf(item), WatchStatus.watching);
    expect(categories.all().single.name, 'Family');
  });
}
