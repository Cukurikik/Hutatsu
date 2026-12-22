import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'nuvio_repo_url.dart';
import '../async/serial_queue.dart';
import '../cache/index_cache.dart';
import '../async/single_flight.dart';
import '../models/video_source.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../platform/platform_info.dart';
import '../profiles/profile_sources.dart';
import '../repository/repo_lifecycle.dart';
import '../provider/provider_manager.dart';
import '../zmode/video_catalogue.dart';
import 'nuvio_manifest.dart';
import 'nuvio_provider.dart';
import 'nuvio_ref.dart';
import 'nuvio_stream_mapping.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// One installed Nuvio plugin repository, as stored.
class NuvioRepo {
  const NuvioRepo({
    required this.key,
    required this.url,
    required this.name,
    required this.version,
    required this.scrapers,
    required this.userEnabled,
    this.enabledByProfile = const {},
  });

  /// Normalised manifest URL — the de-duplication key shared with
  /// the suggestion tile (`nuvioRepoUrlKey`, shared with the nuvio
  /// format), so a repository added by tap and the same one pasted
  /// by hand in another spelling are one repository.
  final String key;
  final String url;
  final String name;
  final String version;
  final List<NuvioScraperInfo> scrapers;

  /// The ACTIVE profile's per-scraper switches. Adding a
  /// repository switches nothing on (the Nuvio guide's own
  /// semantics, and the safe reading for third-party code): a
  /// scraper runs only after the user enables it here. Switches
  /// are per profile — claiming a repository another profile
  /// already has must not inherit that profile's switches
  /// (ronde 49 review M3).
  final Map<String, bool> userEnabled;

  /// Every profile's switches, as stored. [userEnabled] is the
  /// active profile's slice of this.
  final Map<String, Map<String, bool>> enabledByProfile;

  String get tag => nuvioRepoTag(key);

  bool isUserEnabled(NuvioScraperInfo scraper) =>
      userEnabled[scraper.id] == true;
}

/// Why adding, refreshing or enabling a Nuvio repository failed.
/// The screen localizes by kind (siklus35: the raw English
/// [NuvioInstallException.message] no longer reaches the snack);
/// message keeps the exact English wording for logs and tests.
/// No kind carries a URL, token or path.
enum NuvioInstallErrorKind {
  invalidManifestUrl,
  noUsableScrapers,
  scraperDisabled,
  notManifest,
  notRepositoryManifest,
  stremioManifest,
  onlyPublicHttps,
  rateLimited,
  timedOut,
  fileTooLarge,
  httpStatus,
  requestFailed,
  tooManyRedirects,
}

class NuvioInstallException implements Exception {
  const NuvioInstallException(this.kind, {this.status})
    : assert(
        kind != NuvioInstallErrorKind.httpStatus || status != null,
        'httpStatus kind must carry a status',
      );
  final NuvioInstallErrorKind kind;

  /// HTTP status for [NuvioInstallErrorKind.httpStatus] only.
  final int? status;
  String get message => switch (kind) {
    NuvioInstallErrorKind.invalidManifestUrl =>
      'Enter a public https manifest URL.',
    NuvioInstallErrorKind.noUsableScrapers =>
      'That manifest lists no usable scrapers.',
    NuvioInstallErrorKind.scraperDisabled =>
      'This scraper is disabled by its repository.',
    NuvioInstallErrorKind.notManifest =>
      'That URL did not return a Nuvio plugin manifest.',
    NuvioInstallErrorKind.notRepositoryManifest =>
      'That URL is not a Nuvio plugin repository manifest.',
    NuvioInstallErrorKind.stremioManifest =>
      'That URL is not a Nuvio plugin repository manifest. '
          'Stremio-style addon manifests belong under Stremio addons.',
    NuvioInstallErrorKind.onlyPublicHttps =>
      'Only public https URLs can be added.',
    NuvioInstallErrorKind.rateLimited =>
      'The host is rate-limiting requests. Try again later.',
    NuvioInstallErrorKind.timedOut => 'The request timed out.',
    NuvioInstallErrorKind.fileTooLarge => 'That file is too large.',
    NuvioInstallErrorKind.httpStatus => status == null
        ? 'The request failed.'
        : 'The host answered HTTP $status.',
    NuvioInstallErrorKind.requestFailed => 'The request failed.',
    NuvioInstallErrorKind.tooManyRedirects => 'Too many redirects.',
  };
  @override
  String toString() => message;
}

/// Owns installed Nuvio plugin repositories and runs their
/// scrapers on a SEPARATE QuickJS runtime from the provider host
/// (see ProviderManager's Nuvio engine): no shared globals, no
/// user settings, no channel a scraper could impersonate a
/// provider on, and every fetch serviced by polling under the
/// strict public-https bounds. Calls still serialise on the
/// provider scheduler, so a hung scraper queues ahead of other
/// JS sources until its timeout — availability, not security.
///
/// Nothing is fetched at boot or when a screen opens: manifests
/// are fetched on add/refresh, scraper code on first enable/use,
/// and both are cached in Hive afterwards.
class NuvioManager extends ChangeNotifier {
  NuvioManager({
    required Dio dio,
    required ProviderManager providerManager,
    required VideoCatalogue catalogue,
    this.profiles,
    String? platform,
    Future<String> Function(String asset)? loadAsset,
    Duration? manifestFetchTimeout,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
  }) : _dio = dio,
       _indexCache = indexCache,
       _indexFetcher = indexFetcher,
       _providerManager = providerManager,
       _catalogue = catalogue,
       _platform = platform ?? PlatformInfo.system().os.name,
       _loadAsset = loadAsset ?? rootBundle.loadString,
       _fetchTimeout = manifestFetchTimeout ?? fetchTimeout;

  static const String boxName = 'nuvio_repos';
  static const String _masterKey = '__master_enabled';

  /// Hard ceiling for one `getStreams` call, queue wait included
  /// by the host scheduler. Locked by test.
  static const Duration getStreamsTimeout = Duration(seconds: 20);
  static const Duration fetchTimeout = Duration(seconds: 15);
  static const int maxManifestBytes = 1024 * 1024;
  static const int maxCodeBytes = 2 * 1024 * 1024;

  final Dio _dio;

  /// Ronde 55 persistent manifest cache. Null keeps the bounded
  /// direct fetch (unit tests); production injects the shared
  /// cache + bounded Dio transport (public-https, extra marker).
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;

  IndexCacheFreshness? repoStatus(String repoKey) {
    final repo = _storedRepos().where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return null;
    return _indexCache?.repoStatus('nuvio', repo.url);
  }

  bool repoIsStale(String repoKey) =>
      repoStatus(repoKey) == IndexCacheFreshness.stale;
  final ProviderManager _providerManager;
  final VideoCatalogue _catalogue;
  final ProfileSources? profiles;
  final String _platform;
  final Future<String> Function(String asset) _loadAsset;
  final Duration _fetchTimeout;

  int _revision = 0;
  int get revision => _revision;

  final Set<String> _loadedScrapers = {};
  final Map<String, NuvioProvider> _providerCache = {};
  final SingleFlight<String, void> _loadFlights = SingleFlight();
  final SingleFlight<String, void> _cheerioFlight = SingleFlight();
  final SerialQueue _codeQueue = SerialQueue();
  final SerialQueue _switchQueue = SerialQueue();
  bool _cheerioLoaded = false;

  Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<dynamic>(boxName);
    }
  }

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  /// The profile whose switches/master this manager reads and
  /// writes right now. Without profiles that is the default
  /// profile, which is also who pre-M3 stored switches belong to.
  String get _profileId => profiles?.effective() ?? 'default';

  /// Master switch, per profile: one profile turning Nuvio off
  /// must not turn it off (or on) for another. The legacy global
  /// key is the default profile's, read until it writes its own.
  bool get masterEnabled {
    final own = _box.get('$_masterKey:$_profileId');
    if (own is bool) return own;
    if (_profileId == 'default') return _box.get(_masterKey) != false;
    return true;
  }

  void _requireOwnList() {
    if (profiles?.isLocked ?? false) throw const SourcesLockedException();
  }

  void _changed() {
    _revision++;
    _providerCache.clear();
    notifyListeners();
  }

  bool _owns(String repoKey) =>
      profiles == null ||
      profiles!.isVisible(ProfileSources.nsNuvioRepo, repoKey);

  /// Repositories visible to the active profile.
  List<NuvioRepo> get repos => [
    for (final repo in _storedRepos())
      if (_owns(repo.key)) repo,
  ];

  /// Every repository on the device, any profile — for backup,
  /// which carries the whole device and lets profile lists sort
  /// out who sees what on restore.
  List<NuvioRepo> get allRepos => _storedRepos();

  List<NuvioRepo> _storedRepos() {
    final out = <NuvioRepo>[];
    for (final key in _box.keys) {
      if (key is! String || key.startsWith('__')) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      out.add(_repoFromStored(key, raw));
    }
    return stableSorted(
      out,
      ((NuvioRepo a, NuvioRepo b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))
          .thenBy((r) => r.key)
          .thenBy((r) => r.url),
    );
  }

  NuvioRepo _repoFromStored(String key, Map<dynamic, dynamic> raw) {
    final scrapers = <NuvioScraperInfo>[];
    final rawScrapers = raw['scrapers'];
    if (rawScrapers is List) {
      for (final entry in rawScrapers) {
        if (entry is Map) scrapers.add(NuvioScraperInfo.fromJson(entry));
      }
    }
    Map<String, bool> switchesOf(Object? rawMap) => {
      if (rawMap is Map)
        for (final e in rawMap.entries) '${e.key}': e.value == true,
    };
    final byProfile = <String, Map<String, bool>>{};
    final rawByProfile = raw['userEnabledByProfile'];
    if (rawByProfile is Map) {
      for (final e in rawByProfile.entries) {
        byProfile['${e.key}'] = switchesOf(e.value);
      }
    } else {
      // Pre-M3 storage: one global switch map. It belongs to the
      // default profile; every other profile starts with nothing
      // switched on.
      final legacy = switchesOf(raw['userEnabled']);
      if (legacy.isNotEmpty) byProfile['default'] = legacy;
    }
    return NuvioRepo(
      key: key,
      url: '${raw['url'] ?? ''}',
      name: '${raw['name'] ?? ''}',
      version: '${raw['version'] ?? ''}',
      scrapers: scrapers,
      userEnabled: byProfile[_profileId] ?? const {},
      enabledByProfile: byProfile,
    );
  }

  Map<String, dynamic> _storedMap(NuvioRepo repo, {Map<String, String>? code}) {
    final previous = _box.get(repo.key);
    return {
      'url': repo.url,
      'name': repo.name,
      'version': repo.version,
      'scrapers': [for (final s in repo.scrapers) s.toJson()],
      // Legacy mirror of the default profile's switches, so a
      // downgrade keeps them; byProfile is authoritative.
      'userEnabled': repo.enabledByProfile['default'] ?? const {},
      'userEnabledByProfile': repo.enabledByProfile,
      'code': code ?? (previous is Map ? previous['code'] : null) ?? {},
    };
  }

  /// Whether [url] (any spelling) is already added for the active
  /// profile — the suggestion tile's Added state, by the same key
  /// [addRepo] de-duplicates on.
  /// [repo] with [byProfile] as its switches, [NuvioRepo.userEnabled]
  /// re-sliced for the active profile.
  NuvioRepo _withSwitches(
    NuvioRepo repo,
    Map<String, Map<String, bool>> byProfile, {
    List<NuvioScraperInfo>? scrapers,
    String? name,
    String? version,
  }) => NuvioRepo(
    key: repo.key,
    url: repo.url,
    name: name ?? repo.name,
    version: version ?? repo.version,
    scrapers: scrapers ?? repo.scrapers,
    userEnabled: byProfile[_profileId] ?? const {},
    enabledByProfile: byProfile,
  );

  bool isAdded(String url) {
    final key = nuvioRepoUrlKey(url);
    return repos.any((repo) => repo.key == key);
  }

  List<String> get addedUrls => [for (final repo in repos) repo.url];

  /// Adds a repository by manifest URL — the one path behind both
  /// the manual field and a suggested-repo tap. Fetches the
  /// manifest only; no scraper code is downloaded and nothing is
  /// switched on. A repository already on the device for another
  /// profile is claimed without a fetch; one already visible is a
  /// no-op.
  Future<NuvioRepo> addRepo(String url) async {
    _requireOwnList();
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const NuvioInstallException(
        NuvioInstallErrorKind.invalidManifestUrl,
      );
    }
    final key = nuvioRepoUrlKey(trimmed);
    final stored = _storedRepos().where((r) => r.key == key).firstOrNull;
    if (stored != null) {
      if (_owns(key)) return stored;
      await profiles?.addOwner(
        ProfileSources.nsNuvioRepo,
        key,
        alreadyOnDevice: true,
      );
      _changed();
      return stored;
    }
    final manifest = await _fetchManifest(trimmed);
    if (manifest.scrapers.isEmpty) {
      throw const NuvioInstallException(
        NuvioInstallErrorKind.noUsableScrapers,
      );
    }
    final repo = NuvioRepo(
      key: key,
      url: trimmed,
      name: manifest.name.isEmpty ? uri.host : manifest.name,
      version: manifest.version,
      scrapers: manifest.scrapers,
      userEnabled: const {},
    );
    await _box.put(key, _storedMap(repo, code: const {}));
    await profiles?.addOwner(
      ProfileSources.nsNuvioRepo,
      key,
      alreadyOnDevice: false,
    );
    _changed();
    return repo;
  }

  /// Re-fetches the manifest, keeping the user's switches for
  /// scrapers that survive and dropping cached code whose version
  /// or filename changed.
  /// Returns how many active-profile enabled scrapers changed
  /// (version/codeUrl) or vanished. Manual refresh forces past
  /// the TTL; background auto-update respects it, never throws,
  /// and a stale/failed refresh leaves the repo untouched.
  Future<int> refreshRepo(
    String repoKey, {
    bool force = true,
    bool background = false,
  }) async {
    if (!background) _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return 0;
    final NuvioManifest manifest;
    try {
      manifest = await _fetchManifest(repo.url, force: force);
    } catch (_) {
      if (background) return 0;
      rethrow;
    }
    if (manifest.scrapers.isEmpty) {
      // Same rule as add: an empty manifest proves nothing and
      // must not wipe a working repository.
      if (background) return 0;
      throw const NuvioInstallException(
        NuvioInstallErrorKind.noUsableScrapers,
      );
    }
    var changed = 0;
    final newById = {for (final sc in manifest.scrapers) sc.id: sc};
    for (final old in repo.scrapers) {
      if (!repo.isUserEnabled(old)) continue;
      final fresh = newById[old.id];
      if (fresh == null ||
          fresh.version != old.version ||
          fresh.codeUrl != old.codeUrl) {
        changed++;
      }
    }
    final oldById = {for (final s in repo.scrapers) s.id: s};
    final newIds = {for (final s in manifest.scrapers) s.id};
    for (final old in repo.scrapers) {
      // Gone from the manifest: unload its code too, not just
      // stop offering it.
      if (!newIds.contains(old.id)) _unload(repo, old.id);
    }
    final raw = _box.get(repoKey);
    final oldCode = raw is Map && raw['code'] is Map
        ? Map<String, String>.from(
            (raw['code'] as Map).map((k, v) => MapEntry('$k', '$v')),
          )
        : <String, String>{};
    final code = <String, String>{};
    for (final scraper in manifest.scrapers) {
      final old = oldById[scraper.id];
      final cached = oldCode[scraper.id];
      if (cached != null &&
          old != null &&
          old.version == scraper.version &&
          old.codeUrl == scraper.codeUrl) {
        code[scraper.id] = cached;
      } else {
        _unload(repo, scraper.id);
      }
    }
    final updated = _withSwitches(
      repo,
      {
        for (final e in repo.enabledByProfile.entries)
          e.key: {
            for (final scraper in manifest.scrapers)
              if (e.value.containsKey(scraper.id))
                scraper.id: e.value[scraper.id]!,
          },
      },
      scrapers: manifest.scrapers,
      name: manifest.name.isEmpty ? repo.name : manifest.name,
      version: manifest.version,
    );
    await _box.put(repoKey, _storedMap(updated, code: code));
    _changed();
    return changed;
  }

  /// AY24: impak hapus repo terhadap kepemilikan bersama,
  /// untuk dialog konfirmasi — pemilik terakhir menghapus
  /// repo dari perangkat, pemilik lain mempertahankannya.
  RepoRemoveImpact removeRepoImpact(String repoKey) {
    final inProfile = repos.any((r) => r.key == repoKey);
    final otherOwners =
        profiles
            ?.recordedOwners(ProfileSources.nsNuvioRepo, repoKey)
            .where((owner) => owner != _profileId)
            .length ??
        0;
    return repoRemoveImpact(
      inProfile: inProfile,
      otherOwnerCount: otherOwners,
    );
  }

  Future<void> removeRepo(String repoKey) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return;
    final p = profiles;
    if (p != null &&
        !await p.removeOwner(ProfileSources.nsNuvioRepo, repoKey)) {
      // Other profiles still have this repo. This profile's
      // switches go with its claim, so re-adding later starts
      // from nothing switched on, like any fresh claim.
      final byProfile = {...repo.enabledByProfile}..remove(_profileId);
      await _box.put(repoKey, _storedMap(_withSwitches(repo, byProfile)));
      _changed();
      return;
    }
    for (final scraper in repo.scrapers) {
      _unload(repo, scraper.id);
    }
    await _box.delete(repoKey);
    final uri = Uri.tryParse(repo.url);
    if (uri != null) await _indexCache?.evict('nuvio', uri);
    _changed();
  }

  Future<void> setMasterEnabled(bool enabled) async {
    _requireOwnList();
    await _box.put('$_masterKey:$_profileId', enabled);
    _changed();
  }

  /// Switches one scraper on or off. A scraper the manifest itself
  /// disables (or disables on this platform) cannot be switched
  /// on. Switching on downloads its code now, so a broken
  /// download is reported here instead of at play time.
  Future<void> setScraperEnabled(
    String repoKey,
    String scraperId,
    bool enabled,
  ) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    final scraper = repo?.scrapers.where((s) => s.id == scraperId).firstOrNull;
    if (repo == null || scraper == null) return;
    if (enabled && !scraper.allowedOn(_platform)) {
      throw const NuvioInstallException(
        NuvioInstallErrorKind.scraperDisabled,
      );
    }
    await _setEnabledForProfile(repo, scraper, _profileId, enabled);
    _changed();
  }

  /// Writes one profile's switch for [scraper], preserving every
  /// other profile's. Switching on downloads the code now;
  /// switching off unloads it once no profile has it on.
  Future<void> _setEnabledForProfile(
    NuvioRepo repo,
    NuvioScraperInfo scraper,
    String profileId,
    bool enabled,
  ) => _switchQueue.run(
    () => _setEnabledForProfileLocked(repo, scraper, profileId, enabled),
  );

  Future<void> _setEnabledForProfileLocked(
    NuvioRepo repo,
    NuvioScraperInfo scraper,
    String profileId,
    bool enabled,
  ) async {
    if (enabled && !scraper.allowedOn(_platform)) {
      throw const NuvioInstallException(
        NuvioInstallErrorKind.scraperDisabled,
      );
    }
    if (enabled) await _ensureCode(repo, scraper);
    // Re-read: the code download may have rewritten the stored
    // map, and another profile's switch may have landed meanwhile.
    final current =
        _storedRepos().where((r) => r.key == repo.key).firstOrNull ?? repo;
    final byProfile = {
      for (final e in current.enabledByProfile.entries)
        e.key: {...e.value},
    };
    byProfile.putIfAbsent(profileId, () => {})[scraper.id] = enabled;
    await _box.put(
      repo.key,
      _storedMap(_withSwitches(current, byProfile)),
    );
    if (!enabled &&
        !byProfile.values.any((switches) => switches[scraper.id] == true)) {
      _unload(repo, scraper.id);
    }
  }

  /// Scrapers that may run right now: master on, repository
  /// visible, manifest permits this platform, user switched on,
  /// and the scraper serves movie or tv at all.
  List<({NuvioRepo repo, NuvioScraperInfo scraper})> get activeScrapers {
    if (!masterEnabled) return const [];
    return [
      for (final repo in repos)
        for (final scraper in repo.scrapers)
          if (repo.isUserEnabled(scraper) &&
              scraper.allowedOn(_platform) &&
              (scraper.supportsMovie || scraper.supportsTv))
            (repo: repo, scraper: scraper),
    ];
  }

  /// `(id, name)` per active scraper, for source lists. Sync and
  /// fetch-free, like every other ecosystem's installed list.
  List<({EntityId id, String name})> get installedSources => [
    for (final active in activeScrapers)
      (
        id: EntityId(nuvioSourceId(active.repo.tag, active.scraper.id)),
        name: active.scraper.name,
      ),
  ];

  /// Whether the manifest itself permits [scraper] on this
  /// platform (before the user's toggle) — for the screen's
  /// disabled state.
  bool scraperAllowed(NuvioScraperInfo scraper) =>
      scraper.allowedOn(_platform);

  bool hasSource(SourceId sourceId) => get(sourceId) != null;

  /// The provider for one active scraper, or null. Sync; the
  /// scraper's JS loads lazily on the first stream request.
  NuvioProvider? get(SourceId sourceId) {
    final parsed = parseNuvioSourceId(sourceId);
    if (parsed == null) return null;
    for (final active in activeScrapers) {
      if (active.repo.tag == parsed.repoTag &&
          active.scraper.id == parsed.scraperId) {
        return _providerCache[sourceId] ??= NuvioProvider(
          manager: this,
          repo: active.repo,
          scraper: active.scraper,
          catalogue: _catalogue,
        );
      }
    }
    return null;
  }

  String? displayNameFor(SourceId sourceId) => get(sourceId)?.displayName;

  /// Runs one scraper's `getStreams` for a TMDB title and maps the
  /// result. Errors (throw, timeout, missing export, bad code)
  /// propagate as this source's failure only — the resolver's
  /// per-candidate isolation does the rest.
  Future<List<VideoSource>> getStreams(
    NuvioRepo repo,
    NuvioScraperInfo scraper,
    NuvioRef ref,
  ) async {
    if (ref.isTv && (ref.season == null || ref.episode == null)) {
      return const [];
    }
    // Re-check against CURRENT state, not the objects the caller
    // captured: a provider held by the resolver must not run code
    // after the scraper was switched off, the master went off,
    // the repo was removed, or a refresh dropped the scraper.
    var current = _currentlyActive(repo.key, scraper.id);
    if (current == null || !current.scraper.supportsType(ref.mediaType)) {
      return const [];
    }
    await _ensureLoaded(current.repo, current.scraper);
    current = _currentlyActive(repo.key, scraper.id);
    if (current == null) return const [];
    final raw = await _providerManager.callNuvioScraper(
      nuvioSourceId(current.repo.tag, current.scraper.id),
      [ref.tmdbId, ref.mediaType, ref.season, ref.episode],
      timeout: getStreamsTimeout,
    );
    return nuvioVideoSources(jsonDecode(raw));
  }

  /// The currently-stored repo/scraper pair, only while it may
  /// run for the active profile right now.
  ({NuvioRepo repo, NuvioScraperInfo scraper})? _currentlyActive(
    String repoKey,
    String scraperId,
  ) {
    if (!masterEnabled) return null;
    for (final repo in repos) {
      if (repo.key != repoKey) continue;
      for (final scraper in repo.scrapers) {
        if (scraper.id == scraperId &&
            repo.isUserEnabled(scraper) &&
            scraper.allowedOn(_platform)) {
          return (repo: repo, scraper: scraper);
        }
      }
    }
    return null;
  }

  void _unload(NuvioRepo repo, String scraperId) {
    final sourceId = nuvioSourceId(repo.tag, scraperId);
    if (_loadedScrapers.remove(sourceId)) {
      _providerManager.removeNuvioScraper(sourceId);
    }
  }

  Future<void> _ensureLoaded(NuvioRepo repo, NuvioScraperInfo scraper) {
    final sourceId = nuvioSourceId(repo.tag, scraper.id);
    if (_loadedScrapers.contains(sourceId)) return Future.value();
    return _loadFlights.run(sourceId, () async {
      if (_loadedScrapers.contains(sourceId)) return;
      final code = await _ensureCode(repo, scraper);
      await _ensureCheerio();
      await _providerManager.loadNuvioScraper(
        sourceId: sourceId,
        jsSource: code,
        scraperId: scraper.id,
        platform: _platform,
      );
      _loadedScrapers.add(sourceId);
    });
  }

  /// The cheerio bundle already ships for LNReader; loading it
  /// once into the Nuvio runtime lets `require('cheerio')` work
  /// for scrapers that need it. Best-effort: a failure leaves
  /// those scrapers to fail in isolation, never the whole source
  /// list. This is the compatibility risk that cannot be proven
  /// from documentation — which globals a given scraper needs is
  /// only known when it runs on a device.
  Future<void> _ensureCheerio() {
    if (_cheerioLoaded) return Future.value();
    return _cheerioFlight.run('cheerio', () async {
      if (_cheerioLoaded) return;
      try {
        final bundle = await _loadAsset('assets/js/lnreader_cheerio.js');
        await _providerManager.evalAuxiliary(bundle);
        _cheerioLoaded = true;
      } catch (_) {
        // Deliberately silent: no URL or code is involved, and the
        // scraper that needed cheerio reports its own error. Not
        // latched: the next scraper retries the load.
      }
    });
  }

  /// Serialised: two scrapers enabling at once read-modify-write
  /// the same stored code map, and the second write must not
  /// erase the first one's cached code.
  Future<String> _ensureCode(NuvioRepo repo, NuvioScraperInfo scraper) =>
      _codeQueue.run(() => _ensureCodeLocked(repo, scraper));

  Future<String> _ensureCodeLocked(
    NuvioRepo repo,
    NuvioScraperInfo scraper,
  ) async {
    final raw = _box.get(repo.key);
    final codeMap = raw is Map && raw['code'] is Map
        ? Map<String, String>.from(
            (raw['code'] as Map).map((k, v) => MapEntry('$k', '$v')),
          )
        : <String, String>{};
    final cached = codeMap[scraper.id];
    if (cached != null && cached.isNotEmpty) return cached;
    final code = await _fetchBoundedText(scraper.codeUrl, maxCodeBytes);
    codeMap[scraper.id] = code;
    final current =
        _storedRepos().where((r) => r.key == repo.key).firstOrNull ?? repo;
    await _box.put(repo.key, _storedMap(current, code: codeMap));
    return code;
  }

  Future<NuvioManifest> _fetchManifest(
    String url, {
    bool force = false,
  }) async {
    NuvioManifest parse(String text) {
      final Object? decoded;
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        throw const NuvioInstallException(
          NuvioInstallErrorKind.notManifest,
        );
      }
      try {
        return parseNuvioManifest(decoded, url);
      } on NuvioManifestException catch (e) {
        throw NuvioInstallException(switch (e.kind) {
          NuvioManifestErrorKind.notRepositoryManifest =>
            NuvioInstallErrorKind.notRepositoryManifest,
          NuvioManifestErrorKind.stremioManifest =>
            NuvioInstallErrorKind.stremioManifest,
        });
      }
    }

    final cache = _indexCache;
    if (cache == null) {
      return parse(await _fetchBoundedText(url, maxManifestBytes));
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const NuvioInstallException(
        NuvioInstallErrorKind.onlyPublicHttps,
      );
    }
    NuvioManifest? parsed;
    try {
      final result = await cache.getOrFetch(
        ecosystem: 'nuvio',
        url: uri,
        ttl: IndexCacheTtl.jsIndex,
        force: force,
        fetcher: _indexFetcher,
        maxBodyBytes: maxManifestBytes,
        validate: (bytes) {
          parsed = parse(utf8.decode(bytes, allowMalformed: true));
          return parsed!.scrapers.isNotEmpty;
        },
      );
      cache.recordRepoStatus('nuvio', url, result.freshness);
      return parsed ??
          parse(utf8.decode(result.bytes, allowMalformed: true));
    } on NuvioInstallException {
      rethrow;
    } on IndexCacheException catch (e) {
      throw switch (e.status) {
        429 => const NuvioInstallException(
          NuvioInstallErrorKind.rateLimited,
        ),
        null when e.message.contains('not usable') =>
          const NuvioInstallException(
            NuvioInstallErrorKind.noUsableScrapers,
          ),
        null when e.message.contains('timed out') =>
          const NuvioInstallException(NuvioInstallErrorKind.timedOut),
        null when e.message.contains('too large') =>
          const NuvioInstallException(NuvioInstallErrorKind.fileTooLarge),
        final status? => NuvioInstallException(
          NuvioInstallErrorKind.httpStatus,
          status: status,
        ),
        _ => const NuvioInstallException(
          NuvioInstallErrorKind.requestFailed,
        ),
      };
    } catch (_) {
      throw const NuvioInstallException(NuvioInstallErrorKind.requestFailed);
    }
  }

  /// One bounded GET: public-https boundary on the URL and every
  /// redirect hop, streamed body capped at [maxBytes], ONE total
  /// deadline across hops, body, and redirect abandonment (a
  /// slow-drip body or an undrained redirect cannot hang add /
  /// refresh / enable), no retry (a 429 is reported, never
  /// hammered), and the URL is never logged — a manifest URL can
  /// carry a token. Marked in `extra` so shared Dio interceptors
  /// attach no Hutatsu credentials/conventions to it.
  Future<String> _fetchBoundedText(String url, int maxBytes) async {
    final deadline = DateTime.now().add(_fetchTimeout);
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const NuvioInstallException(
          NuvioInstallErrorKind.onlyPublicHttps,
        );
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const NuvioInstallException(NuvioInstallErrorKind.timedOut);
      }
      final cancel = CancelToken();
      final Response<ResponseBody> response;
      try {
        response = await _dio
            .get<ResponseBody>(
              uri.toString(),
              cancelToken: cancel,
              options: Options(
                responseType: ResponseType.stream,
                followRedirects: false,
                validateStatus: (_) => true,
                receiveTimeout: remaining,
                sendTimeout: remaining,
                extra: const {'hutatsu.nuvioScraper': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException('nuvio fetch');
              },
            );
      } on TimeoutException {
        throw const NuvioInstallException(NuvioInstallErrorKind.timedOut);
      } catch (e) {
        if (e is DioException && CancelToken.isCancel(e)) {
          throw const NuvioInstallException(NuvioInstallErrorKind.timedOut);
        }
        throw const NuvioInstallException(NuvioInstallErrorKind.requestFailed);
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        // Abandon, never drain: draining a redirect body has no
        // time bound and proves nothing. The cancel token is
        // what actually stops Dio's eager source subscription.
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || hop >= 3) {
          throw const NuvioInstallException(NuvioInstallErrorKind.tooManyRedirects);
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw const NuvioInstallException(
          NuvioInstallErrorKind.rateLimited,
        );
      }
      if (status != 200) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        // statusCode null collapses to 0 above; never snack HTTP 0.
        throw status == 0
            ? const NuvioInstallException(
                NuvioInstallErrorKind.requestFailed,
              )
            : NuvioInstallException(
                NuvioInstallErrorKind.httpStatus,
                status: status,
              );
      }
      final List<int> bytes;
      try {
        bytes = await readStreamBounded(
          response.data!.stream,
          maxBytes: maxBytes,
          deadline: deadline,
          onAbandon: cancel.cancel,
        );
      } on BoundedStreamException catch (e) {
        throw NuvioInstallException(
          e.failure == BoundedStreamFailure.tooLarge
              ? NuvioInstallErrorKind.fileTooLarge
              : NuvioInstallErrorKind.timedOut,
        );
      } catch (_) {
        throw const NuvioInstallException(NuvioInstallErrorKind.requestFailed);
      }
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  /// Backup entries for every repository on the device:
  /// `{url, enabledScrapers, enabledByProfile}`. Scraper code is
  /// never embedded; it re-downloads on restore.
  List<Map<String, dynamic>> backupEntries() => [
    for (final repo in allRepos)
      {
        'url': repo.url,
        'enabledScrapers': [
          for (final scraper in repo.scrapers)
            if (repo.enabledByProfile.values.any(
              (switches) => switches[scraper.id] == true,
            ))
              scraper.id,
        ],
        'enabledByProfile': {
          for (final e in repo.enabledByProfile.entries)
            e.key: [
              for (final scraper in repo.scrapers)
                if (e.value[scraper.id] == true) scraper.id,
            ],
        },
      },
  ];

  /// Restores [backupEntries] (or a legacy backup's
  /// `{url, enabledScrapers}` list): re-add by manifest URL
  /// through the same path as a manual paste, then re-enable.
  /// Per-profile switches restore to their own profile; a legacy
  /// flat list enables for the active profile. Returns failure
  /// labels, empty on full success.
  Future<List<String>> restoreBackupEntries(List<dynamic> entries) async {
    final failures = <String>[];
    for (final raw in entries) {
      if (raw is! Map) continue;
      final url = (raw['url'] ?? '').toString();
      if (url.isEmpty) continue;
      try {
        final repo = await addRepo(url);
        final byProfile = raw['enabledByProfile'];
        if (byProfile is Map) {
          for (final e in byProfile.entries) {
            final ids = (e.value as List?)?.whereType<String>() ??
                const <String>[];
            for (final scraperId in ids) {
              await _restoreEnable(repo, scraperId, '${e.key}', failures);
            }
          }
        } else {
          final enabled =
              (raw['enabledScrapers'] as List?)?.whereType<String>() ??
              const <String>[];
          for (final scraperId in enabled) {
            await _restoreEnable(repo, scraperId, _profileId, failures);
          }
        }
      } catch (_) {
        failures.add('Nuvio repository: $url');
      }
    }
    return failures;
  }

  Future<void> _restoreEnable(
    NuvioRepo repo,
    String scraperId,
    String profileId,
    List<String> failures,
  ) async {
    try {
      // Stored repo, not the visible list: during a backup
      // restore ownership claims are off and the repo may not be
      // visible to the active profile yet.
      final stored =
          _storedRepos().where((r) => r.key == repo.key).firstOrNull ?? repo;
      final scraper =
          stored.scrapers.where((s) => s.id == scraperId).firstOrNull;
      if (scraper == null) {
        failures.add('Nuvio scraper: $scraperId');
        return;
      }
      await _setEnabledForProfile(stored, scraper, profileId, true);
    } catch (_) {
      failures.add('Nuvio scraper: $scraperId');
    }
  }
}
