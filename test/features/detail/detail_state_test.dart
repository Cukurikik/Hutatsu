// The Detail state as a sealed phase hierarchy: loading, failure (with
// exactly one reason) and content (detail non-null by construction). The
// old flat state combined a status enum with nullable detail/error/
// cloudflareUrl fields, so impossible combinations were representable.
// These tests pin the phases, the transitions load()/refresh() drive
// between them, and the retention rules a reload/refresh relies on.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/metadata/metadata_enrichment.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_extras.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/cubit/detail_cubit.dart';

class _FakeTitlePrefs extends TitlePrefsStore {
  @override
  String? category(String s, String u) => null;

  @override
  Future<void> setCategory(String s, String u, String c) async {}
}

class _FakeMetadataEnrichment extends MetadataEnrichment {
  _FakeMetadataEnrichment() : super(Dio());

  @override
  Future<int?> resolveTmdbId(String title, String? year, bool isTv) async =>
      null;

  @override
  Future<int?> resolveMalId(MediaDetail d) async => null;

  @override
  Future<int?> promoteMovieToAnimeMalId(MediaDetail d) async => null;

  @override
  Future<({List<CastMember> cast, List<MediaRelation> relations})> fetch(
    MediaDetail d,
  ) async => (cast: <CastMember>[], relations: <MediaRelation>[]);
}

/// A scripted repository: each call runs the next step. A step may emit a
/// partial, return a detail, or throw — the three shapes load()/refresh()
/// actually meet.
class _ScriptedRepo implements SourceRepository {
  _ScriptedRepo(this.steps);
  final List<Future<MediaDetail> Function(void Function(MediaDetail)?)>
  steps;
  int calls = 0;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;
  @override
  Future<void> clearHttpCache() async {}

  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) {
    final step = steps[calls < steps.length ? calls : steps.length - 1];
    calls++;
    return step(onPartial);
  }
}

MediaDetail _detail({String title = 'Some Title'}) => MediaDetail(
  id: EntityId('t1'),
  title: title,
  url: WebUrl('http://test/t1'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);

DetailCubit _cubit(_ScriptedRepo repo) => DetailCubit(
  repo: repo,
  url: WebUrl('http://test/t1'),
  prefs: _FakeTitlePrefs(),
);

/// Exhaustive phase label — the switch has no default, so a new phase
/// would fail to compile here exactly as it would in the screens.
String _phase(DetailState state) => switch (state) {
  DetailLoadingState() => 'loading',
  DetailFailureState(reason: DetailLoadFailure(:final code)) => 'failed:$code',
  DetailFailureState(reason: DetailCloudflareFailure()) => 'failed:cloudflare',
  DetailContentState(cloudflareUrl: final url?) => 'content+cloudflare:$url',
  DetailContentState() => 'content',
};

void main() {
  setUp(() async {
    await sl.reset();
    sl.registerSingleton<MetadataEnrichment>(_FakeMetadataEnrichment());
  });

  tearDown(() async {
    await sl.reset();
  });

  group('phases carry only their own data', () {
    test('loading has no detail, error or Cloudflare URL', () {
      const state = DetailLoadingState();
      expect(_phase(state), 'loading');
      expect(state.detail, isNull);
      expect(state.error, isNull);
      expect(state.cloudflareUrl, isNull);
      expect(state.cast, isEmpty);
      expect(state.episodesLoading, isFalse);
    });

    test('a coded failure has a code and no Cloudflare URL', () {
      const state = DetailFailureState(reason: DetailLoadFailure('offline'));
      expect(_phase(state), 'failed:offline');
      expect(state.error, 'offline');
      expect(state.cloudflareUrl, isNull);
    });

    test('a Cloudflare failure has a URL and no error code', () {
      const state = DetailFailureState(
        reason: DetailCloudflareFailure(CloudflareUrl('https://x.test/cf')),
      );
      expect(_phase(state), 'failed:cloudflare');
      expect(state.error, isNull);
      expect(state.cloudflareUrl, 'https://x.test/cf');
    });

    test('content always has its detail', () {
      final state = DetailContentState(
        data: DetailContentData(detail: _detail()),
      );
      expect(_phase(state), 'content');
      expect(state.detail.title, 'Some Title');
      expect(state.error, isNull);
      expect(state.cloudflareUrl, isNull);
    });

    test('extrasLoading is part of the value', () {
      // The old flat state's props omitted extrasLoading, so an
      // extras-only emit compared equal and was dropped by the cubit.
      final a = DetailContentState(data: DetailContentData(detail: _detail()));
      final b = DetailContentState(
        data: DetailContentData(detail: _detail(), extrasLoading: true),
      );
      expect(a, isNot(b));
    });

    test('withCommon and withSnapshot keep the phase', () {
      const failure = DetailFailureState(reason: DetailLoadFailure('offline'));
      final moved = failure.withCommon(selectedSeason: 3, descExpanded: true);
      expect(moved, isA<DetailFailureState>());
      expect(moved.selectedSeason, 3);
      expect(moved.descExpanded, isTrue);
      expect(moved.error, 'offline');

      final content = DetailContentState(
        data: DetailContentData(detail: _detail()),
        cloudflareUrl: const CloudflareUrl('https://x.test/cf'),
      );
      final patched = content.withSnapshot(
        content.data.copyWith(cast: const [CastMember(name: 'Someone')]),
      );
      expect(patched, isA<DetailContentState>());
      expect(patched.cloudflareUrl, 'https://x.test/cf');
      expect(patched.cast.single.name, 'Someone');
    });
  });

  group('load transitions', () {
    test('loading -> content', () async {
      final gate = Completer<MediaDetail>();
      final cubit = _cubit(_ScriptedRepo([(_) => gate.future]));
      expect(cubit.state, isA<DetailLoadingState>());

      final loading = cubit.load();
      expect(cubit.state, isA<DetailLoadingState>());
      gate.complete(_detail());
      await loading;

      expect(cubit.state, isA<DetailContentState>());
      expect(cubit.state.detail?.title, 'Some Title');
      expect(cubit.state.episodesLoading, isFalse);
      await cubit.close();
    });

    test('loading -> failure, then retry -> content', () async {
      final cubit = _cubit(
        _ScriptedRepo([
          (_) async => throw StateError('boom'),
          (_) async => _detail(),
        ]),
      );
      await cubit.load();
      expect(cubit.state, isA<DetailFailureState>());
      expect(cubit.state.error, 'load_failed');
      expect(cubit.state.detail, isNull);

      await cubit.load();
      expect(cubit.state, isA<DetailContentState>());
      expect(cubit.state.error, isNull);
      await cubit.close();
    });

    test('a partial lands as content with episodes still loading', () async {
      final gate = Completer<MediaDetail>();
      final cubit = _cubit(
        _ScriptedRepo([
          (onPartial) {
            onPartial?.call(_detail(title: 'Partial'));
            return gate.future;
          },
        ]),
      );
      final loading = cubit.load();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state, isA<DetailContentState>());
      expect(cubit.state.detail?.title, 'Partial');
      expect(cubit.state.episodesLoading, isTrue);

      gate.complete(_detail(title: 'Final'));
      await loading;
      expect(cubit.state.detail?.title, 'Final');
      expect(cubit.state.episodesLoading, isFalse);
      await cubit.close();
    });

    test('a failure after a partial retains the partial', () async {
      final cubit = _cubit(
        _ScriptedRepo([
          (onPartial) async {
            onPartial?.call(_detail(title: 'Partial'));
            throw StateError('source match died');
          },
        ]),
      );
      await cubit.load();
      expect(cubit.state, isA<DetailFailureState>());
      expect(cubit.state.detail?.title, 'Partial');
      expect(cubit.state.episodesLoading, isFalse);
      await cubit.close();
    });
  });

  group('refresh transitions', () {
    test('a failed refresh keeps the content on screen', () async {
      final cubit = _cubit(
        _ScriptedRepo([
          (_) async => _detail(),
          (_) async => throw StateError('boom'),
        ]),
      );
      await cubit.load();
      await cubit.refresh();
      expect(cubit.state, isA<DetailContentState>());
      expect(cubit.state.detail?.title, 'Some Title');
      expect(cubit.state.error, isNull);
      await cubit.close();
    });

    test(
      'a Cloudflare refresh overlays the content; success clears it',
      () async {
        final cubit = _cubit(
          _ScriptedRepo([
            (_) async => _detail(),
            (_) async =>
                throw CloudflareRequiredException(
                  WebUrl('https://x.test/cf'),
                ),
            (_) async => _detail(title: 'Fresh'),
          ]),
        );
        await cubit.load();
        await cubit.refresh();
        expect(cubit.state, isA<DetailContentState>());
        expect(cubit.state.cloudflareUrl, 'https://x.test/cf');
        expect(cubit.state.detail?.title, 'Some Title');

        await cubit.refresh();
        expect(cubit.state, isA<DetailContentState>());
        expect(cubit.state.cloudflareUrl, isNull);
        expect(cubit.state.detail?.title, 'Fresh');
        await cubit.close();
      },
    );

    test('refresh from a failure can land content', () async {
      final cubit = _cubit(
        _ScriptedRepo([
          (_) async => throw StateError('boom'),
          (_) async => _detail(),
        ]),
      );
      await cubit.load();
      expect(cubit.state, isA<DetailFailureState>());
      await cubit.refresh();
      expect(cubit.state, isA<DetailContentState>());
      await cubit.close();
    });

    test('a failed refresh from a failure re-derives the reason', () async {
      final cubit = _cubit(
        _ScriptedRepo([
          (_) async => throw StateError('boom'),
          (_) async =>
              throw CloudflareRequiredException(WebUrl('https://x.test/cf')),
        ]),
      );
      await cubit.load();
      expect(cubit.state.error, 'load_failed');
      await cubit.refresh();
      expect(cubit.state, isA<DetailFailureState>());
      expect(cubit.state.cloudflareUrl, 'https://x.test/cf');
      expect(cubit.state.error, isNull);
      await cubit.close();
    });
  });

  test('season/description choices survive a reload', () async {
    final cubit = _cubit(
      _ScriptedRepo([(_) async => _detail(), (_) async => _detail()]),
    );
    await cubit.load();
    cubit.selectSeason(2);
    cubit.toggleDesc();
    await cubit.load();
    expect(cubit.state, isA<DetailContentState>());
    expect(cubit.state.selectedSeason, 2);
    expect(cubit.state.descExpanded, isTrue);
    await cubit.close();
  });
}
