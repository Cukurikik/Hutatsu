import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'nuvio_repo_url.dart';
import '../async/single_flight.dart';
import '../models/video_source.dart';
import '../network/public_https_url.dart';
import '../platform/platform_info.dart';
import '../profiles/profile_sources.dart';
import '../provider/provider_manager.dart';
import '../zmode/video_catalogue.dart';
import 'nuvio_manifest.dart';
import 'nuvio_provider.dart';
import 'nuvio_ref.dart';
import 'nuvio_stream_mapping.dart';

/// One installed Nuvio plugin repository, as stored.
class NuvioRepo {
  const NuvioRepo({
    required this.key,
    required this.url,
    required this.name,
    required this.version,
    required this.scrapers,
    required this.userEnabled,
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

  /// The user's per-scraper switches. Adding a repository switches
  /// nothing on (the Nuvio guide's own semantics, and the safe
  /// reading for third-party code): a scraper runs only after the
  /// user enables it here.
  final Map<String, bool> userEnabled;

  String get tag => nuvioRepoTag(key);

  bool isUserEnabled(NuvioScraperInfo scraper) =>
      userEnabled[scraper.id] == true;
}

class NuvioInstallException implements Exception {
  const NuvioInstallException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Owns installed Nuvio plugin repositories and runs their
/// scrapers on the shared provider QuickJS runtime.
///
/// Engine decision, explicit: scrapers share the existing
/// `JsEngine`/`ProviderManager` host (flutter_js binds each
/// message channel to one runtime, so a second channelled runtime
/// would steal the provider host's channels), in their own
/// `__nuvioScrapers` namespace, serialised by the same scheduler.
/// The cost is that a hung scraper queues behind — and ahead of —
/// other JS sources until its timeout; the gain is the existing
/// fetch/timer/crypto channels with stricter bounds applied to
/// the `nuvio:` caller (public-https only, size and time caps, no
/// URL logging). LNReader's separate runtime avoids channels
/// entirely; that pattern cannot be reused here without polling.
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
  }) : _dio = dio,
       _providerManager = providerManager,
       _catalogue = catalogue,
       _platform = platform ?? PlatformInfo.system().os.name,
       _loadAsset = loadAsset ?? rootBundle.loadString;

  static const String boxName = 'nuvio_repos';
  static const String _masterKey = '__master_enabled';

  /// Hard ceiling for one `getStreams` call, queue wait included
  /// by the host scheduler. Locked by test.
  static const Duration getStreamsTimeout = Duration(seconds: 20);
  static const Duration fetchTimeout = Duration(seconds: 15);
  static const int maxManifestBytes = 1024 * 1024;
  static const int maxCodeBytes = 2 * 1024 * 1024;

  final Dio _dio;
  final ProviderManager _providerManager;
  final VideoCatalogue _catalogue;
  final ProfileSources? profiles;
  final String _platform;
  final Future<String> Function(String asset) _loadAsset;

  int _revision = 0;
  int get revision => _revision;

  final Set<String> _loadedScrapers = {};
  final Map<String, NuvioProvider> _providerCache = {};
  final SingleFlight<String, void> _loadFlights = SingleFlight();
  bool _cheerioTried = false;

  Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<dynamic>(boxName);
    }
  }

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  bool get masterEnabled => _box.get(_masterKey) != false;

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
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  NuvioRepo _repoFromStored(String key, Map<dynamic, dynamic> raw) {
    final scrapers = <NuvioScraperInfo>[];
    final rawScrapers = raw['scrapers'];
    if (rawScrapers is List) {
      for (final entry in rawScrapers) {
        if (entry is Map) scrapers.add(NuvioScraperInfo.fromJson(entry));
      }
    }
    final enabled = <String, bool>{};
    final rawEnabled = raw['userEnabled'];
    if (rawEnabled is Map) {
      for (final e in rawEnabled.entries) {
        enabled['${e.key}'] = e.value == true;
      }
    }
    return NuvioRepo(
      key: key,
      url: '${raw['url'] ?? ''}',
      name: '${raw['name'] ?? ''}',
      version: '${raw['version'] ?? ''}',
      scrapers: scrapers,
      userEnabled: enabled,
    );
  }

  Map<String, dynamic> _storedMap(NuvioRepo repo, {Map<String, String>? code}) {
    final previous = _box.get(repo.key);
    return {
      'url': repo.url,
      'name': repo.name,
      'version': repo.version,
      'scrapers': [for (final s in repo.scrapers) s.toJson()],
      'userEnabled': repo.userEnabled,
      'code': code ?? (previous is Map ? previous['code'] : null) ?? {},
    };
  }

  /// Whether [url] (any spelling) is already added for the active
  /// profile — the suggestion tile's Added state, by the same key
  /// [addRepo] de-duplicates on.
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
        'Enter a public https manifest URL.',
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
        'That manifest lists no usable scrapers.',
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
  Future<void> refreshRepo(String repoKey) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return;
    final manifest = await _fetchManifest(repo.url);
    final oldById = {for (final s in repo.scrapers) s.id: s};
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
    final updated = NuvioRepo(
      key: repo.key,
      url: repo.url,
      name: manifest.name.isEmpty ? repo.name : manifest.name,
      version: manifest.version,
      scrapers: manifest.scrapers,
      userEnabled: {
        for (final s in manifest.scrapers)
          if (repo.userEnabled.containsKey(s.id)) s.id: repo.userEnabled[s.id]!,
      },
    );
    await _box.put(repoKey, _storedMap(updated, code: code));
    _changed();
  }

  Future<void> removeRepo(String repoKey) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return;
    final p = profiles;
    if (p != null &&
        !await p.removeOwner(ProfileSources.nsNuvioRepo, repoKey)) {
      _changed();
      return;
    }
    for (final scraper in repo.scrapers) {
      _unload(repo, scraper.id);
    }
    await _box.delete(repoKey);
    _changed();
  }

  Future<void> setMasterEnabled(bool enabled) async {
    _requireOwnList();
    await _box.put(_masterKey, enabled);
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
        'This scraper is disabled by its repository.',
      );
    }
    if (enabled) await _ensureCode(repo, scraper);
    final updated = NuvioRepo(
      key: repo.key,
      url: repo.url,
      name: repo.name,
      version: repo.version,
      scrapers: repo.scrapers,
      userEnabled: {...repo.userEnabled, scraperId: enabled},
    );
    await _box.put(repoKey, _storedMap(updated));
    _changed();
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
    if (!scraper.supportsType(ref.mediaType)) return const [];
    if (ref.isTv && (ref.season == null || ref.episode == null)) {
      return const [];
    }
    await _ensureLoaded(repo, scraper);
    final raw = await _providerManager.callNuvioScraper(
      nuvioSourceId(repo.tag, scraper.id),
      [ref.tmdbId, ref.mediaType, ref.season, ref.episode],
      timeout: getStreamsTimeout,
    );
    return nuvioVideoSources(jsonDecode(raw));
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
  /// once into the shared runtime lets `require('cheerio')` work
  /// for scrapers that need it. Best-effort: a failure leaves
  /// those scrapers to fail in isolation, never the whole source
  /// list. This is the compatibility risk that cannot be proven
  /// from documentation — which globals a given scraper needs is
  /// only known when it runs on a device.
  Future<void> _ensureCheerio() async {
    if (_cheerioTried) return;
    _cheerioTried = true;
    try {
      final bundle = await _loadAsset('assets/js/lnreader_cheerio.js');
      await _providerManager.evalAuxiliary(bundle);
    } catch (_) {
      // Deliberately silent: no URL or code is involved, and the
      // scraper that needed cheerio reports its own error.
    }
  }

  Future<String> _ensureCode(NuvioRepo repo, NuvioScraperInfo scraper) async {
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
    final current = repos.where((r) => r.key == repo.key).firstOrNull ?? repo;
    await _box.put(repo.key, _storedMap(current, code: codeMap));
    return code;
  }

  Future<NuvioManifest> _fetchManifest(String url) async {
    final text = await _fetchBoundedText(url, maxManifestBytes);
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const NuvioInstallException(
        'That URL did not return a Nuvio plugin manifest.',
      );
    }
    try {
      return parseNuvioManifest(decoded, url);
    } on NuvioManifestException catch (e) {
      throw NuvioInstallException(e.message);
    }
  }

  /// One bounded GET: public-https boundary on the URL and every
  /// redirect hop, streamed body capped at [maxBytes], no retry
  /// (a 429 is reported, never hammered), and the URL is never
  /// logged — a manifest URL can carry a token.
  Future<String> _fetchBoundedText(String url, int maxBytes) async {
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const NuvioInstallException(
          'Only public https URLs can be added.',
        );
      }
      final Response<ResponseBody> response;
      try {
        response = await _dio
            .get<ResponseBody>(
              uri.toString(),
              options: Options(
                responseType: ResponseType.stream,
                followRedirects: false,
                validateStatus: (_) => true,
              ),
            )
            .timeout(fetchTimeout);
      } on TimeoutException {
        throw const NuvioInstallException('The request timed out.');
      } catch (_) {
        throw const NuvioInstallException('The request failed.');
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        await response.data?.stream.drain<void>().catchError((_) {});
        if (location == null || hop >= 3) {
          throw const NuvioInstallException('Too many redirects.');
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        throw const NuvioInstallException(
          'The host is rate-limiting requests. Try again later.',
        );
      }
      if (status != 200) {
        throw NuvioInstallException('The host answered HTTP $status.');
      }
      final bytes = <int>[];
      await for (final chunk in response.data!.stream) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) {
          throw const NuvioInstallException('That file is too large.');
        }
      }
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}
