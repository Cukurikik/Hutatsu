// Fix 1: a Cloudflare challenge on the Detail path was silently swallowed by
// DetailCubit's bare `catch (_)` in load()/refresh() — the "solve Cloudflare"
// prompt only ever surfaced from Home. These tests exercise the two fixed
// paths directly: the exception Mihon/Aniyomi throw, and the novel-plugin
// latch fallback (LnReaderProvider.getDetail returns an empty detail rather
// than throwing, mirroring HomeCubit's own fallback for the same reason).

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/lnreader/novel_cloudflare.dart';
import 'package:hutatsu/core/metadata/metadata_enrichment.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/features/detail/cubit/detail_cubit.dart';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/models/media_extras.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeTitlePrefs extends TitlePrefsStore {
  @override
  String? category(String s, String u) => null;

  @override
  Future<void> setCategory(String s, String u, String c) async {}
}

/// Records every call instead of hitting the network — mirrors
/// detail_cubit_test.dart's fake so load()'s fire-and-forget `_enrich` never
/// touches DI singletons that aren't registered.
class _FakeMetadataEnrichment extends MetadataEnrichment {
  _FakeMetadataEnrichment() : super(Dio());

  @override
  Future<int?> resolveTmdbId(String title, String? year, bool isTv) async => null;

  @override
  Future<int?> resolveMalId(MediaDetail d) async => null;

  @override
  Future<int?> promoteMovieToAnimeMalId(MediaDetail d) async => null;

  @override
  Future<({List<CastMember> cast, List<MediaRelation> relations})> fetch(
    MediaDetail d,
  ) async => (cast: <CastMember>[], relations: <MediaRelation>[]);
}

/// `detail()` succeeds [succeedTimes] times (returning [ok]), then throws
/// [CloudflareRequiredException] on every call after — enough to drive both
/// load() (0 successes first) and refresh() (1 success, then the block).
class _CloudflareRepo implements SourceRepository {
  _CloudflareRepo(this.cfUrl, {this.ok, this.succeedTimes = 0});
  final WebUrl cfUrl;
  final MediaDetail? ok;
  final int succeedTimes;
  int calls = 0;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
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
  }) async {
    calls++;
    if (calls <= succeedTimes) return ok!;
    throw CloudflareRequiredException(WebUrl(cfUrl));
  }
}

/// Always succeeds with [okDetail] — the "nothing went wrong" control case.
class _NormalRepo implements SourceRepository {
  _NormalRepo(this.okDetail);
  final MediaDetail okDetail;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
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
  }) async => okDetail;
}

/// `detail()` succeeds but returns an EMPTY-title detail — what a novel
/// plugin's swallowed Cloudflare fetch failure looks like on the wire
/// (LnReaderProvider.getDetail's fallback), never an exception.
class _NovelLatchRepo implements SourceRepository {
  _NovelLatchRepo(this.url);
  final WebUrl url;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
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
  }) async => MediaDetail(
    id: EntityId(url),
    title: '',
    url: WebUrl(url),
    type: ProviderType.novel,
    sourceId: SourceId('lnr:test'),
  );
}

const _cfUrl = 'https://example.test/cf';

MediaDetail _detail({String title = 'Some Title'}) => MediaDetail(
  id: EntityId('t1'),
  title: title,
  url: WebUrl('http://test/t1'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);

void main() {
  setUp(() async {
    await sl.reset();
    sl.registerSingleton<MetadataEnrichment>(_FakeMetadataEnrichment());
  });

  tearDown(() async {
    await sl.reset();
    NovelCloudflare.clear();
  });

  test('load() exposes the Cloudflare URL instead of a generic error',
      () async {
    final cubit = DetailCubit(
      repo: _CloudflareRepo(WebUrl(_cfUrl)),
      url: WebUrl('http://test/t1'),
      prefs: _FakeTitlePrefs(),
    );
    await cubit.load();
    expect(cubit.state.cloudflareUrl, _cfUrl);
    expect(cubit.state, isA<DetailFailureState>());
    expect(
      (cubit.state as DetailFailureState).reason,
      isA<DetailCloudflareFailure>(),
    );
    expect(cubit.state.error, isNull,
        reason: 'a Cloudflare block is not the generic load_failed error');
    await cubit.close();
  });

  test('refresh() exposes the Cloudflare URL instead of a generic error',
      () async {
    final cubit = DetailCubit(
      repo: _CloudflareRepo(WebUrl(_cfUrl), ok: _detail(), succeedTimes: 1),
      url: WebUrl('http://test/t1'),
      prefs: _FakeTitlePrefs(),
    );
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cubit.state.cloudflareUrl, isNull);

    await cubit.refresh();
    // The content stays on screen under the solve overlay.
    expect(cubit.state, isA<DetailContentState>());
    expect(cubit.state.detail?.title, 'Some Title');
    expect(cubit.state.cloudflareUrl, _cfUrl);
    await cubit.close();
  });

  test('a normal load succeeds and sets no Cloudflare URL', () async {
    final cubit = DetailCubit(
      repo: _NormalRepo(_detail()),
      url: WebUrl('http://test/t1'),
      prefs: _FakeTitlePrefs(),
    );
    await cubit.load();
    expect(cubit.state, isA<DetailContentState>());
    expect(cubit.state.cloudflareUrl, isNull);
    await cubit.close();
  });

  test(
    'load() picks up the novel-plugin Cloudflare latch when the detail '
    'comes back empty instead of throwing',
    () async {
      NovelCloudflare.needsSolve(WebUrl(_cfUrl));
      final cubit = DetailCubit(
        repo: _NovelLatchRepo(WebUrl('http://novel.test/t1')),
        url: WebUrl('http://novel.test/t1'),
        prefs: _FakeTitlePrefs(),
      );
      await cubit.load();
      expect(cubit.state.cloudflareUrl, _cfUrl);
      await cubit.close();
    },
  );
}
