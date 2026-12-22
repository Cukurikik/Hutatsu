// AY11 (gelombang AY kesebelas, RB2 lime): sisa AY31 — UI preset +
// operator genre AND/OR/NOT hidup di sheet filter, inputs
// tag/kreator produksi ke scorer Because-You, nama grup pustaka/
// offline l10n. Ditulis bisa-merah dulu sebelum kode.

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
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/search/library_scope_search.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/search/search_filter_preset.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/because_you_inputs.dart';
import 'package:hutatsu/features/home/search_filter_sheet.dart';
import 'package:hutatsu/features/search/bloc/search_bloc.dart';
import 'package:hutatsu/features/search/bloc/search_event.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/l10n/ui_strings.dart';

import '../support/picker_deps.dart';

MediaItem _item(
  String title, {
  List<String> genres = const [],
  List<String> tags = const [],
  List<String> creators = const [],
}) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('https://example.com/$title'),
  type: ProviderType.anime,
  sourceId: const SourceId('src'),
  status: MediaStatus.ongoing,
  genres: genres,
  tags: tags,
  creators: creators,
);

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

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AY11 MediaItem tag/kreator', () {
    test('roundtrip JSON + copyWith membawa tags/creators', () {
      final item = _item(
        'A',
        genres: const ['Action'],
        tags: const ['Time Travel'],
        creators: const ['Studio Pierrot'],
      );
      final back = MediaItem.fromJson(item.toJson());
      expect(back.tags, ['Time Travel']);
      expect(back.creators, ['Studio Pierrot']);
      final moved = item.copyWith(sourceId: const SourceId('other'));
      expect(moved.tags, ['Time Travel']);
      expect(moved.creators, ['Studio Pierrot']);
      final legacy = Map<String, dynamic>.of(item.toJson())
        ..remove('tags')
        ..remove('creators');
      expect(MediaItem.fromJson(legacy).tags, isEmpty);
      expect(MediaItem.fromJson(legacy).creators, isEmpty);
    });

    test('candidate signals: trim, dedupe, kosong dibuang, per id', () {
      final signals = becauseYouCandidateSignals([
        _item('A', tags: const [' Mecha ', 'mecha', ''], creators: const ['Bones']),
        _item('B'),
      ]);
      expect(signals.tags['id-A'], ['Mecha']);
      expect(signals.creators['id-A'], ['Bones']);
      expect(signals.tags.containsKey('id-B'), isFalse);
      expect(signals.creators.containsKey('id-B'), isFalse);
    });
  });

  group('AY11 nama grup l10n', () {
    test('provenance pustaka/offline terlokalisasi, sumber apa adanya',
        () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      final id = await AppLocalizations.delegate.load(const Locale('id'));
      expect(
        searchGroupDisplayName(en, CatalogProvenance.userLibrary, 'My library'),
        'My library',
      );
      expect(
        searchGroupDisplayName(id, CatalogProvenance.userLibrary, 'My library'),
        'Pustaka saya',
      );
      expect(
        searchGroupDisplayName(id, CatalogProvenance.offline, 'Offline'),
        'Offline',
      );
      expect(
        searchGroupDisplayName(id, CatalogProvenance.source, 'AniWave'),
        'AniWave',
      );
      expect(
        searchGroupDisplayName(id, CatalogProvenance.catalogue, 'Catalogue'),
        'Catalogue',
      );
    });
  });

  group('AY11 sheet preset/operator', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay11_sheet');
      Hive.init(dir.path);
      await SearchSourcePrefs.init();
      await PlaybackPrefs.init();
      await Hive.openBox(ViewerProfileStore.boxName);
      await SearchFilterPresetStore.init();
      final profiles = ViewerProfileStore();
      await profiles.loadForUser();
      await registerPickerDeps();
      sl.registerSingleton<SearchSourcePrefs>(SearchSourcePrefs());
      sl.registerSingleton<ViewerProfileStore>(profiles);
    });

    tearDown(() async {
      await disposePickerDeps();
      await sl.reset();
      // The preset save's disk-write future lives in the test's
      // fake-async zone; Hive.close() would wait on it forever
      // even though the keystore (and chip) already reflect it.
      await Hive.close().timeout(
        const Duration(seconds: 3),
        onTimeout: () => <void>[],
      );
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });

    Future<_FakeSearchBloc> pumpSheet(WidgetTester t) async {
      final v = t.view;
      v.physicalSize = const Size(420 * 3, 2600 * 3);
      v.devicePixelRatio = 3;
      addTearDown(v.reset);
      final bloc = _FakeSearchBloc(
        SearchState(
          currentSourceOnly: false,
          groups: [
            SourceResultGroup(
              sourceId: const SourceId('src'),
              sourceName: 'Src',
              arrivalIndex: 0,
              items: [
                _item('A', genres: const ['Action', 'Comedy']),
                _item('B', genres: const ['Action']),
              ],
            ),
          ],
        ),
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

    testWidgets('operator All + tap kedua genre jadi exclude (NOT)',
        (t) async {
      final bloc = await pumpSheet(t);
      await t.tap(find.text('Action'));
      await t.pumpAndSettle();
      expect(bloc.state.facets.genres, {'action'});
      await t.tap(find.text('All of these'));
      await t.pumpAndSettle();
      expect(bloc.state.facets.genreMode, GenreOperator.and);
      await t.tap(find.text('Action'));
      await t.pumpAndSettle();
      expect(bloc.state.facets.genres, isEmpty);
      expect(bloc.state.facets.excludedGenres, {'action'});
      await t.tap(find.textContaining('Action'));
      await t.pumpAndSettle();
      expect(bloc.state.facets.excludedGenres, isEmpty);
    });

    testWidgets('preset simpan lalu terapkan dari sheet', (t) async {
      final bloc = await pumpSheet(t);
      await t.tap(find.text('Comedy'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(bloc.state.facets.genres, {'comedy'});
      await t.tap(find.text('Save preset'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      await t.enterText(find.byType(TextField), 'Favoritku');
      await t.tap(find.text('Save'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Favoritku'), findsOneWidget);
      // First 'Any' is the genre group's (status group follows).
      await t.tap(find.text('Any').first);
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(bloc.state.facets.genres, isEmpty);
      await t.tap(find.text('Favoritku'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(bloc.state.facets.genres, {'comedy'});
      // Let the preset Hive write land between frames; otherwise
      // tearDown's Hive.close() waits on its fake-zone future.
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    });
  });
}
