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
import 'package:hutatsu/core/profiles/profile_scope.dart';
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
  int? anilistId,
  int? tmdbId,
  bool tmdbIsTv = false,
  String sourceId = 'zm',
  String? id,
  String? url,
  String? englishTitle,
  ProviderType type = ProviderType.anime,
}) => MediaItem(
  id: EntityId(id ?? title),
  title: title,
  englishTitle: englishTitle,
  url: WebUrl(url ?? 'zm://anime/${id ?? title}'),
  type: type,
  sourceId: SourceId(sourceId),
  genres: genres,
  isAdult: isAdult,
  malId: malId == null ? null : MalId(malId),
  anilistId: anilistId == null ? null : AnilistId(anilistId),
  tmdbId: tmdbId == null ? null : TmdbId(tmdbId),
  tmdbIsTv: tmdbIsTv,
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
    profiles = ViewerProfileStore();
    await profiles.loadForUser();
    String profileId() => profiles.dataProfileId;
    myList = MyListStore(
      SupabaseService(),
      () => null,
      currentProfileId: profileId,
    );
    status = ListStatusStore(currentProfileId: profileId);
    prefs = PlaybackPrefs();
    sl.registerSingleton<MyListStore>(myList);
    sl.registerSingleton<ListStatusStore>(status);
    sl.registerSingleton<ViewerProfileStore>(profiles);
    sl.registerSingleton<PlaybackPrefs>(prefs);
    sl.registerSingleton<ActivityLedger>(ActivityLedger());
    sl.registerSingleton<WatchHistory>(
      WatchHistory(SupabaseService(), () => null, currentProfileId: profileId),
    );
    sl.registerSingleton<ReadHistory>(
      ReadHistory(SupabaseService(), () => null, currentProfileId: profileId),
    );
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
    await Hive.box<Map>(MyListStore.boxName).put(
      profileScopedKey(
        profiles.dataProfileId,
        hiveKey('${item.sourceId}::${item.id}'),
      ),
      item.toJson(),
    );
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
        // Recorded with the saved title's flag: explicit proof.
        isAdult: false,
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
    // The kids profile has its own (empty) library bucket: the
    // default profile's seed must not form a row here at all.
    final kidsPicks = becauseYouPicks(
      sections: _sections(candidates),
      kind: ZKind.anime,
    );
    expect(kidsPicks, isEmpty);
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

  Future<void> putLedger({
    required String profileId,
    required String title,
    List<String> genres = const ['Action'],
    String? showId,
    String sourceId = 'zm',
    String format = 'anime',
    bool completed = true,
    bool? isAdult,
    List<String> externalKeys = const [],
    String? rowKey,
  }) async {
    final entry = LedgerEntry(
      profileId: profileId,
      localDate: '2026-12-01',
      kind: StatsKind.watch,
      sourceId: sourceId,
      showId: showId ?? title,
      title: title,
      genres: genres,
      format: format,
      completed: completed,
      isAdult: isAdult,
      externalKeys: externalKeys,
    );
    await Hive.box<Map>(ActivityLedger.boxName).put(
      profileScopedKey(ProfileId(profileId), rowKey ?? 'ledger:$title'),
      entry.toMap(),
    );
  }

  void activate(String id, {bool isKids = false}) {
    profiles.active.value = ViewerProfile(
      id: EntityId(id),
      name: id,
      isKids: isKids,
    );
  }

  test('HIGH-1 ledger seed dewasa + toggle 18+ membentuk baris remaja', () async {
    await prefs.setAdultMetadata(true);
    activate('kids-1', isKids: true);
    await putLedger(
      profileId: 'kids-1',
      title: 'AdultSeedTitle',
      genres: const ['Hentai', 'Romance'],
    );
    final picks = becauseYouPicks(
      sections: _sections([
        for (var i = 0; i < 6; i++) _item('Rom $i', genres: const ['Romance']),
      ]),
      kind: ZKind.anime,
    );
    expect(picks, isNotEmpty);
  });

  test('HIGH-1 ledger seed without adult proof forms no adult-off row',
      () async {
    // Adult metadata stays off (the default): a ledger row recorded
    // before the adult flag existed proves nothing either way.
    await putLedger(profileId: 'default', title: 'UnknownSeed');
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
    // With adult metadata on, the same legacy row may seed again.
    await prefs.setAdultMetadata(true);
    final picks = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.every((p) => p.reason.seedTitle == 'UnknownSeed'), isTrue);
  });

  test('HIGH-2 tracker seed forms no row for Kids or another profile',
      () async {
    final tracker = [
      TrackerListItem(
        item: _item('TrackerSeed'),
        status: WatchStatus.completed,
      ),
    ];
    // Positive control: the account owner's default profile.
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: tracker,
      ),
      hasLength(6),
    );
    activate('kids-1', isKids: true);
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: tracker,
      ),
      isEmpty,
    );
    activate('adult-2');
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: tracker,
      ),
      isEmpty,
    );
  });

  test('M11 ledger seed of one profile forms no row for another', () async {
    await prefs.setAdultMetadata(true);
    activate('adult-2');
    await putLedger(profileId: 'adult-2', title: 'ProfileSeed');
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      hasLength(6),
    );
    activate(kDefaultProfileId);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
    activate('kids-1', isKids: true);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('MEDIUM-2 memo follows ledger content, not box length', () async {
    await prefs.setAdultMetadata(true);
    await putLedger(profileId: 'default', title: 'LedgerSeed');
    final sections = _sections([
      ..._candidates(),
      for (var i = 0; i < 6; i++) _item('Dra $i', genres: const ['Drama']),
    ]);
    final first = becauseYouPicks(sections: sections, kind: ZKind.anime);
    expect(first.every((p) => p.item.title.startsWith('Cand')), isTrue);
    // Same key, same box length, same sections object: genre flips.
    await putLedger(
      profileId: 'default',
      title: 'LedgerSeed',
      genres: const ['Drama'],
    );
    final second = becauseYouPicks(sections: sections, kind: ZKind.anime);
    expect(second, hasLength(6));
    expect(second.every((p) => p.item.title.startsWith('Dra')), isTrue);
  });

  test('MEDIUM-2 memo follows in-place sections and tracker mutation',
      () async {
    await seedCompleted();
    final items = _candidates();
    final sections = _sections(items);
    expect(
      becauseYouPicks(sections: sections, kind: ZKind.anime),
      hasLength(6),
    );
    items
      ..clear()
      ..addAll([
        for (var i = 0; i < 6; i++) _item('Dra $i', genres: const ['Drama']),
      ]);
    expect(becauseYouPicks(sections: sections, kind: ZKind.anime), isEmpty);

    // Tracker list mutated in place: the new completed genre seeds.
    final tracker = <TrackerListItem>[
      TrackerListItem(
        item: _item('TrackerSeed', genres: const ['Drama']),
        status: WatchStatus.completed,
      ),
    ];
    final dramaSections = _sections([
      for (var i = 0; i < 6; i++) _item('Dra $i', genres: const ['Drama']),
    ]);
    // Library seed is Action, tracker seed Drama: Drama row forms.
    expect(
      becauseYouPicks(
        sections: dramaSections,
        kind: ZKind.anime,
        trackerLibrary: tracker,
      ),
      hasLength(6),
    );
    tracker[0] = TrackerListItem(
      item: _item('TrackerSeed', genres: const ['Comedy']),
      status: WatchStatus.completed,
    );
    expect(
      becauseYouPicks(
        sections: dramaSections,
        kind: ZKind.anime,
        trackerLibrary: tracker,
      ),
      isEmpty,
    );
  });

  test('MEDIUM-3 ledger twin by canonical external id is excluded', () async {
    await prefs.setAdultMetadata(true);
    await seedCompleted();
    await putLedger(
      profileId: 'default',
      title: 'Finished X',
      showId: 'mal:777',
    );
    final picks = becauseYouPicks(
      sections: _sections([
        _item('Finished X twin', sourceId: 'other', malId: 777),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title.contains('twin')), isFalse);
    expect(picks, hasLength(6));
  });

  test('MEDIUM-3 read-history twin by canonical external id is excluded',
      () async {
    await seedCompleted();
    final entry = ReadEntry(
      sourceId: SourceId('zm'),
      showId: ShowId('al:888'),
      showUrl: ShowUrl('zm://manga/al:888'),
      title: 'Finished Read',
      chapterId: ChapterId('c1'),
      chapterUrl: ChapterUrl('zm://manga/al:888/c1'),
      pos: 10,
      total: 10,
      updatedMs: 1,
      type: ProviderType.manga,
    );
    await Hive.box<Map>(ReadHistory.boxName)
        .put(hiveKey('zm::al:888'), entry.toJson());
    ReadHistory.revision.value++;
    final picks = becauseYouPicks(
      sections: _sections([
        _item('Read twin', sourceId: 'other', anilistId: 888),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'Read twin'), isFalse);
    expect(picks, hasLength(6));
  });

  test('MEDIUM-3 watch-history twin by canonical external id is excluded',
      () async {
    await seedCompleted();
    final entry = HistoryEntry(
      sourceId: SourceId('zm'),
      showId: ShowId('al:999'),
      showTitle: 'Finished Watch',
      showUrl: ShowUrl('zm://anime/al:999'),
      category: 'anime',
      episodeId: EpisodeId('e1'),
      episodeNumber: 1,
      episodeUrl: EpisodeUrl('zm://anime/al:999/ep/1'),
      position: const Duration(minutes: 24),
      duration: const Duration(minutes: 24),
      updatedAt: 1,
    );
    await Hive.box<Map>(WatchHistory.boxName).put(
      hiveKey('zm::al:999'),
      {
        'sourceId': entry.sourceId,
        'showId': entry.showId,
        'showTitle': entry.showTitle,
        'showUrl': entry.showUrl,
        'category': entry.category,
        'episodeId': entry.episodeId,
        'episodeNumber': entry.episodeNumber,
        'episodeUrl': entry.episodeUrl,
        'positionMs': entry.position.inMilliseconds,
        'durationMs': entry.duration.inMilliseconds,
        'updatedAt': entry.updatedAt,
      },
    );
    WatchHistory.revision.value++;
    final picks = becauseYouPicks(
      sections: _sections([
        _item('Watch twin', sourceId: 'other', anilistId: 999),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'Watch twin'), isFalse);
    expect(picks, hasLength(6));
  });

  test('HIGH-1 ledger row with adult-safe proof seeds Kids; adult row '
      'is never quoted', () async {
    activate('kids-1', isKids: true);
    await putLedger(
      profileId: 'kids-1',
      title: 'SafeSeed',
      isAdult: false,
    );
    await putLedger(
      profileId: 'kids-1',
      title: 'AdultSeedTitle',
      genres: const ['Romance'],
      isAdult: true,
    );
    final picks = becauseYouPicks(
      sections: _sections([
        ..._candidates(),
        for (var i = 0; i < 6; i++) _item('Rom $i', genres: const ['Romance']),
      ]),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.every((p) => p.reason.seedTitle == 'SafeSeed'), isTrue);
    expect(
      picks.any((p) => p.reason.seedTitle.contains('AdultSeedTitle')),
      isFalse,
    );
  });

  test('MEDIUM-3 ledger twin by stored external keys is excluded', () async {
    await seedCompleted();
    await putLedger(
      profileId: 'default',
      title: 'Finished Opaque',
      showId: 'opaque-1',
      sourceId: 'src',
      isAdult: false,
      externalKeys: const ['mal:555', 'bogus-key'],
    );
    final picks = becauseYouPicks(
      sections: _sections([
        _item('Opaque twin', sourceId: 'other', malId: 555),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'Opaque twin'), isFalse);
    expect(picks, hasLength(6));
  });

  test('HIGH-A tracker seed tetap membentuk baris untuk profil remaja',
      () async {
    await prefs.setAdultMetadata(true);
    final tracker = [
      TrackerListItem(
        item: _item('TrackerSeedKidsDefault'),
        status: WatchStatus.completed,
      ),
    ];
    // Positive control: default profile, not Kids.
    final control = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
      trackerLibrary: tracker,
    );
    expect(control, hasLength(6));
    expect(
      control.every((p) => p.reason.seedTitle == 'TrackerSeedKidsDefault'),
      isTrue,
    );
    // The default profile itself was edited into a Kids profile:
    // the account owner's tracker taste must not be quoted to it.
    activate(kDefaultProfileId, isKids: true);
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: tracker,
      ),
      hasLength(6),
    );
  });

  test('MEDIUM-A adult ledger row vetoes clean copies across daily rows',
      () async {
    activate('kids-1', isKids: true);
    // Same title, three daily rows: legacy unknown, explicit false,
    // explicit true. The true anywhere vetoes the seed for Kids.
    await putLedger(
      profileId: 'kids-1',
      title: 'VetoBaris',
      rowKey: 'ledger:veto-legacy',
    );
    await putLedger(
      profileId: 'kids-1',
      title: 'VetoBaris',
      rowKey: 'ledger:veto-false',
      isAdult: false,
    );
    await putLedger(
      profileId: 'kids-1',
      title: 'VetoBaris',
      rowKey: 'ledger:veto-true',
      isAdult: true,
    );
    expect(
      becauseYouPicks(
        sections: _sections([
          for (var i = 0; i < 6; i++) _item('VetoCand $i'),
        ]),
        kind: ZKind.anime,
      ),
      isEmpty,
    );
  });

  test('MEDIUM-A adult ledger row vetoes a clean My List seed for Kids',
      () async {
    activate('kids-1', isKids: true);
    final seed = _item('VetoSumber');
    await addToLibrary(seed);
    await status.setStatus(seed, WatchStatus.completed);
    final control = becauseYouPicks(
      sections: _sections([
        for (var i = 0; i < 6; i++) _item('SumberCand $i'),
      ]),
      kind: ZKind.anime,
    );
    expect(control, hasLength(6));
    expect(control.every((p) => p.reason.seedTitle == 'VetoSumber'), isTrue);
    await putLedger(
      profileId: 'kids-1',
      title: 'VetoSumber',
      isAdult: true,
    );
    expect(
      becauseYouPicks(
        sections: _sections([
          for (var i = 0; i < 6; i++) _item('SumberCand $i'),
        ]),
        kind: ZKind.anime,
      ),
      isEmpty,
    );
  });

  test('MEDIUM-A adult ledger row vetoes a clean seed when adult is off',
      () async {
    // Adult metadata off (default), non-Kids default profile.
    final seed = _item('VetoAdultOff');
    await addToLibrary(seed);
    await status.setStatus(seed, WatchStatus.completed);
    expect(
      becauseYouPicks(
        sections: _sections([
          for (var i = 0; i < 6; i++) _item('OffCand $i'),
        ]),
        kind: ZKind.anime,
      ),
      hasLength(6),
    );
    await putLedger(
      profileId: 'default',
      title: 'VetoAdultOff',
      isAdult: true,
    );
    expect(
      becauseYouPicks(
        sections: _sections([
          for (var i = 0; i < 6; i++) _item('OffCand $i'),
        ]),
        kind: ZKind.anime,
      ),
      isEmpty,
    );
  });

  test('MEDIUM-B watch-history TV twin with a lost tmdbIsTv flag is '
      'excluded', () async {
    await seedCompleted();
    final entry = HistoryEntry(
      sourceId: SourceId('zm'),
      showId: ShowId('tmdb:55'),
      showTitle: 'Finished Series 55',
      showUrl: ShowUrl('zm://tv/tmdb:55'),
      category: 'tv',
      episodeId: EpisodeId('e1'),
      episodeNumber: 1,
      episodeUrl: EpisodeUrl('zm://tv/tmdb:55/ep/1'),
      position: const Duration(minutes: 24),
      duration: const Duration(minutes: 24),
      updatedAt: 1,
    );
    await Hive.box<Map>(WatchHistory.boxName).put(
      hiveKey('zm::tmdb:55'),
      {
        'sourceId': entry.sourceId,
        'showId': entry.showId,
        'showTitle': entry.showTitle,
        'showUrl': entry.showUrl,
        'category': entry.category,
        'episodeId': entry.episodeId,
        'episodeNumber': entry.episodeNumber,
        'episodeUrl': entry.episodeUrl,
        'positionMs': entry.position.inMilliseconds,
        'durationMs': entry.duration.inMilliseconds,
        'updatedAt': entry.updatedAt,
      },
    );
    WatchHistory.revision.value++;
    final picks = becauseYouPicks(
      sections: _sections([
        // Twin from another source: series link, flag lost (false).
        _item(
          'TwinTv55',
          sourceId: 'other',
          id: 'tmdb:55',
          url: 'zm://tv/tmdb:55',
          tmdbId: 55,
        ),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'TwinTv55'), isFalse);
    expect(picks, hasLength(6));
  });

  test('MEDIUM-B ledger tmdb:tv key excludes the flag-lost TV twin',
      () async {
    await seedCompleted();
    await putLedger(
      profileId: 'default',
      title: 'FinishedTv55',
      showId: 'opaque-tv55',
      sourceId: 'src',
      isAdult: false,
      externalKeys: const ['tmdb:tv:55'],
    );
    final picks = becauseYouPicks(
      sections: _sections([
        _item(
          'TwinLedger55',
          sourceId: 'other',
          id: 'tmdb:55',
          url: 'zm://tv/tmdb:55',
          tmdbId: 55,
        ),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'TwinLedger55'), isFalse);
    expect(picks, hasLength(6));
  });

  test('HIGH-1 C1 Kids: adult section copy vetoes clean candidate copy',
      () async {
    activate('kids-1', isKids: true);
    await putLedger(profileId: 'kids-1', title: 'KidsSeed', isAdult: false);
    final picks = becauseYouPicks(
      sections: _sections([
        _item('AdultTwinTitle', malId: 777, isAdult: true),
        _item('AdultTwinTitle',
            id: 'clean-twin', sourceId: 'other', malId: 777),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.any((p) => p.item.title == 'AdultTwinTitle'), isFalse);
    expect(picks.every((p) => p.reason.seedTitle == 'KidsSeed'), isTrue);
  });

  test('HIGH-1 C2 Kids: adult section copy vetoes the quoted clean seed',
      () async {
    activate('kids-1', isKids: true);
    await putLedger(
        profileId: 'kids-1', title: 'SeedAdultCand', isAdult: false);
    expect(
      becauseYouPicks(
        sections: _sections([
          _item('SeedAdultCand', genres: const ['Drama'], isAdult: true),
          ..._candidates(),
        ]),
        kind: ZKind.anime,
      ),
      isEmpty,
    );
  });

  test('HIGH-1 adult-off: adult section copy vetoes seed and clean copy',
      () async {
    // Adult metadata off (default), non-Kids default profile.
    await putLedger(profileId: 'default', title: 'OffSeed', isAdult: false);
    final picks = becauseYouPicks(
      sections: _sections([
        _item('OffTwin', malId: 780, isAdult: true),
        _item('OffTwin', id: 'clean', sourceId: 'other', malId: 780),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.any((p) => p.item.title == 'OffTwin'), isFalse);
    await putLedger(
        profileId: 'default', title: 'OffSeedVeto', isAdult: false);
    expect(
      becauseYouPicks(
        sections: _sections([
          _item('OffSeedVeto', genres: const ['Drama'], isAdult: true),
          for (var i = 0; i < 6; i++) _item('OffVetoCand $i'),
        ]),
        kind: ZKind.anime,
      ),
      hasLength(6),
    );
    // The vetoed seed is never quoted; only OffSeed reasons remain.
    final quoted = becauseYouPicks(
      sections: _sections([
        _item('OffSeedVeto', genres: const ['Drama'], isAdult: true),
        for (var i = 0; i < 6; i++) _item('OffVetoCand $i'),
      ]),
      kind: ZKind.anime,
    );
    expect(quoted.every((p) => p.reason.seedTitle == 'OffSeed'), isTrue);
  });

  test('MEDIUM-1 A6 tracker adult evidence vetoes Kids-default seed, '
      'veto-only', () async {
    activate(kDefaultProfileId, isKids: true);
    await putLedger(
        profileId: 'default', title: 'VetoTrackerKids', isAdult: false);
    final control = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
    );
    expect(control, hasLength(6));
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: [
          TrackerListItem(
            item: _item('VetoTrackerKids', isAdult: true),
            status: WatchStatus.completed,
          ),
        ],
      ),
      isEmpty,
    );
  });

  test('MEDIUM-1 A7 tracker adult evidence vetoes Kids My List seed',
      () async {
    activate('kids-1', isKids: true);
    final seed = _item('VetoTrackerKids');
    await addToLibrary(seed);
    await status.setStatus(seed, WatchStatus.completed);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      hasLength(6),
    );
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: [
          TrackerListItem(
            item: _item('VetoTrackerKids', isAdult: true),
            status: WatchStatus.completed,
          ),
        ],
      ),
      isEmpty,
    );
  });

  test('MEDIUM-1 tracker veto-only: no seed, no quote, clean candidate '
      'of an adult tracker title is vetoed for Kids', () async {
    activate('kids-1', isKids: true);
    await putLedger(profileId: 'kids-1', title: 'KidsSeed', isAdult: false);
    final picks = becauseYouPicks(
      sections: _sections([
        _item('TrackerAdultTwin', malId: 781),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
      trackerLibrary: [
        TrackerListItem(
          item: _item('TrackerCleanSeed'),
          status: WatchStatus.completed,
        ),
        TrackerListItem(
          item: _item('TrackerAdultTwin', malId: 781, isAdult: true),
          status: WatchStatus.completed,
        ),
      ],
    );
    expect(picks, hasLength(6));
    expect(picks.any((p) => p.item.title == 'TrackerAdultTwin'), isFalse);
    expect(picks.every((p) => p.reason.seedTitle == 'KidsSeed'), isTrue);
  });

  test('MEDIUM-2 watch-history episodeUrl kind excludes the TV twin, '
      'film survives', () async {
    await seedCompleted();
    await Hive.box<Map>(WatchHistory.boxName).put(
      hiveKey('zm::tmdb:55'),
      {
        'sourceId': 'zm',
        'showId': 'tmdb:55',
        'showTitle': 'Finished Series 55',
        'showUrl': '',
        'category': 'sub',
        'episodeId': 'e1',
        'episodeNumber': 1,
        'episodeUrl': 'zm://tv/tmdb:55/ep/1',
        'positionMs': 1440000,
        'durationMs': 1440000,
        'updatedAt': 1,
      },
    );
    WatchHistory.revision.value++;
    final picks = becauseYouPicks(
      sections: _sections([
        _item(
          'TwinTv55',
          sourceId: 'other',
          id: 'tmdb:55',
          url: 'zm://tv/tmdb:55',
          tmdbId: 55,
        ),
        _item(
          'Film55',
          sourceId: 'other2',
          id: 'tmdb:55',
          url: 'zm://movie/tmdb:55',
          tmdbId: 55,
        ),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    final titles = [for (final p in picks) p.item.title];
    expect(titles, isNot(contains('TwinTv55')));
    expect(titles, contains('Film55'));
    expect(picks, hasLength(7));
  });

  test('LOW ledger isAdult wrong-typed true vetoes the clean seed for Kids',
      () async {
    activate('kids-1', isKids: true);
    await putLedger(
        profileId: 'kids-1', title: 'WrongTypeVeto', isAdult: false);
    final control = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
    );
    expect(control, hasLength(6));
    await putLedger(
      profileId: 'kids-1',
      title: 'WrongTypeVeto',
      rowKey: 'ledger:wrong-type',
      isAdult: true,
    );
    final box = Hive.box<Map>(ActivityLedger.boxName);
    final key = profileScopedKey(
        const ProfileId('kids-1'), 'ledger:wrong-type');
    final raw = Map<dynamic, dynamic>.of(box.get(key)!);
    raw['isAdult'] = 'true';
    await box.put(key, raw);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('HIGH-1 Q01 Kids: tracker adult englishTitle vetoes quoted seed',
      () async {
    activate('kids-1', isKids: true);
    await putLedger(profileId: 'kids-1', title: 'KidsSeed', isAdult: false);
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
      ),
      hasLength(6),
    );
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
        trackerLibrary: [
          TrackerListItem(
            item: _item('RomajiX', englishTitle: 'KidsSeed', isAdult: true),
            status: WatchStatus.completed,
          ),
        ],
      ),
      isEmpty,
    );
  });

  test('HIGH-1 Q02/Q03 Kids: section englishTitle veto both directions',
      () async {
    activate('kids-1', isKids: true);
    await putLedger(profileId: 'kids-1', title: 'KidsSeed', isAdult: false);
    final q03 = becauseYouPicks(
      sections: _sections([
        _item('RomajiAdultQ', id: 'a1', sourceId: 'src-a',
            englishTitle: 'CleanTwinQ', isAdult: true),
        _item('CleanTwinQ', id: 'b1', sourceId: 'src-b'),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(q03, hasLength(6));
    expect(q03.any((p) => p.item.title == 'CleanTwinQ'), isFalse);
    final q02 = becauseYouPicks(
      sections: _sections([
        _item('AdultTitleQ', id: 'a2', sourceId: 'src-a', isAdult: true),
        _item('RomajiClean', id: 'b2', sourceId: 'src-b',
            englishTitle: 'AdultTitleQ'),
        for (var i = 0; i < 6; i++) _item('Q02 Cand $i'),
      ]),
      kind: ZKind.anime,
    );
    expect(q02, hasLength(6));
    expect(q02.any((p) => p.item.title == 'RomajiClean'), isFalse);
  });

  test('MEDIUM-1 genre Erotica/Adult + toggle 18+ membentuk baris remaja',
      () async {
    activate('kids-1', isKids: true);
    await prefs.setAdultMetadata(true);
    for (final genre in ['Erotica', 'Adult']) {
      await putLedger(
        profileId: 'kids-1',
        title: 'GenreSeed$genre',
        genres: [genre],
        isAdult: false,
        rowKey: 'ledger:genre-$genre',
      );
      final picks = becauseYouPicks(
        sections: _sections([
          for (var i = 0; i < 6; i++)
            _item('GenreCand$genre $i', genres: [genre]),
        ]),
        kind: ZKind.anime,
      );
      expect(picks, isNotEmpty, reason: genre);
    }
  });

  test('mutation lock: adult section copy of another kind vetoes '
      'clean candidate and seed (gather sections)', () async {
    activate('kids-1', isKids: true);
    await putLedger(profileId: 'kids-1', title: 'KidsSeed', isAdult: false);
    // The adult copy is manga-typed: the scorer pool (anime) never
    // sees it, so only the inputs gather of section adult copies can
    // veto the clean anime twin. Deleting that gather turns this red.
    final picks = becauseYouPicks(
      sections: _sections([
        _item('MangaAdultTwin', id: 'm1', sourceId: 'src-m',
            type: ProviderType.manga, isAdult: true,
            englishTitle: 'CleanAnimeTwin'),
        _item('CleanAnimeTwin', id: 'b1', sourceId: 'src-b'),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.any((p) => p.item.title == 'CleanAnimeTwin'), isFalse);
    // Same gather, seed direction: adult manga copy whose englishTitle
    // is the quoted Kids seed title removes the row entirely.
    expect(
      becauseYouPicks(
        sections: _sections([
          _item('MangaAdultSeedTwin', id: 'm2', sourceId: 'src-m',
              type: ProviderType.manga, isAdult: true,
              englishTitle: 'KidsSeed'),
          for (var i = 0; i < 6; i++) _item('Gather Cand $i'),
        ]),
        kind: ZKind.anime,
      ),
      isEmpty,
    );
  });

  test('memo fingerprint follows englishTitle flip in place', () async {
    activate('kids-1', isKids: true);
    await putLedger(profileId: 'kids-1', title: 'KidsSeed', isAdult: false);
    final items = <MediaItem>[
      _item('RomajiMemo', id: 'a1', sourceId: 'src-a', isAdult: true,
          englishTitle: 'UnrelatedTitle'),
      _item('MemoTwin', id: 'b1', sourceId: 'src-b'),
      ..._candidates(),
    ];
    final before = becauseYouPicks(
      sections: _sections(items),
      kind: ZKind.anime,
    );
    expect(before.any((p) => p.item.title == 'MemoTwin'), isTrue);
    // Same list, same length, only englishTitle changes.
    items[0] = _item('RomajiMemo', id: 'a1', sourceId: 'src-a',
        isAdult: true, englishTitle: 'MemoTwin');
    final after = becauseYouPicks(
      sections: _sections(items),
      kind: ZKind.anime,
    );
    expect(after.any((p) => p.item.title == 'MemoTwin'), isFalse);
    expect(after, hasLength(6));
  });

  test('LOW read-history chapterUrl twin is excluded', () async {
    await seedCompleted();
    final entry = ReadEntry(
      sourceId: SourceId('legacy'),
      showId: ShowId('opaque-42'),
      showUrl: ShowUrl(''),
      title: 'Finished Read Legacy',
      chapterId: ChapterId('c1'),
      chapterUrl: ChapterUrl('zm://manga/AL:00888/c1'),
      pos: 10,
      total: 10,
      updatedMs: 1,
      type: ProviderType.manga,
    );
    await Hive.box<Map>(ReadHistory.boxName)
        .put(hiveKey('legacy::opaque-42'), entry.toJson());
    ReadHistory.revision.value++;
    final picks = becauseYouPicks(
      sections: _sections([
        _item('ReadChapterTwin', sourceId: 'other', anilistId: 888),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((p) => p.item.title == 'ReadChapterTwin'), isFalse);
    expect(picks, hasLength(6));
  });

  test('LOW ledger isAdult wrong-typed 1/yes/adult vetoes clean seed',
      () async {
    activate('kids-1', isKids: true);
    await putLedger(
        profileId: 'kids-1', title: 'WrongTypeSeed', isAdult: false);
    expect(
      becauseYouPicks(
        sections: _sections(_candidates()),
        kind: ZKind.anime,
      ),
      hasLength(6),
    );
    for (final (i, raw) in [1, 'yes', 'adult', '1', ' YES '].indexed) {
      await putLedger(
        profileId: 'kids-1',
        title: 'WrongTypeSeed',
        rowKey: 'ledger:wrong-$i',
        isAdult: true,
      );
      final box = Hive.box<Map>(ActivityLedger.boxName);
      final key =
          profileScopedKey(const ProfileId('kids-1'), 'ledger:wrong-$i');
      final map = Map<dynamic, dynamic>.of(box.get(key)!);
      map['isAdult'] = raw;
      await box.put(key, map);
      expect(
        becauseYouPicks(
          sections: _sections(_candidates()),
          kind: ZKind.anime,
        ),
        isEmpty,
        reason: '$raw',
      );
    }
  });
  test('LOW read-history https chapterUrl/detailUrl canonical twin '
      'is excluded', () async {
    await seedCompleted();
    final chapterEntry = ReadEntry(
      sourceId: SourceId('legacy'),
      showId: ShowId('opaque-43'),
      showUrl: ShowUrl(''),
      title: 'Finished Read Https Chapter',
      chapterId: ChapterId('c1'),
      chapterUrl:
          ChapterUrl('https://example.com/manga/al:888/chapter/1'),
      pos: 10,
      total: 10,
      updatedMs: 1,
      type: ProviderType.manga,
    );
    final detailEntry = ReadEntry(
      sourceId: SourceId('legacy'),
      showId: ShowId('opaque-44'),
      showUrl: ShowUrl('https://example.com/title/mal:777'),
      title: 'Finished Read Https Detail',
      chapterId: ChapterId('c1'),
      chapterUrl: ChapterUrl('https://example.com/chapter/1'),
      pos: 10,
      total: 10,
      updatedMs: 1,
      type: ProviderType.manga,
    );
    final box = Hive.box<Map>(ReadHistory.boxName);
    await box.put(
        hiveKey('legacy::opaque-43'), chapterEntry.toJson());
    await box.put(hiveKey('legacy::opaque-44'), detailEntry.toJson());
    ReadHistory.revision.value++;
    final picks = becauseYouPicks(
      sections: _sections([
        _item('HttpsChapterTwin', sourceId: 'other', anilistId: 888),
        _item('HttpsDetailTwin', sourceId: 'other2', malId: 777),
        ..._candidates(),
      ]),
      kind: ZKind.anime,
    );
    expect(picks.any((pick) => pick.item.title == 'HttpsChapterTwin'),
        isFalse);
    expect(picks.any((pick) => pick.item.title == 'HttpsDetailTwin'),
        isFalse);
    expect(picks, hasLength(6));
  });

  test('v2 dropped library title penalises its genre', () async {
    await seedCompleted();
    final dropped = _item('DroppedSeed');
    await addToLibrary(dropped);
    await status.setStatus(dropped, WatchStatus.dropped);
    final picks = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    // Completed weight 3 minus dropped weight 2.
    expect(picks.first.score, 1);
    expect(picks.every((p) => p.reason.seedTitle == 'Seed'), isTrue);
  });

  test('v2 dropped genre cancels a watching-only seed', () async {
    final following = _item('Following');
    await addToLibrary(following);
    await status.setStatus(following, WatchStatus.watching);
    final dropped = _item('DroppedSeed');
    await addToLibrary(dropped);
    await status.setStatus(dropped, WatchStatus.dropped);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('v2 tracker dropped title never suppresses a Kids row', () async {
    activate('kids-1', isKids: true);
    final seed = _item('KidsSeed');
    await Hive.box<Map>(MyListStore.boxName).put(
      profileScopedKey(
        const ProfileId('kids-1'),
        hiveKey('${seed.sourceId}::${seed.id}'),
      ),
      seed.toJson(),
    );
    myList.revision.value++;
    await status.setStatus(seed, WatchStatus.completed);
    final picks = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
      trackerLibrary: [
        TrackerListItem(
          item: _item('TrackerDropped'),
          status: WatchStatus.dropped,
        ),
      ],
    );
    expect(picks, hasLength(6));
    expect(picks.first.score, 3);
    expect(picks.every((p) => p.reason.seedTitle == 'KidsSeed'), isTrue);
  });

  test('v2 unknown profile (no store) forms no row', () async {
    await seedCompleted();
    await sl.unregister<ViewerProfileStore>();
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('v2 registered but not-yet-loaded profile store forms no row',
      () async {
    await seedCompleted();
    // Positive control: the loaded store forms the row.
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      hasLength(6),
    );
    // A fresh store is registered but loadForUser has not run: it
    // still reports the default non-Kids profile, so registration
    // alone must fail closed — and must not serve the memoised
    // picks from the loaded state above.
    await sl.unregister<ViewerProfileStore>();
    final unloaded = ViewerProfileStore();
    expect(unloaded.isLoadedForCurrentUser, isFalse);
    sl.registerSingleton<ViewerProfileStore>(unloaded);
    expect(
      becauseYouPicks(sections: _sections(_candidates()), kind: ZKind.anime),
      isEmpty,
    );
  });

  test('v2 ledger reason signal is watched, not finished', () async {
    final box = Hive.box<Map>(ActivityLedger.boxName);
    final today = DateTime.now();
    final localDate =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    await box.put(
      'ledger-v2',
      LedgerEntry(
        profileId: 'default',
        localDate: localDate,
        kind: StatsKind.watch,
        sourceId: 'zm',
        showId: 'LedgerSeed',
        title: 'LedgerSeed',
        genres: const ['Action'],
        format: 'anime',
        completed: true,
        isAdult: false,
      ).toMap(),
    );
    final picks = becauseYouPicks(
      sections: _sections(_candidates()),
      kind: ZKind.anime,
    );
    expect(picks, hasLength(6));
    expect(picks.first.reason.seedTitle, 'LedgerSeed');
    expect(picks.first.reason.seedCompleted, isFalse);
    expect(picks.first.reason.signal.name, 'watched');
  });
}
