import 'dart:async';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'package:hutatsu/core/extensions/secondary_extension_client.dart';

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

/// One-shot seed marker for the second repo (box `default_repo_seed`).
/// Marker done + repo absent from the registry means the user removed
/// it, so extractor sync must stop too; marker not done means the seed
/// is still pending (fresh install), so sync must not be skipped.
const String kSecondDefaultRepoSeedMarker = 'seeded_hutatsu_extensions_v1';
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


/// Sync record for the second repo: source id -> last synced version.
/// Lets every boot install providers the repo gained since the last
/// launch and update installed ones, without resurrecting a source
/// the user uninstalled (a known id that is no longer installed is
/// left alone) or a repo the user removed (seed marker done + repo
/// absent skips the whole sync, same rule as extractor sync).
const String kSecondDefaultRepoSyncMarker = 'synced_hutatsu_extensions_v1';

/// Every-boot synchronization of `Cukurikik/hutatsu-extensions` into
/// the app. The one-shot seed alone froze existing installs at the
/// index of their first launch: providers added to the repo later
/// (14 -> 35 entries by 30 Dec 2026) never reached them. This sync
/// fetches the live index each boot, installs new anime/movie/drama
/// entries, force-updates installed entries whose index version is
/// newer, and records what it synced. Music entries stay skipped:
/// the app ships its own built-in radio surface for that catalog.
/// Failures are per-source and retried next boot; nothing is
/// recorded for a source whose install failed.
Future<DefaultRepoSeedResult> syncSecondDefaultRepo({
  required ProviderReposRegistry repos,
  required ProviderRegistry registry,
}) async {
  const boxName = 'default_repo_seed';
  final box = Hive.isBoxOpen(boxName)
      ? Hive.box<Map>(boxName)
      : await openBoxSafely<Map>(boxName);
  final seedDone = box.get(kSecondDefaultRepoSeedMarker)?['done'] == true;
  if (seedDone && !repos.has(const WebUrl(kSecondDefaultRepoUrl))) {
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
      const WebUrl(kSecondDefaultRepoUrl),
      customName: kSecondDefaultRepoLabel,
    );
  } catch (e) {
    ErrorReporting.debug('[DefaultRepoSeed] second repo sync fetch failed: $e');
    return const DefaultRepoSeedResult(
      seeded: false,
      installed: 0,
      failed: 1,
      skipped: false,
    );
  }
  final synced = <String, String>{
    for (final e
        in (box.get(kSecondDefaultRepoSyncMarker)?['entries'] as Map? ??
                const {})
            .entries)
      e.key.toString(): e.value.toString(),
  };
  final installedVersions = <String, String>{
    for (final e in registry.getAllInstalled())
      if (e.originRepoUrl == const RepoUrl(kSecondDefaultRepoUrl))
        e.name: e.version,
  };
  var installed = 0;
  var failed = 0;
  for (final source in repo.sources) {
    if (!kSecondDefaultRepoInstallTypes.contains(source.type)) continue;
    final id = source.id.toString();
    final known = synced[id];
    final onDevice = installedVersions[id];
    if (known != null && onDevice == null) continue; // user uninstalled
    if (onDevice != null &&
        !isProviderVersionNewer(source.version, onDevice)) {
      synced[id] = source.version;
      continue;
    }
    try {
      await registry.install(
        sourceId: SourceId(source.id),
        fileUrl: repos.resolveFileUrl(repo, source),
        repoUrl: const RepoUrl(kSecondDefaultRepoUrl),
        displayName: source.name,
        version: source.version,
        logoUrl: ImageUrl(
          ProviderReposRegistry.resolveLogoUrl(repo, source) ?? '',
        ),
        force: onDevice != null,
        claim: onDevice == null,
      );
      synced[id] = source.version;
      installed++;
    } catch (e) {
      failed++;
      ErrorReporting.debug('[DefaultRepoSeed] sync install $id failed: $e');
    }
  }
  await box.put(kSecondDefaultRepoSyncMarker, {'entries': synced});
  if (failed == 0 && !seedDone) {
    await box.put(kSecondDefaultRepoSeedMarker, {'done': true});
  }
  return DefaultRepoSeedResult(
    seeded: failed == 0,
    installed: installed,
    failed: failed,
    skipped: false,
  );
}

void _logNonFatal(String what, Object e) =>
    ErrorReporting.debug('$what failed (non-fatal): $e');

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
  unawaited(
    ensureDefaultRepoSeed(repos: repos, registry: registry).catchError(
      (Object e) {
        _logNonFatal('default repo seed', e);
        return const DefaultRepoSeedResult(
          seeded: false,
          installed: 0,
          failed: 1,
          skipped: false,
        );
      },
    ),
  );
  // The second repo syncs every boot (new + updated providers from
  // the live index), not just on first launch.
  final secondSeed = syncSecondDefaultRepo(
    repos: repos,
    registry: registry,
  ).catchError((Object e) {
    _logNonFatal('second repo sync', e);
    return const DefaultRepoSeedResult(
      seeded: false,
      installed: 0,
      failed: 1,
      skipped: false,
    );
  });
  // Extractors live only in the JS runtime, so they must be
  // re-synced every boot -- independent of the one-shot seed
  // marker above. Only the second repo ships repo extractors.
  // Sync is chained AFTER the second seed settles (still unawaited
  // at this level, so boot never waits on the network): on a fresh
  // install the repo is registered by then, and the removal check
  // in syncDefaultRepoExtractors can tell "user removed it"
  // (marker done, repo absent) from "seed still pending".
  if (onLoadExtractor != null) {
    unawaited(
      secondSeed.then(
        (_) => syncDefaultRepoExtractors(
          repos: repos,
          onLoadExtractor: onLoadExtractor,
        ),
      ).catchError((Object e) {
        _logNonFatal('repo extractor sync', e);
        return const ExtractorSyncResult(
          loaded: 0,
          failed: 1,
          notFound: false,
        );
      }),
    );
  } else {
    unawaited(secondSeed);
  }
  // Secondary extension APKs (Model B): discover trusted installed
  // packages at boot so the host side of the AIDL bridge is live,
  // not just compiled in. Non-fatal everywhere: no channel on
  // non-Android, no packages installed, or an untrusted signer all
  // simply discover nothing.
  unawaited(
    SecondaryExtensionClient()
        .discoverExtensions()
        .then(
          (found) => ErrorReporting.debug(
            '[SecondaryExtensions] discovered ${found.length} trusted '
            'extension APK(s)',
          ),
        )
        .catchError((Object e) => _logNonFatal('secondary discovery', e)),
  );
}

/// Hive box holding the last successfully downloaded repo
/// extractor JS, keyed by manifest URL, for offline boots.
const String kRepoExtractorCacheBox = 'repo_extractor_cache';

/// Syncs the second repo's extractors into the JS runtime. Runs
/// every boot (also when the seed marker is already done), in the
/// background from [scheduleDefaultRepoSeed], chained after the
/// second seed settles. Fresh downloads are cached; when the wire
/// fails, the cache is loaded instead so an offline boot keeps
/// yesterday's extractors. A proven 404 clears the cache (repo
/// declares no extractors anymore). No URL is logged.
///
/// Removal sticks: marker done + repo no longer registered means
/// the user removed "Hutatsu Extension", so nothing is fetched or
/// loaded and the cached JS is deleted. Marker not done (fresh
/// install, seed pending or failed) is NOT a removal and sync
/// proceeds.
Future<ExtractorSyncResult> syncDefaultRepoExtractors({
  required ProviderReposRegistry repos,
  required Future<void> Function(ExtractorId id, String jsSource)
      onLoadExtractor,
}) async {
  final box = Hive.isBoxOpen(kRepoExtractorCacheBox)
      ? Hive.box<Map>(kRepoExtractorCacheBox)
      : await openBoxSafely<Map>(kRepoExtractorCacheBox);
  const markerBoxName = 'default_repo_seed';
  final markerBox = Hive.isBoxOpen(markerBoxName)
      ? Hive.box<Map>(markerBoxName)
      : await openBoxSafely<Map>(markerBoxName);
  final seedDone =
      markerBox.get(kSecondDefaultRepoSeedMarker)?['done'] == true;
  if (seedDone && !repos.has(const WebUrl(kSecondDefaultRepoUrl))) {
    await box.delete(kSecondDefaultRepoUrl);
    return const ExtractorSyncResult(
      loaded: 0,
      failed: 0,
      notFound: false,
      skippedRemoved: true,
    );
  }
  final loadedIds = <String>{};
  final fresh = <Map<String, Object?>>[];
  final result = await syncRepoExtractors(
    dio: repos.dio,
    manifestUrl: const WebUrl(kSecondDefaultRepoUrl),
    onLoadExtractor: (id, js) async {
      loadedIds.add(id);
      await onLoadExtractor(id, js);
    },
    onCacheExtractor: (ex, js) async {
      fresh.add({...ex.toJson(), 'js': js});
    },
  );
  if (result.notFound) {
    await box.delete(kSecondDefaultRepoUrl);
    return result;
  }
  if (fresh.isNotEmpty) {
    await box.put(kSecondDefaultRepoUrl, {'entries': fresh});
  }
  if (result.failed == 0) return result;
  // Wire failed (offline/5xx/partial): fall back to cached JS for
  // every extractor not already loaded fresh this boot.
  final cached = box.get(kSecondDefaultRepoUrl)?['entries'];
  if (cached is! List) return result;
  var fromCache = 0;
  for (final entry in cached.whereType<Map>()) {
    final id = entry['id'] as String? ?? '';
    final js = entry['js'] as String? ?? '';
    final hosts = (entry['hosts'] as List? ?? const [])
        .whereType<String>()
        .toList();
    if (id.isEmpty || js.trim().isEmpty || loadedIds.contains(id)) {
      continue;
    }
    if (hosts.any(kBundledExtractorHosts.contains)) continue;
    try {
      await onLoadExtractor(ExtractorId(id), js);
      fromCache++;
    } catch (e) {
      _logNonFatal('repo extractor cache load $id', e);
    }
  }
  return ExtractorSyncResult(
    loaded: result.loaded + fromCache,
    failed: result.failed,
    notFound: false,
    skippedReserved: result.skippedReserved,
    fromCache: fromCache,
  );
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
