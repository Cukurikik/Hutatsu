// P0 RB4 isi ulang: Search tidak boleh loading tanpa akhir di jalur
// filter/browse, dan hasil yang sudah tampil tidak hilang saat re-fetch
// filter timeout.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/search/bloc/search_bloc.dart';
import 'package:hutatsu/features/search/bloc/search_event.dart';

class _Prefs extends SearchPrefs {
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
  int? get decade => null;
  @override
  bool get currentSourceOnly => true;
  @override
  Future<void> setSortName(String name) async {}
}

class _History extends SearchHistory {
  @override
  List<String> recent() => const [];
  @override
  List<String> suggestionsFor(String q, {int limit = 8}) => const [];
  @override
  Future<void> add(String q) async {}
}

class _Repo implements CatalogueRepository {
  bool hang = false;
  List<MediaItem> items = const [];
  @override
  SourceId get sourceId => SourceId('zm');
  @override
  List<({EntityId id, String name})> get loadedSources => const [];
  @override
  bool hasSource(SourceId id) => false;
  @override
  String displayName(SourceId id) => 'Fake';
  @override
  void syncSearchCache() {}
  @override
  Future<List<HomeSection>> home({String category = 'sub', SourceId? sourceId}) =>
      hang ? Completer<List<HomeSection>>().future : Future.value(const []);
  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) => hang
      ? Completer<({List<MediaItem> items, SourceOutcome outcome})>().future
      : Future.value((
          items: items,
          outcome: items.isEmpty ? SourceOutcome.empty : SourceOutcome.ok,
        ));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

MediaItem _item(String id) => MediaItem(
  id: EntityId(id),
  title: 'Naruto $id',
  url: WebUrl('anilist:$id'),
  sourceId: SourceId('zm'),
  type: ProviderType.anime,
);

void main() {
  SearchBloc bloc(_Repo repo) => SearchBloc(
    repo: repo,
    history: _History(),
    prefs: _Prefs(),
    timeout: const Duration(milliseconds: 50),
  );

  test('filtered browse yang hang berhenti loading (deadline)', () async {
    final repo = _Repo()..hang = true;
    final b = bloc(repo);
    b.add(SearchSourceFiltersApplied(SourceId('zm'), '{"sort":"POPULAR"}'));
    await b.stream.firstWhere((s) => s.filteredBrowseLoading);
    final done = await b.stream
        .firstWhere((s) => !s.filteredBrowseLoading)
        .timeout(const Duration(seconds: 5));
    expect(done.filteredBrowse, isEmpty);
    await b.close();
  });

  test('re-fetch filter timeout tidak menghapus hasil tampil', () async {
    final repo = _Repo()..items = [_item('20')];
    final b = bloc(repo);
    b.add(const SearchQueryChanged('Naruto'));
    b.add(SearchSourceFiltersApplied(SourceId('zm'), '{"a":1}'));
    await b.stream.firstWhere((s) => s.groups.isNotEmpty);
    repo.hang = true;
    b.add(SearchSourceFiltersApplied(SourceId('zm'), '{"a":2}'));
    final done = await b.stream
        .firstWhere((s) => s.failedSources.isNotEmpty)
        .timeout(const Duration(seconds: 5));
    expect(done.groups.single.items.single.title, 'Naruto 20');
    expect(done.failedSources.values.single, SourceOutcome.timeout);
    await b.close();
  });

  test('browse-more yang hang berhenti dan menandai akhir', () async {
    final repo = _Repo()..items = [_item('20')];
    final b = bloc(repo);
    b.add(SearchSourceFiltersApplied(SourceId('zm'), '{"sort":"POPULAR"}'));
    await b.stream.firstWhere((s) => s.filteredBrowse.isNotEmpty);
    repo.hang = true;
    b.add(const SearchFilteredBrowseMore());
    final done = await b.stream
        .firstWhere((s) => s.filteredBrowseAtEnd)
        .timeout(const Duration(seconds: 5));
    expect(done.filteredBrowseLoadingMore, isFalse);
    expect(done.filteredBrowse.single.title, 'Naruto 20');
    await b.close();
  });
}
