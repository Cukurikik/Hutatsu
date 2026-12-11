// Redesign lanjutan (UI-OWNER-DESIGNS §1.12 + §4.6): Search — field cari
// metadata (surface + border hairline, aksen 1.5pt saat fokus) dan tombol
// filter bundar yang membuka sheet Filter.
//
// Harness mirrors search_voice_input_test.dart (same SearchScreen DI graph),
// minus the voice mocks: with no recogniser handler the mic stays hidden.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/ui/buttons.dart';
import 'package:hutatsu/core/zmode/metadata_repository.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/search_screen.dart';

import '../../support/picker_deps.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeSourceRepo implements SourceRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  List<({EntityId id, String name})> get loadedSources => const [];

  @override
  SourceId get sourceId => SourceId('fake-source');

  @override
  String displayName(SourceId id) => id;

  @override
  bool hasSource(SourceId id) => false;

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  void syncSearchCache() {}

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => const [];

  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) async => (items: const <MediaItem>[], outcome: SourceOutcome.ok);
}

/// Library scope (`ZModePrefs.setEnabled(true)` in setUp) builds the bloc
/// against the metadata catalogue — see `_repoForScope` in search_screen.dart
/// — so the harness must register one, same as search_scope_screen_test.dart.
/// Without it the bloc's `create` throws before the first frame.
class _FakeMetadataRepo implements MetadataRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  SourceId get sourceId => SourceId('zm');

  // The filter button asks before opening the sheet: a provider that cannot
  // filter gets a toast instead of controls that would not work.
  @override
  bool get supportsFilters => true;

  @override
  List<({EntityId id, String name})> get loadedSources => const [];

  @override
  String displayName(SourceId id) => id;

  @override
  bool hasSource(SourceId id) => false;

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => const [];
}

class _FakeMyListStore implements MyListStore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<MediaItem> all() => const [];

  @override
  bool contains(MediaItem m) => false;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

class _FakeHealth implements SourceHealthStore {
  @override
  bool isSkippable(EntityId id) => false;

  @override
  SourceHealth statusOf(EntityId id) => SourceHealth.ok;

  @override
  Future<void> record(
    EntityId id,
    SourceOutcome outcome, {
    int? responseMs,
  }) async {}

  @override
  Future<void> clear(EntityId id) async {}

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeHistory extends SearchHistory {
  @override
  List<String> recent() => const [];

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('search_redesign');
    Hive.init(dir.path);
    await SearchHistory.init();
    await SearchPrefs.init();
    await SearchSourcePrefs.init();
    await ZModePrefs.init();
    await ZModePrefs.setEnabled(true);
    await registerPickerDeps();

    final repo = _FakeSourceRepo();
    sl.registerSingleton<SearchHistory>(_FakeHistory());
    sl.registerSingleton<SearchPrefs>(SearchPrefs());
    sl.registerSingleton<SearchSourcePrefs>(SearchSourcePrefs());
    sl.registerSingleton<SourceHealthStore>(_FakeHealth());
    sl.registerSingleton<SourceRepository>(repo);
    sl.registerSingleton<CatalogueRepository>(repo);
    sl.registerSingleton<MetadataRepository>(_FakeMetadataRepo());
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<TitleSuggestionService>(TitleSuggestionService(Dio()));
  });

  tearDown(() async {
    await disposePickerDeps();
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpSearch(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: BlocProvider<ActiveSourceCubit>.value(
          value: sl<ActiveSourceCubit>(),
          child: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('library search field renders with surface + hairline border',
      (tester) async {
    await pumpSearch(tester);

    // The field autofocuses on open, which paints the accent border; the
    // hairline border is the idle state, so drop focus before asserting it.
    FocusManager.instance.primaryFocus?.unfocus();
    // One pump does not flush the focus change into the decoration; settle
    // so the idle (hairline) border is actually painted before asserting.
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.hintText, 'Search anime');
    final box = find.ancestor(
      of: find.byType(TextField),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == AppColors.surface,
      ),
    );
    expect(box, findsOneWidget);
    final decoration =
        tester.widget<DecoratedBox>(box).decoration as BoxDecoration;
    expect(decoration.border, isA<Border>());
    expect(
      (decoration.border as Border).top.color,
      AppColors.hairline,
    );
    expect(decoration.borderRadius, BorderRadius.circular(16));
  });

  testWidgets('filter button opens the Filter sheet with a white Apply pill',
      (tester) async {
    await pumpSearch(tester);

    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();

    expect(find.text('Filters'), findsOneWidget);
    final apply = tester.widget<PrimaryButton>(
      find.ancestor(
        of: find.text('Apply'),
        matching: find.byType(PrimaryButton),
      ),
    );
    expect(apply.label, 'Apply');
    expect(apply.pill, isTrue);
  });

  testWidgets('empty state invites a search', (tester) async {
    await pumpSearch(tester);

    expect(find.text('Search for something to watch'), findsOneWidget);
    expect(find.byKey(const ValueKey('search_schedule_action')), findsOneWidget);
  });
}
