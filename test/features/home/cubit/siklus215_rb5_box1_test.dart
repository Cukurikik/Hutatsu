import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/cubit/because_you_inputs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

List<HomeSection> _sections() => [
  HomeSection(
    title: 'Trending',
    items: [
      MediaItem(
        id: EntityId('c1'),
        title: 'Cand 1',
        url: WebUrl('zm://anime/c1'),
        type: ProviderType.anime,
        sourceId: SourceId('zm'),
        genres: const ['Action'],
        isAdult: false,
        malId: null,
        anilistId: null,
        tmdbId: null,
        tmdbIsTv: false,
      ),
    ],
  ),
];

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb5s215box1');
    Hive.init(dir.path);
    await HomeRowsPrefs.init();
    await Hive.openBox<Map>(MyListStore.boxName);
    await Hive.openBox(ListStatusStore.boxName);
    await Hive.openBox(PlaybackPrefs.boxName);
    await Hive.openBox<Map>(WatchHistory.boxName);
    await Hive.openBox<Map>(ReadHistory.boxName);
    await Hive.openBox(ViewerProfileStore.boxName);
    await sl.reset();
    final profiles = ViewerProfileStore();
    await profiles.loadForUser();
    sl.registerSingleton<ViewerProfileStore>(profiles);
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('pin215 box Object? sah fingerprint tidak throw', () async {
    final box = await Hive.openBox<Object?>(ActivityLedger.boxName);
    await box.put('sentinel', 7);
    expect(
      becauseYouPicks(sections: _sections(), kind: ZKind.anime),
      isEmpty,
    );
    expect(box.get('sentinel'), 7);
    expect(box.length, 1);
  });

  test('pin215 box Object sah fingerprint tidak throw', () async {
    final box = await Hive.openBox<Object>(ActivityLedger.boxName);
    await box.put('sentinel', 7);
    expect(
      becauseYouPicks(sections: _sections(), kind: ZKind.anime),
      isEmpty,
    );
    expect(box.length, 1);
  });

  test('pin215 box asing int default zero-write utuh', () async {
    final box = await Hive.openBox<int>(ActivityLedger.boxName);
    await box.put('sentinel', 7);
    expect(
      becauseYouPicks(sections: _sections(), kind: ZKind.anime),
      isEmpty,
    );
    expect(box.get('sentinel'), 7);
    expect(box.length, 1);
  });

  test('pin215 box tertutup fingerprint default', () {
    expect(
      becauseYouPicks(sections: _sections(), kind: ZKind.anime),
      isEmpty,
    );
  });
}
