import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../async/serial_queue.dart';
import '../cache/index_cache.dart';
import '../async/single_flight.dart';
import '../models/provider_info.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../profiles/profile_sources.dart';
import '../repository/repo_lifecycle.dart';
import 'seanime_marketplace.dart';
import 'seanime_provider.dart';
import 'seanime_ref.dart';
import 'seanime_repo_url.dart';
import 'seanime_runtime.dart';
import 'seanime_shim.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// One installed Seanime marketplace (or single manifest), as stored.
class SeanimeRepo {
  const SeanimeRepo({
    required this.key,
    required this.url,
    required this.name,
    required this.extensions,
    required this.filteredCounts,
    required this.userEnabled,
    this.enabledByProfile = const {},
    this.singleManifest = false,
  });

  /// Normalised marketplace URL — the de-duplication key shared
  /// with the suggestion tile (`seanimeRepoUrlKey`).
  final String key;
  final String url;
  final String name;

  /// Supported extensions only. Filtered types never appear here.
  final List<SeanimeExtensionInfo> extensions;

  /// Filtered-out counts by wire type, stated in the UI.
  final Map<String, int> filteredCounts;

  /// The ACTIVE profile's per-extension switches. Adding a
  /// marketplace switches nothing on and downloads no code; an
  /// extension's manifest+payload are fetched only when the user
  /// enables that extension. Switches are per profile.
  final Map<String, bool> userEnabled;
  final Map<String, Map<String, bool>> enabledByProfile;

  /// True when the user pasted one extension manifest directly
  /// instead of a marketplace index.
  final bool singleManifest;

  String get tag => seanimeRepoTag(key);
  int get filteredTotal =>
      filteredCounts.values.fold(0, (sum, n) => sum + n);

  bool isUserEnabled(SeanimeExtensionInfo extension) =>
      userEnabled[extension.id] == true;
}

/// Why adding, refreshing or enabling a Seanime marketplace
/// or manifest failed. The screen localizes by kind
/// (siklus37, pola Nuvio siklus35/Hayase siklus36); message
/// keeps the exact English wording for logs and tests. No
/// kind carries a URL, token or path; detail is only an
/// extension language or type name.
enum SeanimeInstallErrorKind {
  invalidUrl,
  notMarketplace,
  noSupportedExtensionsFiltered,
  noSupportedExtensions,
  notManifest,
  manifestRefreshKeptInstalled,
  marketplaceRefreshKeptInstalled,
  repositoryRemoved,
  extensionNoLongerInRepository,
  unsupportedLanguage,
  flaggedSourcesToggleOff,
  manifestNotJson,
  codeTooLarge,
  unsupportedType,
  unsupportedTypeUnknown,
  manifestTypeMismatch,
  manifestNoId,
  manifestIdMismatch,
  manifestNoCode,
  codeUrlNotPublicHttps,
  onlyPublicHttps,
  rateLimited,
  timedOut,
  fileTooLarge,
  httpStatus,
  requestFailed,
  tooManyRedirects,
}

class SeanimeInstallException implements Exception {
  const SeanimeInstallException(
    this.kind, {
    this.status,
    this.count,
    this.detail,
  }) : assert(
         kind != SeanimeInstallErrorKind.httpStatus || status != null,
         'httpStatus kind must carry a status',
       ),
       assert(
         kind != SeanimeInstallErrorKind.noSupportedExtensionsFiltered ||
             count != null,
         'noSupportedExtensionsFiltered kind must carry a count',
       );
  final SeanimeInstallErrorKind kind;

  /// HTTP status for [SeanimeInstallErrorKind.httpStatus] only.
  final int? status;

  /// Filtered-out count for
  /// [SeanimeInstallErrorKind.noSupportedExtensionsFiltered] only.
  final int? count;

  /// Language or type name for the unsupported kinds only.
  final String? detail;
  String get message => switch (kind) {
    SeanimeInstallErrorKind.invalidUrl =>
      'Enter a public https marketplace or manifest URL.',
    SeanimeInstallErrorKind.notMarketplace =>
      'That URL did not return a Seanime marketplace.',
    SeanimeInstallErrorKind.noSupportedExtensionsFiltered =>
      'That marketplace lists no supported extensions '
          '($count filtered out: only online-stream and manga '
          'providers are supported).',
    SeanimeInstallErrorKind.noSupportedExtensions =>
      'That marketplace lists no supported extensions.',
    SeanimeInstallErrorKind.notManifest =>
      'That URL did not return a Seanime extension manifest.',
    SeanimeInstallErrorKind.manifestRefreshKeptInstalled =>
      'That manifest could not be refreshed; '
          'the installed copy was kept.',
    SeanimeInstallErrorKind.marketplaceRefreshKeptInstalled =>
      'That marketplace could not be refreshed; '
          'the installed copy was kept.',
    SeanimeInstallErrorKind.repositoryRemoved =>
      'This repository was removed.',
    SeanimeInstallErrorKind.extensionNoLongerInRepository =>
      'This extension is no longer in the repository.',
    SeanimeInstallErrorKind.unsupportedLanguage =>
      'Unsupported extension language: ${detail ?? 'unknown'}.',
    SeanimeInstallErrorKind.flaggedSourcesToggleOff =>
      'This extension is flagged 18+ and the 18+ sources '
          'toggle is off.',
    SeanimeInstallErrorKind.manifestNotJson =>
      'The extension manifest is not valid JSON.',
    SeanimeInstallErrorKind.codeTooLarge =>
      'The extension code is too large.',
    SeanimeInstallErrorKind.unsupportedType => detail == null
        ? 'Unsupported Seanime extension type.'
        : 'Unsupported Seanime extension type: $detail. '
              'Only online-stream and manga providers are supported.',
    SeanimeInstallErrorKind.unsupportedTypeUnknown =>
      'Unsupported Seanime extension type.',
    SeanimeInstallErrorKind.manifestTypeMismatch =>
      'The extension manifest type does not match its '
          'marketplace entry.',
    SeanimeInstallErrorKind.manifestNoId =>
      'The extension manifest has no id.',
    SeanimeInstallErrorKind.manifestIdMismatch =>
      'The extension manifest id does not match its '
          'marketplace entry.',
    SeanimeInstallErrorKind.manifestNoCode =>
      'The extension manifest carries no code.',
    SeanimeInstallErrorKind.codeUrlNotPublicHttps =>
      'The extension code URL is not a public https URL.',
    SeanimeInstallErrorKind.onlyPublicHttps =>
      'Only public https URLs can be added.',
    SeanimeInstallErrorKind.rateLimited =>
      'The host is rate-limiting requests. Try again later.',
    SeanimeInstallErrorKind.timedOut => 'The request timed out.',
    SeanimeInstallErrorKind.fileTooLarge => 'That file is too large.',
    SeanimeInstallErrorKind.httpStatus => status == null
        ? 'The request failed.'
        : 'The host answered HTTP $status.',
    SeanimeInstallErrorKind.requestFailed => 'The request failed.',
    SeanimeInstallErrorKind.tooManyRedirects => 'Too many redirects.',
  };
  @override
  String toString() => message;
}

/// Maps a parse failure to its install kind (siklus37: no
/// raw-message passthrough reaches the snack).
SeanimeInstallException _seanimeInstallFromFormat(
  SeanimeFormatException e,
) => SeanimeInstallException(
  switch (e.kind) {
    SeanimeFormatErrorKind.notMarketplace =>
      SeanimeInstallErrorKind.notMarketplace,
    SeanimeFormatErrorKind.notManifest =>
      SeanimeInstallErrorKind.notManifest,
    SeanimeFormatErrorKind.unsupportedType =>
      SeanimeInstallErrorKind.unsupportedType,
    SeanimeFormatErrorKind.unsupportedTypeUnknown =>
      SeanimeInstallErrorKind.unsupportedTypeUnknown,
    SeanimeFormatErrorKind.manifestTypeMismatch =>
      SeanimeInstallErrorKind.manifestTypeMismatch,
    SeanimeFormatErrorKind.manifestNoId =>
      SeanimeInstallErrorKind.manifestNoId,
    SeanimeFormatErrorKind.manifestIdMismatch =>
      SeanimeInstallErrorKind.manifestIdMismatch,
    SeanimeFormatErrorKind.manifestNoCode =>
      SeanimeInstallErrorKind.manifestNoCode,
    SeanimeFormatErrorKind.codeUrlNotPublicHttps =>
      SeanimeInstallErrorKind.codeUrlNotPublicHttps,
  },
  detail: e.detail,
);

/// Thrown when an extension declares `userConfig.requiresConfig`
/// and the active profile has not saved values yet. The screen
/// renders the form from [config] and retries the enable.
class SeanimeConfigRequiredException implements Exception {
  const SeanimeConfigRequiredException(this.config);
  final SeanimeUserConfig config;
  @override
  String toString() => 'This extension needs configuration first.';
}

/// Owns installed Seanime marketplaces and runs their extensions
/// in per-extension QuickJS engines (see [SeanimeRuntime]).
/// Nothing is fetched at boot or when a screen opens: the index
/// is fetched on add/refresh, a manifest+payload only on enable,
/// and both are cached in Hive afterwards. userConfig values
/// (which can be cookies/tokens) live per profile in the same
/// box, are never logged, and never enter a backup.
class SeanimeManager extends ChangeNotifier {
  SeanimeManager({
    required Dio dio,
    this.profiles,
    Future<String> Function(String asset)? loadAsset,
    Duration? fetchTimeout,
    bool Function()? nsfwAllowed,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
  }) : _dio = dio,
       _indexCache = indexCache,
       _indexFetcher = indexFetcher,
       _fetchTimeout = fetchTimeout ?? defaultFetchTimeout,
       _nsfwAllowed = nsfwAllowed {
    _runtime = SeanimeRuntime(
      dio: dio,
      loadAsset: loadAsset,
      onStoreChanged: _onStoreChanged,
    );
  }

  static const String boxName = 'seanime_repos';
  static const String _masterKey = '__master_enabled';

  /// Hard ceiling for one provider method call. Locked by test.
  static const Duration callTimeout = Duration(seconds: 20);
  static const Duration defaultFetchTimeout = Duration(seconds: 15);
  static const int maxMarketplaceBytes = 4 * 1024 * 1024;
  static const int maxManifestBytes = 3 * 1024 * 1024;
  static const int maxCodeBytes = 2 * 1024 * 1024;

  /// `$store` caps, enforced in Dart on every persisted write
  /// (the JS shim mirrors them, but the outbox is
  /// payload-controlled and can bypass the shim). Total is the
  /// stored byte size: UTF-8 of JSON key + JSON value, summed
  /// per extension per profile.
  static const int maxStoreKeys = 100;
  static const int maxStoreValueBytes = 65536;
  static const int maxStoreTotalBytes = 262144;

  final Dio _dio;

  /// Ronde 55 persistent index cache. Null keeps the bounded
  /// direct fetch (unit tests); production injects the shared
  /// cache + bounded Dio transport (public-https, extra marker).
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;

  IndexCacheFreshness? repoStatus(String repoKey) {
    final repo = _storedRepo(repoKey);
    if (repo == null) return null;
    return _indexCache?.repoStatus('seanime', repo.url);
  }

  bool repoIsStale(String repoKey) =>
      repoStatus(repoKey) == IndexCacheFreshness.stale;
  final ProfileSources? profiles;
  final Duration _fetchTimeout;
  final bool Function()? _nsfwAllowed;
  late final SeanimeRuntime _runtime;

  int _revision = 0;
  int get revision => _revision;

  final Map<String, SeanimeProvider> _providerCache = {};
  final SingleFlight<String, void> _loadFlights = SingleFlight();
  final SerialQueue _switchQueue = SerialQueue();
  final SerialQueue _storeQueue = SerialQueue();

  /// Every read-modify-write of a stored repo record (and the
  /// master key) runs inside this queue, re-reading the record
  /// at write time. Fetches and other long work stay OUTSIDE
  /// it: a slow add/refresh/enable must not block another
  /// profile's enable, but its final write must merge into
  /// whatever state landed while it fetched instead of
  /// overwriting that state with a pre-fetch snapshot (a
  /// concurrent add of the same repo used to erase every
  /// profile's switches and cached code this way). Bodies here
  /// only await Hive puts/deletes and, for add/claim, ownership
  /// registration — never a fetch and never the switch/store/
  /// call queues — so queue ordering cannot cycle: switch ->
  /// record, store -> record, record -> ownership, and remove
  /// takes ownership before record.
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

  /// Master switch, per profile.
  bool get masterEnabled => _masterEnabledFor(_profileId);

  bool _masterEnabledFor(String profileId) {
    final own = _box.get('$_masterKey:$profileId');
    if (own is bool) return own;
    if (profileId == 'default') return _box.get(_masterKey) != false;
    return true;
  }

  /// The profile an operation starting right now belongs to.
  /// Multi-leg provider operations capture this once and pass it
  /// to every [callExtension] leg, so a profile flip between legs
  /// cannot re-home the later legs (cookie/store of the new
  /// profile answering the old profile's query).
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
        ProfileSources.nsSeanimeRepo,
        repoKey,
        ProfileId(profileId),
      );

  List<SeanimeRepo> get repos => [
    for (final repo in _storedRepos())
      if (_owns(repo.key)) repo,
  ];

  List<SeanimeRepo> get allRepos => _storedRepos();

  List<SeanimeRepo> _storedRepos() {
    final out = <SeanimeRepo>[];
    for (final key in _box.keys) {
      if (key is! String || key.startsWith('__')) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      out.add(_repoFromStored(key, raw));
    }
    return stableSorted(
      out,
      ((SeanimeRepo a, SeanimeRepo b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))
          .thenBy((r) => r.key)
          .thenBy((r) => r.url),
    );
  }

  SeanimeRepo _repoFromStored(String key, Map<dynamic, dynamic> raw) {
    final extensions = <SeanimeExtensionInfo>[];
    final rawExtensions = raw['extensions'];
    if (rawExtensions is List) {
      for (final entry in rawExtensions) {
        if (entry is Map) {
          extensions.add(SeanimeExtensionInfo.fromJson(entry));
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
    return SeanimeRepo(
      key: key,
      url: '${raw['url'] ?? ''}',
      name: '${raw['name'] ?? ''}',
      extensions: extensions,
      filteredCounts: filtered,
      userEnabled: byProfile[_profileId] ?? const {},
      enabledByProfile: byProfile,
      singleManifest: raw['singleManifest'] == true,
    );
  }

  /// Writes [repo] back, preserving the side maps (cached code,
  /// config values, `$store`) unless replacements are given.
  Map<String, dynamic> _storedMap(
    SeanimeRepo repo, {
    Map<String, dynamic>? code,
    Map<String, dynamic>? configByProfile,
    Map<String, dynamic>? storeByProfile,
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
      'extensions': [for (final e in repo.extensions) e.toJson()],
      'filteredCounts': repo.filteredCounts,
      'enabledByProfile': repo.enabledByProfile,
      'singleManifest': repo.singleManifest,
      'code': side('code', code),
      'configByProfile': side('configByProfile', configByProfile),
      'storeByProfile': side('storeByProfile', storeByProfile),
    };
  }

  SeanimeRepo _withSwitches(
    SeanimeRepo repo,
    Map<String, Map<String, bool>> byProfile, {
    List<SeanimeExtensionInfo>? extensions,
    Map<String, int>? filteredCounts,
    String? name,
    String? profileId,
  }) => SeanimeRepo(
    key: repo.key,
    url: repo.url,
    name: name ?? repo.name,
    extensions: extensions ?? repo.extensions,
    filteredCounts: filteredCounts ?? repo.filteredCounts,
    userEnabled: byProfile[profileId ?? _profileId] ?? const {},
    enabledByProfile: byProfile,
    singleManifest: repo.singleManifest,
  );

  SeanimeRepo? _storedRepo(String key) =>
      _storedRepos().where((r) => r.key == key).firstOrNull;

  /// [repo] with [profileId]'s switches removed, plus its
  /// config/`$store` side maps with that profile's entry
  /// removed. The fresh-claim rule: state recorded under a
  /// profile before it claimed the repo is never inherited.
  /// Callers run this inside [_recordQueue] so the side maps
  /// are read at write time, not from a stale snapshot.
  ({
    SeanimeRepo repo,
    Map<String, dynamic> configByProfile,
    Map<String, dynamic> storeByProfile,
  })
  _withoutProfileState(SeanimeRepo repo, String profileId) {
    final byProfile = {
      for (final e in repo.enabledByProfile.entries)
        if (e.key != profileId) e.key: {...e.value},
    };
    return (
      repo: _withSwitches(repo, byProfile, profileId: profileId),
      configByProfile: _sideMap(repo.key, 'configByProfile')
        ..remove(profileId),
      storeByProfile: _sideMap(repo.key, 'storeByProfile')
        ..remove(profileId),
    );
  }

  /// AY23: a deleted profile's switches, config, `$store` and
  /// master flag are forgotten, so a later profile reusing the id
  /// inherits nothing (mirror of EchoManager.forgetProfile; the
  /// injector sweep wiring is a board remainder while injector is
  /// claimed by AY15).
  Future<void> forgetProfile(String profileId) async {
    await _recordQueue.run(() async {
      for (final repo in _storedRepos()) {
        final stripped = _withoutProfileState(repo, profileId);
        await _box.put(
          repo.key,
          _storedMap(
            stripped.repo,
            configByProfile: stripped.configByProfile,
            storeByProfile: stripped.storeByProfile,
          ),
        );
      }
      await _box.delete('$_masterKey:$profileId');
    });
    _changed();
  }

  bool isAdded(String url) {
    final key = seanimeRepoUrlKey(url);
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
    return uri.host;
  }

  /// Claims an already-stored repo for [profileId] inside the
  /// record queue, re-reading the record at write time. Null
  /// when the record vanished before the claim write ran (the
  /// caller then falls through to a fresh fetch-add). Holding
  /// the queue across ownership registration is what lets a
  /// concurrent remove tell, at delete time, that this claim
  /// landed meanwhile.
  Future<SeanimeRepo?> _claimStored(String key, String profileId) {
    return _recordQueue.run(() async {
      final stored = _storedRepo(key);
      if (stored == null) return null;
      if (_ownsFor(key, profileId) ||
          (profiles?.isRestoring ?? false)) {
        // Already this profile's (or a backup restore whose
        // ownership lists land right after): nothing stripped,
        // nothing written.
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
          configByProfile: stripped.configByProfile,
          storeByProfile: stripped.storeByProfile,
        ),
      );
      for (final ext in stored.extensions) {
        _unload(stored, ext.id, profileId: profileId);
      }
      await profiles?.addOwner(
        ProfileSources.nsSeanimeRepo,
        key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return stripped.repo;
    });
  }

  /// Installs a just-fetched repo (marketplace index or single
  /// manifest) inside the record queue. The fetch ran outside
  /// the queue, so the same repo may have landed meanwhile —
  /// another profile added it and already enabled extensions,
  /// cached code, saved config. That state is never
  /// overwritten by this add's fresh record: the fetched
  /// metadata merges over the stored record, switches/code/
  /// config/`$store` survive, and the capturing profile
  /// claims the repo like any claim (its own pre-claim state,
  /// if any was recorded before it owned the repo, is
  /// stripped; a profile that already owns it keeps its
  /// switches, so concurrent adds by two profiles both keep
  /// their enables).
  Future<SeanimeRepo> _installFetched(
    SeanimeRepo fetched,
    String profileId,
  ) {
    return _recordQueue.run(() async {
      final existing = _storedRepo(fetched.key);
      if (existing == null) {
        await _box.put(
          fetched.key,
          _storedMap(fetched, code: const {}),
        );
        await profiles?.addOwner(
          ProfileSources.nsSeanimeRepo,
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
      final merged = SeanimeRepo(
        key: fetched.key,
        url: fetched.url,
        name: fetched.name,
        extensions: fetched.extensions,
        filteredCounts: fetched.filteredCounts,
        userEnabled: byProfile[profileId] ?? const {},
        enabledByProfile: byProfile,
        singleManifest: fetched.singleManifest,
      );
      // Cached code survives for extensions whose identity did
      // not change in the fetched metadata; changed or
      // vanished extensions drop code and engines, as refresh
      // does. Config/`$store` side maps are preserved by
      // _storedMap unless this is a fresh claim stripping the
      // capturing profile's pre-claim entries.
      final oldById = {for (final e in existing.extensions) e.id: e};
      final newIds = {for (final e in fetched.extensions) e.id};
      final code = _sideMap(fetched.key, 'code');
      final dropped = <String>[];
      for (final ext in fetched.extensions) {
        final old = oldById[ext.id];
        if (old != null &&
            (old.version != ext.version ||
                old.manifestUri != ext.manifestUri ||
                old.type != ext.type)) {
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
      await _box.put(
        fetched.key,
        _storedMap(
          merged,
          code: code,
          configByProfile: keepMine
              ? null
              : (_sideMap(fetched.key, 'configByProfile')
                  ..remove(profileId)),
          storeByProfile: keepMine
              ? null
              : (_sideMap(fetched.key, 'storeByProfile')
                  ..remove(profileId)),
        ),
      );
      for (final id in dropped) {
        _unload(merged, id);
      }
      if (!keepMine) {
        for (final ext in merged.extensions) {
          _unload(merged, ext.id, profileId: profileId);
        }
      }
      await profiles?.addOwner(
        ProfileSources.nsSeanimeRepo,
        fetched.key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return merged;
    });
  }

  /// Adds a marketplace by index URL — or one extension by its
  /// manifest URL — through the one path behind both the manual
  /// field and a suggested-repo tap. A marketplace add fetches
  /// the index only: no manifest, no code, nothing switched on.
  /// A marketplace with no supported extension (e.g. only
  /// torrent/plugin/custom-source entries) is rejected honestly.
  /// A repository already on the device for another profile is
  /// claimed without a fetch.
  Future<SeanimeRepo> addRepo(String url) => _addRepo(url, _profileId);

  Future<SeanimeRepo> _addRepo(String url, String profileId) async {
    // [profileId] is captured when the add starts: the index
    // fetch below can outlive a profile flip, and the claim must
    // still land on the profile that asked for it — never on
    // whichever profile is active when the fetch returns.
    _requireOwnList();
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const SeanimeInstallException(SeanimeInstallErrorKind.invalidUrl);
    }
    final key = seanimeRepoUrlKey(trimmed);
    if (_storedRepo(key) != null) {
      // Already on the device: claim without a fetch. The
      // claim re-reads inside the record queue; if the record
      // was removed between this check and the claim write,
      // fall through and add it fresh below.
      final claimed = await _claimStored(key, profileId);
      if (claimed != null) return claimed;
    }
    final fetched = await _fetchIndexText(
      trimmed,
      maxMarketplaceBytes,
      validate: (body) {
        final Object? decoded;
        try {
          decoded = jsonDecode(body);
        } on FormatException {
          throw const SeanimeInstallException(SeanimeInstallErrorKind.notMarketplace);
        }
        if (decoded is List) {
          final marketplace = parseSeanimeMarketplace(decoded);
          if (marketplace.extensions.isEmpty) {
            throw SeanimeInstallException(
            SeanimeInstallErrorKind.noSupportedExtensionsFiltered,
            count: marketplace.filteredTotal,
          );
          }
          return true;
        }
        if (decoded is Map) {
          try {
            parseSeanimeManifest(decoded);
          } on SeanimeFormatException catch (e) {
            throw _seanimeInstallFromFormat(e);
          }
          return true;
        }
        throw const SeanimeInstallException(SeanimeInstallErrorKind.notMarketplace);
      },
    );
    final text = fetched.text;
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const SeanimeInstallException(SeanimeInstallErrorKind.notMarketplace);
    }
    if (decoded is List) {
      final marketplace = parseSeanimeMarketplace(decoded);
      if (marketplace.extensions.isEmpty) {
        throw SeanimeInstallException(
            SeanimeInstallErrorKind.noSupportedExtensionsFiltered,
            count: marketplace.filteredTotal,
          );
      }
      final repo = SeanimeRepo(
        key: key,
        url: trimmed,
        name: _repoNameFor(trimmed),
        extensions: marketplace.extensions,
        filteredCounts: marketplace.filteredCounts,
        userEnabled: const {},
      );
      return _installFetched(repo, profileId);
    }
    if (decoded is Map) {
      // A single manifest pasted directly. Its type is filtered
      // here too — a torrent/plugin/custom-source manifest is
      // rejected before its payload is cached or evaluated.
      final SeanimeManifest manifest;
      try {
        manifest = parseSeanimeManifest(decoded);
      } on SeanimeFormatException catch (e) {
        throw _seanimeInstallFromFormat(e);
      }
      final info = SeanimeExtensionInfo(
        id: manifest.id,
        name: manifest.name,
        type: manifest.type,
        manifestUri: trimmed,
        description: manifest.description,
        author: manifest.author,
        icon: manifest.icon,
        language: manifest.language,
        lang: manifest.lang,
        version: manifest.version,
        isNsfw: _manifestIsNsfw(manifest),
      );
      final repo = SeanimeRepo(
        key: key,
        url: trimmed,
        name: manifest.name,
        extensions: [info],
        filteredCounts: const {},
        userEnabled: const {},
        singleManifest: true,
      );
      return _installFetched(repo, profileId);
    }
    throw const SeanimeInstallException(SeanimeInstallErrorKind.notMarketplace);
  }

  bool _manifestIsNsfw(SeanimeManifest manifest) {
    final haystack =
        '${manifest.id} ${manifest.name} ${manifest.description}'
            .toLowerCase();
    return haystack.contains('hentai') ||
        haystack.contains('nsfw') ||
        haystack.contains('18+');
  }

  /// Re-fetches the index (or the single manifest), keeping
  /// switches for extensions that survive and dropping cached
  /// code whose marketplace version or manifest URI changed.
  /// An index that now lists nothing supported proves nothing
  /// and must not wipe a working repository.
  /// Returns how many active-profile enabled extensions changed
  /// (version/manifestUri/type) or vanished. Manual refresh
  /// forces past the TTL; background auto-update respects it,
  /// never throws, and stale/failed leaves the repo untouched.
  Future<int> refreshRepo(
    String repoKey, {
    bool force = true,
    bool background = false,
  }) async {
    if (!background) _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return 0;
    try {
      return await _refreshRepo(repoKey, repo, force: force, background: background);
    } catch (_) {
      if (background) return 0;
      rethrow;
    }
  }

  Future<int> _refreshRepo(
    String repoKey,
    SeanimeRepo repo, {
    required bool force,
    required bool background,
  }) async {
    if (repo.singleManifest) {
      final fetched = await _fetchIndexText(
        repo.url,
        maxManifestBytes,
        force: force,
        validate: (body) {
          final Object? decoded;
          try {
            decoded = jsonDecode(body);
          } on FormatException {
            throw const SeanimeInstallException(SeanimeInstallErrorKind.notManifest);
          }
          try {
            parseSeanimeManifest(
              decoded,
              expectedType: repo.extensions.firstOrNull?.type,
              expectedId: repo.extensions.firstOrNull?.id,
            );
          } on SeanimeFormatException catch (e) {
            throw _seanimeInstallFromFormat(e);
          }
          return true;
        },
      );
      // Ronde 55 fix: a stale body proves nothing current.
      // Applying it used to unload every engine and drop the
      // cached code, so an offline background refresh broke an
      // extension that worked offline. Stale leaves the repo
      // untouched; a manual refresh says so honestly.
      if (fetched.freshness == IndexCacheFreshness.stale) {
        if (background) return 0;
        throw const SeanimeInstallException(SeanimeInstallErrorKind.manifestRefreshKeptInstalled);
      }
      final text = fetched.text;
      final Object? decoded;
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.notManifest);
      }
      final SeanimeManifest manifest;
      try {
        manifest = parseSeanimeManifest(
          decoded,
          expectedType: repo.extensions.firstOrNull?.type,
          expectedId: repo.extensions.firstOrNull?.id,
        );
      } on SeanimeFormatException catch (e) {
        throw _seanimeInstallFromFormat(e);
      }
      var changed = 0;
      final old = repo.extensions.firstOrNull;
      if (old != null &&
          repo.isUserEnabled(old) &&
          manifest.version != old.version) {
        changed = 1;
      }
      final refreshed = await _recordQueue.run(() async {
        final fresh = _storedRepo(repoKey);
        if (fresh == null) return false;
        // Marketplace parity (ronde 55 fix): cached code and the
        // running engine survive a refresh whose version/type
        // did not change — a same-version manifest is not a
        // silent payload swap, and background refresh must not
        // force an offline re-download. Only a real version or
        // type change drops code and unloads.
        final oldCode = _sideMap(repoKey, 'code');
        final code = <String, dynamic>{};
        for (final ext in fresh.extensions) {
          final cached = oldCode[ext.id];
          if (cached != null &&
              ext.version == manifest.version &&
              ext.type == manifest.type) {
            code[ext.id] = cached;
          } else if (ext.version != manifest.version ||
              ext.type != manifest.type) {
            _unload(fresh, ext.id);
          }
        }
        // Keep the stored extension metadata current too:
        // version/name/icon follow the manifest.
        final updated = _withSwitches(
          fresh,
          fresh.enabledByProfile,
          extensions: [
            for (final ext in fresh.extensions)
              SeanimeExtensionInfo(
                id: ext.id,
                name: manifest.name,
                type: manifest.type,
                manifestUri: ext.manifestUri,
                description: manifest.description,
                author: manifest.author,
                icon: manifest.icon,
                language: manifest.language,
                lang: manifest.lang,
                version: manifest.version,
                isNsfw: _manifestIsNsfw(manifest),
              ),
          ],
          name: manifest.name,
        );
        await _box.put(repoKey, _storedMap(updated, code: code));
        return true;
      });
      if (refreshed) _changed();
      return refreshed ? changed : 0;
    }
    final fetched = await _fetchIndexText(
      repo.url,
      maxMarketplaceBytes,
      force: force,
      validate: (body) {
        final Object? decoded;
        try {
          decoded = jsonDecode(body);
        } on FormatException {
          throw const SeanimeInstallException(SeanimeInstallErrorKind.notMarketplace);
        }
        final marketplace = parseSeanimeMarketplace(decoded);
        if (marketplace.extensions.isEmpty) {
          throw const SeanimeInstallException(SeanimeInstallErrorKind.noSupportedExtensions);
        }
        return true;
      },
    );
    // Same stale discipline as the single-manifest path: a
    // stale index must not regress metadata or drop code.
    if (fetched.freshness == IndexCacheFreshness.stale) {
      if (background) return 0;
      throw const SeanimeInstallException(SeanimeInstallErrorKind.marketplaceRefreshKeptInstalled);
    }
    final text = fetched.text;
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const SeanimeInstallException(SeanimeInstallErrorKind.notMarketplace);
    }
    final marketplace = parseSeanimeMarketplace(decoded);
    if (marketplace.extensions.isEmpty) {
      throw const SeanimeInstallException(SeanimeInstallErrorKind.noSupportedExtensions);
    }
    var changed = 0;
    final newById = {for (final e in marketplace.extensions) e.id: e};
    for (final old in repo.extensions) {
      if (!repo.isUserEnabled(old)) continue;
      final fresh = newById[old.id];
      if (fresh == null ||
          fresh.version != old.version ||
          fresh.manifestUri != old.manifestUri ||
          fresh.type != old.type) {
        changed++;
      }
    }
    final refreshed = await _recordQueue.run(() async {
      final fresh = _storedRepo(repoKey);
      if (fresh == null) return false;
      final oldById = {for (final e in fresh.extensions) e.id: e};
      final newIds = {for (final e in marketplace.extensions) e.id};
      for (final old in fresh.extensions) {
        if (!newIds.contains(old.id)) _unload(fresh, old.id);
      }
      final oldCode = _sideMap(repoKey, 'code');
      final code = <String, dynamic>{};
      for (final ext in marketplace.extensions) {
        final old = oldById[ext.id];
        final cached = oldCode[ext.id];
        if (cached != null &&
            old != null &&
            old.version == ext.version &&
            old.manifestUri == ext.manifestUri &&
            old.type == ext.type) {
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
              for (final ext in marketplace.extensions)
                if (e.value.containsKey(ext.id))
                  ext.id: e.value[ext.id]!,
            },
        },
        extensions: marketplace.extensions,
        filteredCounts: marketplace.filteredCounts,
      );
      await _box.put(repoKey, _storedMap(updated, code: code));
      return true;
    });
    if (refreshed) _changed();
    return refreshed ? changed : 0;
  }

  /// AY24: impak hapus repo terhadap kepemilikan bersama,
  /// untuk dialog konfirmasi — pemilik terakhir menghapus
  /// repo dari perangkat, pemilik lain mempertahankannya.
  RepoRemoveImpact removeRepoImpact(String repoKey) {
    final inProfile = repos.any((r) => r.key == repoKey);
    final otherOwners =
        profiles
            ?.recordedOwners(ProfileSources.nsSeanimeRepo, repoKey)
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
    // Captured at entry: the ownership queue below can drain
    // after a profile flip, and only THIS profile's switches,
    // config, store, and engines may go with its claim.
    final profileId = _profileId;
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    if (repo == null) return;
    final p = profiles;
    final lastOwner =
        p == null ||
        await p.removeOwner(
          ProfileSources.nsSeanimeRepo,
          repoKey,
          forProfile: ProfileId(profileId),
        );
    // The record write re-reads inside the record queue. The
    // last-owner verdict can be overtaken by a claim that was
    // waiting on the ownership queue while removeOwner ran:
    // a claim holds the record queue across its addOwner, so
    // by the time this delete runs, recorded owners include
    // the claimer and only the capturing profile is stripped
    // instead of deleting the claimer's repo. A record that
    // is already gone stays gone — no snapshot resurrection.
    await _recordQueue.run(() async {
      final fresh = _storedRepo(repoKey);
      if (fresh == null) return;
      final otherOwners =
          p
              ?.recordedOwners(ProfileSources.nsSeanimeRepo, repoKey)
              .where((owner) => owner != profileId) ??
          const <String>[];
      if (lastOwner && otherOwners.isEmpty) {
        for (final ext in fresh.extensions) {
          _unload(fresh, ext.id);
        }
        await _box.delete(repoKey);
        return;
      }
      // Other profiles still have this repo. This profile's
      // switches, config values, and $store go with its claim,
      // so re-adding later starts clean like any fresh claim.
      // Only this profile's engines die with its claim; other
      // profiles keep theirs (and their baked-in prefs/store).
      final stripped = _withoutProfileState(fresh, profileId);
      await _box.put(
        repoKey,
        _storedMap(
          stripped.repo,
          configByProfile: stripped.configByProfile,
          storeByProfile: stripped.storeByProfile,
        ),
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
    // Single key, no record snapshot; still serialized with
    // record writes so toggle order is write order.
    await _recordQueue.run(
      () => _box.put('$_masterKey:$profileId', enabled),
    );
    if (!enabled) {
      // Engines are per extension per profile; dropping this
      // profile's is the honest "off" (they rebuild lazily if
      // switched back on). Other profiles' engines stay — the
      // captured profile's, even if the active profile flipped
      // during the write above.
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
  /// Switching on downloads its manifest+payload now (validating
  /// type/id against the marketplace entry, transpiling
  /// TypeScript), so a broken download is reported here instead
  /// of at play time. An adult-flagged extension cannot be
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
    // Captured now: the switch queue may run this after a flip.
    await _setEnabledForProfile(repo, ext, _profileId, enabled);
    _changed();
  }

  Future<void> _setEnabledForProfile(
    SeanimeRepo repo,
    SeanimeExtensionInfo ext,
    String profileId,
    bool enabled,
  ) => _switchQueue.run(
    () => _setEnabledForProfileLocked(repo, ext, profileId, enabled),
  );

  Future<void> _setEnabledForProfileLocked(
    SeanimeRepo repo,
    SeanimeExtensionInfo ext,
    String profileId,
    bool enabled,
  ) async {
    // Resolve fresh at this switch's queue turn: the snapshot
    // may predate a refresh, a concurrent add-merge, or a
    // remove that landed while the switch waited.
    final freshRepo = _storedRepo(repo.key);
    final freshExt = freshRepo?.extensions
        .where((e) => e.id == ext.id)
        .firstOrNull;
    if (freshRepo == null || freshExt == null) {
      // Removed while queued: writing the snapshot back would
      // resurrect the repo. Enabling fails honestly;
      // disabling is already done.
      if (enabled) {
        throw SeanimeInstallException(
          freshRepo == null
              ? SeanimeInstallErrorKind.repositoryRemoved
              : SeanimeInstallErrorKind.extensionNoLongerInRepository,
        );
      }
      _unload(repo, ext.id, profileId: profileId);
      return;
    }
    if (enabled) {
      if (!freshExt.languageSupported) {
        throw SeanimeInstallException(
          SeanimeInstallErrorKind.unsupportedLanguage,
          detail: freshExt.language.isEmpty
              ? 'unknown'
              : freshExt.language,
        );
      }
      if (freshExt.isNsfw && !nsfwAllowed) {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.flaggedSourcesToggleOff);
      }
      await _ensureCode(freshRepo, freshExt, profileId: profileId);
    }
    // Final switch write merges into the record as stored
    // NOW, inside the record queue: switches, config, store
    // and code other profiles landed during the manifest
    // fetch survive untouched.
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
        _storedMap(
          _withSwitches(current, byProfile, profileId: profileId),
        ),
      );
      return true;
    });
    if (!written) {
      if (enabled) {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.repositoryRemoved);
      }
      return;
    }
    if (!enabled) {
      // Only the disabling profile's engine goes; another
      // profile with the same extension on keeps running.
      _unload(freshRepo, ext.id, profileId: profileId);
    }
  }

  /// Extensions that may run right now: master on, repo visible,
  /// user switched on, and the 18+ gate satisfied.
  List<({SeanimeRepo repo, SeanimeExtensionInfo extension})>
  get activeExtensions {
    if (!masterEnabled) return const [];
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
        id: EntityId(seanimeSourceId(active.repo.tag, active.extension.id)),
        name: active.extension.name,
      ),
  ];

  bool hasSource(SourceId sourceId) => get(sourceId) != null;

  SeanimeProvider? get(SourceId sourceId) {
    final parsed = parseSeanimeSourceId(sourceId);
    if (parsed == null) return null;
    for (final active in activeExtensions) {
      if (active.repo.tag == parsed.repoTag &&
          active.extension.id == parsed.extensionId) {
        return _providerCache[sourceId] ??= SeanimeProvider(
          manager: this,
          repo: active.repo,
          extension: active.extension,
        );
      }
    }
    return null;
  }

  String? displayNameFor(SourceId sourceId) => get(sourceId)?.displayName;

  ProviderType? typeFor(SourceId sourceId) {
    final parsed = parseSeanimeSourceId(sourceId);
    if (parsed == null) return null;
    for (final repo in repos) {
      if (repo.tag != parsed.repoTag) continue;
      for (final ext in repo.extensions) {
        if (ext.id == parsed.extensionId) {
          return ext.type == SeanimeExtensionType.manga
              ? ProviderType.manga
              : ProviderType.anime;
        }
      }
    }
    return null;
  }

  /// Unloads one profile's engine for the extension, or every
  /// profile's when [profileId] is null (cached code dropped,
  /// repo deleted for everyone).
  void _unload(SeanimeRepo repo, String extensionId, {String? profileId}) {
    _runtime.unload(
      seanimeSourceId(repo.tag, extensionId),
      profileId: profileId,
    );
  }

  // ---- userConfig ----

  Map<String, dynamic> _sideMap(String repoKey, String name) {
    final raw = _box.get(repoKey);
    return raw is Map && raw[name] is Map
        ? Map<String, dynamic>.from(raw[name] as Map)
        : <String, dynamic>{};
  }

  /// The cached userConfig schema for an extension, known after
  /// its first enable attempt fetched the manifest. Null before
  /// that — the form cannot be rendered from the marketplace
  /// entry alone, and the screen says so by omission.
  SeanimeUserConfig? userConfigFor(String repoKey, String extensionId) {
    final code = _sideMap(repoKey, 'code')[extensionId];
    if (code is! Map || code['userConfig'] is! Map) return null;
    final config = SeanimeUserConfig.fromJson(
      Map<dynamic, dynamic>.from(code['userConfig'] as Map),
    );
    return config.isEmpty ? null : config;
  }

  /// The active profile's saved values (not defaults), for form
  /// prefill. Never logged, never backed up.
  Map<String, String> configValuesFor(String repoKey, String extensionId) {
    final byProfile = _sideMap(repoKey, 'configByProfile')[_profileId];
    if (byProfile is! Map) return const {};
    final values = byProfile[extensionId];
    if (values is! Map) return const {};
    return {
      for (final e in values.entries) '${e.key}': '${e.value}',
    };
  }

  Future<void> setUserConfig(
    String repoKey,
    String extensionId,
    Map<String, String> values,
  ) async {
    _requireOwnList();
    final profileId = _profileId;
    SeanimeRepo? freshRepo;
    // Read-modify-write inside the record queue: the config
    // side map and the record it rides on are read at write
    // time, so a switch/code/store write that landed first
    // is never overwritten by this snapshot.
    await _recordQueue.run(() async {
      final repo = _storedRepo(repoKey);
      if (repo == null || !_ownsFor(repoKey, profileId)) return;
      freshRepo = repo;
      final configByProfile = _sideMap(repoKey, 'configByProfile');
      final mine = configByProfile[profileId] is Map
          ? Map<String, dynamic>.from(
              configByProfile[profileId] as Map,
            )
          : <String, dynamic>{};
      mine[extensionId] = values;
      configByProfile[profileId] = mine;
      await _box.put(
        repoKey,
        _storedMap(repo, configByProfile: configByProfile),
      );
    });
    final repo = freshRepo;
    if (repo == null) return;
    // Values are baked into this profile's engine at load
    // (substitution + $getUserPreference), so a change unloads
    // that engine; the next call rebuilds with the new values.
    // Another profile's engine keeps its own values.
    _unload(repo, extensionId, profileId: profileId);
    _changed();
  }

  Map<String, String> _mergedPrefs(
    String repoKey,
    String extensionId,
    SeanimeUserConfig config,
    String profileId,
  ) {
    final byProfile = _sideMap(repoKey, 'configByProfile')[profileId];
    final saved = byProfile is Map && byProfile[extensionId] is Map
        ? {
            for (final e in (byProfile[extensionId] as Map).entries)
              '${e.key}': '${e.value}',
          }
        : const <String, String>{};
    return {...config.defaults, ...saved};
  }

  bool _hasSavedConfig(String repoKey, String extensionId, String profileId) {
    final byProfile = _sideMap(repoKey, 'configByProfile')[profileId];
    return byProfile is Map && byProfile[extensionId] is Map;
  }

  // ---- code download / cache ----

  /// Downloads (or reuses) the extension's code. Enable always
  /// tries the manifest fresh so updates land; a network/parse
  /// failure falls back to the cached code for the same manifest
  /// URI rather than bricking an extension that worked offline.
  /// Throws [SeanimeConfigRequiredException] after caching when
  /// the manifest requires configuration the profile has not
  /// saved yet.
  Future<({String js, SeanimeUserConfig config})> _ensureCode(
    SeanimeRepo repo,
    SeanimeExtensionInfo ext, {
    required String profileId,
  }) async {
    try {
      final text = await _fetchBoundedText(
        ext.manifestUri,
        maxManifestBytes,
      );
      final Object? decoded;
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.manifestNotJson);
      }
      final SeanimeManifest manifest;
      try {
        manifest = parseSeanimeManifest(
          decoded,
          expectedType: ext.type,
          expectedId: ext.id,
        );
      } on SeanimeFormatException catch (e) {
        throw _seanimeInstallFromFormat(e);
      }
      final language = manifest.language.isEmpty
          ? ext.language
          : manifest.language;
      if (language != 'javascript' && language != 'typescript') {
        throw SeanimeInstallException(
          SeanimeInstallErrorKind.unsupportedLanguage,
          detail: language.isEmpty ? 'unknown' : language,
        );
      }
      var code = manifest.payload;
      if (code.trim().isEmpty) {
        code = await _fetchBoundedText(manifest.payloadUri, maxCodeBytes);
      }
      if (utf8.encode(code).length > maxCodeBytes) {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.codeTooLarge);
      }
      final js = language == 'typescript'
          ? await _runtime.transpileTypeScript(code)
          : code;
      // Cache write merges inside the record queue: the code
      // side map and the record are read at write time, so
      // switches/config/store/code landed during the manifest
      // fetch survive, and a repo removed meanwhile is not
      // resurrected by caching its code.
      await _recordQueue.run(() async {
        final current = _storedRepo(repo.key);
        if (current == null) {
          throw const SeanimeInstallException(SeanimeInstallErrorKind.repositoryRemoved);
        }
        final codeMap = _sideMap(repo.key, 'code');
        codeMap[ext.id] = {
          'version': manifest.version,
          'manifestUri': ext.manifestUri,
          'js': js,
          'userConfig': manifest.userConfig.toJson(),
        };
        await _box.put(repo.key, _storedMap(current, code: codeMap));
      });
      if (manifest.userConfig.requiresConfig &&
          !manifest.userConfig.isEmpty &&
          !_hasSavedConfig(repo.key, ext.id, profileId)) {
        throw SeanimeConfigRequiredException(manifest.userConfig);
      }
      return (js: js, config: manifest.userConfig);
    } catch (e) {
      if (e is SeanimeConfigRequiredException) rethrow;
      // A type/id mismatch or unsupported language is a verdict,
      // not a network failure: never fall back past it.
      if (e is SeanimeInstallException &&
          (e.kind == SeanimeInstallErrorKind.manifestTypeMismatch ||
              e.kind == SeanimeInstallErrorKind.manifestIdMismatch ||
              e.kind == SeanimeInstallErrorKind.unsupportedType ||
              e.kind == SeanimeInstallErrorKind.unsupportedTypeUnknown ||
              e.kind == SeanimeInstallErrorKind.unsupportedLanguage ||
              e.kind == SeanimeInstallErrorKind.codeTooLarge)) {
        rethrow;
      }
      // Fall back to the cache as stored NOW, not the
      // pre-fetch snapshot: a refresh that dropped the code
      // (or a remove) during the fetch must not be undone by
      // resurrecting the old payload, and a newer cache a
      // concurrent enable landed is the honest fallback.
      final currentCached = _sideMap(repo.key, 'code')[ext.id];
      if (currentCached is Map &&
          currentCached['manifestUri'] == ext.manifestUri &&
          currentCached['js'] is String &&
          (currentCached['js'] as String).isNotEmpty) {
        final config = currentCached['userConfig'] is Map
            ? SeanimeUserConfig.fromJson(
                Map<dynamic, dynamic>.from(
                  currentCached['userConfig'] as Map,
                ),
              )
            : const SeanimeUserConfig();
        if (config.requiresConfig &&
            !config.isEmpty &&
            !_hasSavedConfig(repo.key, ext.id, profileId)) {
          throw SeanimeConfigRequiredException(config);
        }
        return (js: currentCached['js'] as String, config: config);
      }
      rethrow;
    }
  }

  // ---- running ----

  /// Whether the extension may run for [profileId] — the profile
  /// captured when the call started, which is not necessarily
  /// the active one by the time a queued call runs. Master,
  /// ownership, and the switch are all read for that profile;
  /// reading the active profile's here is what let a queued call
  /// execute as whichever profile was active at its turn.
  ({SeanimeRepo repo, SeanimeExtensionInfo extension})? _currentlyActive(
    String repoKey,
    String extensionId,
    String profileId,
  ) {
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

  int _storeEntryBytes(String key, Object? value) =>
      utf8.encode(jsonEncode(key)).length +
      utf8.encode(jsonEncode(value)).length;

  int _storeTotalBytes(Map<String, dynamic> store) {
    var total = 0;
    for (final e in store.entries) {
      try {
        total += _storeEntryBytes(e.key, e.value);
      } catch (_) {
        return maxStoreTotalBytes + 1;
      }
    }
    return total;
  }

  /// Drops entries past the caps (key count, value size, total
  /// stored bytes), in stored order. Applied at load so a store
  /// persisted before the Dart cap existed (or forged past the
  /// shim) is trimmed honestly instead of re-entering an engine
  /// whole; the trimmed store is persisted back.
  Map<String, dynamic> _trimStore(Map<String, dynamic> raw) {
    final out = <String, dynamic>{};
    var total = 0;
    for (final e in raw.entries) {
      if (out.length >= maxStoreKeys) break;
      final int entryBytes;
      try {
        if (utf8.encode(jsonEncode(e.value)).length >
            maxStoreValueBytes) {
          continue;
        }
        entryBytes = _storeEntryBytes(e.key, e.value);
      } catch (_) {
        continue;
      }
      if (total + entryBytes > maxStoreTotalBytes) continue;
      out[e.key] = e.value;
      total += entryBytes;
    }
    return out;
  }

  Future<void> _ensureLoaded(
    SeanimeRepo repo,
    SeanimeExtensionInfo ext,
    String profileId,
  ) {
    final sourceId = seanimeSourceId(repo.tag, ext.id);
    if (_runtime.isLoaded(sourceId, profileId)) return Future.value();
    return _loadFlights.run('$profileId\u0000$sourceId', () async {
      if (_runtime.isLoaded(sourceId, profileId)) return;
      // Code from cache only: loading must not fetch. Enable
      // already downloaded it; a missing cache means the switch
      // state outlived its code (refresh dropped it), so fetch
      // through the same enable path.
      final cached = _sideMap(repo.key, 'code')[ext.id];
      final ({String js, SeanimeUserConfig config}) ready;
      if (cached is Map &&
          cached['js'] is String &&
          (cached['js'] as String).isNotEmpty) {
        ready = (
          js: cached['js'] as String,
          config: cached['userConfig'] is Map
              ? SeanimeUserConfig.fromJson(
                  Map<dynamic, dynamic>.from(cached['userConfig'] as Map),
                )
              : const SeanimeUserConfig(),
        );
      } else {
        ready = await _ensureCode(repo, ext, profileId: profileId);
      }
      // Prefs and store are THIS profile's, captured with the
      // call — an engine loaded for profile A must never answer
      // profile B with A's cookie/token or store. Both are
      // read inside the record queue at load time; the trim
      // write-back merges into the record as stored then, and
      // never resurrects a repo removed while loading.
      final loaded = await _recordQueue.run(() async {
        final prefs = _mergedPrefs(
          repo.key,
          ext.id,
          ready.config,
          profileId,
        );
        final allStores = _sideMap(repo.key, 'storeByProfile');
        final mineRaw = allStores[profileId];
        final rawStore = mineRaw is Map && mineRaw[ext.id] is Map
            ? Map<String, dynamic>.from(mineRaw[ext.id] as Map)
            : <String, dynamic>{};
        final store = _trimStore(rawStore);
        if (store.length != rawStore.length) {
          final fresh = _storedRepo(repo.key);
          if (fresh != null) {
            final mine = mineRaw is Map
                ? Map<String, dynamic>.from(mineRaw)
                : <String, dynamic>{};
            mine[ext.id] = store;
            allStores[profileId] = mine;
            await _box.put(
              repo.key,
              _storedMap(fresh, storeByProfile: allStores),
            );
          }
        }
        return (prefs: prefs, store: store);
      });
      await _runtime.load(
        sourceId: sourceId,
        profileId: profileId,
        js: seanimeSubstituteConfig(ready.js, loaded.prefs),
        prefs: loaded.prefs,
        store: loaded.store,
      );
    });
  }

  /// Runs one provider method for an extension that is active
  /// right now, returning the decoded JSON result — or null when
  /// the extension is no longer active (disabled, master off,
  /// repo removed, 18+ gate closed), so a stale provider answers
  /// empty instead of running code. Extension errors and
  /// timeouts throw, isolated to this source.
  Future<Object?> callExtension(
    SeanimeRepo repo,
    SeanimeExtensionInfo ext,
    String method,
    List<Object?> args, {
    Duration timeout = callTimeout,
    String? profileId,
  }) {
    // Captured BEFORE the queue, when the call starts — not when
    // its turn comes. A call queued behind a slow one used to
    // read the profile inside the queue, so a flip while it
    // waited executed it as the new profile: that profile's
    // cookie/token sent with the old profile's query, its $store
    // written, its result returned to the old profile's future.
    // Engine, prefs, store, and the active check below all
    // belong to the captured profile; if THAT profile has since
    // disabled/removed the extension, the call answers empty
    // instead of running as anyone else.
    final capturedProfileId = profileId ?? _profileId;
    final sourceId = seanimeSourceId(repo.tag, ext.id);
    final queue = _callQueues.putIfAbsent(sourceId, SerialQueue.new);
    return queue.run(() async {
      var current = _currentlyActive(repo.key, ext.id, capturedProfileId);
      if (current == null) return null;
      try {
        await _ensureLoaded(
          current.repo,
          current.extension,
          capturedProfileId,
        );
      } catch (_) {
        // Disabled/removed while loading: empty, not an error
        // and never a run under another profile.
        if (_currentlyActive(repo.key, ext.id, capturedProfileId) == null) {
          return null;
        }
        rethrow;
      }
      current = _currentlyActive(repo.key, ext.id, capturedProfileId);
      if (current == null) {
        // Disabled/removed while the engine loaded (the unload
        // raced ahead of the load): drop the just-loaded engine
        // so no stale code stays resident for this profile.
        _unload(repo, ext.id, profileId: capturedProfileId);
        return null;
      }
      final raw = await _runtime.call(
        sourceId,
        capturedProfileId,
        method,
        args,
        timeout: timeout,
      );
      await _storeQueue.idle;
      if (raw.isEmpty || raw == 'null') return null;
      return jsonDecode(raw);
    });
  }

  void _onStoreChanged(
    String sourceId,
    String profileId,
    String key,
    Object? value,
    bool deleted,
  ) {
    final parsed = parseSeanimeSourceId(sourceId);
    if (parsed == null || key.isEmpty || key.length > 256) return;
    // Caps mirror the JS shim; enforced again here because the
    // outbox payload is payload-controlled and can forge store
    // writes past the shim entirely. The write lands in the
    // engine's profile store ([profileId], fixed at load),
    // never whichever profile is active now.
    if (!deleted) {
      try {
        if (utf8.encode(jsonEncode(value)).length >
            maxStoreValueBytes) {
          return;
        }
      } catch (_) {
        return;
      }
    }
    // Store queue, then record queue: the record and store
    // side map are re-read at write time, so this write
    // merges into current switches/config/code instead of
    // overwriting them with the snapshot from when the
    // outbox entry was queued.
    unawaited(
      _storeQueue.run(
        () => _recordQueue.run(() async {
          final repo = _storedRepos()
              .where((r) => r.tag == parsed.repoTag)
              .firstOrNull;
          if (repo == null) return;
          final storeByProfile = _sideMap(
            repo.key,
            'storeByProfile',
          );
          final mine = storeByProfile[profileId] is Map
              ? Map<String, dynamic>.from(
                  storeByProfile[profileId] as Map,
                )
              : <String, dynamic>{};
          final extStore = mine[parsed.extensionId] is Map
              ? Map<String, dynamic>.from(
                  mine[parsed.extensionId] as Map,
                )
              : <String, dynamic>{};
          if (deleted) {
            extStore.remove(key);
          } else {
            if (!extStore.containsKey(key) &&
                extStore.length >= maxStoreKeys) {
              return;
            }
            final candidate = {...extStore, key: value};
            final candidateTotal = _storeTotalBytes(candidate);
            // Total stored bytes per extension per profile. A
            // write that would grow the store past the cap is
            // refused whole (nothing partial is persisted); a
            // write that shrinks a legacy over-cap store is let
            // through so it can trim its way back under.
            if (candidateTotal > maxStoreTotalBytes &&
                candidateTotal >= _storeTotalBytes(extStore)) {
              return;
            }
            extStore[key] = value;
          }
          mine[parsed.extensionId] = extStore;
          storeByProfile[profileId] = mine;
          await _box.put(
            repo.key,
            _storedMap(repo, storeByProfile: storeByProfile),
          );
        }),
      ),
    );
  }

  // ---- bounded fetch (index / manifest / payload) ----

  /// One bounded GET: public-https boundary on the URL and every
  /// redirect hop, streamed body capped, ONE total deadline, no
  /// retry (a 429 is reported, never hammered), URL never
  /// logged, marked in `extra` so shared interceptors attach no
  /// Hutatsu credentials/conventions.
  /// Index/manifest fetch through the ronde-55 cache when
  /// injected; [validate] is the real parser and must throw
  /// [SeanimeInstallException] for a body that must not replace
  /// the stored one. Without a cache this is the old bounded
  /// fetch plus the same validation.
  /// Freshness rides along (ronde 55 fix): callers that mutate
  /// installed state must know a stale body from a proven one.
  /// Null freshness = the no-cache bounded fetch, which only
  /// returns a body it just proved.
  Future<({String text, IndexCacheFreshness? freshness})> _fetchIndexText(
    String url,
    int maxBytes, {
    bool force = false,
    required bool Function(String body) validate,
  }) async {
    final cache = _indexCache;
    if (cache == null) {
      final text = await _fetchBoundedText(url, maxBytes);
      validate(text);
      return (text: text, freshness: null);
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const SeanimeInstallException(SeanimeInstallErrorKind.onlyPublicHttps);
    }
    try {
      final result = await cache.getOrFetch(
        ecosystem: 'seanime',
        url: uri,
        ttl: IndexCacheTtl.jsIndex,
        force: force,
        fetcher: _indexFetcher,
        maxBodyBytes: maxBytes,
        validate: (bytes) =>
            validate(utf8.decode(bytes, allowMalformed: true)),
      );
      cache.recordRepoStatus('seanime', url, result.freshness);
      return (
        text: utf8.decode(result.bytes, allowMalformed: true),
        freshness: result.freshness,
      );
    } on SeanimeInstallException {
      rethrow;
    } on IndexCacheException catch (e) {
      throw switch (e.status) {
        429 => const SeanimeInstallException(
          SeanimeInstallErrorKind.rateLimited,
        ),
        null when e.message.contains('timed out') =>
          const SeanimeInstallException(
            SeanimeInstallErrorKind.timedOut,
          ),
        null when e.message.contains('too large') =>
          const SeanimeInstallException(
            SeanimeInstallErrorKind.fileTooLarge,
          ),
        final status? => SeanimeInstallException(
          SeanimeInstallErrorKind.httpStatus,
          status: status,
        ),
        _ => const SeanimeInstallException(
          SeanimeInstallErrorKind.requestFailed,
        ),
      };
    } catch (_) {
      throw const SeanimeInstallException(SeanimeInstallErrorKind.requestFailed);
    }
  }

  Future<String> _fetchBoundedText(String url, int maxBytes) async {
    final deadline = DateTime.now().add(_fetchTimeout);
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.onlyPublicHttps);
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.timedOut);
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
                extra: const {'hutatsu.seanimeExtension': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException('seanime fetch');
              },
            );
      } on TimeoutException {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.timedOut);
      } catch (e) {
        if (e is DioException && CancelToken.isCancel(e)) {
          throw const SeanimeInstallException(SeanimeInstallErrorKind.timedOut);
        }
        throw const SeanimeInstallException(SeanimeInstallErrorKind.requestFailed);
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || hop >= 3) {
          throw const SeanimeInstallException(SeanimeInstallErrorKind.tooManyRedirects);
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw const SeanimeInstallException(SeanimeInstallErrorKind.rateLimited);
      }
      if (status != 200) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        // statusCode null collapses to 0 above; never snack HTTP 0.
        throw status == 0
            ? const SeanimeInstallException(
                SeanimeInstallErrorKind.requestFailed,
              )
            : SeanimeInstallException(
                SeanimeInstallErrorKind.httpStatus,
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
        throw SeanimeInstallException(
          e.failure == BoundedStreamFailure.tooLarge
              ? SeanimeInstallErrorKind.fileTooLarge
              : SeanimeInstallErrorKind.timedOut,
        );
      } catch (_) {
        throw const SeanimeInstallException(SeanimeInstallErrorKind.requestFailed);
      }
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  // ---- backup ----

  /// Backup entries: `{url, enabledExtensions, enabledByProfile}`.
  /// Code and userConfig values are never embedded — code
  /// re-downloads on restore, config must be re-entered.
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
    // Captured at entry: a flip mid-restore must not re-home
    // the remaining repos/enables to the new active profile.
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
        failures.add('Seanime repository: $url');
      }
    }
    return failures;
  }

  Future<void> _restoreEnable(
    SeanimeRepo repo,
    String extensionId,
    String profileId,
    String restoringProfileId,
    List<String> failures,
  ) async {
    // A restore must not switch an extension on for a profile
    // that has not claimed the repo: that profile would inherit
    // the switch when it later claims (claim also strips, belt
    // and braces). The restoring profile itself, a profile that
    // already claimed the repo, and a full backup restore
    // (ownership lists applied right after) may be enabled.
    final p = profiles;
    final mayEnable =
        profileId == restoringProfileId ||
        (p != null &&
            (p.isRestoring ||
                p
                    .recordedOwners(ProfileSources.nsSeanimeRepo, repo.key)
                    .contains(profileId)));
    if (!mayEnable) {
      failures.add(
        'Seanime extension: $extensionId '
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
        failures.add('Seanime extension: $extensionId');
        return;
      }
      await _setEnabledForProfile(stored, ext, profileId, true);
    } catch (_) {
      failures.add('Seanime extension: $extensionId');
    }
  }

  @override
  void dispose() {
    _runtime.dispose();
    super.dispose();
  }
}
