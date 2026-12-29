import 'dart:async';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'provider_registry.dart';
import 'provider_repo_registry.dart';
import 'repo_extractor.dart';

/// Owner order 23 Dec 2026: this repository is the built-in default
/// for anime, film, comic and novel -- not Stremio. The manifest
/// currently lists anime + movie sources only (verified live
/// 23 Dec 2026: 5 anime, 6 movie, no manga/novel entries), so comic
/// and novel keep their existing real built-in/suggested sources;
/// no manga/novel source is invented from this index. The label the
/// user sees is [kDefaultRepoLabel]; the manifest's own name never
/// reaches the UI (seeded as the repo custom name, which wins).
const String kDefaultRepoUrl =
    'https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json';
const String kDefaultRepoLabel = 'Hutatsu';

/// Owner order 29 Dec 2026: second built-in Hutatsu repository
/// (JS QuickJS providers, bare-array index) + Aniyomi repository,
/// both ready to install with zero input.
const String kSecondDefaultRepoUrl =
    'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/index.json';
const String kSecondDefaultRepoLabel = 'Hutatsu Extension';
const String kDefaultAniyomiRepoUrl =
    'https://raw.githubusercontent.com/Cukurikik/Extension/repo';
const String kDefaultAniyomiRepoIndexUrl =
    'https://raw.githubusercontent.com/Cukurikik/Extension/repo/index.min.json';

/// Content categories whose default repository is [kDefaultRepoUrl].
const List<String> kDefaultRepoCategories = [
  'anime',
  'movie',
  'manga',
  'novel',
];

/// Default repository URL per category: one repository for all four.
const Map<String, String> kDefaultRepoUrlByCategory = {
  'anime': kDefaultRepoUrl,
  'movie': kDefaultRepoUrl,
  'manga': kDefaultRepoUrl,
  'novel': kDefaultRepoUrl,
};

/// Manifest source types this seed installs. Manga/novel entries, if
/// the index ever gains them, are not JS providers this registry can
/// load, so they are skipped rather than faked.
const Set<String> kDefaultRepoInstallTypes = {'anime', 'movie'};
const Set<String> kSecondDefaultRepoInstallTypes = {
  'anime',
  'movie',
  'drama',
};

class DefaultRepoSeedResult {
  const DefaultRepoSeedResult({
    required this.seeded,
    required this.installed,
    required this.failed,
    required this.skipped,
  });

  /// True once the marker is written (seed will not run again).
  final bool seeded;
  final int installed;
  final int failed;

  /// True when a previous seed already ran (user removals stick).
  final bool skipped;
}

/// Seeds the default repository once: adds the repo under the
/// Hutatsu label and installs its anime/movie sources enabled, so a
/// fresh install with zero input has real content. A marker box
/// makes it one-shot -- removing the repo or a source afterwards is
/// the user's choice and is never resurrected. A failed manifest
/// fetch writes no marker, so the next launch retries; per-source
/// install failures likewise leave the marker unset and already
/// installed sources are skipped on retry.
Future<DefaultRepoSeedResult> ensureDefaultRepoSeed({
  required ProviderReposRegistry repos,
  required ProviderRegistry registry,
  String repoUrl = kDefaultRepoUrl,
  String label = kDefaultRepoLabel,
  String marker = 'seeded_v1',
  Set<String> installTypes = kDefaultRepoInstallTypes,
  Future<void> Function(ExtractorId id, String jsSource)? onLoadExtractor,
}) async {
  const boxName = 'default_repo_seed';
  final box = Hive.isBoxOpen(boxName)
      ? Hive.box<Map>(boxName)
      : await openBoxSafely<Map>(boxName);
  if (box.get(marker)?['done'] == true) {
    return const DefaultRepoSeedResult(
      seeded: true,
      installed: 0,
      failed: 0,
      skipped: true,
    );
  }
  final ProviderRepo repo;
  try {
    repo = await repos.fetchAndCache(
      WebUrl(repoUrl),
      customName: label,
    );
  } catch (e) {
    ErrorReporting.debug('[DefaultRepoSeed] manifest fetch failed: $e');
    return const DefaultRepoSeedResult(
      seeded: false,
      installed: 0,
      failed: 1,
      skipped: false,
    );
  }
  var installed = 0;
  var failed = 0;
  for (final source in repo.sources) {
    if (!installTypes.contains(source.type)) continue;
    final key = ProviderRegistry.providerKey(
      RepoUrl(repoUrl),
      SourceId(source.id),
    );
    if (registry.isInstalledOnDevice(key)) {
      installed++;
      continue;
    }
    try {
      await registry.install(
        sourceId: SourceId(source.id),
        fileUrl: repos.resolveFileUrl(repo, source),
        repoUrl: RepoUrl(repoUrl),
        displayName: source.name,
        version: source.version,
        logoUrl: ImageUrl(
          ProviderReposRegistry.resolveLogoUrl(repo, source) ?? '',
        ),
      );
      installed++;
    } catch (e) {
      failed++;
      ErrorReporting.debug('[DefaultRepoSeed] install ${source.id} failed: $e');
    }
  }
  if (onLoadExtractor != null) {
    final exResult = await syncRepoExtractors(
      dio: repos.dio,
      manifestUrl: WebUrl(repoUrl),
      onLoadExtractor: onLoadExtractor,
    );
    if (exResult.failed > 0) {
      ErrorReporting.debug(
        '[DefaultRepoSeed] extractor sync had ${exResult.failed} failure(s)',
      );
    }
  }
  final done = failed == 0;
  if (done) {
    await box.put(marker, {'done': true});
  }
  return DefaultRepoSeedResult(
    seeded: done,
    installed: installed,
    failed: failed,
    skipped: false,
  );
}


/// Boot wiring: seed in the background so boot is never held on
/// the network. Failures are non-fatal and logged without the
/// index URL.
///
/// AY121 P0: this must NOT purge bundled entries. Boot order in
/// the injector is seedBuiltinSources() first -- which already
/// drops legacy bundled entries while keeping the shipped
/// built-ins, then installs them -- and this second. A
/// purgeBundled() with no keep-set here wiped every just-seeded
/// built-in source on every boot, so a fresh install showed no
/// built-in content.
Future<void> scheduleDefaultRepoSeed({
  required ProviderReposRegistry repos,
  required ProviderRegistry registry,
  Future<void> Function(ExtractorId id, String jsSource)? onLoadExtractor,
}) async {
  for (final seed in [
    ensureDefaultRepoSeed(repos: repos, registry: registry),
    ensureDefaultRepoSeed(
      repos: repos,
      registry: registry,
      repoUrl: kSecondDefaultRepoUrl,
      label: kSecondDefaultRepoLabel,
      marker: 'seeded_hutatsu_extensions_v1',
      installTypes: kSecondDefaultRepoInstallTypes,
      // Only the second (hutatsu-extensions) repo may ship repo
      // extractors; the first repo never receives this callback.
      onLoadExtractor: onLoadExtractor,
    ),
  ]) {
    unawaited(
      seed.catchError(
        (Object e) {
          ErrorReporting.debug('default repo seed failed (non-fatal): $e');
          return const DefaultRepoSeedResult(
            seeded: false,
            installed: 0,
            failed: 1,
            skipped: false,
          );
        },
      ),
    );
  }
}

/// Seeds the owner Aniyomi repository into `aniyomi_repos` once, so
/// its extensions are ready to install with zero input. Marker
/// makes user removal stick.
Future<bool> ensureDefaultAniyomiRepoSeed() async {
  const boxName = 'default_repo_seed';
  final markerBox = Hive.isBoxOpen(boxName)
      ? Hive.box<Map>(boxName)
      : await openBoxSafely<Map>(boxName);
  if (markerBox.get('seeded_aniyomi_v1')?['done'] == true) return false;
  final box = Hive.isBoxOpen('aniyomi_repos')
      ? Hive.box<String>('aniyomi_repos')
      : await openBoxSafely<String>('aniyomi_repos');
  if (!box.values.contains(kDefaultAniyomiRepoUrl)) {
    await box.add(kDefaultAniyomiRepoUrl);
  }
  await markerBox.put('seeded_aniyomi_v1', {'done': true});
  return true;
}
