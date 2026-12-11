import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/zmode/zmode_source_prefs.dart';
import 'package:hutatsu/core/zmode/source_matcher.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/detail/cubit/wrong_title_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Src implements SourceRepository {
  _Src({this.fail = false, this.byQuery = const {}, this.pending = const {}});
  final bool fail;
  final searched = <String>[];
  final queries = <String>[];
  final Map<String, List<MediaItem>> byQuery;
  final Map<String, Completer<List<MediaItem>>> pending;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;
  @override
  String baseUrlFor(SourceId id) =>
      id.startsWith('ani:') || id.startsWith('mihon:') || id.startsWith('lnr:')
      ? 'https://example.test'
      : '';
  @override
  bool hasSource(SourceId sourceId) => true;
  @override
  Future<List<MediaItem>> search(
    String q, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    searched.add(sourceId!);
    queries.add(q);
    if (fail) throw StateError('dead');
    if (pending[q] case final completer?) return completer.future;
    if (byQuery.containsKey(q)) return byQuery[q]!;
    return [
      MediaItem(
        id: EntityId('fmab'),
        title: 'FMA: Brotherhood',
        url: WebUrl('https://$sourceId/fmab'),
        type: ProviderType.anime,
        sourceId: SourceId(sourceId),
      ),
    ];
  }
}

/// The results a phase carries; initial carries none.
List<MediaItem> _results(WrongTitleCubit c) => switch (c.state) {
  WrongTitleInitial() => const [],
  WrongTitleSearching(:final results) => results,
  WrongTitleResults(:final results) => results,
};

void main() {
  late Directory dir;
  late MatchStore store;
  late ZSourcePrefs prefs;
  const fma = ZCanonical(ZKind.anime, EntityId('mal:5114'));

  WrongTitleCubit build(_Src src, {SourceId sourceId = const SourceId('allanime')}) =>
      WrongTitleCubit(
        sources: src,
        matcher: SourceMatcher(
          sources: src,
          store: store,
          prefs: prefs,
          candidates: (_) => [
            (id: EntityId('allanime'), name: 'AllAnime'),
            (id: EntityId('hianime'), name: 'HiAnime'),
          ],
        ),
        canonical: fma,
        sourceId: SourceId(sourceId),
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wrongshow_cubit');
    Hive.init(dir.path);
    store = await MatchStore.open();
    prefs = await ZSourcePrefs.open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('starts with no results, scoped to the given source', () {
    final c = build(_Src());
    expect(c.sourceId, 'allanime');
    expect(_results(c), isEmpty);
    expect(c.state, isA<WrongTitleInitial>());
  });

  test('search only ever searches the fixed source', () async {
    final src = _Src();
    final c = build(src, sourceId: SourceId('hianime'));
    await c.search('fma');
    expect(src.searched, ['hianime']);
    expect(_results(c).single.sourceId, 'hianime');
    expect(c.state, isA<WrongTitleResults>());
  });

  test('a dead source empties results instead of throwing', () async {
    final c = build(_Src(fail: true));
    await c.search('fma');
    expect(_results(c), isEmpty);
    expect(c.state, isA<WrongTitleResults>());
  });

  test(
    'retries up to three metadata aliases and merges results as they arrive',
    () async {
      final aliasSearch = Completer<List<MediaItem>>();
      final first = MediaItem(
        id: EntityId('unrelated'),
        title: 'Unrelated result',
        url: WebUrl('https://hianime/unrelated'),
        type: ProviderType.anime,
        sourceId: SourceId('hianime'),
      );
      final duplicate = MediaItem(
        id: EntityId('unrelated-copy'),
        title: 'Unrelated result',
        url: WebUrl('https://hianime/unrelated'),
        type: ProviderType.anime,
        sourceId: SourceId('hianime'),
      );
      const japaneseTitle = '鋼の錬金術師';
      final correct = MediaItem(
        id: EntityId('fma'),
        title: japaneseTitle,
        url: WebUrl('https://hianime/fma'),
        type: ProviderType.anime,
        sourceId: SourceId('hianime'),
      );
      final src = _Src(
        byQuery: {
          'English title': [first],
          'Romaji title': [duplicate],
        },
        pending: {japaneseTitle: aliasSearch},
      );
      final c = build(src, sourceId: SourceId('hianime'));

      final search = c.search(
        'English title',
        retryWithMetadataAliases: true,
        metadataAliases: const [
          'English title',
          'Romaji title',
          japaneseTitle,
          'Synonym one',
          'Synonym two',
        ],
      );
      await Future<void>.delayed(Duration.zero);

      expect(src.queries, ['English title', 'Romaji title', japaneseTitle]);
      expect((c.state as WrongTitleSearching).query, 'English title');
      expect(c.state, isA<WrongTitleSearching>());
      expect(_results(c), [first], reason: 'primary results stay visible');

      aliasSearch.complete([correct]);
      await search;

      expect(src.queries, ['English title', 'Romaji title', japaneseTitle]);
      expect(_results(c), [first, correct]);
      expect(c.state, isA<WrongTitleResults>());
    },
  );

  test(
    'does not retry aliases when a clear metadata-title match exists',
    () async {
      final result = MediaItem(
        id: EntityId('fma'),
        title: '鋼の錬金術師',
        url: WebUrl('https://hianime/fma'),
        type: ProviderType.anime,
        sourceId: SourceId('hianime'),
      );
      final src = _Src(
        byQuery: {
          'English title': [result],
        },
      );
      final c = build(src, sourceId: SourceId('hianime'));

      await c.search(
        'English title',
        retryWithMetadataAliases: true,
        metadataAliases: const ['鋼の錬金術師', 'Romaji title'],
      );

      expect(src.queries, ['English title']);
      expect(_results(c), [result]);
      expect(c.state, isA<WrongTitleResults>());
    },
  );

  test(
    'manual searches remain literal and do not retry metadata aliases',
    () async {
      final src = _Src();
      final c = build(src, sourceId: SourceId('hianime'));

      await c.search('my typed query');

      expect(src.queries, ['my typed query']);
    },
  );

  test('alias fallback makes at most three additional requests', () async {
    final src = _Src(byQuery: {'Main title': const []});
    final c = build(src, sourceId: SourceId('hianime'));

    await c.search(
      'Main title',
      retryWithMetadataAliases: true,
      metadataAliases: const [
        'Main title',
        'Alias one',
        'Alias two',
        'Alias three',
        'Alias four',
      ],
    );

    expect(src.queries, [
      'Main title',
      'Alias one',
      'Alias two',
      'Alias three',
    ]);
  });

  test(
    'changing source retries aliases only on the newly selected source',
    () async {
      final src = _Src(byQuery: {'Main title': const []});
      final c = build(src);

      await c.search(
        'Main title',
        retryWithMetadataAliases: true,
        metadataAliases: const ['Alias title'],
      );
      await c.setSource(EntityId('hianime'));

      expect(src.queries, [
        'Main title',
        'Alias title',
        'Main title',
        'Alias title',
      ]);
      expect(src.searched, ['allanime', 'allanime', 'hianime', 'hianime']);
    },
  );

  test('choose pins the pick for its source', () async {
    final c = build(_Src(), sourceId: SourceId('hianime'));
    await c.search('fma');
    final m = await c.choose(_results(c).single);
    expect(m.pinned, isTrue);
    expect(store.get(fma, SourceId('hianime'))?.showId, 'fmab');
    // For this title only — the kind default is not a place to record one
    // show's correction.
    expect(prefs.get(fma.kind), isNull);
  });
}
