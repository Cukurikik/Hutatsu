import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

import '../cache/index_cache.dart';
import '../extension_adapter/mangayomi_lnreader_unified_catalog.dart';
import '../error/exceptions.dart';
import '../models/source_pref.dart';
import '../profiles/profile_sources.dart';
import '../aniyomi/aniyomi_source_info.dart'
    show normalizeCloudflareSolveUrl;
import '../provider/cf_solve_needed.dart';
import '../network/update_service.dart';
import '../provider/suggested_repo_url.dart';
import 'mangayomi_provider.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class MangayomiManager extends ChangeNotifier {
  MangayomiManager(
    this.service, {
    this.profiles,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
  }) : _indexCache = indexCache,
       _indexFetcher = indexFetcher {
    // Switching profile or editing a list changes what every screen shows.
    profiles?.revision.addListener(_changed);
  }

  final MangayomiExtensionService service;

  /// Ronde 55 persistent index cache. Null keeps the bridge
  /// service's own fetch (unit tests with a fake service);
  /// production injects the shared cache + a Dio transport so
  /// each index file gets TTL/ETag/stale-on-error while parsing
  /// stays with the bridge's own parser.
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;
  final Map<Uri, IndexCacheFreshness> _catalogueStatus = {};

  IndexCacheFreshness? catalogueStatus(Uri repository) =>
      _catalogueStatus[repository];
  bool catalogueIsStale(Uri repository) =>
      _catalogueStatus[repository] == IndexCacheFreshness.stale;

  /// Which profile has which source and repo. Null = one shared list (tests).
  /// The code files are installed once; this only decides what each profile
  /// sees, and may add or remove.
  final ProfileSources? profiles;

  bool owns(SourceId sourceId) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsMg, sourceId);

  /// A profile on the main profile's list can look but not change it.
  void _requireOwnList() {
    if (profiles?.isLocked ?? false) throw const SourcesLockedException();
  }

  final Map<String, InstalledMangayomiSource> _installed = {};
  final Map<Uri, List<MangayomiSource>> _catalogues = {};
  final Map<String, MangayomiProvider> _providers = {};
  final LinkedHashMap<String, _WorkerEntry> _workers = LinkedHashMap();
  final Map<String, Future<MangayomiRuntimeWorker>> _workerLoads = {};
  final FlutterSecureStorage _settings = const FlutterSecureStorage();
  List<Uri> _repositories = const [];
  var _initialized = false;
  var revision = 0;

  /// The sources the ACTIVE profile has.
  List<InstalledMangayomiSource> get installed =>
      List.unmodifiable(_installed.values.where((i) => owns(SourceId(i.source.key))));

  /// Every source installed on the device, whoever has it.
  List<InstalledMangayomiSource> get allInstalled =>
      List.unmodifiable(_installed.values);

  /// Every repo on the device, whoever added it (for a backup).
  List<Uri> get allRepositories => List.unmodifiable(_repositories);

  /// The repos the ACTIVE profile has added.
  List<Uri> get repositories => List.unmodifiable(
    _repositories.where(
      (u) =>
          profiles == null ||
          profiles!.isVisible(ProfileSources.nsMgRepo, '$u'),
    ),
  );
  List<MangayomiSource> get updates => mangayomiOutdatedSources(
    installed,
    [
      for (final entry in _catalogues.entries)
        if (repositories.contains(entry.key)) ...entry.value,
    ],
  );
  int get updateCount => updates.length;

  Future<void> init() async {
    if (_initialized) return;
    _repositories = await service.repositories();
    for (final item in await service.installed()) {
      _installed[item.source.key] = item;
    }
    _initialized = true;
  }

  MangayomiProvider? get(SourceId sourceId) {
    final item = _installed[sourceId];
    if (item == null) return null;
    return _providers.putIfAbsent(
      sourceId,
      () => MangayomiProvider(manager: this, installed: item),
    );
  }

  List<MangayomiProvider> get all => _installed.keys
      .where(((String v) => (owns)(SourceId(v))))
      .map(((String v) => (get)(SourceId(v))))
      .whereType<MangayomiProvider>()
      .toList();

  MangayomiSource? sourceFor(SourceId sourceId) => _installed[sourceId]?.source;

  List<MangayomiSource> catalogueFor(Uri repository) =>
      List.unmodifiable(_catalogues[repository] ?? const []);

  Future<List<MangayomiSource>> addRepository(Uri url) async {
    _requireOwnList();
    // Equivalence-aware: the same repo stored in another spelling (mirror
    // CDN, github-raw) — typically by another profile, so the suggestion
    // tile still offered Add — is claimed as the stored Uri, and its
    // catalogue refreshed from that entry, instead of registering a
    // second repository for the same index. Exact spelling unchanged.
    final stored = equivalentStoredRepoUrl(
      SuggestedRepoFormat.mangayomi,
      '$url',
      _repositories.map((u) => '$u'),
    );
    final effective = stored == null ? url : Uri.parse(stored);
    final existed = stored != null;
    // With the ronde-55 cache the catalogue comes from the
    // cached index files; the bridge service still registers
    // the repository (it exposes no register-only path, so its
    // own fetch runs once on this explicit add — refreshes and
    // auto-update never take that path).
    final cached = _indexCache == null
        ? null
        : await _fetchCatalogueCached(effective);
    final registered = await service.addRepository(effective);
    final sources = cached ?? registered;
    _repositories = await service.repositories();
    await profiles?.addOwner(
      ProfileSources.nsMgRepo,
      '$effective',
      alreadyOnDevice: existed,
    );
    _catalogues[effective] = sources;
    notifyListeners();
    return sources;
  }

  Future<List<MangayomiSource>> refreshRepository(
    Uri url, {
    bool force = false,
  }) async {
    // A failed refresh keeps the previous catalogue: the screen
    // labels it stale instead of rendering an empty repo.
    final sources = _indexCache == null
        ? await service.refreshRepository(url)
        : await _fetchCatalogueCached(url, force: force);
    _catalogues[url] = sources;
    notifyListeners();
    return sources;
  }

  static List<Uri> _indexUrls(Uri url) => url.path.endsWith('.json')
      ? [url]
      : [
          for (final name in [
            'index.json',
            'anime_index.json',
            'manga_index.json',
            'novel_index.json',
          ])
            url.replace(
              path:
                  '${url.path.endsWith('/') ? url.path : '${url.path}/'}$name',
            ),
        ];

  Future<List<MangayomiSource>> _fetchCatalogueCached(
    Uri url, {
    bool force = false,
  }) async {
    if (url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        url.hasQuery) {
      throw const FormatException(
        'Repository URL must use HTTPS without credentials, query, or fragment',
      );
    }
    final cache = _indexCache!;
    final indexes = _indexUrls(url);
    final sources = <String, MangayomiSource>{};
    var foundIndex = false;
    var freshness = IndexCacheFreshness.fresh;
    for (final index in indexes) {
      List<MangayomiSource>? parsed;
      IndexCacheResult result;
      try {
        result = await cache.getOrFetch(
          ecosystem: 'mangayomi',
          url: index,
          ttl: IndexCacheTtl.jsIndex,
          force: force,
          fetcher: _indexFetcher,
          maxBodyBytes: 5 * 1024 * 1024,
          validate: (bytes) {
            parsed = MangayomiRepository(index).parseIndex(
              utf8.decode(bytes),
            );
            return parsed!.isNotEmpty;
          },
        );
      } on IndexCacheException catch (e) {
        if (e.status == 404 && indexes.length > 1) continue;
        rethrow;
      }
      foundIndex = true;
      if (result.isStale) {
        freshness = IndexCacheFreshness.stale;
      } else if (result.freshness == IndexCacheFreshness.fetched &&
          freshness != IndexCacheFreshness.stale) {
        freshness = IndexCacheFreshness.fetched;
      } else if (result.freshness == IndexCacheFreshness.revalidated &&
          freshness == IndexCacheFreshness.fresh) {
        freshness = IndexCacheFreshness.revalidated;
      }
      final entries =
          parsed ??
          MangayomiRepository(index).parseIndex(utf8.decode(result.bytes));
      for (final source in entries) {
        final existing = sources[source.key];
        if (existing == null) {
          sources[source.key] = source;
        } else if (jsonEncode(existing.toManifest()) !=
            jsonEncode(source.toManifest())) {
          throw FormatException('Conflicting source ${source.name}');
        }
      }
    }
    if (!foundIndex) throw const FormatException('No repository index found');
    _catalogueStatus[url] = freshness;
    cache.recordRepoStatus('mangayomi', '$url', freshness);
    return List.unmodifiable(sources.values);
  }

  Future<void> removeRepository(Uri url) async {
    _requireOwnList();
    // Only this profile's copy goes; the repo is dropped when nobody has it.
    final p = profiles;
    if (p != null && !await p.removeOwner(ProfileSources.nsMgRepo, '$url')) {
      notifyListeners();
      return;
    }
    await service.removeRepository(url);
    _repositories = await service.repositories();
    _catalogues.remove(url);
    _catalogueStatus.remove(url);
    final cache = _indexCache;
    if (cache != null) {
      for (final index in _indexUrls(url)) {
        await cache.evict('mangayomi', index);
      }
    }
    notifyListeners();
  }

  Future<void> install(
    MangayomiSource source, {
    bool background = false,
  }) async {
    if (background) {
      // Ronde 55 auto-update: only an already-owned source's
      // newer version, no claim and no locked-profile refusal —
      // the profile already has this source on its list.
      if (!owns(SourceId(source.key))) {
        throw const SourcesLockedException();
      }
      final item = await service.install(source);
      await _dropWorker(SourceId(source.key));
      _installed[source.key] = item;
      _providers.remove(source.key);
      _changed();
      return;
    }
    _requireOwnList();
    final onDevice = _installed.containsKey(source.key);
    final p = profiles;
    if (p != null && onDevice && !owns(SourceId(source.key))) {
      // Already on the device for another profile: turning it on here needs no
      // download.
      await p.addOwner(ProfileSources.nsMg, source.key, alreadyOnDevice: true);
      _changed();
      return;
    }
    final item = await service.install(source);
    await _dropWorker(SourceId(source.key));
    _installed[source.key] = item;
    _providers.remove(source.key);
    await p?.addOwner(
      ProfileSources.nsMg,
      source.key,
      alreadyOnDevice: onDevice,
    );
    _changed();
  }

  Future<void> uninstall(SourceId sourceId) async {
    _requireOwnList();
    // Another profile may still have it: then only this profile's copy goes.
    final p = profiles;
    if (p != null && !await p.removeOwner(ProfileSources.nsMg, sourceId)) {
      _changed();
      return;
    }
    await service.uninstall(sourceId);
    await _dropWorker(sourceId);
    _installed.remove(sourceId);
    _providers.remove(sourceId);
    try {
      await _settings.delete(key: 'mangayomi:$sourceId');
    } catch (_) {}
    _changed();
  }

  Future<Map<String, dynamic>> _savedSettings(SourceId sourceId) async {
    try {
      final raw = await _settings.read(key: 'mangayomi:$sourceId');
      return raw == null
          ? {}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<List<SourcePref>> sourcePreferences(SourceId sourceId) async {
    List<dynamic> raw;
    try {
      raw = await run(sourceId, (worker) => worker.getSourcePreferences());
    } catch (error) {
      // Sources that never declare preferences have NO settings, not an
      // error — the JS base source throws "getSourcePreferences not
      // implemented" for them. Anything else is a real failure.
      if (!error.toString().contains('not implemented')) rethrow;
      raw = const [];
    }
    final saved = await _savedSettings(sourceId);
    return [
      for (final item in raw)
        if (item is Map && item['key'] is String)
          SourcePref.fromMap({
            ...item,
            'values': item['entryValues'] ?? item['values'] ?? const [],
            'value': saved.containsKey(item['key'])
                ? saved[item['key']]
                : item['value'],
          }),
    ];
  }

  Future<bool> setSourcePreference(
    SourceId sourceId,
    String key,
    Object? value,
  ) async {
    try {
      final saved = await _savedSettings(sourceId);
      saved[key] = value;
      await _settings.write(
        key: 'mangayomi:$sourceId',
        value: jsonEncode(saved),
      );
      await _dropWorker(sourceId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<T> run<T>(
    SourceId sourceId,
    Future<T> Function(MangayomiRuntimeWorker worker) operation,
  ) async {
    final entry = await _workerEntry(sourceId);
    entry.active++;
    try {
      return await operation(entry.worker);
    } on StateError catch (error, stackTrace) {
      final url = mangayomiCloudflareChallengeUrl(error);
      if (url == null) Error.throwWithStackTrace(error, stackTrace);
      CfSolveNeeded.needsSolve(HostName(Uri.parse(url).host), WebUrl(url), sourceId: sourceId);
      Error.throwWithStackTrace(CloudflareRequiredException(WebUrl(url)), stackTrace);
    } finally {
      entry.active--;
      await _trimWorkers();
    }
  }

  Future<MangayomiRuntimeWorker> _loadWorker(SourceId sourceId) async {
    final item = _installed[sourceId];
    if (item == null) throw StateError('Mangayomi source is not installed');
    final code = await item.codeFile.readAsString();
    return MangayomiRuntimeWorker(
      item.source.toRuntimeSource(),
      code,
      item.source.codeLanguage,
      preferences: await _savedSettings(sourceId),
    );
  }

  Future<_WorkerEntry> _workerEntry(SourceId sourceId) async {
    final existing = _workers.remove(sourceId);
    if (existing != null) {
      _workers[sourceId] = existing;
      return existing;
    }
    final worker = await (_workerLoads[sourceId] ??= _loadWorker(sourceId));
    _workerLoads.remove(sourceId);
    return _workers.putIfAbsent(sourceId, () => _WorkerEntry(worker));
  }

  Future<void> _trimWorkers() async {
    while (_workers.length > 2) {
      final idleKey = _workers.keys.firstWhere(
        (key) => _workers[key]!.active == 0,
        orElse: () => '',
      );
      if (idleKey.isEmpty) return;
      final entry = _workers.remove(idleKey)!;
      await entry.worker.dispose();
    }
  }

  Future<void> _dropWorker(SourceId sourceId) async {
    final entry = _workers.remove(sourceId);
    _workerLoads.remove(sourceId);
    if (entry != null) await entry.worker.dispose();
  }

  void _changed() {
    revision++;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final entry in _workers.values) {
      entry.worker.dispose();
    }
    _workers.clear();
    service.dispose();
    super.dispose();
  }
}

@visibleForTesting
CloudflareUrl? mangayomiCloudflareChallengeUrl(Object error) {
  if (error is! StateError) return null;
  const marker = 'Cloudflare challenge at ';
  final message = error.toString();
  final markerIndex = message.indexOf(marker);
  if (markerIndex < 0) return null;
  var url = message.substring(markerIndex + marker.length).trim();
  // Siklus78: sentence punctuation closing around the URL in the error
  // prose is not part of the challenge path — strip trailing
  // . , ; : ! ? and unbalanced closing brackets (a balanced pair in a
  // legitimate query stays).
  while (url.isNotEmpty) {
    final last = url[url.length - 1];
    if ('.,;:!?'.contains(last)) {
      url = url.substring(0, url.length - 1);
    } else if (last == ')' &&
        ')'.allMatches(url).length > '('.allMatches(url).length) {
      url = url.substring(0, url.length - 1);
    } else if (last == ']' &&
        ']'.allMatches(url).length > '['.allMatches(url).length) {
      url = url.substring(0, url.length - 1);
    } else {
      break;
    }
  }
  // Fail-closed (siklus76): same one S74 definition as every other solve
  // path; prose after the URL no longer extracts.
  final clean = normalizeCloudflareSolveUrl(url, '');
  if (clean.isEmpty) return null;
  return CloudflareUrl(clean);
}

class _WorkerEntry {
  _WorkerEntry(this.worker);
  final MangayomiRuntimeWorker worker;
  int active = 0;
}

/// Catalogue entries whose version no longer matches the installed copy —
/// the sources an "update extensions" pass should install.
List<MangayomiSource> mangayomiOutdatedSources(
  Iterable<InstalledMangayomiSource> installed,
  Iterable<MangayomiSource> catalogue,
) {
  final byKey = {for (final source in catalogue) source.key: source};
  return [
    for (final item in installed)
      if (byKey[item.source.key] case final source?
          when mangayomiVersionIsNewer(source.version, item.source.version))
        source,
  ];
}

bool mangayomiVersionIsNewer(String available, String installed) =>
    UpdateService.compareVersions(available, installed) > 0;

/// Adapter katalog gabungan Mangayomi+LNReader: permukaan ini yang
/// memegang tipe bridge, lapisan penyatuan tetap murni deklaratif.
extension MangayomiUnifiedCatalogEntry on MangayomiSource {
  UnifiedCatalogEntry get unifiedCatalogEntry => UnifiedCatalogEntry(
    ecosystem: UnifiedCatalogEcosystem.mangayomi,
    id: id.toString(),
    name: name,
    lang: language,
    version: version,
    kind: switch (contentType) {
      MangayomiContentType.manga => UnifiedCatalogKind.manga,
      MangayomiContentType.video => UnifiedCatalogKind.anime,
      MangayomiContentType.novel => UnifiedCatalogKind.novel,
    },
    siteUrl: baseUrl.toString(),
    codeUrl: codeUrl.toString(),
    iconUrl: iconUrl?.toString(),
    repositoryUrl: repository.toString(),
    nsfw: isNsfw,
    nsfwDeclared: true,
  );
}
