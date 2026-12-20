import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/ui/tracker_entry_sheet.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/ui/tracker_sync_sheet.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A connected fake tracker that records the [MediaKind] it was queried/
/// written with and hands back a canned [TrackerEntry] — no network.
class _FakeTracker extends ChangeNotifier implements Tracker {
  @override
  bool get supportsReading => true;

  _FakeTracker(this.name, {this.entry});

  final String name;
  TrackerEntry? entry;
  MediaKind? lastFetchKind;
  MediaKind? lastUpdateKind;
  bool? lastPrivacy;
  int writes = 0;
  bool failSave = false;

  @override
  String get displayName => name;
  @override
  bool get isConnected => true;
  @override
  String? get viewerName => 'someone';
  @override
  ImageUrl? get viewerAvatar => null;
  @override
  bool get autoSync => true;
  @override
  set autoSync(bool value) {}

  @override
  Future<bool> connect() async => true;
  @override
  Future<void> disconnect() async {}

  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<void> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {}

  @override
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<List<TrackerListItem>> fetchList() async => const [];

  @override
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    lastFetchKind = kind;
    return entry;
  }

  @override
  Future<void> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) async {
    if (failSave) throw StateError('offline');
    writes++;
    lastPrivacy = isPrivate;
    lastUpdateKind = kind;
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
    bool novelFormat = false,
  }) async => const [];

  @override
  Map<String, dynamic>? exportSession() => null;
  @override
  Future<void> importSession(Map<String, dynamic> session) async {}
}

class _FakeAniList extends _FakeTracker implements AniListService {
  _FakeAniList({TrackerEntry? entry}) : super('AniList', entry: entry);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
  });

  tearDown(() async {
    await sl.reset();
  });

  Widget harness(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('combined editor reads AniList privacy, saves only to AniList', (
    tester,
  ) async {
    final al = _FakeAniList(
      entry: const TrackerEntry(
        trackerName: 'AniList',
        onList: true,
        isPrivate: true,
      ),
    );
    final mal = _FakeTracker(
      'MyAnimeList',
      entry: const TrackerEntry(trackerName: 'MyAnimeList', onList: true),
    );
    sl.registerSingleton<TrackerHub>(TrackerHub([mal, al]));
    await tester.pumpWidget(
      harness(const TrackerSyncSheet(title: 'Anime', isAnime: true)),
    );
    await tester.pumpAndSettle();
    final toggle = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final apply = find.text('Apply');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(al.lastPrivacy, isFalse);
    expect(al.writes, 1);
    expect(mal.writes, 0);
  });

  for (final editScore in [false, true]) {
    testWidgets('private entry stays private when score edit is $editScore', (
      tester,
    ) async {
      final al = _FakeAniList(
        entry: const TrackerEntry(
          trackerName: 'AniList',
          onList: true,
          isPrivate: true,
        ),
      );
      sl.registerSingleton<TrackerHub>(TrackerHub([al]));
      await tester.pumpWidget(
        harness(TrackerSyncSheet(title: 'Anime', isAnime: true, tracker: al)),
      );
      await tester.pumpAndSettle();
      if (editScore) {
        final increase = find.byIcon(Icons.add_rounded).first;
        await tester.ensureVisible(increase);
        await tester.tap(increase);
        await tester.pumpAndSettle();
      }
      final apply = find.text('Apply');
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(al.writes, editScore ? 1 : 0);
      expect(al.lastPrivacy, isNull);
    });
  }

  testWidgets('failed privacy save stays open and shows a retry message', (
    tester,
  ) async {
    final al = _FakeAniList()..failSave = true;
    sl.registerSingleton<TrackerHub>(TrackerHub([al]));
    await tester.pumpWidget(
      harness(TrackerSyncSheet(title: 'Anime', isAnime: true, tracker: al)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    final apply = find.text('Apply');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    // R11: the failure is named per-tracker instead of a generic message,
    // and Apply does not claim "Synced".
    expect(find.text('Failed: AniList'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
  });

  testWidgets('library editor loads privacy and can make entry public', (
    tester,
  ) async {
    final al = _FakeAniList();
    await tester.pumpWidget(
      harness(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showTrackerEntrySheet(
              context,
              tracker: al,
              item: const MediaItem(
                id: EntityId('7'),
                title: 'Anime',
                url: WebUrl(''),
                sourceId: SourceId(''),
                type: ProviderType.anime,
                anilistId: AnilistId(7),
              ),
              isPrivate: true,
            ),
            child: const Text('Edit'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final toggle = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final apply = find.text('Apply changes');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(al.lastPrivacy, isFalse);
    expect(al.writes, 1);
  });

  testWidgets('anime item (reading: false, the default) shows EPISODES '
      'WATCHED, not CHAPTERS READ', (tester) async {
    final al = _FakeTracker(
      'AniList',
      entry: const TrackerEntry(
        trackerName: 'AniList',
        onList: true,
        progress: 10,
        maxEpisodes: 24,
      ),
    );
    sl.registerSingleton<TrackerHub>(TrackerHub([al]));

    await tester.pumpWidget(
      harness(const TrackerSyncSheet(title: 'Some Anime', isAnime: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text('EPISODES WATCHED'), findsOneWidget);
    expect(find.text('CHAPTERS READ'), findsNothing);
    expect(find.text('10 / 24'), findsOneWidget);
    expect(al.lastFetchKind, MediaKind.anime);
  });

  testWidgets('reading item (reading: true) shows CHAPTERS READ, not '
      'EPISODES WATCHED', (tester) async {
    final al = _FakeTracker(
      'AniList',
      entry: const TrackerEntry(
        trackerName: 'AniList',
        onList: true,
        progress: 5,
        chapters: 12,
      ),
    );
    sl.registerSingleton<TrackerHub>(TrackerHub([al]));

    await tester.pumpWidget(
      harness(
        const TrackerSyncSheet(
          title: 'Some Manga',
          isAnime: false,
          reading: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CHAPTERS READ'), findsOneWidget);
    expect(find.text('EPISODES WATCHED'), findsNothing);
    expect(find.text('5 / 12'), findsOneWidget);
    expect(al.lastFetchKind, MediaKind.manga);
  });

  testWidgets('a connected Simkl shows it cannot track manga when reading', (
    tester,
  ) async {
    final al = _FakeTracker('AniList');
    final simkl = _FakeTracker('Simkl');
    sl.registerSingleton<TrackerHub>(TrackerHub([al, simkl]));

    await tester.pumpWidget(
      harness(
        const TrackerSyncSheet(
          title: 'Some Manga',
          isAnime: false,
          reading: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('no manga'), findsOneWidget);
  });

  testWidgets(
    "Simkl's no-manga note does NOT show for an anime item (unchanged)",
    (tester) async {
      final al = _FakeTracker('AniList');
      final simkl = _FakeTracker('Simkl');
      sl.registerSingleton<TrackerHub>(TrackerHub([al, simkl]));

      await tester.pumpWidget(
        harness(const TrackerSyncSheet(title: 'Some Anime', isAnime: true)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('no manga'), findsNothing);
    },
  );
}
