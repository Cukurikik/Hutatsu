// Pencarian v2: minimum-rating filter + highest-rated sort over the real
// catalogue score, one-edit typo tolerance in best-match relevance, and the
// fail-closed search-history privacy gate (kids/guest/unloaded/incognito,
// adult-mode queries never recorded, internal re-runs never resurrect them).

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/search/bloc/search_bloc.dart';
import 'package:hutatsu/features/search/bloc/search_event.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';

MediaItem _item(String title, {int? score, String? id, String? english}) =>
    MediaItem(
      id: EntityId(id ?? 'id-$title'),
      title: title,
      englishTitle: english,
      url: WebUrl('https://example.com/${id ?? title}'),
      type: ProviderType.anime,
      sourceId: const SourceId('src'),
      score: score,
    );

SearchState _state(
  List<MediaItem> items, {
  String query = '',
  SearchSort sort = SearchSort.bestMatch,
  SearchRatingFilter rating = SearchRatingFilter.any,
}) => SearchState(
  status: SearchStatus.success,
  query: query,
  sort: sort,
  ratingFilter: rating,
  groups: [
    SourceResultGroup(
      sourceId: const SourceId('src'),
      sourceName: 'src',
      items: items,
    ),
  ],
);

List<String> _titles(SearchState s) =>
    s.visibleResults.map((i) => i.title).toList();

void main() {
  group('rating filter (real score, unknown honest)', () {
    final items = [
      _item('Low', score: 55),
      _item('Mid', score: 72),
      _item('High', score: 91),
      _item('Unscored'), // source row: score null, never invented
    ];

    test('threshold keeps scored at/above, drops below and unknown', () {
      final s = _state(items, rating: SearchRatingFilter.atLeast70);
      expect(_titles(s), ['Mid', 'High']);
      expect(s.hasActiveFilter, isTrue);
      expect(s.activeFilterCount, 1);
      expect(s.totalCount, 2);
    });

    test('any keeps everything including unknown', () {
      expect(_titles(_state(items)).length, 4);
    });

    test('hasAnyScore / hasItemsWithoutScore drive sheet honesty', () {
      expect(_state(items).hasAnyScore, isTrue);
      expect(_state(items).hasItemsWithoutScore, isTrue);
      expect(_state([_item('A'), _item('B')]).hasAnyScore, isFalse);
      expect(_state([_item('A', score: 80)]).hasItemsWithoutScore, isFalse);
    });
  });

  group('highest-rated sort', () {
    test('score desc, unknown sinks, ties by title then id', () {
      final s = _state(
        [
          _item('Unscored B', id: 'ub'),
          _item('Beta', score: 80, id: 'b'),
          _item('Top', score: 95, id: 't'),
          _item('Alpha', score: 80, id: 'a'),
          _item('Unscored A', id: 'ua'),
          _item('Zero', score: 0, id: 'z'),
        ],
        sort: SearchSort.highestRated,
      );
      // A real 0 still ranks above unknown: unknown is not 0.
      expect(_titles(s), [
        'Top',
        'Alpha',
        'Beta',
        'Zero',
        'Unscored A',
        'Unscored B',
      ]);
    });

    test('does not mutate the group list', () {
      final items = [_item('B', score: 10), _item('A', score: 90)];
      _state(items, sort: SearchSort.highestRated).visibleResults;
      expect(items.map((i) => i.title), ['B', 'A']);
    });
  });

  group('typo + diacritic tolerance in best-match', () {
    test('one-edit typo finds the title, below exact/prefix', () {
      final s = _state(
        [
          _item('Bleach'),
          _item('Naruto Shippuden'),
          _item('Boruto'),
        ],
        query: 'naruti', // substitution i->o
      );
      expect(_titles(s).first, 'Naruto Shippuden');
    });

    test('transposition and deletion count as one edit', () {
      expect(
        _titles(_state([_item('Bleach'), _item('Naruto')], query: 'nartuo'))
            .first,
        'Naruto',
      );
      expect(
        _titles(_state([_item('Bleach'), _item('Naruto')], query: 'narut'))
            .first,
        'Naruto',
      );
    });

    test('typo full match beats partial exact, loses to all-words exact', () {
      final s = _state(
        [
          _item('One Day'), // one of two words exact (partial 15)
          _item('One Piece'), // 'peice' is one transposition from 'piece'
          _item('One Peice'), // both words exact as typed (40)
        ],
        query: 'one peice',
      );
      expect(_titles(s), ['One Peice', 'One Piece', 'One Day']);
    });

    test('short words get no typo tolerance (cat != bat)', () {
      final s = _state(
        [_item('Batman'), _item('Cat Returns')],
        query: 'cat',
      );
      expect(_titles(s).first, 'Cat Returns');
      // Batman must not typo-match 'cat'; it stays behind on source order
      // only if scores tie at 0 — here Cat Returns scores, Batman 0.
      expect(_titles(s).last, 'Batman');
    });

    test('two edits do not match', () {
      final s = _state(
        [_item('Zeta'), _item('Naruto')],
        query: 'noruti', // two substitutions
      );
      // No typo score: both 0, source order preserved.
      expect(_titles(s), ['Zeta', 'Naruto']);
    });

    test('diacritic query token matches folded title', () {
      final s = _state(
        [_item('Digimon'), _item('Pokemon Journeys')],
        query: 'pokémon',
      );
      expect(_titles(s).first, 'Pokemon Journeys');
    });
  });

  group('search history privacy gate', () {
    late Directory dir;
    var allowed = true;

    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('search_v2_history');
      Hive.init(dir.path);
      await SearchHistory.init();
    });

    setUp(() async {
      allowed = true;
      IncognitoMode.notifier.value = false;
      await SearchHistory().clear();
    });

    tearDownAll(() async {
      IncognitoMode.notifier.value = false;
      await Hive.close();
      await dir.delete(recursive: true);
    });

    SearchHistory gated() => SearchHistory(canRecord: () => allowed);

    test('allowed: records and shows', () async {
      await gated().add('naruto');
      expect(gated().recent(), ['naruto']);
    });

    test('gate closed (kids/guest/unloaded): no record, no show, '
        'stored history survives for the owner profile', () async {
      await gated().add('adult query');
      allowed = false; // profile switch re-gates live
      expect(gated().recent(), isEmpty);
      await gated().add('kids query');
      allowed = true;
      expect(gated().recent(), ['adult query']);
    });

    test('incognito: no record, hidden while on', () async {
      await gated().add('before');
      IncognitoMode.notifier.value = true;
      await gated().add('secret');
      expect(gated().recent(), isEmpty);
      IncognitoMode.notifier.value = false;
      expect(gated().recent(), ['before']);
    });

    test('remove while gated does not wipe stored history', () async {
      await gated().add('one');
      await gated().add('two');
      allowed = false;
      await gated().remove('one');
      allowed = true;
      expect(gated().recent(), ['two']);
    });
  });

  group('bloc: sensitive runs and re-runs never record history', () {
    // Sharding CI memotong irisan kontigu per suite: grup ini bisa
    // jalan tanpa grup privacy di atas, jadi Hive wajib di-init
    // sendiri di sini (ContentModeCubit.create membuka box).
    // Tanpa ini shard7 vc23923 gagal HiveError belum init +
    // LateInitializationError bloc di tearDown.
    late Directory hiveDir;
    setUpAll(() async {
      hiveDir = await Directory.systemTemp.createTemp('search_v2_bloc');
      Hive.init(hiveDir.path);
    });
    tearDownAll(() async {
      await Hive.close();
      await hiveDir.delete(recursive: true);
    });

    late _RecordingHistory history;
    late SearchBloc bloc;
    late ActiveSourceCubit activeSource;
    late ContentModeCubit modeCubit;
    late Directory dir;

    // This group must initialise Hive itself: sharding can run it
    // without the history group above, whose setUpAll used to be the
    // only Hive.init in the file.
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('search_v2_bloc');
      Hive.init(dir.path);
    });
    tearDownAll(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    setUp(() async {
      activeSource = ActiveSourceCubit();
      modeCubit = await ContentModeCubit.create(activeSource);
      sl.registerSingleton<ContentModeCubit>(modeCubit);
      sl.registerSingleton<SearchSourcePrefs>(_FakeSourcePrefs());
      sl.registerSingleton<SourceHealthStore>(_FakeHealth());
      history = _RecordingHistory();
      bloc = SearchBloc(
        repo: _FakeRepo(),
        history: history,
        prefs: _FakePrefs(),
        suggestions: _FakeSuggestions(),
      );
    });
    tearDown(() async {
      await bloc.close();
      await modeCubit.close();
      await activeSource.close();
      await sl.reset();
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    test('explicit normal run records once', () async {
      bloc.add(const SearchRunRequested('naruto'));
      await settle();
      expect(history.added, ['naruto']);
    });

    test('adult-mode run (recordHistory false) records nothing, and a '
        'submitted re-run does not resurrect it', () async {
      bloc.add(const SearchRunRequested('sensitive', false));
      await settle();
      bloc.add(const SearchSubmitted());
      await settle();
      expect(history.added, isEmpty);
    });

    test('rating filter event applies and persists by name', () async {
      final prefs = _FakePrefs();
      final b = SearchBloc(
        repo: _FakeRepo(),
        history: _RecordingHistory(),
        prefs: prefs,
        suggestions: _FakeSuggestions(),
      );
      b.add(const SearchRatingFilterChanged(SearchRatingFilter.atLeast80));
      await settle();
      expect(b.state.ratingFilter, SearchRatingFilter.atLeast80);
      expect(prefs.savedRating, 'atLeast80');
      await b.close();
    });
  });
}

class _RecordingHistory extends SearchHistory {
  final List<String> added = [];
  @override
  List<String> recent() => [];
  @override
  Future<void> add(String query) async => added.add(query);
  @override
  Future<void> remove(String query) async {}
  @override
  Future<void> clear() async {}
}

class _FakePrefs extends SearchPrefs {
  String? savedRating;
  @override
  String? get contentFilterName => null;
  @override
  String? get audioFilterName => null;
  @override
  String? get statusFilterName => null;
  @override
  String? get sortName => null;
  @override
  String? get genre => null;
  @override
  String? get ratingFilterName => null;
  @override
  bool get currentSourceOnly => false;
  @override
  Future<void> setContentFilterName(String name) async {}
  @override
  Future<void> setAudioFilterName(String name) async {}
  @override
  Future<void> setStatusFilterName(String name) async {}
  @override
  Future<void> setSortName(String name) async {}
  @override
  Future<void> setGenre(String? genre) async {}
  @override
  Future<void> setRatingFilterName(String name) async => savedRating = name;
  @override
  Future<void> setCurrentSourceOnly(bool value) async {}
}

class _FakeSuggestions extends TitleSuggestionService {
  _FakeSuggestions() : super(Dio());
  @override
  Future<List<String>> suggest(
    String query, {
    int limit = 8,
    CancelToken? cancelToken,
  }) async => [];
}

class _FakeSourcePrefs extends SearchSourcePrefs {
  @override
  bool isIncluded(EntityId id) => true;
}

class _FakeHealth extends SourceHealthStore {
  @override
  SourceHealth statusOf(EntityId id) => SourceHealth.ok;
  @override
  bool isSkippable(EntityId id) => false;
  @override
  Future<void> record(EntityId id, SourceOutcome outcome,
      {int? responseMs}) async {}
  @override
  Future<void> clear(EntityId id) async {}
}

class _FakeRepo implements SourceRepository {
  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;
  @override
  List<({EntityId id, String name})> get loadedSources =>
      const [(id: EntityId('ani:good'), name: 'Good')];
  @override
  String displayName(SourceId sourceId) => sourceId;
  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) async =>
      (items: const <MediaItem>[], outcome: SourceOutcome.empty);
  @override
  void syncSearchCache() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
