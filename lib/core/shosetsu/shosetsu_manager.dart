import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../async/serial_queue.dart';
import '../async/single_flight.dart';
import '../cache/index_cache.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../profiles/profile_sources.dart';
import '../repository/repo_lifecycle.dart';
import 'shosetsu_index.dart';
import 'shosetsu_provider.dart';
import 'shosetsu_repo_url.dart';
import 'shosetsu_runtime.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// One installed Shosetsu repository, as stored.
class ShosetsuRepo {
  const ShosetsuRepo({
    required this.key,
    required this.url,
    required this.name,
    required this.scripts,
    required this.libraries,
    required this.userEnabled,
    this.enabledByProfile = const {},
  });

  /// Normalised repo base — the de-duplication key shared with
  /// the suggestion tile (`shosetsuRepoUrlKey`).
  final String key;
  final String url;
  final String name;
  final List<ShosetsuScriptInfo> scripts;
  final List<ShosetsuLibraryInfo> libraries;

  /// The ACTIVE profile's per-extension switches. Adding a repo
  /// switches nothing on and downloads no Lua; a script (and
  /// its declared libraries) is fetched only when the user
  /// enables that extension. Switches are per profile.
  final Map<String, bool> userEnabled;
  final Map<String, Map<String, bool>> enabledByProfile;

  String get tag => shosetsuRepoTag(key);

  bool isUserEnabled(ShosetsuScriptInfo script) =>
      userEnabled[script.id] == true;
}

/// Why adding, refreshing or enabling a Shosetsu repository
/// failed. The screen localizes by kind (siklus37, pola
/// Nuvio siklus35/Hayase siklus36); message keeps the exact
/// English wording for logs and tests. No kind carries a
/// URL, token or path; detail is only a library version or
/// library name.
enum ShosetsuInstallErrorKind {
  invalidUrl,
  noUsableExtensions,
  refreshKeptInstalled,
  repositoryRemoved,
  extensionNoLongerInRepository,
  libraryVersionUnsupported,
  flaggedSourcesToggleOff,
  extensionHashMismatch,
  libraryHashMismatch,
  noUsableDownloadUrl,
  noShosetsuHeader,
  headerIncomplete,
  headerIdMismatch,
  headerVersionMismatch,
  headerLibraryVersionMismatch,
  missingExtensionLibrary,
  notIndex,
  onlyPublicHttps,
  rateLimited,
  timedOut,
  fileTooLarge,
  httpStatus,
  requestFailed,
  tooManyRedirects,
}

class ShosetsuInstallException implements Exception {
  const ShosetsuInstallException(this.kind, {this.status, this.detail})
    : assert(
        kind != ShosetsuInstallErrorKind.httpStatus || status != null,
        'httpStatus kind must carry a status',
      );
  final ShosetsuInstallErrorKind kind;

  /// HTTP status for [ShosetsuInstallErrorKind.httpStatus] only.
  final int? status;

  /// Library version or name for the library kinds only.
  final String? detail;
  String get message => switch (kind) {
    ShosetsuInstallErrorKind.invalidUrl =>
      'Enter a public https Shosetsu repository URL.',
    ShosetsuInstallErrorKind.noUsableExtensions =>
      'That repository lists no usable Shosetsu extensions.',
    ShosetsuInstallErrorKind.refreshKeptInstalled =>
      'That repository could not be refreshed; '
          'the installed copy was kept.',
    ShosetsuInstallErrorKind.repositoryRemoved =>
      'This repository was removed.',
    ShosetsuInstallErrorKind.extensionNoLongerInRepository =>
      'This extension is no longer in the repository.',
    ShosetsuInstallErrorKind.libraryVersionUnsupported =>
      'This extension needs Shosetsu library '
          '${detail ?? ''}; this host supports '
          '$shosetsuSupportedLibVer.',
    ShosetsuInstallErrorKind.flaggedSourcesToggleOff =>
      'This extension is flagged 18+ and the 18+ sources '
          'toggle is off.',
    ShosetsuInstallErrorKind.extensionHashMismatch =>
      'The downloaded extension does not match its declared hash.',
    ShosetsuInstallErrorKind.libraryHashMismatch =>
      'The downloaded library does not match its declared hash.',
    ShosetsuInstallErrorKind.noUsableDownloadUrl =>
      'This extension has no usable download URL.',
    ShosetsuInstallErrorKind.noShosetsuHeader =>
      'This extension has no Shosetsu header.',
    ShosetsuInstallErrorKind.headerIncomplete =>
      'The extension header does not declare its id, '
          'version and library version.',
    ShosetsuInstallErrorKind.headerIdMismatch =>
      'The extension header id does not match the index.',
    ShosetsuInstallErrorKind.headerVersionMismatch =>
      'The extension header version does not match the index.',
    ShosetsuInstallErrorKind.headerLibraryVersionMismatch =>
      'The extension header library version does not match '
          'the index.',
    ShosetsuInstallErrorKind.missingExtensionLibrary =>
      'MissingExtensionLibrary: ${detail ?? ''}',
    ShosetsuInstallErrorKind.notIndex =>
      'That URL did not return a Shosetsu repository index.',
    ShosetsuInstallErrorKind.onlyPublicHttps =>
      'Only public https URLs can be added.',
    ShosetsuInstallErrorKind.rateLimited =>
      'The host is rate-limiting requests. Try again later.',
    ShosetsuInstallErrorKind.timedOut => 'The request timed out.',
    ShosetsuInstallErrorKind.fileTooLarge => 'That file is too large.',
    ShosetsuInstallErrorKind.httpStatus => status == null
        ? 'The request failed.'
        : 'The host answered HTTP $status.',
    ShosetsuInstallErrorKind.requestFailed => 'The request failed.',
    ShosetsuInstallErrorKind.tooManyRedirects => 'Too many redirects.',
  };
  @override
  String toString() => message;
}

/// Owns installed Shosetsu repositories and runs their Lua
/// extensions in per-extension worker isolates (see
/// [ShosetsuRuntime]). Nothing is fetched at boot or when a
/// screen opens: the index is fetched on add/refresh, script
/// and library Lua only on enable (or a `Require` the header
/// did not declare), and both are cached in Hive afterwards.
/// Settings values live per profile in the same box, are never
/// logged, and never enter a backup.
class ShosetsuManager extends ChangeNotifier {
  ShosetsuManager({
    required Dio dio,
    this.profiles,
    Duration? fetchTimeout,
    bool Function()? nsfwAllowed,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
  }) : _dio = dio,
       _indexCache = indexCache,
       _indexFetcher = indexFetcher,
       _fetchTimeout = fetchTimeout ?? defaultFetchTimeout,
       _nsfwAllowed = nsfwAllowed {
    _runtime = ShosetsuRuntime(dio: dio);
  }

  static const String boxName = 'shosetsu_repos';
  static const String _masterKey = '__master_enabled';

  /// Hard ceiling for one provider method call. Locked by test.
  static const Duration callTimeout = Duration(seconds: 20);
  static const Duration defaultFetchTimeout = Duration(seconds: 15);
  static const int maxIndexBytes = 4 * 1024 * 1024;
  static const int maxCodeBytes = 2 * 1024 * 1024;

  final Dio _dio;
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;
  final ProfileSources? profiles;
  final Duration _fetchTimeout;
  final bool Function()? _nsfwAllowed;
  late final ShosetsuRuntime _runtime;

  IndexCacheFreshness? repoStatus(String repoKey) {
    final repo = _storedRepo(repoKey);
    if (repo == null) return null;
    return _indexCache?.repoStatus('shosetsu', shosetsuIndexUrl(repo.url));
  }

  bool repoIsStale(String repoKey) =>
      repoStatus(repoKey) == IndexCacheFreshness.stale;

  int _revision = 0;
  int get revision => _revision;

  final Map<String, ShosetsuProvider> _providerCache = {};
  final SingleFlight<String, void> _loadFlights = SingleFlight();
  final SerialQueue _switchQueue = SerialQueue();
  final SerialQueue _recordQueue = SerialQueue();
  final Map<String, SerialQueue> _callQueues = {};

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
        ProfileSources.nsShosetsuRepo,
        repoKey,
        ProfileId(profileId),
      );

  List<ShosetsuRepo> get repos => [
    for (final repo in _storedRepos())
      if (_owns(repo.key)) repo,
  ];

  List<ShosetsuRepo> get allRepos => _storedRepos();

  List<ShosetsuRepo> _storedRepos() {
    final out = <ShosetsuRepo>[];
    for (final key in _box.keys) {
      if (key is! String || key.startsWith('__')) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      out.add(_repoFromStored(key, raw));
    }
    return stableSorted(
      out,
      ((ShosetsuRepo a, ShosetsuRepo b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))
          .thenBy((r) => r.key)
          .thenBy((r) => r.url),
    );
  }

  ShosetsuRepo _repoFromStored(String key, Map<dynamic, dynamic> raw) {
    final scripts = <ShosetsuScriptInfo>[];
    if (raw['scripts'] is List) {
      for (final entry in raw['scripts'] as List) {
        if (entry is Map) {
          final info = ShosetsuScriptInfo.fromStored(entry);
          if (info != null) scripts.add(info);
        }
      }
    }
    final libraries = <ShosetsuLibraryInfo>[];
    if (raw['libraries'] is List) {
      for (final entry in raw['libraries'] as List) {
        if (entry is Map) {
          final info = ShosetsuLibraryInfo.fromJson(entry);
          if (info != null) libraries.add(info);
        }
      }
    }
    Map<String, bool> switchesOf(Object? rawMap) => {
      if (rawMap is Map)
        for (final e in rawMap.entries) '${e.key}': e.value == true,
    };
    final byProfile = <String, Map<String, bool>>{};
    if (raw['enabledByProfile'] is Map) {
      for (final e in (raw['enabledByProfile'] as Map).entries) {
        byProfile['${e.key}'] = switchesOf(e.value);
      }
    }
    return ShosetsuRepo(
      key: key,
      url: '${raw['url'] ?? ''}',
      name: '${raw['name'] ?? ''}',
      scripts: scripts,
      libraries: libraries,
      userEnabled: byProfile[_profileId] ?? const {},
      enabledByProfile: byProfile,
    );
  }

  Map<String, dynamic> _storedMap(
    ShosetsuRepo repo, {
    Map<String, dynamic>? code,
    Map<String, dynamic>? libraryCode,
    Map<String, dynamic>? settingsByProfile,
  }) {
    final previous = _box.get(repo.key);
    Map<String, dynamic> side(String name, Map<String, dynamic>? given) =>
        given ??
        (previous is Map && previous[name] is Map
            ? Map<String, dynamic>.from(previous[name] as Map)
            : <String, dynamic>{});
    return {
      'url': repo.url,
      'name': repo.name,
      'scripts': [for (final s in repo.scripts) s.toJson()],
      'libraries': [for (final l in repo.libraries) l.toJson()],
      'enabledByProfile': repo.enabledByProfile,
      'code': side('code', code),
      'libraryCode': side('libraryCode', libraryCode),
      'settingsByProfile': side('settingsByProfile', settingsByProfile),
    };
  }

  ShosetsuRepo _withSwitches(
    ShosetsuRepo repo,
    Map<String, Map<String, bool>> byProfile, {
    List<ShosetsuScriptInfo>? scripts,
    List<ShosetsuLibraryInfo>? libraries,
    String? profileId,
  }) => ShosetsuRepo(
    key: repo.key,
    url: repo.url,
    name: repo.name,
    scripts: scripts ?? repo.scripts,
    libraries: libraries ?? repo.libraries,
    userEnabled: byProfile[profileId ?? _profileId] ?? const {},
    enabledByProfile: byProfile,
  );

  ShosetsuRepo? _storedRepo(String key) =>
      _storedRepos().where((r) => r.key == key).firstOrNull;

  Map<String, dynamic> _sideMap(String repoKey, String name) {
    final raw = _box.get(repoKey);
    return raw is Map && raw[name] is Map
        ? Map<String, dynamic>.from(raw[name] as Map)
        : <String, dynamic>{};
  }

  ({ShosetsuRepo repo, Map<String, dynamic> settingsByProfile})
  _withoutProfileState(ShosetsuRepo repo, String profileId) {
    final byProfile = {
      for (final e in repo.enabledByProfile.entries)
        if (e.key != profileId) e.key: {...e.value},
    };
    return (
      repo: _withSwitches(repo, byProfile, profileId: profileId),
      settingsByProfile: _sideMap(repo.key, 'settingsByProfile')
        ..remove(profileId),
    );
  }

  bool isAdded(String url) {
    final key = shosetsuRepoUrlKey(url);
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
    if (segs.isNotEmpty) return '${uri.host}/${segs.last}';
    return uri.host;
  }

  Future<ShosetsuRepo?> _claimStored(String key, String profileId) {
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
      final stripped = _withoutProfileState(stored, profileId);
      await _box.put(
        key,
        _storedMap(
          stripped.repo,
          settingsByProfile: stripped.settingsByProfile,
        ),
      );
      for (final script in stored.scripts) {
        _unload(stored, script.id, profileId: profileId);
      }
      await profiles?.addOwner(
        ProfileSources.nsShosetsuRepo,
        key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return stripped.repo;
    });
  }

  /// Installs a just-fetched index inside the record queue,
  /// merging over any record that landed meanwhile: switches,
  /// cached code and settings survive; code whose script
  /// identity changed is dropped with its engine.
  Future<ShosetsuRepo> _installFetched(
    ShosetsuRepo fetched,
    String profileId,
  ) {
    return _recordQueue.run(() async {
      final existing = _storedRepo(fetched.key);
      if (existing == null) {
        await _box.put(
          fetched.key,
          _storedMap(fetched, code: const {}, libraryCode: const {}),
        );
        await profiles?.addOwner(
          ProfileSources.nsShosetsuRepo,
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
      final merged = _withSwitches(
        fetched,
        byProfile,
        profileId: profileId,
      );
      final dropped = _dropChangedCode(existing, fetched);
      await _box.put(
        fetched.key,
        _storedMap(
          merged,
          code: dropped.code,
          libraryCode: dropped.libraryCode,
          settingsByProfile: keepMine
              ? null
              : (_sideMap(fetched.key, 'settingsByProfile')
                  ..remove(profileId)),
        ),
      );
      for (final id in dropped.unloadIds) {
        _unload(merged, id);
      }
      if (!keepMine) {
        for (final script in merged.scripts) {
          _unload(merged, script.id, profileId: profileId);
        }
      }
      await profiles?.addOwner(
        ProfileSources.nsShosetsuRepo,
        fetched.key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return merged;
    });
  }

  /// Cached code/library maps with entries whose identity
  /// changed between [oldRepo] and [newRepo] removed, plus the
  /// script ids whose engines must die.
  ({
    Map<String, dynamic> code,
    Map<String, dynamic> libraryCode,
    List<String> unloadIds,
  })
  _dropChangedCode(ShosetsuRepo oldRepo, ShosetsuRepo newRepo) {
    final oldById = {for (final s in oldRepo.scripts) s.id: s};
    final newIds = {for (final s in newRepo.scripts) s.id};
    final code = _sideMap(newRepo.key, 'code');
    final unloadIds = <String>[];
    for (final script in newRepo.scripts) {
      final old = oldById[script.id];
      if (old != null &&
          (old.version != script.version ||
              old.fileName != script.fileName ||
              old.lang != script.lang)) {
        code.remove(script.id);
        unloadIds.add(script.id);
      }
    }
    for (final old in oldRepo.scripts) {
      if (!newIds.contains(old.id)) {
        code.remove(old.id);
        unloadIds.add(old.id);
      }
    }
    final oldLibraries = {for (final l in oldRepo.libraries) l.name: l};
    final libraryCode = _sideMap(newRepo.key, 'libraryCode');
    var libraryChanged = false;
    for (final library in newRepo.libraries) {
      final old = oldLibraries[library.name];
      if (old != null &&
          (old.version != library.version || old.url != library.url)) {
        libraryCode.remove(library.name);
        libraryChanged = true;
      }
    }
    if (libraryChanged) {
      // A changed theme library invalidates every engine that
      // may have Required it.
      unloadIds.addAll(newIds);
    }
    return (code: code, libraryCode: libraryCode, unloadIds: unloadIds);
  }

  /// Adds a repository by base URL (or its `index.json` URL) —
  /// the one path behind both the manual field and a suggested
  /// tap. Fetches the index only: no Lua, nothing switched on.
  /// A repo already on the device for another profile is
  /// claimed without a fetch and without inheriting switches
  /// or settings.
  Future<ShosetsuRepo> addRepo(String url) => _addRepo(url, _profileId);

  Future<ShosetsuRepo> _addRepo(String url, String profileId) async {
    _requireOwnList();
    final trimmed = url.trim();
    // The key canonicalises scheme spellings, so the public-
    // https bar is applied to what the user actually pasted:
    // an http:// or credentialed URL is refused, not upgraded.
    final pasted = Uri.tryParse(trimmed);
    final base = shosetsuRepoBaseUrl(trimmed);
    final uri = Uri.tryParse(base);
    if (pasted == null ||
        !isPublicHttpsUrl(pasted) ||
        uri == null ||
        !isPublicHttpsUrl(uri)) {
      throw const ShosetsuInstallException(ShosetsuInstallErrorKind.invalidUrl);
    }
    final key = shosetsuRepoUrlKey(trimmed);
    if (_storedRepo(key) != null) {
      final claimed = await _claimStored(key, profileId);
      if (claimed != null) return claimed;
    }
    final fetched = await _fetchIndexText(
      base,
      validate: (body) {
        final index = parseShosetsuIndex(body, repoBaseUrl: base);
        if (index.scripts.isEmpty) {
          throw const ShosetsuInstallException(ShosetsuInstallErrorKind.noUsableExtensions);
        }
        return true;
      },
    );
    final index = parseShosetsuIndex(fetched.text, repoBaseUrl: base);
    if (index.scripts.isEmpty) {
      throw const ShosetsuInstallException(ShosetsuInstallErrorKind.noUsableExtensions);
    }
    return _installFetched(
      ShosetsuRepo(
        key: key,
        url: base,
        name: _repoNameFor(base),
        scripts: index.scripts,
        libraries: index.libraries,
        userEnabled: const {},
      ),
      profileId,
    );
  }

  /// Re-fetches the index, keeping switches for scripts that
  /// survive and dropping cached code whose identity changed.
  /// Returns how many active-profile enabled extensions changed
  /// or vanished. Manual refresh forces past the TTL;
  /// background auto-update respects it and never throws.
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
          final index = parseShosetsuIndex(body, repoBaseUrl: repo.url);
          if (index.scripts.isEmpty) {
            throw const ShosetsuInstallException(ShosetsuInstallErrorKind.noUsableExtensions);
          }
          return true;
        },
      );
      if (fetched.freshness == IndexCacheFreshness.stale) {
        if (background) return 0;
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.refreshKeptInstalled);
      }
      final index = parseShosetsuIndex(fetched.text, repoBaseUrl: repo.url);
      if (index.scripts.isEmpty) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.noUsableExtensions);
      }
      var changed = 0;
      final newById = {for (final s in index.scripts) s.id: s};
      for (final old in repo.scripts) {
        if (!repo.isUserEnabled(old)) continue;
        final fresh = newById[old.id];
        if (fresh == null ||
            fresh.version != old.version ||
            fresh.fileName != old.fileName ||
            fresh.lang != old.lang) {
          changed++;
        }
      }
      final refreshed = await _recordQueue.run(() async {
        final fresh = _storedRepo(repoKey);
        if (fresh == null) return false;
        final updated = _withSwitches(
          fresh,
          {
            for (final e in fresh.enabledByProfile.entries)
              e.key: {
                for (final script in index.scripts)
                  if (e.value.containsKey(script.id))
                    script.id: e.value[script.id]!,
              },
          },
          scripts: index.scripts,
          libraries: index.libraries,
        );
        final dropped = _dropChangedCode(fresh, updated);
        await _box.put(
          repoKey,
          _storedMap(
            updated,
            code: dropped.code,
            libraryCode: dropped.libraryCode,
          ),
        );
        for (final id in dropped.unloadIds) {
          _unload(updated, id);
        }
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
            ?.recordedOwners(ProfileSources.nsShosetsuRepo, repoKey)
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
          ProfileSources.nsShosetsuRepo,
          repoKey,
          forProfile: ProfileId(profileId),
        );
    await _recordQueue.run(() async {
      final fresh = _storedRepo(repoKey);
      if (fresh == null) return;
      final otherOwners =
          p
              ?.recordedOwners(ProfileSources.nsShosetsuRepo, repoKey)
              .where((owner) => owner != profileId) ??
          const <String>[];
      if (lastOwner && otherOwners.isEmpty) {
        for (final script in fresh.scripts) {
          _unload(fresh, script.id);
        }
        await _box.delete(repoKey);
        return;
      }
      final stripped = _withoutProfileState(fresh, profileId);
      await _box.put(
        repoKey,
        _storedMap(
          stripped.repo,
          settingsByProfile: stripped.settingsByProfile,
        ),
      );
      for (final script in fresh.scripts) {
        _unload(fresh, script.id, profileId: profileId);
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
        for (final script in repo.scripts) {
          _unload(repo, script.id, profileId: profileId);
        }
      }
    }
    _changed();
  }

  /// Switches one extension on or off for the active profile.
  /// Switching on downloads its Lua (validating the header
  /// against the index and any declared hash) plus its
  /// declared libraries, so a broken download is reported here
  /// instead of at read time. An adult-signalled extension
  /// cannot be switched on while the 18+ toggle is off, and a
  /// script needing a newer kotlin-lib than this host is
  /// refused honestly.
  Future<void> setExtensionEnabled(
    String repoKey,
    String scriptId,
    bool enabled,
  ) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    final script = repo?.scripts.where((s) => s.id == scriptId).firstOrNull;
    if (repo == null || script == null) return;
    await _setEnabledForProfile(repo, script, _profileId, enabled);
    _changed();
  }

  Future<void> _setEnabledForProfile(
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
    String profileId,
    bool enabled,
  ) => _switchQueue.run(
    () => _setEnabledForProfileLocked(repo, script, profileId, enabled),
  );

  Future<void> _setEnabledForProfileLocked(
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
    String profileId,
    bool enabled,
  ) async {
    final freshRepo = _storedRepo(repo.key);
    final freshScript = freshRepo?.scripts
        .where((s) => s.id == script.id)
        .firstOrNull;
    if (freshRepo == null || freshScript == null) {
      if (enabled) {
        throw ShosetsuInstallException(
          freshRepo == null
              ? ShosetsuInstallErrorKind.repositoryRemoved
              : ShosetsuInstallErrorKind.extensionNoLongerInRepository,
        );
      }
      _unload(repo, script.id, profileId: profileId);
      return;
    }
    if (enabled) {
      if (!freshScript.libVerSupported) {
        throw ShosetsuInstallException(
          ShosetsuInstallErrorKind.libraryVersionUnsupported,
          detail: freshScript.libVer,
        );
      }
      if (freshScript.isNsfw && !nsfwAllowed) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.flaggedSourcesToggleOff);
      }
      await _ensureCode(freshRepo, freshScript);
    }
    final written = await _recordQueue.run(() async {
      final current = _storedRepo(repo.key);
      if (current == null ||
          !current.scripts.any((s) => s.id == script.id)) {
        return false;
      }
      final byProfile = {
        for (final e in current.enabledByProfile.entries)
          e.key: {...e.value},
      };
      byProfile.putIfAbsent(profileId, () => {})[script.id] = enabled;
      await _box.put(
        repo.key,
        _storedMap(
          _withSwitches(current, byProfile, profileId: profileId),
        ),
      );
      return true;
    });
    if (!written) {
      if (enabled) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.repositoryRemoved);
      }
      return;
    }
    if (!enabled) {
      _unload(freshRepo, script.id, profileId: profileId);
    }
  }

  /// Extensions that may run right now: master on, repo
  /// visible, user switched on, 18+ gate satisfied, libVer
  /// supported.
  List<({ShosetsuRepo repo, ShosetsuScriptInfo script})>
  get activeExtensions {
    if (!masterEnabled) return const [];
    return [
      for (final repo in repos)
        for (final script in repo.scripts)
          if (repo.isUserEnabled(script) &&
              script.libVerSupported &&
              (!script.isNsfw || nsfwAllowed))
            (repo: repo, script: script),
    ];
  }

  List<({EntityId id, String name})> get installedSources => [
    for (final active in activeExtensions)
      (
        id: EntityId(shosetsuSourceId(active.repo.tag, active.script.id)),
        name: active.script.name,
      ),
  ];

  bool hasSource(SourceId sourceId) => get(sourceId) != null;

  ShosetsuProvider? get(SourceId sourceId) {
    final parsed = parseShosetsuSourceId(sourceId);
    if (parsed == null) return null;
    for (final active in activeExtensions) {
      if (active.repo.tag == parsed.repoTag &&
          active.script.id == parsed.scriptId) {
        return _providerCache[sourceId] ??= ShosetsuProvider(
          manager: this,
          repo: active.repo,
          script: active.script,
        );
      }
    }
    return null;
  }

  String? displayNameFor(SourceId sourceId) => get(sourceId)?.displayName;

  void _unload(ShosetsuRepo repo, String scriptId, {String? profileId}) {
    _runtime.unload(
      shosetsuSourceId(repo.tag, scriptId),
      profileId: profileId,
    );
  }

  // ── settings ──

  /// Declared settings schema, known after the extension first
  /// loaded. Null before that.
  List<Map<String, dynamic>>? settingsSchemaFor(
    String repoKey,
    String scriptId,
  ) {
    final meta = metadataFor(repoKey, scriptId);
    final settings = meta?['settings'];
    if (settings is! List || settings.isEmpty) return null;
    return [
      for (final entry in settings)
        if (entry is Map) Map<String, dynamic>.from(entry),
    ];
  }

  Map<String, dynamic>? metadataFor(String repoKey, String scriptId) {
    final code = _sideMap(repoKey, 'code')[scriptId];
    if (code is! Map || code['meta'] is! Map) return null;
    return Map<String, dynamic>.from(code['meta'] as Map);
  }

  Map<String, Object?> settingValuesFor(String repoKey, String scriptId) {
    final byProfile = _sideMap(repoKey, 'settingsByProfile')[_profileId];
    if (byProfile is! Map) return const {};
    final values = byProfile[scriptId];
    if (values is! Map) return const {};
    return {for (final e in values.entries) '${e.key}': e.value};
  }

  Future<void> setSettingValues(
    String repoKey,
    String scriptId,
    Map<String, Object?> values,
  ) async {
    _requireOwnList();
    final profileId = _profileId;
    ShosetsuRepo? freshRepo;
    await _recordQueue.run(() async {
      final repo = _storedRepo(repoKey);
      if (repo == null || !_ownsFor(repoKey, profileId)) return;
      freshRepo = repo;
      final settingsByProfile = _sideMap(repoKey, 'settingsByProfile');
      final mine = settingsByProfile[profileId] is Map
          ? Map<String, dynamic>.from(settingsByProfile[profileId] as Map)
          : <String, dynamic>{};
      mine[scriptId] = values;
      settingsByProfile[profileId] = mine;
      await _box.put(
        repoKey,
        _storedMap(repo, settingsByProfile: settingsByProfile),
      );
    });
    final repo = freshRepo;
    if (repo == null) return;
    // Values bake into the engine at load; drop this profile's
    // engine so the next call rebuilds with the new values.
    _unload(repo, scriptId, profileId: profileId);
    _changed();
  }

  Map<String, Object?> _settingValuesForProfile(
    String repoKey,
    String scriptId,
    String profileId,
  ) {
    final byProfile = _sideMap(repoKey, 'settingsByProfile')[profileId];
    if (byProfile is! Map) return const {};
    final values = byProfile[scriptId];
    if (values is! Map) return const {};
    return {for (final e in values.entries) '${e.key}': e.value};
  }

  // ── code download / cache ──

  void _verifyDeclaredHash(String declared, String code, String what) {
    if (declared.isEmpty) return;
    final bytes = utf8.encode(code);
    final actual = switch (declared.length) {
      32 => md5.convert(bytes).toString(),
      40 => sha1.convert(bytes).toString(),
      64 => sha256.convert(bytes).toString(),
      _ => null,
    };
    if (actual == null || actual != declared) {
      throw ShosetsuInstallException(
        what == 'library'
            ? ShosetsuInstallErrorKind.libraryHashMismatch
            : ShosetsuInstallErrorKind.extensionHashMismatch,
      );
    }
  }

  /// Downloads (or reuses) the extension's Lua plus its
  /// declared libraries. Enable tries fresh so updates land; a
  /// network failure falls back to cached code for the same
  /// script identity. Identity/hash verdicts never fall back.
  Future<String> _ensureCode(
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
  ) async {
    try {
      final url = resolveShosetsuScriptUrl(
        repo.url,
        script.lang,
        script.fileName,
      );
      if (url == null) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.noUsableDownloadUrl);
      }
      final code = await _fetchBoundedText(url, maxCodeBytes);
      _verifyDeclaredHash(script.md5, code, 'extension');
      final header = parseShosetsuHeader(code);
      if (header == null) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.noShosetsuHeader);
      }
      // Identity must be declared AND match the index: a
      // header without id/ver/libVer is not a match by
      // omission (ronde-56 review, LOW-2).
      if (header.id == null ||
          header.id!.isEmpty ||
          header.version.isEmpty ||
          header.libVer.isEmpty) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.headerIncomplete);
      }
      if (header.id != script.id) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.headerIdMismatch);
      }
      if (header.version != script.version) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.headerVersionMismatch);
      }
      if (header.libVer != script.libVer) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.headerLibraryVersionMismatch);
      }
      for (final dep in header.dep) {
        await _ensureLibrary(repo, dep);
      }
      await _recordQueue.run(() async {
        final current = _storedRepo(repo.key);
        if (current == null) {
          throw const ShosetsuInstallException(ShosetsuInstallErrorKind.repositoryRemoved);
        }
        final codeMap = _sideMap(repo.key, 'code');
        final previous = codeMap[script.id];
        codeMap[script.id] = {
          'version': script.version,
          'fileName': script.fileName,
          'lang': script.lang,
          'code': code,
          'dep': header.dep,
          if (previous is Map && previous['meta'] is Map)
            'meta': previous['meta'],
        };
        await _box.put(repo.key, _storedMap(current, code: codeMap));
      });
      return code;
    } catch (e) {
      if (e is ShosetsuInstallException &&
          (e.kind == ShosetsuInstallErrorKind.extensionHashMismatch ||
              e.kind == ShosetsuInstallErrorKind.libraryHashMismatch ||
              e.kind == ShosetsuInstallErrorKind.headerIdMismatch ||
              e.kind == ShosetsuInstallErrorKind.headerVersionMismatch ||
              e.kind ==
                  ShosetsuInstallErrorKind.headerLibraryVersionMismatch ||
              e.kind == ShosetsuInstallErrorKind.noShosetsuHeader ||
              e.kind == ShosetsuInstallErrorKind.noUsableDownloadUrl ||
              e.kind == ShosetsuInstallErrorKind.noUsableExtensions)) {
        rethrow;
      }
      final cached = _sideMap(repo.key, 'code')[script.id];
      if (cached is Map &&
          cached['version'] == script.version &&
          cached['fileName'] == script.fileName &&
          cached['lang'] == script.lang &&
          cached['code'] is String &&
          (cached['code'] as String).isNotEmpty) {
        return cached['code'] as String;
      }
      rethrow;
    }
  }

  /// Library code for [name] from this repo only: cache first,
  /// then the index-declared external URL, then `lib/<name>`
  /// candidates inside the same repo. A declared hash must
  /// match; traversal names never resolve.
  Future<String> _ensureLibrary(ShosetsuRepo repo, String name) async {
    if (!isSafeShosetsuSegment(name)) {
      throw ShosetsuInstallException(
        ShosetsuInstallErrorKind.missingExtensionLibrary,
        detail: name,
      );
    }
    final info = repo.libraries.where((l) => l.name == name).firstOrNull;
    final cached = _sideMap(repo.key, 'libraryCode')[name];
    if (cached is Map &&
        cached['code'] is String &&
        (cached['code'] as String).isNotEmpty &&
        (info == null || cached['version'] == info.version)) {
      return cached['code'] as String;
    }
    final String code;
    if (info?.url != null) {
      code = await _fetchBoundedText(info!.url!, maxCodeBytes);
      _verifyDeclaredHash(info.hash, code, 'library');
    } else {
      String? found;
      for (final candidate in shosetsuLibraryUrlCandidates(repo.url, name)) {
        found = await _fetchBoundedTextOrNull(candidate, maxCodeBytes);
        if (found != null) break;
      }
      if (found == null) {
        throw ShosetsuInstallException(
        ShosetsuInstallErrorKind.missingExtensionLibrary,
        detail: name,
      );
      }
      code = found;
      if (info != null) _verifyDeclaredHash(info.hash, code, 'library');
    }
    await _recordQueue.run(() async {
      final current = _storedRepo(repo.key);
      if (current == null) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.repositoryRemoved);
      }
      final libraryCode = _sideMap(repo.key, 'libraryCode');
      libraryCode[name] = {'version': info?.version ?? '', 'code': code};
      await _box.put(
        repo.key,
        _storedMap(current, libraryCode: libraryCode),
      );
    });
    return code;
  }

  // ── running ──

  ({ShosetsuRepo repo, ShosetsuScriptInfo script})? _currentlyActive(
    String repoKey,
    String scriptId,
    String profileId,
  ) {
    if (!_masterEnabledFor(profileId)) return null;
    if (!_ownsFor(repoKey, profileId)) return null;
    for (final repo in _storedRepos()) {
      if (repo.key != repoKey) continue;
      for (final script in repo.scripts) {
        if (script.id == scriptId &&
            repo.enabledByProfile[profileId]?[script.id] == true &&
            script.libVerSupported &&
            (!script.isNsfw || nsfwAllowed)) {
          return (
            repo: _withSwitches(
              repo,
              repo.enabledByProfile,
              profileId: profileId,
            ),
            script: script,
          );
        }
      }
    }
    return null;
  }

  Future<void> _ensureLoaded(
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
    String profileId,
  ) {
    final sourceId = shosetsuSourceId(repo.tag, script.id);
    if (_runtime.isLoaded(sourceId, profileId)) return Future.value();
    return _loadFlights.run('$profileId\u0000$sourceId', () async {
      if (_runtime.isLoaded(sourceId, profileId)) return;
      final cached = _sideMap(repo.key, 'code')[script.id];
      final String code;
      if (cached is Map &&
          cached['code'] is String &&
          (cached['code'] as String).isNotEmpty &&
          cached['version'] == script.version) {
        code = cached['code'] as String;
      } else {
        code = await _ensureCode(repo, script);
      }
      final settings = _settingValuesForProfile(
        repo.key,
        script.id,
        profileId,
      );
      final metadata = await _runtime.load(
        sourceId: sourceId,
        profileId: profileId,
        code: code,
        settings: settings,
        libraryLoader: (name) async {
          final fresh = _storedRepo(repo.key);
          if (fresh == null) {
            throw ShosetsuInstallException(
              ShosetsuInstallErrorKind.missingExtensionLibrary,
              detail: name,
            );
          }
          try {
            return await _ensureLibrary(fresh, name);
          } on ShosetsuInstallException catch (e) {
            throw ShosetsuRuntimeException(e.message);
          }
        },
        timeout: callTimeout,
      );
      // Cache the metadata the host read (listings, chapter
      // type, settings schema) beside the code, merging into
      // the record as stored now.
      await _recordQueue.run(() async {
        final current = _storedRepo(repo.key);
        if (current == null) return;
        final codeMap = _sideMap(repo.key, 'code');
        final entry = codeMap[script.id];
        if (entry is Map) {
          codeMap[script.id] = {...entry, 'meta': metadata};
          await _box.put(repo.key, _storedMap(current, code: codeMap));
        }
      });
    });
  }

  /// Runs one provider method for an extension active right
  /// now, or null when it is no longer active (disabled,
  /// master off, repo removed, 18+ gate closed) so a stale
  /// provider answers empty instead of running code. Extension
  /// errors and timeouts throw, isolated to this source.
  Future<Object?> callExtension(
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
    String method,
    List<Object?> args, {
    Duration timeout = callTimeout,
    String? profileId,
  }) {
    final capturedProfileId = profileId ?? _profileId;
    final sourceId = shosetsuSourceId(repo.tag, script.id);
    final queue = _callQueues.putIfAbsent(sourceId, SerialQueue.new);
    return queue.run(() async {
      var current = _currentlyActive(repo.key, script.id, capturedProfileId);
      if (current == null) return null;
      try {
        await _ensureLoaded(current.repo, current.script, capturedProfileId);
      } catch (_) {
        if (_currentlyActive(repo.key, script.id, capturedProfileId) ==
            null) {
          return null;
        }
        rethrow;
      }
      current = _currentlyActive(repo.key, script.id, capturedProfileId);
      if (current == null) {
        _unload(repo, script.id, profileId: capturedProfileId);
        return null;
      }
      return _runtime.call(
        sourceId,
        capturedProfileId,
        method,
        args,
        timeout: timeout,
      );
    });
  }

  // ── bounded fetch (index / script / library) ──

  Future<({String text, IndexCacheFreshness? freshness})> _fetchIndexText(
    String repoBaseUrl, {
    bool force = false,
    required bool Function(String body) validate,
  }) async {
    final indexUrl = shosetsuIndexUrl(repoBaseUrl);
    final cache = _indexCache;
    if (cache == null) {
      final text = await _fetchBoundedText(indexUrl, maxIndexBytes);
      validate(text);
      return (text: text, freshness: null);
    }
    final uri = Uri.tryParse(indexUrl);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const ShosetsuInstallException(ShosetsuInstallErrorKind.onlyPublicHttps);
    }
    try {
      final result = await cache.getOrFetch(
        ecosystem: 'shosetsu',
        url: uri,
        ttl: IndexCacheTtl.jsIndex,
        force: force,
        fetcher: _indexFetcher,
        maxBodyBytes: maxIndexBytes,
        validate: (bytes) =>
            validate(utf8.decode(bytes, allowMalformed: true)),
      );
      cache.recordRepoStatus('shosetsu', indexUrl, result.freshness);
      return (
        text: utf8.decode(result.bytes, allowMalformed: true),
        freshness: result.freshness,
      );
    } on ShosetsuInstallException {
      rethrow;
    } on ShosetsuFormatException {
      throw const ShosetsuInstallException(
        ShosetsuInstallErrorKind.notIndex,
      );
    } on IndexCacheException catch (e) {
      throw switch (e.status) {
        429 => const ShosetsuInstallException(
          ShosetsuInstallErrorKind.rateLimited,
        ),
        null when e.message.contains('timed out') =>
          const ShosetsuInstallException(
            ShosetsuInstallErrorKind.timedOut,
          ),
        null when e.message.contains('too large') =>
          const ShosetsuInstallException(
            ShosetsuInstallErrorKind.fileTooLarge,
          ),
        final status? => ShosetsuInstallException(
          ShosetsuInstallErrorKind.httpStatus,
          status: status,
        ),
        _ => const ShosetsuInstallException(
          ShosetsuInstallErrorKind.requestFailed,
        ),
      };
    } catch (_) {
      throw const ShosetsuInstallException(ShosetsuInstallErrorKind.requestFailed);
    }
  }

  Future<String?> _fetchBoundedTextOrNull(String url, int maxBytes) async {
    try {
      return await _fetchBoundedText(url, maxBytes);
    } on ShosetsuInstallException catch (e) {
      if (e.kind == ShosetsuInstallErrorKind.httpStatus &&
          e.status == 404) {
        return null;
      }
      rethrow;
    }
  }

  Future<String> _fetchBoundedText(String url, int maxBytes) async {
    final deadline = DateTime.now().add(_fetchTimeout);
    var uri = Uri.tryParse(url);
    for (var hop = 0; hop <= 3; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.onlyPublicHttps);
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.timedOut);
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
                extra: const {'hutatsu.shosetsuExtension': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException('shosetsu fetch');
              },
            );
      } on TimeoutException {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.timedOut);
      } catch (e) {
        if (e is DioException && CancelToken.isCancel(e)) {
          throw const ShosetsuInstallException(ShosetsuInstallErrorKind.timedOut);
        }
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.requestFailed);
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || hop >= 3) {
          throw const ShosetsuInstallException(ShosetsuInstallErrorKind.tooManyRedirects);
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.rateLimited);
      }
      if (status != 200) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        // statusCode null collapses to 0 above; never snack HTTP 0.
        throw status == 0
            ? const ShosetsuInstallException(
                ShosetsuInstallErrorKind.requestFailed,
              )
            : ShosetsuInstallException(
                ShosetsuInstallErrorKind.httpStatus,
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
        throw ShosetsuInstallException(
          e.failure == BoundedStreamFailure.tooLarge
              ? ShosetsuInstallErrorKind.fileTooLarge
              : ShosetsuInstallErrorKind.timedOut,
        );
      } catch (_) {
        throw const ShosetsuInstallException(ShosetsuInstallErrorKind.requestFailed);
      }
      return utf8.decode(bytes, allowMalformed: true);
    }
    throw const ShosetsuInstallException(ShosetsuInstallErrorKind.tooManyRedirects);
  }

  // ── backup ──

  /// Backup entries: `{url, enabledExtensions,
  /// enabledByProfile}`. Code, library code and settings
  /// values are never embedded.
  List<Map<String, dynamic>> backupEntries() => [
    for (final repo in allRepos)
      {
        'url': repo.url,
        'enabledExtensions': [
          for (final script in repo.scripts)
            if (repo.enabledByProfile.values.any(
              (switches) => switches[script.id] == true,
            ))
              script.id,
        ],
        'enabledByProfile': {
          for (final e in repo.enabledByProfile.entries)
            e.key: [
              for (final script in repo.scripts)
                if (e.value[script.id] == true) script.id,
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
            for (final scriptId in ids) {
              await _restoreEnable(
                repo,
                scriptId,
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
          for (final scriptId in enabled) {
            await _restoreEnable(
              repo,
              scriptId,
              restoringProfileId,
              restoringProfileId,
              failures,
            );
          }
        }
      } catch (_) {
        failures.add('Shosetsu repository: $url');
      }
    }
    return failures;
  }

  Future<void> _restoreEnable(
    ShosetsuRepo repo,
    String scriptId,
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
                    .recordedOwners(ProfileSources.nsShosetsuRepo, repo.key)
                    .contains(profileId)));
    if (!mayEnable) {
      failures.add(
        'Shosetsu extension: $scriptId '
        '(profile has not claimed this repository)',
      );
      return;
    }
    try {
      final stored =
          _storedRepos().where((r) => r.key == repo.key).firstOrNull ?? repo;
      final script = stored.scripts
          .where((s) => s.id == scriptId)
          .firstOrNull;
      if (script == null) {
        failures.add('Shosetsu extension: $scriptId');
        return;
      }
      await _setEnabledForProfile(stored, script, profileId, true);
    } catch (_) {
      failures.add('Shosetsu extension: $scriptId');
    }
  }

  @override
  void dispose() {
    _runtime.dispose();
    super.dispose();
  }
}
