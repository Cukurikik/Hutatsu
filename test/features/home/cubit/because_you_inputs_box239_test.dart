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
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/cubit/because_you_inputs.dart';

// Siklus239 pin: fingerprint box MyList terbuka Object?/Object
// jalur lain atau tipe asing membuat fallback Hive.box polos
// throw di becauseYouPicks Home. Whitelist Map/dynamic/
// Object?/Object; asing fingerprint fail-closed, box utuh.
void main() {
  late Directory dir;

  Future<void> setup(Future<void> Function() openMyList) async {
    dir = await Directory.systemTemp.createTemp('byi239');
    Hive.init(dir.path);
    await HomeRowsPrefs.init();
    await openMyList();
    await Hive.openBox(ListStatusStore.boxName);
    await Hive.openBox(PlaybackPrefs.boxName);
    await Hive.openBox<Map>(WatchHistory.boxName);
    await Hive.openBox<Map>(ReadHistory.boxName);
    await Hive.openBox<Map>(ActivityLedger.boxName);
    await Hive.openBox(ViewerProfileStore.boxName);
    await sl.reset();
    final profiles = ViewerProfileStore();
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

  List<HomeSection> sections(String tag) => [
    HomeSection(
      title: 'Trending $tag',
      items: [
        for (var i = 0; i < 6; i++)
          MediaItem(
            id: EntityId('$tag-$i'),
            title: 'Cand $tag $i',
            url: WebUrl('zm://anime/$tag-$i'),
            type: ProviderType.anime,
            sourceId: const SourceId('zm'),
            genres: const ['Action'],
          ),
      ],
    ),
  ];

  test('kontrol box Map sah tidak throw', () async {
    await setup(() => Hive.openBox<Map>(MyListStore.boxName));
    expect(
      becauseYouPicks(sections: sections('map'), kind: ZKind.anime),
      isA<List>(),
    );
  });

  test('box Object? tidak throw di fingerprint', () async {
    await setup(() => Hive.openBox<Object?>(MyListStore.boxName));
    expect(
      becauseYouPicks(sections: sections('objq'), kind: ZKind.anime),
      isA<List>(),
    );
  });

  test('box Object tidak throw di fingerprint', () async {
    await setup(() => Hive.openBox<Object>(MyListStore.boxName));
    expect(
      becauseYouPicks(sections: sections('obj'), kind: ZKind.anime),
      isA<List>(),
    );
  });

  test('box asing String inert dan utuh tanpa reopen', () async {
    await setup(() async {
      final box = await Hive.openBox<String>(MyListStore.boxName);
      await box.put('asing', 'tetap');
    });
    expect(
      becauseYouPicks(sections: sections('asing'), kind: ZKind.anime),
      isA<List>(),
    );
    expect(Hive.box<String>(MyListStore.boxName).get('asing'), 'tetap');
    expect(Hive.box<String>(MyListStore.boxName).length, 1);
  });
}
