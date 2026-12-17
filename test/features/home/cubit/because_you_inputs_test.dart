import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/because_you_prefs.dart';
import 'package:hutatsu/features/home/cubit/because_you_inputs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(
  String title, {
  List<String> genres = const ['Action'],
  bool isAdult = false,
  int? malId,
}) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
  genres: genres,
  isAdult: isAdult,
  malId: malId == null ? null : MalId(malId),
);

List<HomeSection> _sections(List<MediaItem> items) => [
  HomeSection(title: 'Trending', items: items),
];

List<MediaItem> _candidates() => [
  for (var i = 0; i < 6; i++) _item('Cand $i'),
];

void main() {
  late Directory dir;
  late MyListStore myList;
  late ListStatusStore status;
  late ViewerProfileStore profiles;
  late PlaybackPrefs prefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('because_you_inputs');
    Hive.init(dir.path);
    await HomeRowsPrefs.init();
    await Hive.openBox<Map>(MyListStore.boxName);
    await Hive.openBox(ListStatusStore.boxName);
    await Hive.openBox(PlaybackPrefs.boxName);
    await Hive.openBox<Map>(WatchHistory.boxName);
    await Hive.openBox<Map>(ReadHistory.boxName);
    await Hive.openBox<Map>(ActivityLedger.boxName);
    await Hive.openBox(ViewerProfileStore.boxName);
    await sl.reset();
    myList = MyListStore(SupabaseService(), () => null);
    status = ListStatusStore();
    profiles = ViewerProfileStore();
    prefs = PlaybackPrefs();
    sl.registerSingleton<MyListStore>(myList);
    sl.registerSingleton<ListStatusStore>(status);
    sl.registerSingleton<ViewerProfileStore>(profiles);
    sl.registerSingleton<PlaybackPrefs>(prefs);
    sl.registerSingleton<ActivityLedger>(ActivityLedger());
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  // MyListStore.add requires a signed-in account; the box shape is
  // what all() reads, so write it directly and bump the revision
  // the way a real add would.
  Future<void> addToLibrary(MediaItem item) async {
    await Hive.box<Map>(MyListStore.boxName)
        .put(hiveKey('${item.sourceId}::${item.id}'), item.toJson());
    myList.revision.value++;
  }

  Future<void> seedCompleted() async {
    final seed = _item('Seed');
    await addToLibrary(seed);
    await status.setStatus(seed, WatchStatus.completed);
  }

  test('cold profile: no seeds, row absent', () {
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('completed library title seeds picks with its reason', () async {
    await seedCompleted();
    final picks = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.every((p) => p.reason.seedTitle == 'Seed'), isTrue);
  });

  test('planning/dropped/status-less library titles do not seed', () async {
    for (final s in [WatchStatus.planning, WatchStatus.dropped]) {
      final item = _item('Seed${s.name}');
      await addToLibrary(item);
      await status.setStatus(item, s);
    }
    await addToLibrary(_item('NoStatus'));
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('library and tracker titles are excluded from candidates', () async {
    await seedCompleted();
    final inLibrary = _item('Cand 0');
    await addToLibrary(inLibrary);
    await status.setStatus(inLibrary, WatchStatus.planning);
    final picks = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
      trackerLibrary: [
        TrackerListItem(
          item: _item('Cand 1', malId: 42),
          status: WatchStatus.watching,
          progress: 3,
        ),
        TrackerListItem(
          item: _item('Twin', malId: 43),
          status: WatchStatus.completed,
        ),
      ],
    );
    final titles = [for (final p in picks) p.item.title];
    expect(titles, isNot(contains('Cand 0')));
    expect(titles, isNot(contains('Cand 1')));
    expect(titles, hasLength(4));
  });

  test('ledger completed title seeds; ledger title is excluded', () async {
    final box = Hive.box<Map>(ActivityLedger.boxName);
    await box.put(
      'ledger-1',
      const LedgerEntry(
        profileId: 'default',
        localDate: '2026-12-01',
        kind: StatsKind.watch,
        sourceId: 'zm',
        showId: 'LedgerSeed',
        title: 'LedgerSeed',
        genres: ['Action'],
        format: 'anime',
        completed: true,
      ).toMap(),
    );
    final picks = becauseYouPicks(
      sections: _sections([..._candidates(), _item('LedgerSeed')]),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.every((p) => p.reason.seedTitle == 'LedgerSeed'), isTrue);
    expect(picks.any((p) => p.item.title == 'LedgerSeed'), isFalse);
  });

  test('incognito hides the row outright', () async {
    await seedCompleted();
    IncognitoMode.notifier.value = true;
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
    IncognitoMode.notifier.value = false;
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      hasLength(6),
    );
  });

  test('per-profile opt-out hides the row', () async {
    await seedCompleted();
    await BecauseYouPrefs.setEnabledFor(kDefaultProfileId, false);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('kids profile drops adult picks even with adult metadata on',
      () async {
    await seedCompleted();
    await prefs.setAdultMetadata(true);
    final candidates = [
      _item('AdultPick', isAdult: true),
      ..._candidates(),
    ];
    final adultPicks = becauseYouPicks(
      sections: _sections(candidates),
      kind: ZKind.anime,
    );
    expect(adultPicks.any((p) => p.item.title == 'AdultPick'), isTrue);

    profiles.active.value = const ViewerProfile(
      id: EntityId('kids-1'),
      name: 'Kids',
      isKids: true,
    );
    // The kids profile has its own (empty) library bucket in
    // production; here the seed store still answers for default, so
    // this pins the gate itself: adult picks must vanish.
    final kidsPicks = becauseYouPicks(
      sections: _sections(candidates),
      kind: ZKind.anime,
    );
    expect(kidsPicks.any((p) => p.item.title == 'AdultPick'), isFalse);
  });

  test('adult metadata off drops adult picks for a non-kids profile',
      () async {
    await seedCompleted();
    final picks = becauseYouPicks(
      sections: _sections([_item('AdultPick', isAdult: true), ..._candidates()]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'AdultPick'), isFalse);
    expect(picks, hasLength(6));
  });

  test('kind scoping: anime seeds do not suggest in the movie pool',
      () async {
    await seedCompleted();
    final movieCandidates = [
      for (var i = 0; i < 6; i++)
        MediaItem(
          id: EntityId('Movie $i'),
          title: 'Movie $i',
          url: WebUrl('zm://movie/$i'),
          type: ProviderType.movie,
          sourceId: SourceId('zm'),
          genres: const ['Action'],
        ),
    ];
    expect(
      becauseYouPicks(sections: _sections(movieCandidates), kind: ZKind.movie),
      isEmpty,
    );
  });
}
