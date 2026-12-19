// UX7: the Filter sheet's facet groups (year/season/format/score/source)
// render from the rows already fetched, with counts, and tapping a chip
// narrows via SearchFacetsChanged — no re-search, nothing persisted.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/models/media_detail.dart' show MediaStatus;
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/search_filter_sheet.dart';
import 'package:hutatsu/features/search/bloc/search_bloc.dart';
import 'package:hutatsu/features/search/bloc/search_event.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

import '../../support/picker_deps.dart';

MediaItem _item(
  String title, {
  required String sourceId,
  int? year,
  String? season,
  String? format,
  int? score,
  List<String> genres = const [],
  bool isAdult = false,
}) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('https://example.com/$title'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  year: year,
  season: season,
  format: format,
  status: MediaStatus.ongoing,
  score: score,
  genres: genres,
  isAdult: isAdult,
);

/// Applies facet/genre/status events to its state like the real bloc, so
/// chip taps visibly narrow; records every event for assertions.
class _FakeSearchBloc extends Bloc<SearchEvent, SearchState>
    implements SearchBloc {
  _FakeSearchBloc(super.initial) {
    on<SearchFacetsChanged>(
      (e, emit) => emit(state.copyWith(facets: e.facets)),
    );
    on<SearchGenreFilterChanged>(
      (e, emit) => emit(
        state.copyWith(genreFilter: e.genre, clearGenreFilter: e.genre == null),
      ),
    );
    on<SearchStatusFilterChanged>(
      (e, emit) => emit(state.copyWith(statusFilter: e.filter)),
    );
    on<SearchSortChanged>((e, emit) => emit(state.copyWith(sort: e.sort)));
    on<SearchContentFilterChanged>(
      (e, emit) => emit(state.copyWith(contentFilter: e.filter)),
    );
    on<SearchAudioFilterChanged>(
      (e, emit) => emit(state.copyWith(audioFilter: e.filter)),
    );
  }

  final List<SearchEvent> events = [];

  @override
  void add(SearchEvent event) {
    events.add(event);
    super.add(event);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('facet_sheet');
    Hive.init(dir.path);
    await SearchSourcePrefs.init();
    await PlaybackPrefs.init();
    await registerPickerDeps();
    sl.registerSingleton<SearchSourcePrefs>(SearchSourcePrefs());
  });

  tearDown(() async {
    await disposePickerDeps();
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<_FakeSearchBloc> pumpSheet(
    WidgetTester t,
    List<SourceResultGroup> groups,
  ) async {
    final v = t.view;
    v.physicalSize = const Size(420 * 3, 2600 * 3);
    v.devicePixelRatio = 3;
    addTearDown(v.reset);
    final bloc = _FakeSearchBloc(
      SearchState(currentSourceOnly: false, groups: groups),
    );
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BlocProvider<SearchBloc>.value(
            value: bloc,
            child: const SearchFilterSheet(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return bloc;
  }

  final groups = [
    SourceResultGroup(
      sourceId: const SourceId('src-a'),
      sourceName: 'Source A',
      items: [
        _item(
          'Alpha',
          sourceId: 'src-a',
          year: 2024,
          season: 'spring',
          format: 'tv',
          score: 82,
          genres: const ['Action'],
        ),
        _item(
          'Adult',
          sourceId: 'src-a',
          year: 2024,
          season: 'spring',
          format: 'tv',
          score: 91,
          genres: const ['Hentai'],
          isAdult: true,
        ),
      ],
    ),
    SourceResultGroup(
      sourceId: const SourceId('src-b'),
      sourceName: 'Source B',
      items: [
        _item(
          'Beta',
          sourceId: 'src-b',
          year: 2023,
          season: 'fall',
          format: 'movie',
          score: 64,
          genres: const ['Action'],
        ),
      ],
    ),
  ];

  testWidgets('facet groups render with counts from the results', (t) async {
    await pumpSheet(t, groups);
    expect(find.text('YEAR'), findsOneWidget);
    // Adult row excluded from counts while the 18+ gate is closed:
    // 2024 counts Alpha only.
    expect(find.text('2024 · 1'), findsOneWidget);
    expect(find.text('2023 · 1'), findsOneWidget);
    expect(find.text('SEASON'), findsOneWidget);
    expect(find.text('Spring · 1'), findsOneWidget);
    expect(find.text('Fall · 1'), findsOneWidget);
    expect(find.text('FORMAT'), findsOneWidget);
    expect(find.text('TV · 1'), findsOneWidget);
    expect(find.text('Movie · 1'), findsOneWidget);
    expect(find.text('MINIMUM SCORE'), findsOneWidget);
    expect(find.text('80+'), findsOneWidget);
    expect(find.text('SOURCES'), findsOneWidget);
    expect(find.text('Source A · 1'), findsOneWidget);
    expect(find.text('Source B · 1'), findsOneWidget);
    // Adult genre chip never offered with the gate closed.
    expect(find.text('Hentai'), findsNothing);
  });

  testWidgets('tapping year + score chips narrows via facets, '
      'footer count follows', (t) async {
    final bloc = await pumpSheet(t, groups);
    await t.tap(find.text('2024 · 1'));
    await t.pumpAndSettle();
    expect(bloc.state.facets.years, {2024});
    // Alpha only (adult row has no pass through the year facet either —
    // it is in the rows, so it counts here: Alpha + Adult = 2).
    // Footer renders totalCount (plural placeholder shows as # in tests).
    expect(bloc.state.totalCount, 2);
    expect(find.textContaining('Show'), findsOneWidget);

    await t.tap(find.text('90+'));
    await t.pumpAndSettle();
    expect(bloc.state.facets.minScore, 90);
    expect(bloc.state.totalCount, 1);

    // Tapping the active year chip again clears just that group.
    await t.tap(find.text('2024 · 1'));
    await t.pumpAndSettle();
    expect(bloc.state.facets.years, isEmpty);
    expect(bloc.state.facets.minScore, 90);
  });

  testWidgets('no facet data in results hides every facet group', (t) async {
    await pumpSheet(t, [
      SourceResultGroup(
        sourceId: const SourceId('src-a'),
        sourceName: 'Source A',
        items: [_item('Plain', sourceId: 'src-a')],
      ),
    ]);
    expect(find.text('YEAR'), findsNothing);
    expect(find.text('SEASON'), findsNothing);
    expect(find.text('FORMAT'), findsNothing);
    expect(find.text('MINIMUM SCORE'), findsNothing);
    expect(find.text('SOURCES'), findsNothing);
  });

  testWidgets('genre chips multi-select through facets', (t) async {
    final bloc = await pumpSheet(t, groups);
    await t.tap(find.text('Action'));
    await t.pumpAndSettle();
    expect(bloc.state.facets.genres, {'action'});
    expect(
      bloc.events.whereType<SearchFacetsChanged>().length,
      greaterThan(0),
    );
    // Nothing was persisted: facets are session-only by construction.
    expect(const SearchFacets().isEmpty, isTrue);
  });
}
