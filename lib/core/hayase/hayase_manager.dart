import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../async/serial_queue.dart';
import '../async/single_flight.dart';
import '../cache/index_cache.dart';
import '../models/provider_info.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../profiles/profile_sources.dart';
import '../repository/repo_lifecycle.dart';
import 'hayase_manifest.dart';
import 'hayase_provider.dart';
import 'hayase_ref.dart';
import 'hayase_repo_url.dart';
import 'hayase_runtime.dart';
import 'hayase_shim.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// One installed Hayase index, as stored.
class HayaseRepo {
  const HayaseRepo({
    required this.key,
    required this.url,
    required this.name,
    required this.extensions,
    required this.filteredCounts,
    required this.userEnabled,
    this.enabledByProfile = const {},
  });

  /// Normalised index URL — the de-duplication key shared with
  /// the suggestion tile (`hayaseRepoUrlKey`).
  final String key;
  final String url;
  final String name;

  /// Torrent extensions only. Filtered types (nzb, subtitle,
  /// http, unknown) never appear here.
  final List<HayaseExtensionInfo> extensions;

  /// Filtered-out counts by declared type/reason, stated in UI.
  final Map<String, int> filteredCounts;

  /// The ACTIVE profile's per-extension switches. Adding an
  /// index switches nothing on and downloads no code; an
  /// extension's JS is fetched only when the user enables it.
  /// Switches are per profile.
  final Map<String, bool> userEnabled;
  final Map<String, Map<String, bool>> enabledByProfile;

  String get tag => hayaseRepoTag(key);
  int get filteredTotal =>
      filteredCounts.values.fold(0, (sum, n) => sum + n);

  bool isUserEnabled(HayaseExtensionInfo extension) =>
      userEnabled[extension.id] == true;
}

/// Why adding, refreshing or enabling a Hayase index failed.
/// The screen localizes by kind (siklus36: the raw English
/// [HayaseInstallException.message] no longer reaches the
/// snack, same pattern as Nuvio siklus35); message keeps the
/// exact English wording for logs and tests. No kind carries
/// a URL, token or path.
enum HayaseInstallErrorKind {
  notIndex,
  invalidIndexUrl,
  noSupportedExtensionsFiltered,
  noSupportedExtensions,
  refreshKeptInstalled,
  repositoryRemoved,
  extensionNoLongerInRepository,
  flaggedSourcesToggleOff,
  codeTooLarge,
  noHayaseSourceExport,
  onlyPublicHttps,
  rateLimited,
  timedOut,
  fileTooLarge,
  httpStatus,
  requestFailed,
  tooManyRedirects,
}

class HayaseInstallException implements Exception {
  const HayaseInstallException(this.kind, {this.status, this.count})
    : assert(
        kind != HayaseInstallErrorKind.httpStatus || status != null,
        'httpStatus kind must carry a status',
      ),
      assert(
        kind != HayaseInstallErrorKind.noSupportedExtensionsFiltered ||
            count != null,
        'noSupportedExtensionsFiltered kind must carry a count',
      );
  final HayaseInstallErrorKind kind;

  /// HTTP status for [HayaseInstallErrorKind.httpStatus] only.
  final int? status;

  /// Filtered-out count for
  /// [HayaseInstallErrorKind.noSupportedExtensionsFiltered] only.
  final int? count;
  String get message => switch (kind) {
    HayaseInstallErrorKind.notIndex =>
      'That URL did not return a Hayase extension index.',
    HayaseInstallErrorKind.invalidIndexUrl =>
      'Enter a public https Hayase index URL.',
    HayaseInstallErrorKind.noSupportedExtensionsFiltered =>
      'That index lists no supported extensions '
          '($count filtered out: only torrent extensions are '
          'supported; NZB, subtitle and WebSeed are not).',
    HayaseInstallErrorKind.noSupportedExtensions =>
      'That index lists no supported extensions.',
    HayaseInstallErrorKind.refreshKeptInstalled =>
      'That index could not be refreshed; '
          'the installed copy was kept.',
    HayaseInstallErrorKind.repositoryRemoved =>
      'This repository was removed.',
    HayaseInstallErrorKind.extensionNoLongerInRepository =>
      'This extension is no longer in the repository.',
    HayaseInstallErrorKind.flaggedSourcesToggleOff =>
      'This extension is flagged 18+ and the 18+ sources '
          'toggle is off.',
    HayaseInstallErrorKind.codeTooLarge =>
      'The extension code is too large.',
    HayaseInstallErrorKind.noHayaseSourceExport =>
      'This extension does not export a Hayase source.',
    HayaseInstallErrorKind.onlyPublicHttps =>
      'Only public https URLs can be added.',
    HayaseInstallErrorKind.rateLimited =>
      'The host is rate-limiting requests. Try again later.',
    HayaseInstallErrorKind.timedOut => 'The request timed out.',
    HayaseInstallErrorKind.fileTooLarge => 'That file is too large.',
    HayaseInstallErrorKind.httpStatus => status == null
        ? 'The request failed.'
        : 'The host answered HTTP $status.',
    HayaseInstallErrorKind.requestFailed => 'The request failed.',
    HayaseInstallErrorKind.tooManyRedirects => 'Too many redirects.',
  };
  @override
  String toString() => message;
}

/// Owns installed Hayase indexes and runs their extensions in
/// per-extension-per-profile QuickJS engines (see
/// [HayaseRuntime]). Nothing is fetched at boot or when a
/// screen opens: the index is fetched on add/refresh, code
/// only on enable, and both are cached in Hive afterwards.
/// No credentials are collected or stored — manifest options
/// that look like API keys are refused at parse time and never
/// reach an extension.
class HayaseManager extends ChangeNotifier {
  HayaseManager({
    required Dio dio,
    this.profiles,
    Duration? fetchTimeout,
    bool Function()? nsfwAllowed,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
    this.catalogueSearch,
    bool? torrentSupported,
  }) : _dio = dio,
       _indexCache = indexCache,
       _indexFetcher = indexFetcher,
       _fetchTimeout = fetchTimeout ?? defaultFetchTimeout,
       _nsfwAllowed = nsfwAllowed,
       torrentSupported = torrentSupported ?? Platform.isAndroid {
    _runtime = HayaseRuntime(dio: dio);
  }

  static const String boxName = 'hayase_repos';
  static const String _masterKey = '__master_enabled';

  static const Duration callTimeout = Duration(seconds: 20);
  static const Duration defaultFetchTimeout = Duration(seconds: 15);
  static const int maxIndexBytes = 2 * 1024 * 1024;
  static const int maxCodeBytes = 2 * 1024 * 1024;

  final Dio _dio;
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;
  final ProfileSources? profiles;
  final Duration _fetchTimeout;
  final bool Function()? _nsfwAllowed;

  /// AniList search for the provider catalogue side.
  final HayaseCatalogueSearch? catalogueSearch;

  /// Torrent playback/download is Android-only (libtorrent4j
  /// native). Elsewhere the source stays out of the installed
  /// list and the screen states the limit.
  final bool torrentSupported;

  late final HayaseRuntime _runtime;

  int _revision = 0;
  int get revision => _revision;

  final Map<String, HayaseProvider> _providerCache = {};
  final SingleFlight<String, void> _loadFlights = SingleFlight();
  final SerialQueue _switchQueue = SerialQueue();
  final SerialQueue _recordQueue = SerialQueue();
  final Map<String, SerialQueue> _callQueues = {};
  final Map<String, DateTime> _lastCallAt = {};

  IndexCacheFreshness? repoStatus(String repoKey) {
    final repo = _storedRepo(repoKey);
    if (repo == null) return null;
    return _indexCache?.repoStatus('hayase', repo.url);
  }

  bool repoIsStale(String repoKey) =>
      repoStatus(repoKey) == IndexCacheFreshness.stale;

  Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<dynamic>(boxName);
    }
  }

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  String get _profileId => profiles?.effective() ?? 'default';

  bool get nsfwAllowed => _nsfwAllowed?.call() ?? false;

  bool get masterEnabled => _masterEnabledFor(_profileId);

  bool _masterEnabledFor(String profileId) {
    final own = _box.get('$_masterKey:$profileId');
    if (own is bool) return own;
    if (profileId == 'default') return _box.get(_masterKey) != false;
    return true;
  }

  /// The profile an operation starting right now belongs to.
  String get currentProfileId => _profileId;

  void _requireOwnList() {
    if (profiles?.isLocked ?? false) throw const SourcesLockedException();
  }

  void _changed() {
    _revision++;
    _providerCache.clear();
    notifyListeners();
  }

  bool _owns(String repoKey) => _ownsFor(repoKey, _profileId);

  bool _ownsFor(String repoKey, String profileId) =>
      profiles == null ||
      profiles!.isVisible(
        ProfileSources.nsHayaseRepo,
        repoKey,
        ProfileId(profileId),
      );

  List<HayaseRepo> get repos => [
    for (final repo in _storedRepos())
      if (_owns(repo.key)) repo,
  ];

  List<HayaseRepo> get allRepos => _storedRepos();

  List<HayaseRepo> _storedRepos() {
    final out = <HayaseRepo>[];
    for (final key in _box.keys) {
      if (key is! String || key.startsWith('__')) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      out.add(_repoFromStored(key, raw));
    }
    return stableSorted(
      out,
      ((HayaseRepo a, HayaseRepo b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))
          .thenBy((r) => r.key)
          .thenBy((r) => r.url),
    );
  }

  HayaseRepo _repoFromStored(String key, Map<dynamic, dynamic> raw) {
    final extensions = <HayaseExtensionInfo>[];
    final rawExtensions = raw['extensions'];
    if (rawExtensions is List) {
      for (final entry in rawExtensions) {
        if (entry is Map) {
          extensions.add(HayaseExtensionInfo.fromJson(entry));
        }
      }
    }
    Map<String, bool> switchesOf(Object? rawMap) => {
      if (rawMap is Map)
        for (final e in rawMap.entries) '${e.key}': e.value == true,
    };
    final byProfile = <String, Map<String, bool>>{};
    final rawByProfile = raw['enabledByProfile'];
    if (rawByProfile is Map) {
      for (final e in rawByProfile.entries) {
        byProfile['${e.key}'] = switchesOf(e.value);
      }
    }
    final filtered = <String, int>{};
    final rawFiltered = raw['filteredCounts'];
    if (rawFiltered is Map) {
      for (final e in rawFiltered.entries) {
        if (e.value is num) filtered['${e.key}'] = (e.value as num).toInt();
      }
    }
    return HayaseRepo(
      key: key,
      url: '${raw['url'] ?? ''}',
      name: '${raw['name'] ?? ''}',
      extensions: extensions,
      filteredCounts: filtered,
      userEnabled: byProfile[_profileId] ?? const {},
      enabledByProfile: byProfile,
    );
  }

  Map<String, dynamic> _storedMap(
    HayaseRepo repo, {
    Map<String, dynamic>? code,
  }) {
    final previous = _box.get(repo.key);
    return {
      'url': repo.url,
      'name': repo.name,
      'extensions': [for (final e in repo.extensions) e.toJson()],
      'filteredCounts': repo.filteredCounts,
      'enabledByProfile': repo.enabledByProfile,
      'code':
          code ??
          (previous is Map && previous['code'] is Map
              ? Map<String, dynamic>.from(previous['code'] as Map)
              : <String, dynamic>{}),
    };
  }

  HayaseRepo _withSwitches(
    HayaseRepo repo,
    Map<String, Map<String, bool>> byProfile, {
    List<HayaseExtensionInfo>? extensions,
    Map<String, int>? filteredCounts,
    String? profileId,
  }) => HayaseRepo(
    key: repo.key,
    url: repo.url,
    name: repo.name,
    extensions: extensions ?? repo.extensions,
    filteredCounts: filteredCounts ?? repo.filteredCounts,
    userEnabled: byProfile[profileId ?? _profileId] ?? const {},
    enabledByProfile: byProfile,
  );

  HayaseRepo? _storedRepo(String key) =>
      _storedRepos().where((r) => r.key == key).firstOrNull;

  Map<String, dynamic> _codeMap(String repoKey) {
    final raw = _box.get(repoKey);
    return raw is Map && raw['code'] is Map
        ? Map<String, dynamic>.from(raw['code'] as Map)
        : <String, dynamic>{};
  }

  bool isAdded(String url) {
    final key = hayaseRepoUrlKey(url);
    return repos.any((repo) => repo.key == key);
  }

  List<String> get addedUrls => [for (final repo in repos) repo.url];

  String _repoNameFor(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.host == 'raw.githubusercontent.com' && segs.length >= 2) {
      return '${segs[0]}/${segs[1]}';
    }
    // exten.pages.dev/index.json vs dub/index.json must read
    // as different repos in the list.
    final dir = segs.length > 1 ? segs.sublist(0, segs.length - 1) : const [];
    return dir.isEmpty ? uri.host : '${uri.host}/${dir.join('/')}';
  }

  /// Claims an already-stored repo for [profileId] inside the
  /// record queue, stripping any state recorded under that
  /// profile before it claimed the repo (fresh-claim rule).
  Future<HayaseRepo?> _claimStored(String key, String profileId) {
    return _recordQueue.run(() async {
      final stored = _storedRepo(key);
      if (stored == null) return null;
      if (_ownsFor(key, profileId) || (profiles?.isRestoring ?? false)) {
        return _withSwitches(
          stored,
          stored.enabledByProfile,
          profileId: profileId,
        );
      }
      final byProfile = {
        for (final e in stored.enabledByProfile.entries)
          if (e.key != profileId) e.key: {...e.value},
      };
      final stripped = _withSwitches(stored, byProfile, profileId: profileId);
      await _box.put(key, _storedMap(stripped));
      for (final ext in stored.extensions) {
        _unload(stored, ext.id, profileId: profileId);
      }
      await profiles?.addOwner(
        ProfileSources.nsHayaseRepo,
        key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return stripped;
    });
  }

  /// Installs a just-fetched repo inside the record queue,
  /// merging over any record that landed meanwhile so another
  /// profile's switches and cached code survive.
  Future<HayaseRepo> _installFetched(HayaseRepo fetched, String profileId) {
    return _recordQueue.run(() async {
      final existing = _storedRepo(fetched.key);
      if (existing == null) {
        await _box.put(fetched.key, _storedMap(fetched, code: const {}));
        await profiles?.addOwner(
          ProfileSources.nsHayaseRepo,
          fetched.key,
          alreadyOnDevice: false,
          forProfile: ProfileId(profileId),
        );
        _changed();
        return fetched;
      }
      final keepMine =
          _ownsFor(fetched.key, profileId) ||
          (profiles?.isRestoring ?? false);
      final byProfile = {
        for (final e in existing.enabledByProfile.entries)
          if (keepMine || e.key != profileId) e.key: {...e.value},
      };
      final merged = HayaseRepo(
        key: fetched.key,
        url: fetched.url,
        name: fetched.name,
        extensions: fetched.extensions,
        filteredCounts: fetched.filteredCounts,
        userEnabled: byProfile[profileId] ?? const {},
        enabledByProfile: byProfile,
      );
      final oldById = {for (final e in existing.extensions) e.id: e};
      final newIds = {for (final e in fetched.extensions) e.id};
      final code = _codeMap(fetched.key);
      final dropped = <String>[];
      for (final ext in fetched.extensions) {
        final old = oldById[ext.id];
        if (old != null &&
            (old.version != ext.version || old.codeUrl != ext.codeUrl)) {
          code.remove(ext.id);
          dropped.add(ext.id);
        }
      }
      for (final old in existing.extensions) {
        if (!newIds.contains(old.id)) {
          code.remove(old.id);
          dropped.add(old.id);
        }
      }
      await _box.put(fetched.key, _storedMap(merged, code: code));
      for (final id in dropped) {
        _unload(merged, id);
      }
      if (!keepMine) {
        for (final ext in merged.extensions) {
          _unload(merged, ext.id, profileId: profileId);
        }
      }
      await profiles?.addOwner(
        ProfileSources.nsHayaseRepo,
        fetched.key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return merged;
    });
  }

  ({List<HayaseExtensionInfo> extensions, Map<String, int> filteredCounts})
  _parseIndexText(String text, String url) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const HayaseInstallException(HayaseInstallErrorKind.notIndex);
    }
    try {
      return parseHayaseIndex(decoded, repoUrl: url);
    } on HayaseFormatException {
      // The parser's only wording is the notIndex sentence.
      throw const HayaseInstallException(HayaseInstallErrorKind.notIndex);
    }
  }

  /// Adds an index by URL through the one path behind both the
  /// manual field and a suggested-repo tap. Fetches the index
  /// only: no code, nothing switched on. An index with no
  /// torrent extension (e.g. NZB-only) is rejected honestly.
  /// A repo already on the device for another profile is
  /// claimed without a fetch.
  Future<HayaseRepo> addRepo(String url) => _addRepo(url, _profileId);

  Future<HayaseRepo> _addRepo(String url, String profileId) async {
    _requireOwnList();
    final trimmed = url.trim();
    // An already-stored repo is claimed/returned whatever
    // spelling (http, mirror, case) the duplicate arrived in;
    // only a genuinely new index must be public https.
    final key = hayaseRepoUrlKey(trimmed);
    if (_storedRepo(key) != null) {
      final claimed = await _claimStored(key, profileId);
      if (claimed != null) return claimed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const HayaseInstallException(HayaseInstallErrorKind.invalidIndexUrl);
    }
    final fetched = await _fetchIndexText(
      trimmed,
      validate: (body) {
        final parsed = _parseIndexText(body, trimmed);
        if (parsed.extensions.isEmpty) {
          throw HayaseInstallException(
            HayaseInstallErrorKind.noSupportedExtensionsFiltered,
            count: parsed.filteredCounts.values.fold<int>(0, (a, b) => a + b),
          );
        }
        return true;
      },
    );
    final parsed = _parseIndexText(fetched.text, trimmed);
    if (parsed.extensions.isEmpty) {
      throw const HayaseInstallException(HayaseInstallErrorKind.noSupportedExtensions);
    }
    final repo = HayaseRepo(
      key: key,
      url: trimmed,
      name: _repoNameFor(trimmed),
      extensions: parsed.extensions,
      filteredCounts: parsed.filteredCounts,
      userEnabled: const {},
    );
    return _installFetched(repo, profileId);
  }

  /// Re-fetches the index, keeping switches for extensions
  /// that survive and dropping cached code whose version or
  /// code URL changed. A stale body proves nothing current and
  /// leaves the repo untouched. Returns how many
  /// active-profile enabled extensions changed or vanished.
  Future<int> refreshRepo(
    String repoKey, {
    bool force = true,
    bool background = false,
  }) async {
    if (!background) _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return 0;
    try {
      final fetched = await _fetchIndexText(
        repo.url,
        force: force,
        validate: (body) {
          final parsed = _parseIndexText(body, repo.url);
          if (parsed.extensions.isEmpty) {
            throw const HayaseInstallException(HayaseInstallErrorKind.noSupportedExtensions);
          }
          return true;
        },
      );
      if (fetched.freshness == IndexCacheFreshness.stale) {
        if (background) return 0;
        throw const HayaseInstallException(HayaseInstallErrorKind.refreshKeptInstalled);
      }
      final parsed = _parseIndexText(fetched.text, repo.url);
      if (parsed.extensions.isEmpty) {
        throw const HayaseInstallException(HayaseInstallErrorKind.noSupportedExtensions);
      }
      var changed = 0;
      final newById = {for (final e in parsed.extensions) e.id: e};
      for (final old in repo.extensions) {
        if (!repo.isUserEnabled(old)) continue;
        final fresh = newById[old.id];
        if (fresh == null ||
            fresh.version != old.version ||
            fresh.codeUrl != old.codeUrl) {
          changed++;
        }
      }
      final refreshed = await _recordQueue.run(() async {
        final fresh = _storedRepo(repoKey);
        if (fresh == null) return false;
        final oldById = {for (final e in fresh.extensions) e.id: e};
        final newIds = {for (final e in parsed.extensions) e.id};
        for (final old in fresh.extensions) {
          if (!newIds.contains(old.id)) _unload(fresh, old.id);
        }
        final oldCode = _codeMap(repoKey);
        final code = <String, dynamic>{};
        for (final ext in parsed.extensions) {
          final old = oldById[ext.id];
          final cached = oldCode[ext.id];
          if (cached != null &&
              old != null &&
              old.version == ext.version &&
              old.codeUrl == ext.codeUrl) {
            code[ext.id] = cached;
          } else {
            _unload(fresh, ext.id);
          }
        }
        final updated = _withSwitches(
          fresh,
          {
            for (final e in fresh.enabledByProfile.entries)
              e.key: {
                for (final ext in parsed.extensions)
                  if (e.value.containsKey(ext.id)) ext.id: e.value[ext.id]!,
              },
          },
          extensions: parsed.extensions,
          filteredCounts: parsed.filteredCounts,
        );
        await _box.put(repoKey, _storedMap(updated, code: code));
        return true;
      });
      if (refreshed) _changed();
      return refreshed ? changed : 0;
    } catch (_) {
      if (background) return 0;
      rethrow;
    }
  }

  /// AY24: impak hapus repo terhadap kepemilikan bersama,
  /// untuk dialog konfirmasi — pemilik terakhir menghapus
  /// repo dari perangkat, pemilik lain mempertahankannya.
  RepoRemoveImpact removeRepoImpact(String repoKey) {
    final inProfile = repos.any((r) => r.key == repoKey);
    final otherOwners =
        profiles
            ?.recordedOwners(ProfileSources.nsHayaseRepo, repoKey)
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
    final profileId = _profileId;
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return;
    final p = profiles;
    final lastOwner =
        p == null ||
        await p.removeOwner(
          ProfileSources.nsHayaseRepo,
          repoKey,
          forProfile: ProfileId(profileId),
        );
    await _recordQueue.run(() async {
      final fresh = _storedRepo(repoKey);
      if (fresh == null) return;
      final otherOwners =
          p
              ?.recordedOwners(ProfileSources.nsHayaseRepo, repoKey)
              .where((owner) => owner != profileId) ??
          const <String>[];
      if (lastOwner && otherOwners.isEmpty) {
        for (final ext in fresh.extensions) {
          _unload(fresh, ext.id);
        }
        await _box.delete(repoKey);
        return;
      }
      final byProfile = {
        for (final e in fresh.enabledByProfile.entries)
          if (e.key != profileId) e.key: {...e.value},
      };
      await _box.put(
        repoKey,
        _storedMap(_withSwitches(fresh, byProfile, profileId: profileId)),
      );
      for (final ext in fresh.extensions) {
        _unload(fresh, ext.id, profileId: profileId);
      }
    });
    _changed();
  }

  Future<void> setMasterEnabled(bool enabled) async {
    _requireOwnList();
    final profileId = _profileId;
    await _recordQueue.run(
      () => _box.put('$_masterKey:$profileId', enabled),
    );
    if (!enabled) {
      for (final repo in _storedRepos()) {
        if (!_ownsFor(repo.key, profileId)) continue;
        for (final ext in repo.extensions) {
          _unload(repo, ext.id, profileId: profileId);
        }
      }
    }
    _changed();
  }

  /// Switches one extension on or off for the active profile.
  /// Switching on downloads its JS now (validating the default
  /// export), so a broken bundle is reported here instead of
  /// at play time. An adult-flagged extension cannot be
  /// switched on while the 18+ toggle is off.
  Future<void> setExtensionEnabled(
    String repoKey,
    String extensionId,
    bool enabled,
  ) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    final ext = repo?.extensions
        .where((e) => e.id == extensionId)
        .firstOrNull;
    if (repo == null || ext == null) return;
    await _setEnabledForProfile(repo, ext, _profileId, enabled);
    _changed();
  }

  Future<void> _setEnabledForProfile(
    HayaseRepo repo,
    HayaseExtensionInfo ext,
    String profileId,
    bool enabled,
  ) => _switchQueue.run(
    () => _setEnabledForProfileLocked(repo, ext, profileId, enabled),
  );

  Future<void> _setEnabledForProfileLocked(
    HayaseRepo repo,
    HayaseExtensionInfo ext,
    String profileId,
    bool enabled,
  ) async {
    final freshRepo = _storedRepo(repo.key);
    final freshExt = freshRepo?.extensions
        .where((e) => e.id == ext.id)
        .firstOrNull;
    if (freshRepo == null || freshExt == null) {
      if (enabled) {
        throw HayaseInstallException(
          freshRepo == null
              ? HayaseInstallErrorKind.repositoryRemoved
              : HayaseInstallErrorKind.extensionNoLongerInRepository,
        );
      }
      _unload(repo, ext.id, profileId: profileId);
      return;
    }
    if (enabled) {
      if (freshExt.isNsfw && !nsfwAllowed) {
        throw const HayaseInstallException(HayaseInstallErrorKind.flaggedSourcesToggleOff);
      }
      await _ensureCode(freshRepo, freshExt);
    }
    final written = await _recordQueue.run(() async {
      final current = _storedRepo(repo.key);
      if (current == null ||
          !current.extensions.any((e) => e.id == ext.id)) {
        return false;
      }
      final byProfile = {
        for (final e in current.enabledByProfile.entries)
          e.key: {...e.value},
      };
      byProfile.putIfAbsent(profileId, () => {})[ext.id] = enabled;
      await _box.put(
        repo.key,
        _storedMap(_withSwitches(current, byProfile, profileId: profileId)),
      );
      return true;
    });
    if (!written) {
      if (enabled) {
        throw const HayaseInstallException(HayaseInstallErrorKind.repositoryRemoved);
      }
      return;
    }
    if (!enabled) {
      _unload(freshRepo, ext.id, profileId: profileId);
    }
  }

  /// Extensions that may run right now: master on, repo
  /// visible, user switched on, 18+ gate satisfied, and a
  /// torrent engine exists on this platform.
  List<({HayaseRepo repo, HayaseExtensionInfo extension})>
  get activeExtensions {
    if (!masterEnabled || !torrentSupported) return const [];
    return [
      for (final repo in repos)
        for (final ext in repo.extensions)
          if (repo.isUserEnabled(ext) && (!ext.isNsfw || nsfwAllowed))
            (repo: repo, extension: ext),
    ];
  }

  List<({EntityId id, String name})> get installedSources => [
    for (final active in activeExtensions)
      (
        id: EntityId(hayaseSourceId(active.repo.tag, active.extension.id)),
        name: active.extension.name,
      ),
  ];

  bool hasSource(SourceId sourceId) => get(sourceId) != null;

  HayaseProvider? get(SourceId sourceId) {
    final parsed = parseHayaseSourceId(sourceId);
    if (parsed == null) return null;
    for (final active in activeExtensions) {
      if (active.repo.tag == parsed.repoTag &&
          active.extension.id == parsed.extensionId) {
        return _providerCache[sourceId] ??= HayaseProvider(
          manager: this,
          repo: active.repo,
          extension: active.extension,
        );
      }
    }
    return null;
  }

  String? displayNameFor(SourceId sourceId) => get(sourceId)?.displayName;

  ProviderType? typeFor(SourceId sourceId) =>
      parseHayaseSourceId(sourceId) == null ? null : ProviderType.anime;

  void _unload(HayaseRepo repo, String extensionId, {String? profileId}) {
    _runtime.unload(
      hayaseSourceId(repo.tag, extensionId),
      profileId: profileId,
    );
  }

  /// Downloads (or reuses) the extension JS, validates the
  /// default export by transforming it, and caches the
  /// transformed code. Falls back to the cache as stored now
  /// on a network failure; a contract verdict (no default
  /// export, too large) never falls back.
  Future<String> _ensureCode(
    HayaseRepo repo,
    HayaseExtensionInfo ext,
  ) async {
    try {
      final code = await _fetchBoundedText(ext.codeUrl, maxCodeBytes);
      if (utf8.encode(code).length > maxCodeBytes) {
        throw const HayaseInstallException(HayaseInstallErrorKind.codeTooLarge);
      }
      final js = hayaseTransformCode(code);
      if (js == null) {
        throw const HayaseInstallException(HayaseInstallErrorKind.noHayaseSourceExport);
      }
      await _recordQueue.run(() async {
        final current = _storedRepo(repo.key);
        if (current == null) {
          throw const HayaseInstallException(HayaseInstallErrorKind.repositoryRemoved);
        }
        final codeMap = _codeMap(repo.key);
        codeMap[ext.id] = {
          'version': ext.version,
          'codeUrl': ext.codeUrl,
          'js': js,
        };
        await _box.put(repo.key, _storedMap(current, code: codeMap));
      });
      return js;
    } catch (e) {
      if (e is HayaseInstallException &&
          (e.kind == HayaseInstallErrorKind.noHayaseSourceExport ||
              e.kind == HayaseInstallErrorKind.codeTooLarge ||
              e.kind == HayaseInstallErrorKind.repositoryRemoved)) {
        rethrow;
      }
      final cached = _codeMap(repo.key)[ext.id];
      if (cached is Map &&
          cached['codeUrl'] == ext.codeUrl &&
          cached['js'] is String &&
          (cached['js'] as String).isNotEmpty) {
        return cached['js'] as String;
      }
      rethrow;
    }
  }

  ({HayaseRepo repo, HayaseExtensionInfo extension})? _currentlyActive(
    String repoKey,
    String extensionId,
    String profileId,
  ) {
    if (!torrentSupported) return null;
    if (!_masterEnabledFor(profileId)) return null;
    if (!_ownsFor(repoKey, profileId)) return null;
    for (final repo in _storedRepos()) {
      if (repo.key != repoKey) continue;
      for (final ext in repo.extensions) {
        if (ext.id == extensionId &&
            repo.enabledByProfile[profileId]?[ext.id] == true &&
            (!ext.isNsfw || nsfwAllowed)) {
          return (
            repo: _withSwitches(
              repo,
              repo.enabledByProfile,
              profileId: profileId,
            ),
            extension: ext,
          );
        }
      }
    }
    return null;
  }

  Future<void> _ensureLoaded(
    HayaseRepo repo,
    HayaseExtensionInfo ext,
    String profileId,
  ) {
    final sourceId = hayaseSourceId(repo.tag, ext.id);
    if (_runtime.isLoaded(sourceId, profileId)) return Future.value();
    return _loadFlights.run('$profileId\u0000$sourceId', () async {
      if (_runtime.isLoaded(sourceId, profileId)) return;
      final cached = _codeMap(repo.key)[ext.id];
      final String js;
      if (cached is Map &&
          cached['js'] is String &&
          (cached['js'] as String).isNotEmpty) {
        js = cached['js'] as String;
      } else {
        js = await _ensureCode(repo, ext);
      }
      await _runtime.load(
        sourceId: sourceId,
        profileId: profileId,
        js: js,
      );
    });
  }

  /// Runs one extension method for an extension active right
  /// now, returning the decoded JSON result — or null when it
  /// is no longer active (disabled, master off, repo removed,
  /// 18+ gate closed, non-Android), so a stale provider
  /// answers empty instead of running code.
  Future<Object?> callExtension(
    HayaseRepo repo,
    HayaseExtensionInfo ext,
    String method,
    List<Object?> args, {
    Duration timeout = callTimeout,
    String? profileId,
  }) {
    final capturedProfileId = profileId ?? _profileId;
    final sourceId = hayaseSourceId(repo.tag, ext.id);
    final queue = _callQueues.putIfAbsent(sourceId, SerialQueue.new);
    return queue.run(() async {
      var current = _currentlyActive(repo.key, ext.id, capturedProfileId);
      if (current == null) return null;
      // Manifest rateLimit: space calls to this extension.
      final rate = current.extension.rateLimit;
      if (rate != null && rate > 0) {
        final last = _lastCallAt[sourceId];
        if (last != null) {
          final minGap = Duration(milliseconds: (1000 / rate).ceil());
          final wait = minGap - DateTime.now().difference(last);
          if (wait > Duration.zero) await Future<void>.delayed(wait);
        }
      }
      try {
        await _ensureLoaded(
          current.repo,
          current.extension,
          capturedProfileId,
        );
      } catch (_) {
        if (_currentlyActive(repo.key, ext.id, capturedProfileId) == null) {
          return null;
        }
        rethrow;
      }
      current = _currentlyActive(repo.key, ext.id, capturedProfileId);
      if (current == null) {
        _unload(repo, ext.id, profileId: capturedProfileId);
        return null;
      }
      _lastCallAt[sourceId] = DateTime.now();
      final raw = await _runtime.call(
        sourceId,
        capturedProfileId,
        method,
        args,
        timeout: timeout,
      );
      if (raw.isEmpty || raw == 'null') return null;
      return jsonDecode(raw);
    });
  }

  // ---- bounded fetch (index / code) ----

  Future<({String text, IndexCacheFreshness? freshness})> _fetchIndexText(
    String url, {
    bool force = false,
    required bool Function(String body) validate,
  }) async {
    final cache = _indexCache;
    if (cache == null) {
      final text = await _fetchBoundedText(url, maxIndexBytes);
      validate(text);
      return (text: text, freshness: null);
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const HayaseInstallException(HayaseInstallErrorKind.onlyPublicHttps);
    }
    try {
      final result = await cache.getOrFetch(
        ecosystem: 'hayase',
        url: uri,
        ttl: IndexCacheTtl.jsIndex,
        force: force,
        fetcher: _indexFetcher,
        maxBodyBytes: maxIndexBytes,
        validate: (bytes) =>
            validate(utf8.decode(bytes, allowMalformed: true)),
      );
      cache.recordRepoStatus('hayase', url, result.freshness);
      return (
        text: utf8.decode(result.bytes, allowMalformed: true),
        freshness: result.freshness,
      );
    } on HayaseInstallException {
      rethrow;
    } on IndexCacheException catch (e) {
      throw switch (e.status) {
        429 => const HayaseInstallException(HayaseInstallErrorKind.rateLimited),
        null when e.message.contains('timed out') =>
          const HayaseInstallException(HayaseInstallErrorKind.timedOut),
        null when e.message.contains('too large') =>
          const HayaseInstallException(HayaseInstallErrorKind.fileTooLarge),
        final status? => HayaseInstallException(
          HayaseInstallErrorKind.httpStatus,
          status: status,
        ),
        _ => const HayaseInstallException(HayaseInstallErrorKind.requestFailed),
      };
    } catch (_) {
      throw const HayaseInstallException(HayaseInstallErrorKind.requestFailed);
    }
  }

  Future<String> _fetchBoundedText(String url, int maxBytes) async {
    final deadline = DateTime.now().add(_fetchTimeout);
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const HayaseInstallException(HayaseInstallErrorKind.onlyPublicHttps);
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const HayaseInstallException(HayaseInstallErrorKind.timedOut);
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
                extra: const {'hutatsu.hayaseExtension': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException('hayase fetch');
              },
            );
      } on TimeoutException {
        throw const HayaseInstallException(HayaseInstallErrorKind.timedOut);
      } catch (e) {
        if (e is DioException && CancelToken.isCancel(e)) {
          throw const HayaseInstallException(HayaseInstallErrorKind.timedOut);
        }
        throw const HayaseInstallException(HayaseInstallErrorKind.requestFailed);
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || hop >= 3) {
          throw const HayaseInstallException(HayaseInstallErrorKind.tooManyRedirects);
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw const HayaseInstallException(HayaseInstallErrorKind.rateLimited);
      }
      if (status != 200) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        // statusCode null collapses to 0 above; never snack HTTP 0.
        throw status == 0
            ? const HayaseInstallException(HayaseInstallErrorKind.requestFailed)
            : HayaseInstallException(HayaseInstallErrorKind.httpStatus, status: status);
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
        throw HayaseInstallException(
          e.failure == BoundedStreamFailure.tooLarge
              ? HayaseInstallErrorKind.fileTooLarge
              : HayaseInstallErrorKind.timedOut,
        );
      } catch (_) {
        throw const HayaseInstallException(HayaseInstallErrorKind.requestFailed);
      }
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  // ---- backup ----

  /// Backup entries: `{url, enabledExtensions,
  /// enabledByProfile}`. Code is never embedded — it
  /// re-downloads on restore. P2P consent never enters a
  /// backup either (see TorrentPrivacy).
  List<Map<String, dynamic>> backupEntries() => [
    for (final repo in allRepos)
      {
        'url': repo.url,
        'enabledExtensions': [
          for (final ext in repo.extensions)
            if (repo.enabledByProfile.values.any(
              (switches) => switches[ext.id] == true,
            ))
              ext.id,
        ],
        'enabledByProfile': {
          for (final e in repo.enabledByProfile.entries)
            e.key: [
              for (final ext in repo.extensions)
                if (e.value[ext.id] == true) ext.id,
            ],
        },
      },
  ];

  Future<List<String>> restoreBackupEntries(List<dynamic> entries) async {
    final restoringProfileId = _profileId;
    final failures = <String>[];
    for (final raw in entries) {
      if (raw is! Map) continue;
      final url = (raw['url'] ?? '').toString();
      if (url.isEmpty) continue;
      try {
        final repo = await _addRepo(url, restoringProfileId);
        final byProfile = raw['enabledByProfile'];
        if (byProfile is Map) {
          for (final e in byProfile.entries) {
            final ids =
                (e.value as List?)?.whereType<String>() ?? const <String>[];
            for (final extId in ids) {
              await _restoreEnable(
                repo,
                extId,
                '${e.key}',
                restoringProfileId,
                failures,
              );
            }
          }
        } else {
          final enabled =
              (raw['enabledExtensions'] as List?)?.whereType<String>() ??
              const <String>[];
          for (final extId in enabled) {
            await _restoreEnable(
              repo,
              extId,
              restoringProfileId,
              restoringProfileId,
              failures,
            );
          }
        }
      } catch (_) {
        failures.add('Hayase repository: $url');
      }
    }
    return failures;
  }

  Future<void> _restoreEnable(
    HayaseRepo repo,
    String extensionId,
    String profileId,
    String restoringProfileId,
    List<String> failures,
  ) async {
    final p = profiles;
    final mayEnable =
        profileId == restoringProfileId ||
        (p != null &&
            (p.isRestoring ||
                p
                    .recordedOwners(ProfileSources.nsHayaseRepo, repo.key)
                    .contains(profileId)));
    if (!mayEnable) {
      failures.add(
        'Hayase extension: $extensionId '
        '(profile has not claimed this repository)',
      );
      return;
    }
    try {
      final stored =
          _storedRepos().where((r) => r.key == repo.key).firstOrNull ?? repo;
      final ext = stored.extensions
          .where((e) => e.id == extensionId)
          .firstOrNull;
      if (ext == null) {
        failures.add('Hayase extension: $extensionId');
        return;
      }
      await _setEnabledForProfile(stored, ext, profileId, true);
    } catch (_) {
      failures.add('Hayase extension: $extensionId');
    }
  }

  @override
  void dispose() {
    _runtime.dispose();
    super.dispose();
  }
}
