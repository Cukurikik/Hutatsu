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
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/cubit/because_you_inputs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: const SourceId('zm'),
  genres: const ['Action'],
);

void main() {
  group('becauseYouPicks box guard siklus233', () {
    late Directory dir;
    late ViewerProfileStore profiles;

    Future<void> setup({required bool foreign}) async {
      dir = await Directory.systemTemp.createTemp('because_you233');
      Hive.init(dir.path);
      await HomeRowsPrefs.init();
      await Hive.openBox<Map>(MyListStore.boxName);
      await Hive.openBox(ListStatusStore.boxName);
      await Hive.openBox(PlaybackPrefs.boxName);
      if (foreign) {
        final watch = await Hive.openBox<String>(WatchHistory.boxName);
        await watch.put('keep', 'v');
        final read = await Hive.openBox<Object?>(ReadHistory.boxName);
        await read.put('keep', 'v');
      } else {
        await Hive.openBox<Map>(WatchHistory.boxName);
        await Hive.openBox<Map>(ReadHistory.boxName);
      }
      await Hive.openBox<Map>(ActivityLedger.boxName);
      await Hive.openBox(ViewerProfileStore.boxName);
      await sl.reset();
      profiles = ViewerProfileStore();
      await profiles.loadForUser();
      String profileId() => profiles.dataProfileId;
      sl.registerSingleton<MyListStore>(
        MyListStore(SupabaseService(), () => null, currentProfileId: profileId),
      );
      sl.registerSingleton<ListStatusStore>(
        ListStatusStore(currentProfileId: profileId),
      );
      sl.registerSingleton<ViewerProfileStore>(profiles);
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
      sl.registerSingleton<ActivityLedger>(ActivityLedger());
      sl.registerSingleton<WatchHistory>(
        WatchHistory(SupabaseService(), () => null, currentProfileId: profileId),
      );
      sl.registerSingleton<ReadHistory>(
        ReadHistory(SupabaseService(), () => null, currentProfileId: profileId),
      );
      IncognitoMode.notifier.value = false;
    }

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      await sl.reset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('foreign watch/read boxes: picks empty, boxes intact', () async {
      await setup(foreign: true);
      final picks = becauseYouPicks(
        sections: [
          HomeSection(title: 'Trending', items: [_item('Cand 0')]),
        ],
        kind: ZKind.anime,
      );
      expect(picks, isEmpty);
      expect(Hive.box<String>(WatchHistory.boxName).get('keep'), 'v');
      expect(Hive.box<Object?>(ReadHistory.boxName).get('keep'), 'v');
    });

    test('valid boxes: cold profile picks empty', () async {
      await setup(foreign: false);
      final picks = becauseYouPicks(
        sections: [
          HomeSection(title: 'Trending', items: [_item('Cand 0')]),
        ],
        kind: ZKind.anime,
      );
      expect(picks, isEmpty);
    });
  });
}
