import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/personal/personal_setup.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/home_rows_composer.dart';
import 'package:hutatsu/features/onboarding/personal_setup_page.dart';

MediaItem _item(
  String id, {
  List<String> genres = const [],
  int? malId,
  String sourceId = 'zmode',
}) => MediaItem(
  id: EntityId(id),
  title: 'Title $id',
  url: WebUrl('https://x/$id'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: genres,
  malId: malId == null ? null : MalId(malId),
);

class _FakeRemote implements MyListRemote {
  final List<Map<String, dynamic>> rows = [];
  @override
  Future<void> upsert(Map<String, dynamic> row) async => rows.add(row);
  @override
  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ItemId itemId, {
    ProfileId? profileId,
  }) async {}
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeTracker extends ChangeNotifier implements Tracker {
  _FakeTracker({this.library = const []});

  List<TrackerListItem> library;
  bool connected = true;
  void Function()? onFetch;
  int connectCalls = 0;

  @override
  String get displayName => 'FakeList';
  @override
  bool get supportsReading => true;
  @override
  bool get isConnected => connected;
  @override
  String? get viewerName => connected ? 'me' : null;
  @override
  ImageUrl? get viewerAvatar => null;
  @override
  bool get autoSync => true;
  @override
  set autoSync(bool value) {}
  @override
  Future<bool> connect() async {
    connectCalls++;
    connected = true;
    notifyListeners();
    return true;
  }

  @override
  Future<void> disconnect() async {}
  @override
  Future<List<TrackerListItem>> fetchList() async {
    onFetch?.call();
    return library;
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory tmp;
  var owner = 'user1';
  var profile = kDefaultProfileId;
  var loaded = true;
  var incognito = false;
  var signedIn = true;

  PersonalSetupContext context() => PersonalSetupContext(
    identityOf: () =>
        PersonalIdentity(ownerKey: owner, profileId: profile),
    identityLoaded: () => loaded,
    incognitoOn: () => incognito,
    signedIn: () => signedIn,
  );

  setUp(() async {
    owner = 'user1';
    profile = kDefaultProfileId;
    loaded = true;
    incognito = false;
    signedIn = true;
    tmp = await Directory.systemTemp.createTemp('personal_setup');
    Hive.init(tmp.path);
    await Hive.openBox(PersonalSetupStore.boxName);
    await MyListStore.init();
    await ListStatusStore.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('normalizeGenrePicks', () {
    test('canonicalises, dedupes, drops unknown and adult, caps', () {
      final picks = normalizeGenrePicks(
        ['action', 'Action', 'Nope', 'Hentai', 'Comedy', 'Drama',
         'Fantasy', 'Horror', 'Mecha'],
        onboardingGenres(),
      );
      expect(picks, ['Action', 'Comedy', 'Drama', 'Fantasy', 'Horror']);
    });

    test('onboarding never offers the adult genre', () {
      expect(onboardingGenres(), isNot(contains('Hentai')));
      expect(onboardingGenres(), contains('Action'));
    });
  });

  group('PersonalSetupStore gate', () {
    test('saves and reads back for the same identity only', () async {
      final store = PersonalSetupStore(context());
      expect(await store.saveGenres(['Action', 'comedy']), isTrue);
      expect(store.genres, ['Action', 'Comedy']);
      expect(store.setupDone, isTrue);

      // Another account on the same phone, same profile id: no leak.
      owner = 'user2';
      expect(store.genres, isEmpty);
      expect(store.setupDone, isFalse);

      // Same account, another profile: no leak either.
      owner = 'user1';
      profile = const ProfileId('kid');
      expect(store.genres, isEmpty);
    });

    test('incognito blocks save and hides saved picks', () async {
      final store = PersonalSetupStore(context());
      await store.saveGenres(['Action']);
      incognito = true;
      expect(store.genres, isEmpty);
      expect(await store.saveGenres(['Comedy']), isFalse);
      incognito = false;
      expect(store.genres, ['Action']);
    });

    test('identity not loaded fails closed', () async {
      loaded = false;
      final store = PersonalSetupStore(context());
      expect(await store.saveGenres(['Action']), isFalse);
      expect(store.genres, isEmpty);
      expect(await store.markSkipped(), isFalse);
    });
  });

  group('TrackerImporter', () {
    late _FakeRemote remote;
    late MyListStore myList;
    late ListStatusStore statusStore;
    late TrackerImporter importer;

    setUp(() {
      remote = _FakeRemote();
      myList = MyListStore(SupabaseService(), () => 'user1', remote: remote);
      statusStore = ListStatusStore();
      importer = TrackerImporter(
        context: context(),
        myList: myList,
        statusStore: statusStore,
      );
    });

    TrackerListItem entry(
      String id, {
      WatchStatus status = WatchStatus.watching,
      bool isPrivate = false,
      int? malId,
      DateTime? updatedAt,
    }) => TrackerListItem(
      item: _item(id, malId: malId),
      status: status,
      isPrivate: isPrivate,
      updatedAt: updatedAt,
    );

    test('imports own list with status, skips private and listed',
        () async {
      await myList.add(_item('already', malId: 7));
      final tracker = _FakeTracker(library: [
        entry('new1', status: WatchStatus.planning),
        // Same show under a different local id: MAL id dedupes it.
        entry('other-id', malId: 7),
        entry('secret', isPrivate: true),
      ]);
      final s = await importer.importFrom(tracker);
      expect(s.added, 1);
      expect(s.alreadyListed, 1);
      expect(s.skippedPrivate, 1);
      expect(myList.contains(_item('new1')), isTrue);
      expect(myList.contains(_item('secret')), isFalse);
      expect(statusStore.statusOf(_item('new1')), WatchStatus.planning);
      // The pre-existing entry was not overwritten.
      expect(statusStore.statusOf(_item('already')), isNull);
    });

    test('empty read is reported as readEmpty, never proven empty',
        () async {
      final s = await importer.importFrom(_FakeTracker());
      expect(s.readEmpty, isTrue);
      expect(s.added, 0);
    });

    test('guest without Hutatsu account is blocked honestly', () async {
      signedIn = false;
      final s = await importer.importFrom(
        _FakeTracker(library: [entry('a')]),
      );
      expect(s.blocked, PersonalSetupBlock.needsAccount);
      expect(myList.all(), isEmpty);
    });

    test('incognito blocks import before any read lands', () async {
      incognito = true;
      final s = await importer.importFrom(
        _FakeTracker(library: [entry('a')]),
      );
      expect(s.blocked, PersonalSetupBlock.incognito);
      expect(myList.all(), isEmpty);
    });

    test('identity change during fetch stops before any add', () async {
      final tracker = _FakeTracker(library: [entry('a'), entry('b')]);
      tracker.onFetch = () => owner = 'someone-else';
      final s = await importer.importFrom(tracker);
      expect(s.stoppedMidway, isTrue);
      expect(s.added, 0);
      expect(myList.all(), isEmpty);
    });

    test('cap keeps newest and reports the remainder', () async {
      final tracker = _FakeTracker(library: [
        for (var i = 0; i < kMaxImportPerTracker + 5; i++)
          entry('t$i', updatedAt: DateTime(2026, 1, 1).add(Duration(days: i))),
      ]);
      final s = await importer.importFrom(tracker);
      expect(s.added, kMaxImportPerTracker);
      expect(s.overCap, 5);
      // Newest kept: the oldest five are the remainder.
      expect(myList.contains(_item('t0')), isFalse);
      expect(
        myList.contains(_item('t${kMaxImportPerTracker + 4}')),
        isTrue,
      );
    });
  });

  group('personalRailItems', () {
    test('scores by match count, dedupes, keeps catalogue order', () {
      final sections = [
        HomeSection(title: 'Trending', items: [
          _item('a', genres: ['Action']),
          _item('b', genres: ['Action', 'Comedy']),
          _item('c', genres: ['Drama']),
        ]),
        HomeSection(title: 'Popular', items: [
          _item('b', genres: ['Action', 'Comedy']),
          _item('d', genres: ['Comedy']),
        ]),
      ];
      final rail = personalRailItems(sections, ['Action', 'Comedy']);
      expect(rail.map((m) => m.id), ['b', 'a', 'd']);
    });

    test('no picks or no matches means no rail', () {
      final sections = [
        HomeSection(title: 'T', items: [_item('a', genres: ['Drama'])]),
      ];
      expect(personalRailItems(sections, const []), isEmpty);
      expect(personalRailItems(sections, ['Action']), isEmpty);
    });
  });

  group('composer personal rail', () {
    final sections = [
      HomeSection(title: 'Trending', items: [_item('a')]),
    ];
    final personal = PersonalGenreHomeRow(
      genres: const ['Action'],
      items: [_item('a')],
    );

    test('available and default include it visible, under Continue', () {
      final available = availableRowIds(
        sections,
        withTrackerRows: false,
        withPersonalRail: true,
      );
      expect(available.first, localContinueRowId);
      expect(available[1], personalGenreRowId);
      final def = defaultLayout(
        [const SectionId('section:Trending')],
        withTrackerRows: false,
        withPersonalRail: true,
      );
      expect(def, contains(personalGenreRowId));
      expect(def, isNot(contains('!$personalGenreRowId')));
    });

    test('merge emits it, drops it when null, honours hidden', () {
      final layout = sanitizeLayout(
        [localContinueRowId, personalGenreRowId, 'section:Trending'],
        availableRowIds(sections,
            withTrackerRows: false, withPersonalRail: true),
      );
      final rows = mergeHomeRows(
        layout: layout,
        rowSections: sections,
        trackerRows: const [],
        personalRow: personal,
      );
      expect(rows.whereType<PersonalGenreHomeRow>(), hasLength(1));

      final dropped = mergeHomeRows(
        layout: layout,
        rowSections: sections,
        trackerRows: const [],
      );
      expect(dropped.whereType<PersonalGenreHomeRow>(), isEmpty);

      final hidden = mergeHomeRows(
        layout: sanitizeLayout(
          [localContinueRowId, '!$personalGenreRowId', 'section:Trending'],
          availableRowIds(sections,
              withTrackerRows: false, withPersonalRail: true),
        ),
        rowSections: sections,
        trackerRows: const [],
        personalRow: personal,
      );
      expect(hidden.whereType<PersonalGenreHomeRow>(), isEmpty);
    });

    test('saved layout from before D3 re-adds it visible', () {
      final layout = sanitizeLayout(
        [localContinueRowId, 'section:Trending'],
        availableRowIds(sections,
            withTrackerRows: false, withPersonalRail: true),
      );
      final entry = layout.firstWhere((e) => e.id == EntityId(personalGenreRowId));
      expect(entry.hidden, isFalse);
    });
  });

  group('PersonalSetupPage', () {
    testWidgets('pick genres, continue saves and hands off',
        (tester) async {
      final store = PersonalSetupStore(context());
      var done = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PersonalSetupPage(
            active: true,
            onNext: () => done = true,
            context: context(),
            store: store,
            trackers: const [],
            genres: const ['Action', 'Comedy', 'Drama'],
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Action'));
      await tester.tap(find.text('Comedy'));
      await tester.pump();
      await tester.ensureVisible(find.text('Continue'));
      // Hive writes are real IO: tap inside runAsync so the save
      // future lives in the real zone and can actually complete.
      await tester.runAsync(() async {
        await tester.tap(find.text('Continue'));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      expect(done, isTrue);
      expect(store.genres, ['Action', 'Comedy']);
    });

    testWidgets('incognito shows the honest block, no chips',
        (tester) async {
      incognito = true;
      var done = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PersonalSetupPage(
            active: true,
            onNext: () => done = true,
            context: context(),
            store: PersonalSetupStore(context()),
            trackers: const [],
            genres: const ['Action'],
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('Incognito is on'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(find.text('Continue'));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      expect(done, isTrue);
    });

    testWidgets('connected tracker imports and reports counts',
        (tester) async {
      final remote = _FakeRemote();
      final myList =
          MyListStore(SupabaseService(), () => 'user1', remote: remote);
      final tracker = _FakeTracker(library: [
        TrackerListItem(
          item: _item('x1'),
          status: WatchStatus.watching,
        ),
        TrackerListItem(
          item: _item('x2'),
          status: WatchStatus.planning,
          isPrivate: true,
        ),
      ]);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PersonalSetupPage(
            active: true,
            onNext: () {},
            context: context(),
            store: PersonalSetupStore(context()),
            importer: TrackerImporter(
              context: context(),
              myList: myList,
              statusStore: ListStatusStore(),
            ),
            trackers: [tracker],
            genres: const ['Action'],
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(find.text('Import my list'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Import my list'));
        await Future<void>.delayed(const Duration(milliseconds: 800));
      });
      await tester.pump();
      expect(find.textContaining('1 added to My List'), findsOneWidget);
      expect(find.textContaining('private entries skipped'), findsOneWidget);
      expect(myList.contains(_item('x1')), isTrue);
    });
  });
}
