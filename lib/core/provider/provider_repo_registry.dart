import 'dart:convert';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import 'package:json_annotation/json_annotation.dart';

import '../cache/index_cache.dart';
import '../extensions/secondary_extension_client.dart';
import '../profiles/profile_sources.dart';
import 'suggested_repo_url.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

part 'provider_repo_registry.g.dart';

/// Manifest strings were trimmed on read (id/name/file), a false `nsfw`
/// and a null `logo` were omitted on write, and the repo reader skipped
/// non-map source entries, fell back to the epoch for an unparseable
/// sync time, and trimmed a blank custom name back to null. These
/// converters keep each of those tolerances exactly as the manual
/// readers/writers had them.
EntityId _trimmedIdFromJson(String value) => EntityId(value.trim());
String _trimmedFromJson(String value) => value.trim();
bool? _nsfwToJson(bool value) => value ? true : null;

/// `apiVersion` repo bersifat opsional demi backward compatibility:
/// index lama tanpa field ini tetap terbaca (null = legacy, dinilai
/// kompatibel). Nilai rusak menjadi -1 supaya statusnya `invalid`,
/// bukan diam-diam dianggap kompatibel.
int? _apiVersionFromJson(Object? value) => switch (value) {
  null => null,
  final int v => v,
  final num v when v % 1 == 0 => v.toInt(),
  final String v => int.tryParse(v.trim()) ?? -1,
  _ => -1,
};
List<RepoSource> _repoSourcesFromJson(Object? value) =>
    ((value as List<dynamic>?) ?? const [])
        .whereType<Map>()
        .map((m) => RepoSource.fromJson(Map<String, dynamic>.from(m)))
        .toList();
List<Map<String, dynamic>> _repoSourcesToJson(List<RepoSource> value) =>
    value.map((s) => s.toJson()).toList();
DateTime _lastSyncedAtFromJson(Object? value) =>
    DateTime.tryParse(value as String? ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0);
String? _customNameFromJson(String? value) =>
    value?.trim().isNotEmpty == true ? value!.trim() : null;

/// A single source entry inside a provider repo manifest. Matches the
/// minimal v1 manifest schema.
@JsonSerializable()
class RepoSource {
  RepoSource({
    required this.id,
    required this.name,
    required this.version,
    required this.type,
    required this.lang,
    required this.file,
    this.logo,
    this.nsfw = false,
    this.apiVersion,
  });

  /// Stable id used in URLs / source-switcher rows. Lowercase, no spaces.
  @JsonKey(fromJson: _trimmedIdFromJson)
  final EntityId id;
  @JsonKey(fromJson: _trimmedFromJson)
  final String name;
  @JsonKey(defaultValue: '1.0.0')
  final String version;

  /// `'anime'`, `'movie'`, `'drama'`, or `'music'`.
  @JsonKey(defaultValue: 'anime')
  final String type;
  @JsonKey(defaultValue: 'en')
  final String lang;

  /// Relative path to the .js file (joined against the manifest's
  /// directory at install time) or an absolute http(s) URL.
  @JsonKey(fromJson: _trimmedFromJson)
  final String file;
  @JsonKey(includeIfNull: false)
  final ImageUrl? logo;
  @JsonKey(includeIfNull: false, toJson: _nsfwToJson)
  final bool nsfw;

  /// Versi API extension yang dinyatakan repo, bila ada. Opsional:
  /// index lama tanpa field ini (null) tetap kompatibel; bila
  /// dinyatakan, dinilai terhadap rentang host sebelum pasang/bind.
  @JsonKey(includeIfNull: false, fromJson: _apiVersionFromJson)
  final int? apiVersion;

  /// Status kompatibilitas entri repo ini. Tanpa [apiVersion]
  /// (legacy) dianggap compatible; metadata terpasang di APK tetap
  /// dinilai ulang native sebelum bind.
  SecondaryExtensionCompatibility get apiCompatibility => apiVersion == null
      ? SecondaryExtensionCompatibility.compatible
      : SecondaryExtensionApi.evaluate(apiVersion);

  String? get apiIncompatibilityReason =>
      SecondaryExtensionApi.reasonFor(apiCompatibility, apiVersion);

  Map<String, dynamic> toJson() => _$RepoSourceToJson(this);

  factory RepoSource.fromJson(Map<String, dynamic> j) =>
      _$RepoSourceFromJson(j);
}

/// One tracked provider repo. Manifest is refreshed via [fetchAndCache]
/// on first-use and pull-to-refresh; otherwise the cached copy renders
/// instantly.
@JsonSerializable()
class ProviderRepo {
  ProviderRepo({
    required this.url,
    required this.name,
    required this.description,
    required this.sources,
    required this.lastSyncedAt,
    this.customName,
  });

  /// Manifest URL — `https://.../index.json` style.
  final WebUrl url;

  /// Display name straight from the manifest. Use [displayName] in UI
  /// — it falls back to this when no [customName] override is set.
  @JsonKey(defaultValue: 'Unnamed repo')
  final String name;
  @JsonKey(defaultValue: '')
  final String description;
  @JsonKey(fromJson: _repoSourcesFromJson, toJson: _repoSourcesToJson)
  final List<RepoSource> sources;
  @JsonKey(fromJson: _lastSyncedAtFromJson)
  final DateTime lastSyncedAt;

  /// User-set local override for [name]. When non-null and non-empty,
  /// it wins everywhere the repo's name appears in the UI. Persisted
  /// alongside the cached manifest; survives `fetchAndCache` refreshes
  /// so manifest pulls don't clobber a user's rename.
  @JsonKey(includeIfNull: false, fromJson: _customNameFromJson)
  final String? customName;

  /// What to render in the UI. Override beats manifest name.
  String get displayName {
    final c = customName?.trim();
    if (c != null && c.isNotEmpty) return c;
    return name;
  }

  Map<String, dynamic> toJson() => _$ProviderRepoToJson(this);

  factory ProviderRepo.fromJson(Map<String, dynamic> j) =>
      _$ProviderRepoFromJson(j);
}

class ProviderRepoException implements Exception {
  ProviderRepoException(this.message);
  final String message;
  @override
  String toString() => 'ProviderRepoException: $message';
}

/// Local registry of provider repos (Cloudstream-style discovery). The
/// app keeps a Hive list of repo URLs + their cached manifests; the
/// Sources screen renders one section per repo, and tapping Install
/// inside that section calls [ProviderRegistry.install] with the
/// resolved file URL.
///
/// Manifests are JSON files listing every source the repo offers:
/// `{name, description, sources:[{id,name,version,type,lang,file,logo,nsfw}]}`.
class ProviderReposRegistry {
  ProviderReposRegistry({
    required this.dio,
    this.profiles,
    IndexCache? indexCache,
  }) : _indexCache = indexCache ?? IndexCache.shared;

  final Dio dio;

  /// Persistent manifest cache (ronde 55): TTL + ETag + stale-on-
  /// error, shared with every other ecosystem. The Hive manifest
  /// record below remains the render snapshot; this cache decides
  /// whether a refresh needs the network at all.
  final IndexCache _indexCache;

  /// Which profile added which repo. Null keeps the old one-list-for-all
  /// behaviour (tests, anything built without profiles).
  final ProfileSources? profiles;

  static const String boxName = 'provider_repos';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  Box<Map> get _box => Hive.box<Map>(boxName);

  /// The repos the ACTIVE profile has added.
  List<ProviderRepo> getAll() {
    final p = profiles;
    if (p == null) return getAllRaw();
    return [
      for (final r in getAllRaw())
        if (p.isVisible(ProfileSources.nsRepo, r.url)) r,
    ];
  }

  /// Every repo on the device, whoever added it. For background work and
  /// manifest lookups, which must not depend on who is signed in.
  List<ProviderRepo> getAllRaw() {
    final out = <ProviderRepo>[];
    for (final raw in _box.values) {
      try {
        out.add(ProviderRepo.fromJson(Map<String, dynamic>.from(raw)));
      } catch (e) {
        ErrorReporting.debug(
          'ProviderReposRegistry.getAll: corrupt entry — $e',
        );
      }
    }
    // Sort so the user's most-recently-synced repo floats to the top.
    return stableSorted(
      out,
      ((ProviderRepo a, ProviderRepo b) => b.lastSyncedAt.compareTo(
        a.lastSyncedAt,
      )).thenBy((r) => r.name.toLowerCase()).thenBy((r) => r.url),
    );
  }

  ProviderRepo? get(WebUrl url) {
    final raw = _box.get(url);
    if (raw == null) return null;
    try {
      return ProviderRepo.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  bool has(WebUrl url) => _box.containsKey(url);

  /// Fetches the manifest at [url], parses it, persists it. Throws
  /// [ProviderRepoException] on HTTP / parse failure so the UI can show
  /// a meaningful error.
  ///
  /// [customName] is used only on first-time fetches — refreshes
  /// preserve the existing override (if any) so manifest pulls don't
  /// clobber a user's rename.
  ///
  /// [claim] adds the repo to the active profile's list. Background refreshes
  /// of repos someone already has pass false so they can't hand it to whoever
  /// happens to be signed in.
  ///
  /// Ronde 55: the manifest body goes through the shared
  /// [IndexCache] (6h TTL, ETag/304, stale-on-error). A fresh
  /// cached manifest makes zero requests; [force] is the explicit
  /// user refresh and still respects a 429 host cooldown. The old
  /// cache-buster query is gone — it defeated every conditional
  /// request. When refreshing fails but a cached manifest exists,
  /// that manifest is returned (and [lastFetchStatus] reports
  /// stale) instead of throwing the catalogue away.
  Future<ProviderRepo> fetchAndCache(
    WebUrl url, {
    String? customName,
    bool claim = true,
    bool force = false,
  }) async {
    final trimmedInput = url.trim();
    if (trimmedInput.isEmpty) {
      throw ProviderRepoException('Repo URL is empty');
    }
    // Equivalence-aware: the same repo stored in another spelling (mirror
    // CDN, github-raw) — typically by another profile, so the suggestion
    // tile still offered Add — is refreshed and claimed under its stored
    // key instead of caching a second entry for the same manifest.
    // Exact spelling (every refresh of a stored repo) is unchanged.
    final trimmed =
        equivalentStoredRepoUrl(
          SuggestedRepoFormat.hutatsu,
          trimmedInput,
          _box.keys.whereType<String>(),
        ) ??
        trimmedInput;
    // Preserve any existing customName across refreshes; only the explicit
    // [customName] argument (passed at first-add or via setCustomName)
    // can change it.
    final existing = get(WebUrl(trimmed));
    final resolvedCustomName = customName?.trim().isNotEmpty == true
        ? customName!.trim()
        : existing?.customName;
    ProviderRepo parseManifest(List<int> bytes, DateTime syncedAt) {
      final decoded = jsonDecode(utf8.decode(bytes));
      // Owner repo hutatsu-extensions publishes a bare JSON array of
      // sources (no {name,sources} wrapper); accept both shapes.
      final manifest = decoded is List
          ? {'name': 'Hutatsu Extension', 'sources': decoded}
          : decoded is Map<String, dynamic>
          ? decoded
          : throw const FormatException('manifest is not a JSON object');
      final rawSources = manifest['sources'];
      if (rawSources is! List) {
        throw const FormatException('manifest has no sources list');
      }
      final sources = rawSources
          .whereType<Map>()
          .map((m) => RepoSource.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      // An empty manifest never overwrites a working one: empty
      // is not proof the repo was emptied (ronde 48/55).
      if (sources.isEmpty && (existing?.sources.isNotEmpty ?? false)) {
        throw const FormatException('manifest lists no sources');
      }
      return ProviderRepo(
        url: WebUrl(trimmed),
        name: (manifest['name'] as String?) ?? 'Unnamed repo',
        description: (manifest['description'] as String?) ?? '',
        sources: sources,
        customName: resolvedCustomName,
        lastSyncedAt: syncedAt,
      );
    }

    try {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || uri.host.isEmpty) {
        throw ProviderRepoException('Repo URL is not valid');
      }
      final result = await _indexCache.getOrFetch(
        ecosystem: 'native',
        url: uri,
        ttl: IndexCacheTtl.jsIndex,
        force: force,
        fetcher: dioIndexFetcher(
          dio: dio,
          blockPrivateHosts: true,
          extra: const {'hutatsu.indexCache': true},
        ),
        validate: (bytes) {
          parseManifest(bytes, _indexCache.clock.now());
          return true;
        },
      );
      _indexCache.recordRepoStatus('native', trimmed, result.freshness);
      final repo = parseManifest(result.bytes, result.fetchedAt);
      final wasThere = _box.containsKey(trimmed);
      await _box.put(trimmed, repo.toJson());
      if (claim) {
        await profiles?.addOwner(
          ProfileSources.nsRepo,
          trimmed,
          alreadyOnDevice: wasThere,
        );
      }
      return repo;
    } on IndexCacheException catch (e) {
      throw ProviderRepoException(e.message);
    } on DioException catch (e) {
      // Status only: e.message/toString embed the repo URL.
      throw ProviderRepoException(
        'HTTP ${e.response?.statusCode ?? '?'}: request failed',
      );
    } on FormatException catch (e) {
      throw ProviderRepoException('Manifest is not valid JSON: ${e.message}');
    }
  }

  /// How current the last [fetchAndCache] for [url] proved to be
  /// in this process, or null when it has not run. Surfaces use
  /// it to label a stale saved manifest honestly.
  IndexCacheFreshness? lastFetchStatus(WebUrl url) =>
      _indexCache.repoStatus('native', url.trim());

  /// Removes a repo from the registry. Already-installed sources from
  /// that repo are NOT uninstalled — they stay in the user's library
  /// until they manually remove them.
  ///
  /// With profiles, this only takes the repo off the active profile's list; the
  /// manifest is deleted once no profile has it.
  Future<void> remove(WebUrl url) async {
    final p = profiles;
    if (p != null && !await p.removeOwner(ProfileSources.nsRepo, url)) return;
    await _box.delete(url);
    final uri = Uri.tryParse(url.trim());
    if (uri != null) await _indexCache.evict('native', uri);
  }

  /// Sets (or clears) the user's display-name override for [url].
  /// Pass an empty/whitespace string to clear and revert to the
  /// manifest's own name.
  Future<void> setCustomName(WebUrl url, String? name) async {
    final existing = get(url);
    if (existing == null) return;
    final trimmed = name?.trim();
    final resolved = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    final updated = ProviderRepo(
      url: existing.url,
      name: existing.name,
      description: existing.description,
      sources: existing.sources,
      lastSyncedAt: existing.lastSyncedAt,
      customName: resolved,
    );
    await _box.put(url, updated.toJson());
  }

  /// Resolves a [RepoSource]'s relative `file` into a full URL by
  /// joining against the manifest's directory.
  ///
  /// e.g. manifest at `https://x/y/index.json` + file `allanime.js`
  ///   → `https://x/y/allanime.js`. Absolute http(s) `file` passes through.
  DownloadUrl resolveFileUrl(ProviderRepo repo, RepoSource source) {
    // Absolute URL → use as-is. Lets a repo point at sources hosted
    // elsewhere.
    if (source.file.startsWith('http://') ||
        source.file.startsWith('https://')) {
      return DownloadUrl(source.file);
    }
    final uri = Uri.parse(repo.url);
    final segs = List<String>.from(uri.pathSegments);
    if (segs.isNotEmpty) segs.removeLast(); // drop `index.json`
    final dir = segs.isEmpty ? '' : '${segs.join('/')}/';
    return DownloadUrl(uri.replace(path: '/$dir${source.file}').toString());
  }

  /// A source's optional `logo`, joined the same way [resolveFileUrl] joins
  /// `file`. Null when the manifest declares none.
  static ImageUrl? resolveLogoUrl(ProviderRepo repo, RepoSource source) {
    final logo = source.logo;
    if (logo == null || logo.isEmpty) return null;
    if (logo.startsWith('http://') || logo.startsWith('https://')) return logo;
    final uri = Uri.parse(repo.url);
    final segs = List<String>.from(uri.pathSegments);
    if (segs.isNotEmpty) segs.removeLast(); // drop `index.json`
    final dir = segs.isEmpty ? '' : '${segs.join('/')}/';
    return ImageUrl(uri.replace(path: '/$dir$logo').toString());
  }

  Stream<BoxEvent> watch() => _box.watch();
}
