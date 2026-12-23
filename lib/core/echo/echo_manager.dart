import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../async/serial_queue.dart';
import '../cache/index_cache.dart';
import '../dexgate/dex_trust.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../profiles/profile_sources.dart';
import 'builtin_librivox.dart';
import 'builtin_radio.dart';
import '../repository/repo_lifecycle.dart';
import 'echo_catalog.dart';
import 'echo_extension_service.dart';
import 'echo_index.dart';
import 'echo_lyrics.dart';
import 'echo_repo_url.dart';
import 'echo_track.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// One installed Echo index, as stored.
class EchoRepo {
  const EchoRepo({
    required this.key,
    required this.url,
    required this.name,
    required this.extensions,
    required this.filteredCounts,
    required this.userEnabled,
    this.enabledByProfile = const {},
    this.installed = const {},
    this.trustedByProfile = const {},
  });

  /// Normalised index URL — the de-duplication key shared with
  /// the suggestion tile (`echoRepoUrlKey`).
  final String key;
  final String url;
  final String name;

  /// Music + lyrics extensions. Filtered types (tracker,
  /// misc, non-music) never appear here.
  final List<EchoExtensionInfo> extensions;

  /// Filtered-out counts by declared type/reason, stated in UI.
  final Map<String, int> filteredCounts;

  /// The ACTIVE profile's per-extension switches. Adding an
  /// index switches nothing on and downloads no code; an
  /// extension's APK is fetched only when the user enables it.
  final Map<String, bool> userEnabled;
  final Map<String, Map<String, bool>> enabledByProfile;

  /// Installed records by extension id (path, version, code,
  /// capabilities). Device state, never in a backup.
  final Map<String, Map<String, dynamic>> installed;

  /// Per-profile trust consent by extension id (R59 review
  /// HIGH-2): a profile that claims a repo with an extension
  /// already installed does not inherit the installing
  /// profile's TOFU — enabling needs its own explicit consent,
  /// recorded here. Device state, never in a backup (restore
  /// re-consents through the gate).
  final Map<String, List<String>> trustedByProfile;

  bool isTrustedFor(String profileId, EchoExtensionInfo extension) =>
      (trustedByProfile[profileId]?.contains(extension.id) ?? false) ||
      enabledByProfile[profileId]?[extension.id] == true;

  String get tag => echoRepoTag(key);
  int get filteredTotal =>
      filteredCounts.values.fold(0, (sum, n) => sum + n);

  bool isUserEnabled(EchoExtensionInfo extension) =>
      userEnabled[extension.id] == true;

  bool isInstalled(EchoExtensionInfo extension) =>
      installed.containsKey(extension.id);

  String artifactKey(EchoExtensionInfo extension) =>
      echoArtifactKey(tag, extension.id);

  /// Bridge capability recorded at install/load time
  /// (`hasHomeFeed`, `hasRadio`, ...). Null when the record
  /// predates capability recording: unknown, not unsupported
  /// — the first tap loads the extension and learns.
  bool? capability(EchoExtensionInfo extension, String key) {
    final value = installed[extension.id]?[key];
    return value is bool ? value : null;
  }
}

/// The identity/privacy context a catalog or playback action
/// was captured under. Every await in a catalog call
/// re-checks the capture: a profile switch, identity change,
/// Kids/guest transition, 18+ toggle or incognito flip
/// mid-flight discards the result instead of surfacing it
/// under the new context.
///
/// Two different identities ride here and must never be
/// conflated (R78 review MEDIUM, alias identity):
/// [viewerIdentity] is the ACTUAL viewer
/// (`<owner>:<dataProfileId>`, the torrentIdentity shape) and
/// decides same/opening; [sourceProfileId] is only the
/// EFFECTIVE source bucket (`ProfileSources.effective()`),
/// which aliases a uses-primary profile, the guest bucket
/// and every account's default profile onto `default`.
/// Keying same/opening on the bucket alone made a
/// uses-primary -> primary switch look identical (no clear
/// at all), and a Kids uses-primary -> adult primary,
/// guest -> signed-in or account A -> account B switch look
/// like a gate opening for the same profile, so cleared
/// catalog/detail state auto-reloaded under a viewer who
/// never tapped into it.
class EchoContextSnapshot {
  const EchoContextSnapshot({
    required this.viewerIdentity,
    required this.sourceProfileId,
    required this.identityLoaded,
    required this.isGuest,
    required this.incognito,
  });

  /// Actual viewer: `<owner>:<dataProfileId>`.
  final String viewerIdentity;

  /// Effective source bucket the viewer's lists read from.
  /// Ownership/enabled checks use this; identity equality
  /// never does.
  final String sourceProfileId;
  final bool identityLoaded;
  final bool isGuest;
  final bool incognito;

  bool sameAs(EchoContextSnapshot other) =>
      viewerIdentity == other.viewerIdentity &&
      sourceProfileId == other.sourceProfileId &&
      identityLoaded == other.identityLoaded &&
      isGuest == other.isGuest &&
      incognito == other.incognito;

  /// Whether moving from this snapshot to [other] is an
  /// OPENING transition for the SAME viewer on the SAME
  /// source bucket: a blocker is removed (identity loads,
  /// guest leaves, 18+ gate opens, Kids lifts on the same
  /// profile) and no blocker is added. A profile/account
  /// switch — including one the effective bucket aliases
  /// onto the same id (uses-primary, guest, Kids -> adult,
  /// another account's default) — a bucket flip, an
  /// incognito flip, a gate closing or a merely different
  /// context is NOT opening: cleared catalog state stays
  /// cleared instead of reloading under a context the user
  /// never tapped into (R78 review MEDIUM-A + alias).
  /// Pre-identity counts as effective-Kids, so identity
  /// resolving to a Kids profile is an opening, not a Kids
  /// closing — but only when the viewer identity already
  /// read as that same viewer before the load landed.
  bool opensTo(EchoContextSnapshot other) {
    if (viewerIdentity != other.viewerIdentity ||
        sourceProfileId != other.sourceProfileId ||
        incognito != other.incognito) {
      return false;
    }
    // No closing leg, no age gate (owner 20 Dec).
    if (identityLoaded && !other.identityLoaded) return false;
    if (!isGuest && other.isGuest) return false;
    // At least one opening leg; 18+ toggle is not one.
    return (!identityLoaded && other.identityLoaded) ||
        (isGuest && !other.isGuest);
  }
}

/// Why an Echo install/catalog/playback action failed, as a
/// kind the UI localizes (siklus39). The exception carries no
/// free-form detail: only a numeric [count]/[status] where the
/// baseline message had one, so no URL or token can leak into
/// a snack bar. [message] is the exact English baseline.
enum EchoInstallErrorKind {
  notIndex,
  enterPublicHttpsUrl,
  noSupportedExtensionsFiltered,
  noSupportedExtensions,
  refreshKeptInstalled,
  repositoryRemoved,
  extensionNotInRepository,
  needAndroid,
  switchedOff,
  profileChangedCancelled,
  notInstalledEnableFirst,
  profileChangedTrustNotRecorded,
  cannotBeVerified,
  notInAnyRepository,
  notInstalled,
  couldNotBeLoaded,
  noLongerActive,
  trackBeforeProfile,
  catalogNotAvailable,
  stationNoStream,
  chapterFileMissing,
  audiobookNoChapter,
  notAvailableForProfile,
  couldNotBeOpened,
  radioNotAvailable,
  radioCouldNotStart,
  onlyPublicHttps,
  rateLimited,
  requestTimedOut,
  fileTooLarge,
  requestFailed,
  tooManyRedirects,
  hostHttp,
}

class EchoInstallException implements Exception {
  const EchoInstallException(this.kind, {this.count, this.status});
  final EchoInstallErrorKind kind;
  final int? count;
  final int? status;
  String get message => switch (kind) {
      EchoInstallErrorKind.notIndex => 'That URL did not return an Echo extension index.',
      EchoInstallErrorKind.enterPublicHttpsUrl => 'Enter a public https Echo index URL.',
      EchoInstallErrorKind.noSupportedExtensionsFiltered =>
          'That index lists no supported extensions '
          '(${count ?? 0} filtered out: only music and lyrics extensions '
          'are supported; tracker and misc are not).',
      EchoInstallErrorKind.noSupportedExtensions => 'That index lists no supported extensions.',
      EchoInstallErrorKind.refreshKeptInstalled =>
          'That index could not be refreshed; the installed copy was kept.',
      EchoInstallErrorKind.repositoryRemoved => 'This repository was removed.',
      EchoInstallErrorKind.extensionNotInRepository => 'This extension is no longer in the repository.',
      EchoInstallErrorKind.needAndroid =>
          'Echo extensions need Android; they cannot run on this platform.',
      EchoInstallErrorKind.switchedOff => 'Echo extensions are switched off.',
      EchoInstallErrorKind.profileChangedCancelled => 'The active profile changed, so this was cancelled. Try again.',
      EchoInstallErrorKind.notInstalledEnableFirst => 'This extension is not installed; enable it first.',
      EchoInstallErrorKind.profileChangedTrustNotRecorded =>
          'The active profile changed, so trust was not recorded. Try again.',
      EchoInstallErrorKind.cannotBeVerified => 'This extension cannot be verified.',
      EchoInstallErrorKind.notInAnyRepository =>
          'This extension is no longer in a repository, so it cannot be accepted.',
      EchoInstallErrorKind.notInstalled => 'This extension is not installed.',
      EchoInstallErrorKind.couldNotBeLoaded =>
          'This extension could not be loaded. It may have been quarantined by the trust gate.',
      EchoInstallErrorKind.noLongerActive => 'This extension is no longer active.',
      EchoInstallErrorKind.trackBeforeProfile => 'This track cannot play before a profile loads.',
      EchoInstallErrorKind.catalogNotAvailable => 'The catalog is not available for this profile.',
      EchoInstallErrorKind.stationNoStream => 'This station has no playable stream.',
      EchoInstallErrorKind.chapterFileMissing => 'This downloaded chapter file is missing.',
      EchoInstallErrorKind.audiobookNoChapter => 'This audiobook has no playable chapter.',
      EchoInstallErrorKind.notAvailableForProfile => 'This is not available for this profile.',
      EchoInstallErrorKind.couldNotBeOpened => 'This could not be opened.',
      EchoInstallErrorKind.radioNotAvailable => 'Radio is not available for this profile.',
      EchoInstallErrorKind.radioCouldNotStart => 'Radio could not be started.',
      EchoInstallErrorKind.onlyPublicHttps => 'Only public https URLs can be added.',
      EchoInstallErrorKind.rateLimited => 'The host is rate-limiting requests. Try again later.',
      EchoInstallErrorKind.requestTimedOut => 'The request timed out.',
      EchoInstallErrorKind.fileTooLarge => 'That file is too large.',
      EchoInstallErrorKind.requestFailed => 'The request failed.',
      EchoInstallErrorKind.tooManyRedirects => 'Too many redirects.',
      EchoInstallErrorKind.hostHttp =>
          'The host answered HTTP ${status ?? 0}.',
      };
  @override
  String toString() => message;
}

/// Owns installed Echo indexes and their music extensions
/// (ronde 59). Nothing is fetched at boot or when a screen
/// opens: the index is fetched on add/refresh, an extension
/// APK only on explicit enable/install, through the DEX gate.
/// No login is performed and no credentials are collected,
/// stored or handed to extensions. Android-only: elsewhere
/// the surface states the limit and nothing registers.
class EchoManager extends ChangeNotifier {
  EchoManager({
    required Dio dio,
    this.profiles,
    Duration? fetchTimeout,
    bool Function()? identityLoaded,
    bool Function()? isGuest,
    bool Function()? incognito,
    String Function()? viewerIdentity,
    bool Function()? lyricsBlocked,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
    EchoExtensionService? service,
    bool? androidSupported,
  }) : _dio = dio,
       _indexCache = indexCache,
       _indexFetcher = indexFetcher,
       _fetchTimeout = fetchTimeout ?? defaultFetchTimeout,
       _identityLoaded = identityLoaded,
       _isGuest = isGuest,
       _incognito = incognito,
       _viewerIdentity = viewerIdentity,
       _lyricsBlocked = lyricsBlocked,
       _service = service ?? EchoExtensionService(dio: dio),
       androidSupported = androidSupported ?? Platform.isAndroid;

  static const String boxName = 'echo_repos';
  static const String _masterKey = '__master_enabled';

  static const Duration defaultFetchTimeout = Duration(seconds: 15);
  static const int maxIndexBytes = 2 * 1024 * 1024;

  final Dio _dio;
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;
  final ProfileSources? profiles;
  final Duration _fetchTimeout;
  final bool Function()? _identityLoaded;
  final bool Function()? _isGuest;
  final bool Function()? _incognito;

  /// Actual viewer identity (`<owner>:<dataProfileId>`),
  /// wired in the injector from ViewerProfileStore. Absent
  /// (tests, no profile store) the snapshot falls back to
  /// the effective bucket, the pre-alias behaviour.
  final String Function()? _viewerIdentity;
  final bool Function()? _lyricsBlocked;
  final EchoExtensionService _service;

  /// Echo extensions are Android DEX; other platforms get an
  /// honest unavailable surface, never a broken one.
  final bool androidSupported;

  EchoExtensionService get service => _service;

  int _revision = 0;
  int get revision => _revision;

  final SerialQueue _switchQueue = SerialQueue();
  final SerialQueue _recordQueue = SerialQueue();
  int _searchGeneration = 0;
  /// Artifact key -> version stamp of the record that was
  /// actually loaded into the native registry. Version-
  /// bound, not key-only: a record replaced by a newer
  /// version (update landing while the old version loads,
  /// or any record swap) must load again and re-learn its
  /// capabilities instead of the old version's loaded mark
  /// covering it forever (R78 review LOW).
  final Map<String, String> _loadedArtifacts = {};

  // Playback-stop listeners. A set, not a single callback
  // slot: constructing a second player must never silently
  // unwire the first one's stop path, and disposing one
  // must never clear another's (singleton-callback safety,
  // ronde 78). A throwing listener never blocks the rest.
  final Set<void Function(String artifactKey)> _extensionStoppedListeners =
      {};
  final Set<void Function()> _playbackMustStopListeners = {};
  final Set<void Function()> _adultGateClosedListeners = {};

  void addExtensionStoppedListener(
    void Function(String artifactKey) listener,
  ) => _extensionStoppedListeners.add(listener);
  void removeExtensionStoppedListener(
    void Function(String artifactKey) listener,
  ) => _extensionStoppedListeners.remove(listener);
  void addPlaybackMustStopListener(void Function() listener) =>
      _playbackMustStopListeners.add(listener);
  void removePlaybackMustStopListener(void Function() listener) =>
      _playbackMustStopListeners.remove(listener);
  void addAdultGateClosedListener(void Function() listener) =>
      _adultGateClosedListeners.add(listener);
  void removeAdultGateClosedListener(void Function() listener) =>
      _adultGateClosedListeners.remove(listener);

  void _notifyExtensionStopped(String artifactKey) {
    for (final listener in [..._extensionStoppedListeners]) {
      try {
        listener(artifactKey);
      } catch (_) {}
    }
  }

  void _notifyPlaybackMustStop() {
    for (final listener in [..._playbackMustStopListeners]) {
      try {
        listener();
      } catch (_) {}
    }
  }

  void _notifyAdultGateClosed() {
    for (final listener in [..._adultGateClosedListeners]) {
      try {
        listener();
      } catch (_) {}
    }
  }

  /// Called when the 18+ toggle has been turned back on:
  /// the player restores gated entries it hid when the gate
  /// closed, and listeners rebuild so a queue that was all
  /// gated restores from the snapshot (fix2 LOW).
  void Function()? onAdultGateReopened;

  /// Called when a privacy gate closes over a live sleep
  /// timer without stopping playback itself (incognito
  /// turning on): the timer was armed under the old
  /// context and must not fire into the new one. Wired by
  /// the player; invoked from the injector's incognito
  /// listener. Kids/identity flips arrive through
  /// [onPlaybackMustStop], the 18+ toggle through
  /// [onAdultGateClosed] — both cancel in the player too.
  void Function()? onSleepTimerMustCancel;

  /// Incognito turned on: cancel any armed sleep timer.
  /// Playback itself is untouched (incognito refuses
  /// recording, it does not silence a track the listener
  /// started), and turning incognito off never re-arms.
  void handleIncognitoGateClosed() {
    onSleepTimerMustCancel?.call();
  }

  /// Profile switch / context change: music started under the
  /// old profile never continues under the new one (R59
  /// review HIGH-2). Resolve also refuses a captured profile
  /// that is no longer active, so a missed stop still cannot
  /// resolve the stale queue.
  void handleProfileContextChanged() {
    _notifyPlaybackMustStop();
    _changed();
  }

  /// 18+ toggle off: no age gate (owner 20 Dec); only
  /// unknown-explicit hides pre-identity (privacy fail-closed).
  void handleNsfwGateClosed() {
    if (identityLoaded) {
      _changed();
      return;
    }
    _notifyAdultGateClosed();
    _changed();
  }

  /// Hidden unknown-explicit entries restore once identity loads.
  void handleNsfwGateReopened() {
    if (!identityLoaded) return;
    onAdultGateReopened?.call();
    _changed();
  }

  /// Whether [track] may play/resume for the starting profile:
  /// same profile + extension active, no age gate (owner 20 Dec).
  /// [viewerIdentity] is the ACTUAL viewer at playback start —
  /// the bucket aliases uses-primary/guest/default (R78 LOW).
  bool isTrackPlayable(
    EchoTrack track,
    String? profileId, {
    String? viewerIdentity,
  }) {
    if (profileId == null || profileId != _profileId) return false;
    if (viewerIdentity != null &&
        viewerIdentity != captureContext().viewerIdentity) {
      return false;
    }
    // Unknown explicit fails closed only pre-identity.
    if (track.explicitUnknown && !identityLoaded) {
      return false;
    }
    if (track.fromCatalog && !catalogAvailable) return false;
    // Built-in radio: malformed/cleartext payload never playable.
    if (isBuiltinRadioTrack(track)) {
      return builtinRadioStreamUrl(track) != null;
    }
    // Built-in LibriVox: inline MP3, book id, or offline file.
    if (isBuiltinLibrivoxTrack(track)) {
      final offline = builtinLibrivoxOfflineFile(track);
      if (offline != null) return File(offline).existsSync();
      return builtinLibrivoxStreamUrl(track) != null ||
          builtinLibrivoxBookId(track) != null;
    }
    return _currentlyActive(track.extensionKey, profileId) != null;
  }

  IndexCacheFreshness? repoStatus(String repoKey) {
    final repo = _storedRepo(repoKey);
    if (repo == null) return null;
    return _indexCache?.repoStatus('echo', repo.url);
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

  bool get identityLoaded => _identityLoaded?.call() ?? false;
  bool get isGuest => _isGuest?.call() ?? false;
  bool get incognito => _incognito?.call() ?? false;

  EchoContextSnapshot captureContext() => EchoContextSnapshot(
    viewerIdentity: _viewerIdentity?.call() ?? _profileId,
    sourceProfileId: _profileId,
    identityLoaded: identityLoaded,
    isGuest: isGuest,
    incognito: incognito,
  );

  bool contextStillValid(EchoContextSnapshot captured) =>
      captured.sameAs(captureContext());

  /// Catalog/radio fail closed for guest and unloaded
  /// identity: a guest bucket inherits the primary profile's
  /// source list, so browsing under it would surface another
  /// identity's extensions and consent. Kids may browse —
  /// filtered to proven-clean entities by the mapper.
  bool get catalogAvailable => identityLoaded && !isGuest;

  /// The gate mappers filter by. Unknown-explicit also
  /// fails closed before identity load, so the mapper's
  /// Kids leg is effective-Kids: Kids, or identity not yet
  /// loaded (it may still resolve to a Kids profile).
  EchoCatalogGate get catalogGate => (identityLoaded: identityLoaded);

  /// Gate/context changed under an open catalog surface
  /// (18+ toggle either way, incognito flip): listeners
  /// clear their state; playback stop is handled by
  /// [handleNsfwGateClosed] / profile context separately.
  void handleGateContextChanged() {
    // Identity loading restores unknown-explicit entries the
    // queue hid while it was pending; idempotent when the
    // hidden list is already empty.
    if (identityLoaded) onAdultGateReopened?.call();
    _changed();
  }

  /// Kids/incognito: lyrics never leave the device (R77 fix).
  bool get lyricsBlocked => _lyricsBlocked?.call() ?? false;

  bool get masterEnabled => _masterEnabledFor(_profileId);

  bool _masterEnabledFor(String profileId) {
    final own = _box.get('$_masterKey:$profileId');
    if (own is bool) return own;
    if (profileId == 'default') return _box.get(_masterKey) != false;
    return true;
  }

  String get currentProfileId => _profileId;

  /// Actual viewer identity (`<owner>:<dataProfileId>`), for
  /// binding playback to the viewer who started it — never
  /// the effective bucket alone (see [isTrackPlayable]).
  String get currentViewerIdentity => captureContext().viewerIdentity;

  void _requireOwnList() {
    if (profiles?.isLocked ?? false) throw const SourcesLockedException();
  }

  void _changed() {
    _revision++;
    notifyListeners();
  }

  bool _owns(String repoKey) => _ownsFor(repoKey, _profileId);

  bool _ownsFor(String repoKey, String profileId) =>
      profiles == null ||
      profiles!.isVisible(
        ProfileSources.nsEchoRepo,
        repoKey,
        ProfileId(profileId),
      );

  List<EchoRepo> get repos => [
    for (final repo in _storedRepos())
      if (_owns(repo.key)) repo,
  ];

  List<EchoRepo> get allRepos => _storedRepos();

  List<EchoRepo> _storedRepos() {
    final out = <EchoRepo>[];
    for (final key in _box.keys) {
      if (key is! String || key.startsWith('__')) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      out.add(_repoFromStored(key, raw));
    }
    return stableSorted(
      out,
      ((EchoRepo a, EchoRepo b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))
          .thenBy((r) => r.key)
          .thenBy((r) => r.url),
    );
  }

  EchoRepo _repoFromStored(String key, Map<dynamic, dynamic> raw) {
    final extensions = <EchoExtensionInfo>[];
    final rawExtensions = raw['extensions'];
    if (rawExtensions is List) {
      for (final entry in rawExtensions) {
        if (entry is Map) extensions.add(EchoExtensionInfo.fromJson(entry));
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
    final installed = <String, Map<String, dynamic>>{};
    final rawInstalled = raw['installed'];
    if (rawInstalled is Map) {
      for (final e in rawInstalled.entries) {
        if (e.value is Map) {
          installed['${e.key}'] = Map<String, dynamic>.from(e.value as Map);
        }
      }
    }
    final trusted = <String, List<String>>{};
    final rawTrusted = raw['trustedByProfile'];
    if (rawTrusted is Map) {
      for (final e in rawTrusted.entries) {
        if (e.value is List) {
          trusted['${e.key}'] = [
            for (final id in e.value as List) '$id',
          ];
        }
      }
    }
    return EchoRepo(
      key: key,
      url: '${raw['url'] ?? ''}',
      name: '${raw['name'] ?? ''}',
      extensions: extensions,
      filteredCounts: filtered,
      userEnabled: byProfile[_profileId] ?? const {},
      enabledByProfile: byProfile,
      installed: installed,
      trustedByProfile: trusted,
    );
  }

  Map<String, dynamic> _storedMap(EchoRepo repo) {
    final previous = _box.get(repo.key);
    return {
      'url': repo.url,
      'name': repo.name,
      'extensions': [for (final e in repo.extensions) e.toJson()],
      'filteredCounts': repo.filteredCounts,
      'enabledByProfile': repo.enabledByProfile,
      'trustedByProfile': repo.trustedByProfile,
      'installed':
          previous is Map && previous['installed'] is Map
              ? Map<String, dynamic>.from(previous['installed'] as Map)
              : repo.installed,
    };
  }

  EchoRepo _withSwitches(
    EchoRepo repo,
    Map<String, Map<String, bool>> byProfile, {
    List<EchoExtensionInfo>? extensions,
    Map<String, int>? filteredCounts,
    String? profileId,
    Map<String, List<String>>? trustedByProfile,
  }) => EchoRepo(
    key: repo.key,
    url: repo.url,
    name: repo.name,
    extensions: extensions ?? repo.extensions,
    filteredCounts: filteredCounts ?? repo.filteredCounts,
    userEnabled: byProfile[profileId ?? _profileId] ?? const {},
    enabledByProfile: byProfile,
    installed: repo.installed,
    trustedByProfile: trustedByProfile ?? repo.trustedByProfile,
  );

  Map<String, List<String>> _withoutTrust(
    EchoRepo repo,
    String profileId,
  ) => {
    for (final e in repo.trustedByProfile.entries)
      if (e.key != profileId) e.key: [...e.value],
  };

  /// Records [profileId]'s trust consent for [extensionId]
  /// inside a stored-map write the caller already holds.
  void _addTrust(
    Map<String, dynamic> map,
    String profileId,
    String extensionId,
  ) {
    final raw = map['trustedByProfile'];
    final trusted = <String, List<String>>{
      if (raw is Map)
        for (final e in raw.entries)
          '${e.key}': [
            if (e.value is List)
              for (final id in e.value as List) '$id',
          ],
    };
    final list = trusted.putIfAbsent(profileId, () => []);
    if (!list.contains(extensionId)) list.add(extensionId);
    map['trustedByProfile'] = trusted;
  }

  EchoRepo? _storedRepo(String key) =>
      _storedRepos().where((r) => r.key == key).firstOrNull;

  bool isAdded(String url) {
    final key = echoRepoUrlKey(url);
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
    final dir = segs.length > 1 ? segs.sublist(0, segs.length - 1) : const [];
    return dir.isEmpty ? uri.host : '${uri.host}/${dir.join('/')}';
  }

  Future<EchoRepo?> _claimStored(String key, String profileId) {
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
      // Fresh claim: switches recorded under this profile
      // before it claimed the repo are stripped, never
      // inherited.
      final byProfile = {
        for (final e in stored.enabledByProfile.entries)
          if (e.key != profileId) e.key: {...e.value},
      };
      final stripped = _withSwitches(
        stored,
        byProfile,
        profileId: profileId,
        trustedByProfile: _withoutTrust(stored, profileId),
      );
      await _box.put(key, _storedMap(stripped));
      await profiles?.addOwner(
        ProfileSources.nsEchoRepo,
        key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return stripped;
    });
  }

  Future<EchoRepo> _installFetched(EchoRepo fetched, String profileId) {
    return _recordQueue.run(() async {
      final existing = _storedRepo(fetched.key);
      if (existing == null) {
        await _box.put(fetched.key, _storedMap(fetched));
        await profiles?.addOwner(
          ProfileSources.nsEchoRepo,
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
      final merged = EchoRepo(
        key: fetched.key,
        url: fetched.url,
        name: fetched.name,
        extensions: fetched.extensions,
        filteredCounts: fetched.filteredCounts,
        userEnabled: byProfile[profileId] ?? const {},
        enabledByProfile: byProfile,
        installed: existing.installed,
        trustedByProfile: keepMine
            ? existing.trustedByProfile
            : _withoutTrust(existing, profileId),
      );
      await _box.put(fetched.key, _storedMap(merged));
      await profiles?.addOwner(
        ProfileSources.nsEchoRepo,
        fetched.key,
        alreadyOnDevice: true,
        forProfile: ProfileId(profileId),
      );
      _changed();
      return merged;
    });
  }

  ({List<EchoExtensionInfo> extensions, Map<String, int> filteredCounts})
  _parseIndexText(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const EchoInstallException(EchoInstallErrorKind.notIndex);
    }
    try {
      return parseEchoIndex(decoded);
    } on EchoFormatException {
      throw const EchoInstallException(EchoInstallErrorKind.notIndex);
    }
  }

  /// Adds an index by URL through the one path behind both
  /// the manual field and a suggested-repo tap. Fetches the
  /// index only: no code, nothing switched on. An index with
  /// no music extension is rejected honestly. A repo already
  /// on the device for another profile is claimed without a
  /// fetch.
  Future<EchoRepo> addRepo(String url) => _addRepo(url, _profileId);

  Future<EchoRepo> _addRepo(String url, String profileId) async {
    _requireOwnList();
    final trimmed = url.trim();
    final key = echoRepoUrlKey(trimmed);
    if (_storedRepo(key) != null) {
      final claimed = await _claimStored(key, profileId);
      if (claimed != null) return claimed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const EchoInstallException(EchoInstallErrorKind.enterPublicHttpsUrl);
    }
    final fetched = await _fetchIndexText(
      trimmed,
      validate: (body) {
        final parsed = _parseIndexText(body);
        if (parsed.extensions.isEmpty) {
          throw EchoInstallException(
            EchoInstallErrorKind.noSupportedExtensionsFiltered,
            count: parsed.filteredCounts.values.fold<int>(0, (a, b) => a + b),
          );
        }
        return true;
      },
    );
    final parsed = _parseIndexText(fetched.text);
    if (parsed.extensions.isEmpty) {
      throw const EchoInstallException(EchoInstallErrorKind.noSupportedExtensions);
    }
    final repo = EchoRepo(
      key: key,
      url: trimmed,
      name: _repoNameFor(trimmed),
      extensions: parsed.extensions,
      filteredCounts: parsed.filteredCounts,
      userEnabled: const {},
    );
    return _installFetched(repo, profileId);
  }

  /// Re-fetches the index, keeping switches and installed
  /// records for extensions that survive. A stale body proves
  /// nothing current and leaves the repo untouched. Installed
  /// APKs are never silently replaced: an update is an
  /// explicit reinstall through the DEX gate.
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
          final parsed = _parseIndexText(body);
          if (parsed.extensions.isEmpty) {
            throw const EchoInstallException(EchoInstallErrorKind.noSupportedExtensions);
          }
          return true;
        },
      );
      if (fetched.freshness == IndexCacheFreshness.stale) {
        if (background) return 0;
        throw const EchoInstallException(EchoInstallErrorKind.refreshKeptInstalled);
      }
      final parsed = _parseIndexText(fetched.text);
      if (parsed.extensions.isEmpty) {
        throw const EchoInstallException(EchoInstallErrorKind.noSupportedExtensions);
      }
      final newById = {for (final e in parsed.extensions) e.id: e};
      bool mustStop(EchoExtensionInfo old) {
        final fresh = newById[old.id];
        // Gone, moved, or re-typed (R59 review HIGH-1):
        // playback from this extension stops. A newly
        // adult-flagged label no longer stops it — the age
        // gate is deleted (owner 2026-12-20).
        return fresh == null ||
            fresh.updateUrl != old.updateUrl ||
            fresh.type != old.type;
      }

      var changed = 0;
      for (final old in repo.extensions) {
        if (!repo.isUserEnabled(old)) continue;
        if (mustStop(old)) changed++;
      }
      final refreshed = await _recordQueue.run(() async {
        final fresh = _storedRepo(repoKey);
        if (fresh == null) return false;
        final updated = _withSwitches(
          fresh,
          {
            for (final e in fresh.enabledByProfile.entries)
              e.key: {
                for (final ext in parsed.extensions)
                  if (e.value.containsKey(ext.id))
                    ext.id:
                        (repo.extensions
                                .where((o) => o.id == ext.id)
                                .firstOrNull
                                ?.type !=
                            ext.type)
                        ? false
                        : e.value[ext.id]!,
              },
          },
          extensions: parsed.extensions,
          filteredCounts: parsed.filteredCounts,
        );
        await _box.put(repoKey, _storedMap(updated));
        return true;
      });
      if (refreshed) {
        for (final old in repo.extensions) {
          if (!repo.isUserEnabled(old)) continue;
          if (mustStop(old)) {
            _loadedArtifacts.remove(repo.artifactKey(old));
            _notifyExtensionStopped(repo.artifactKey(old));
          }
        }
        _changed();
      }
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
            ?.recordedOwners(ProfileSources.nsEchoRepo, repoKey)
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
          ProfileSources.nsEchoRepo,
          repoKey,
          forProfile: ProfileId(profileId),
        );
    List<Map<String, dynamic>> toUninstall = const [];
    await _recordQueue.run(() async {
      final fresh = _storedRepo(repoKey);
      if (fresh == null) return;
      final otherOwners =
          p
              ?.recordedOwners(ProfileSources.nsEchoRepo, repoKey)
              .where((owner) => owner != profileId) ??
          const <String>[];
      if (lastOwner && otherOwners.isEmpty) {
        toUninstall = [
          for (final e in fresh.installed.entries)
            {'artifactKey': echoArtifactKey(fresh.tag, e.key), ...e.value},
        ];
        await _box.delete(repoKey);
        return;
      }
      final byProfile = {
        for (final e in fresh.enabledByProfile.entries)
          if (e.key != profileId) e.key: {...e.value},
      };
      await _box.put(
        repoKey,
        _storedMap(
          _withSwitches(
            fresh,
            byProfile,
            profileId: profileId,
            trustedByProfile: _withoutTrust(fresh, profileId),
          ),
        ),
      );
    });
    if (toUninstall.isEmpty) {
      // Another profile still owns the repo, so nothing is
      // uninstalled — but this profile removed it, so its
      // playback stops now.
      for (final ext in repo.extensions) {
        _notifyExtensionStopped(repo.artifactKey(ext));
      }
    }
    for (final record in toUninstall) {
      final artifactKey = '${record['artifactKey']}';
      _loadedArtifacts.remove(artifactKey);
      _notifyExtensionStopped(artifactKey);
      await _service.uninstall(artifactKey, record['path'] as String?);
    }
    _changed();
  }

  /// A deleted profile's switches, trust consent and master
  /// flag are forgotten, so a later profile reusing the id
  /// inherits nothing (HIGH-2 class). Playback stops first.
  Future<void> forgetProfile(String profileId) async {
    _notifyPlaybackMustStop();
    await _recordQueue.run(() async {
      for (final repo in _storedRepos()) {
        final byProfile = {
          for (final e in repo.enabledByProfile.entries)
            if (e.key != profileId) e.key: {...e.value},
        };
        await _box.put(
          repo.key,
          _storedMap(
            _withSwitches(
              repo,
              byProfile,
              trustedByProfile: _withoutTrust(repo, profileId),
            ),
          ),
        );
      }
      await _box.delete('$_masterKey:$profileId');
    });
    _changed();
  }

  Future<void> setMasterEnabled(bool enabled) async {
    _requireOwnList();
    final profileId = _profileId;
    await _recordQueue.run(() => _box.put('$_masterKey:$profileId', enabled));
    if (!enabled) {
      for (final repo in _storedRepos()) {
        if (!_ownsFor(repo.key, profileId)) continue;
        for (final ext in repo.extensions) {
          _notifyExtensionStopped(repo.artifactKey(ext));
        }
      }
    }
    _changed();
  }

  /// Switches one extension on or off for the active profile.
  /// Switching on installs its APK now through the DEX gate
  /// ([confirm] shows the trust dialog), so a broken or
  /// untrusted extension is reported here instead of at play
  /// time. Adult-flagged extensions switch on like any
  /// other — no age gate (owner 2026-12-20).
  Future<void> setExtensionEnabled(
    String repoKey,
    String extensionId,
    bool enabled, {
    DexTrustConfirm? confirm,
  }) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    final ext = repo?.extensions
        .where((e) => e.id == extensionId)
        .firstOrNull;
    if (repo == null || ext == null) return;
    final profileId = _profileId;
    await _setEnabledForProfile(
      repo,
      ext,
      profileId,
      enabled,
      confirm,
      guardProfileId: profileId,
    );
    _changed();
  }

  Future<void> _setEnabledForProfile(
    EchoRepo repo,
    EchoExtensionInfo ext,
    String profileId,
    bool enabled,
    DexTrustConfirm? confirm, {
    required String guardProfileId,
  }) => _switchQueue.run(
    () => _setEnabledLocked(
      repo,
      ext,
      profileId,
      enabled,
      confirm,
      guardProfileId: guardProfileId,
    ),
  );

  Future<void> _setEnabledLocked(
    EchoRepo repo,
    EchoExtensionInfo ext,
    String profileId,
    bool enabled,
    DexTrustConfirm? confirm, {
    required String guardProfileId,
  }) async {
    final freshRepo = _storedRepo(repo.key);
    final freshExt = freshRepo?.extensions
        .where((e) => e.id == ext.id)
        .firstOrNull;
    if (freshRepo == null || freshExt == null) {
      if (enabled) {
        throw EchoInstallException(
          freshRepo == null
              ? EchoInstallErrorKind.repositoryRemoved
              : EchoInstallErrorKind.extensionNotInRepository,
        );
      }
      return;
    }
    String? installedStamp;
    if (enabled) {
      // Inside the queue, before any dialog or load: the
      // profile that asked must still be active and its
      // gates still open (R59 re-review class).
      _requireLoadableForCaptured(
        freshExt,
        targetProfileId: profileId,
        guardProfileId: guardProfileId,
      );
      if (freshRepo.isInstalled(freshExt) &&
          !freshRepo.isTrustedFor(profileId, freshExt)) {
        // Already on the device under another profile's TOFU:
        // this profile consents explicitly or stays off
        // (R59 review HIGH-2). Restore passes no confirm
        // callback, so it fails honestly here too.
        await _service.confirmInstalledTrust(
          artifactKey: freshRepo.artifactKey(freshExt),
          displayName: freshExt.name,
          confirm: _guardedConfirm(
            confirm,
            freshExt,
            targetProfileId: profileId,
            guardProfileId: guardProfileId,
          ),
        );
      }
      if (!freshRepo.isInstalled(freshExt)) {
        final record = await _service.install(
          repoTag: freshRepo.tag,
          extension: freshExt,
          confirm: _guardedConfirm(
            confirm,
            freshExt,
            targetProfileId: profileId,
            guardProfileId: guardProfileId,
          ),
        );
        await _recordQueue.run(() async {
          final current = _storedRepo(repo.key);
          if (current == null) {
            throw const EchoInstallException(EchoInstallErrorKind.repositoryRemoved);
          }
          final map = _storedMap(current);
          final installed = Map<String, dynamic>.from(
            map['installed'] as Map? ?? const {},
          );
          installed[freshExt.id] = record;
          map['installed'] = installed;
          await _box.put(repo.key, map);
        });
        installedStamp = _recordStamp(record);
      }
      // Recheck after every await (queue, dialog, download):
      // a profile switch or a gate closing meanwhile cancels
      // honestly — no switch written, no trust recorded for
      // anyone, and the artifact is not marked loaded, so a
      // later use re-verifies through the mirror check.
      _requireLoadableForCaptured(
        freshExt,
        targetProfileId: profileId,
        guardProfileId: guardProfileId,
      );
      if (installedStamp != null) {
        _loadedArtifacts[freshRepo.artifactKey(freshExt)] =
            installedStamp;
      }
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
      final map = _storedMap(
        _withSwitches(current, byProfile, profileId: profileId),
      );
      if (enabled) _addTrust(map, profileId, ext.id);
      await _box.put(repo.key, map);
      return true;
    });
    if (!written) {
      if (enabled) {
        throw const EchoInstallException(EchoInstallErrorKind.repositoryRemoved);
      }
      return;
    }
    if (!enabled) {
      _notifyExtensionStopped(freshRepo.artifactKey(freshExt));
    }
  }

  /// The gates every code-loading path honours (enable,
  /// update, quarantine accept): Android DEX only and the
  /// master switch on for the active profile. Adult-flagged
  /// extensions load like any other — no age gate (owner
  /// 2026-12-20; was R59 review MEDIUM-3).
  void _requireLoadable(EchoExtensionInfo ext, {String? profileId}) {
    if (!androidSupported) {
      throw const EchoInstallException(EchoInstallErrorKind.needAndroid);
    }
    if (!_masterEnabledFor(profileId ?? _profileId)) {
      throw const EchoInstallException(EchoInstallErrorKind.switchedOff);
    }
  }

  /// [_requireLoadable] plus the captured-profile guard
  /// every code-loading / trust-recording path rechecks
  /// inside the switch queue, after its confirm dialog, and
  /// before recording trust (R59 re-review): the profile
  /// that asked must still be the active one, so trust can
  /// never land on a profile that switched in meanwhile and
  /// never consented, and code never loads under a
  /// switched-in profile. [guardProfileId] initiated the
  /// action (for restore: the restoring profile, while the
  /// switch/trust may target another claimed profile);
  /// [targetProfileId] owns the master switch and receives
  /// any trust.
  void _requireLoadableForCaptured(
    EchoExtensionInfo ext, {
    required String targetProfileId,
    required String guardProfileId,
  }) {
    if (guardProfileId != _profileId) {
      throw const EchoInstallException(EchoInstallErrorKind.profileChangedCancelled);
    }
    _requireLoadable(ext, profileId: targetProfileId);
  }

  bool _loadableForCaptured(
    EchoExtensionInfo ext, {
    required String targetProfileId,
    required String guardProfileId,
  }) {
    try {
      _requireLoadableForCaptured(
        ext,
        targetProfileId: targetProfileId,
        guardProfileId: guardProfileId,
      );
      return true;
    } on EchoInstallException {
      return false;
    }
  }

  /// Wraps a trust-dialog callback so consent given while
  /// the profile or a gate changed underneath the dialog
  /// counts as a refusal: the install pipeline then aborts
  /// before swapping or loading any code.
  DexTrustConfirm? _guardedConfirm(
    DexTrustConfirm? confirm,
    EchoExtensionInfo ext, {
    required String targetProfileId,
    required String guardProfileId,
  }) {
    if (confirm == null) return null;
    return (challenge) async {
      if (!await confirm(challenge)) return false;
      return _loadableForCaptured(
        ext,
        targetProfileId: targetProfileId,
        guardProfileId: guardProfileId,
      );
    };
  }

  /// Explicit update: reinstalls through the DEX gate, where
  /// a changed hash needs confirmation. Never called in the
  /// background.
  Future<void> updateExtension(
    String repoKey,
    String extensionId, {
    DexTrustConfirm? confirm,
  }) async {
    _requireOwnList();
    final repo = repos.where((r) => r.key == repoKey).firstOrNull;
    final ext = repo?.extensions
        .where((e) => e.id == extensionId)
        .firstOrNull;
    if (repo == null || ext == null) return;
    // Capture the asking profile at the door: consent and
    // trust belong to it alone, never to whoever is active
    // when the (dialog + download) update finishes.
    final profileId = _profileId;
    _requireLoadable(ext, profileId: profileId);
    if (!repo.isInstalled(ext)) {
      throw const EchoInstallException(EchoInstallErrorKind.notInstalledEnableFirst);
    }
    await _switchQueue.run(() async {
      final freshRepo = _storedRepo(repoKey);
      final freshExt = freshRepo?.extensions
          .where((e) => e.id == extensionId)
          .firstOrNull;
      if (freshRepo == null || freshExt == null) {
        throw const EchoInstallException(EchoInstallErrorKind.extensionNotInRepository);
      }
      _requireLoadableForCaptured(
        freshExt,
        targetProfileId: profileId,
        guardProfileId: profileId,
      );
      if (!freshRepo.isTrustedFor(profileId, freshExt)) {
        await _service.confirmInstalledTrust(
          artifactKey: freshRepo.artifactKey(freshExt),
          displayName: freshExt.name,
          confirm: _guardedConfirm(
            confirm,
            freshExt,
            targetProfileId: profileId,
            guardProfileId: profileId,
          ),
        );
      }
      // Replacing the DEX under a playing track would keep
      // old code running; stop first (stop means stop).
      _notifyExtensionStopped(freshRepo.artifactKey(freshExt));
      final record = await _service.install(
        repoTag: freshRepo.tag,
        extension: freshExt,
        confirm: _guardedConfirm(
          confirm,
          freshExt,
          targetProfileId: profileId,
          guardProfileId: profileId,
        ),
      );
      // The file+pin already swapped, so the installed
      // record is written either way; trust is recorded
      // only for the captured profile and only if it is
      // still active with gates open.
      final stillLoadable = _loadableForCaptured(
        freshExt,
        targetProfileId: profileId,
        guardProfileId: profileId,
      );
      await _recordQueue.run(() async {
        final current = _storedRepo(repoKey);
        if (current == null) return;
        final map = _storedMap(current);
        final installed = Map<String, dynamic>.from(
          map['installed'] as Map? ?? const {},
        );
        installed[freshExt.id] = record;
        map['installed'] = installed;
        if (stillLoadable) _addTrust(map, profileId, freshExt.id);
        await _box.put(repoKey, map);
      });
      if (!stillLoadable) {
        throw const EchoInstallException(EchoInstallErrorKind.profileChangedTrustNotRecorded);
      }
      _loadedArtifacts[freshRepo.artifactKey(freshExt)] =
          _recordStamp(record);
    });
    _changed();
  }

  /// Accepts a quarantined Echo APK after the trust dialog.
  /// Only an extension still listed by an owned repo can be
  /// accepted — an orphan file has no index entry to enable
  /// it from, so it stays quarantined and unloaded.
  Future<void> acceptQuarantined(DexQuarantineEntry entry) async {
    _requireOwnList();
    final rest = entry.identity.startsWith('echo:')
        ? entry.identity.substring('echo:'.length)
        : '';
    final colon = rest.indexOf(':');
    if (colon <= 0) {
      throw const EchoInstallException(EchoInstallErrorKind.cannotBeVerified);
    }
    final tag = rest.substring(0, colon);
    final extId = rest.substring(colon + 1);
    EchoRepo? repo;
    EchoExtensionInfo? ext;
    for (final candidate in repos) {
      if (candidate.tag != tag) continue;
      for (final e in candidate.extensions) {
        if (e.id == extId) {
          repo = candidate;
          ext = e;
        }
      }
    }
    if (repo == null || ext == null) {
      throw const EchoInstallException(EchoInstallErrorKind.notInAnyRepository);
    }
    // Accept loads and initialises code, so it honours the
    // same NSFW/Android/master gates as enable (R59 review
    // MEDIUM-3); the quarantine entry survives a refusal.
    // Capture the asking profile at the door and recheck
    // inside the queue: an accept queued behind another
    // action must not load code or record trust after a
    // profile switch / gate closing (R59 re-review).
    final profileId = _profileId;
    _requireLoadable(ext, profileId: profileId);
    final acceptedRepo = repo;
    await _switchQueue.run(() async {
      final freshRepo = _storedRepo(acceptedRepo.key);
      final freshExt = freshRepo?.extensions
          .where((e) => e.id == extId)
          .firstOrNull;
      if (freshRepo == null ||
          freshExt == null ||
          !_ownsFor(freshRepo.key, profileId)) {
        throw const EchoInstallException(EchoInstallErrorKind.notInAnyRepository);
      }
      _requireLoadableForCaptured(
        freshExt,
        targetProfileId: profileId,
        guardProfileId: profileId,
      );
      final artifactKey = freshRepo.artifactKey(freshExt);
      final record = await _service.acceptQuarantined(
        entry,
        artifactKey: artifactKey,
        expectedId: freshExt.id,
        expectedType: freshExt.type,
      );
      final stillLoadable = _loadableForCaptured(
        freshExt,
        targetProfileId: profileId,
        guardProfileId: profileId,
      );
      await _recordQueue.run(() async {
        final current = _storedRepo(acceptedRepo.key);
        if (current == null) return;
        final map = _storedMap(current);
        final installed = Map<String, dynamic>.from(
          map['installed'] as Map? ?? const {},
        );
        installed[freshExt.id] = record;
        map['installed'] = installed;
        if (stillLoadable) _addTrust(map, profileId, freshExt.id);
        await _box.put(acceptedRepo.key, map);
      });
      if (!stillLoadable) {
        throw const EchoInstallException(EchoInstallErrorKind.profileChangedTrustNotRecorded);
      }
      _loadedArtifacts[artifactKey] = _recordStamp(record);
    });
    _changed();
  }

  /// Extensions that may run right now: master on, repo
  /// visible, user switched on, installed, and DEX exists
  /// on this platform. Adult-flagged included — no age gate.
  List<({EchoRepo repo, EchoExtensionInfo extension})>
  get activeExtensions => _activeOfType('music');

  /// Lyrics extensions that may run right now (ronde 77),
  /// same gates as music.
  List<({EchoRepo repo, EchoExtensionInfo extension})>
  get activeLyricsExtensions => _activeOfType('lyrics');

  List<({EchoRepo repo, EchoExtensionInfo extension})> _activeOfType(
    String type,
  ) {
    if (!masterEnabled || !androidSupported) return const [];
    return [
      for (final repo in repos)
        for (final ext in repo.extensions)
          if (ext.type == type &&
              repo.isUserEnabled(ext) &&
              repo.isInstalled(ext))
            (repo: repo, extension: ext),
    ];
  }

  ({EchoRepo repo, EchoExtensionInfo extension})? _currentlyActive(
    String artifactKey,
    String profileId, {
    String? type,
  }) {
    if (!androidSupported) return null;
    if (!_masterEnabledFor(profileId)) return null;
    for (final repo in _storedRepos()) {
      if (!_ownsFor(repo.key, profileId)) continue;
      for (final ext in repo.extensions) {
        if ((type == null || ext.type == type) &&
            repo.artifactKey(ext) == artifactKey &&
            repo.enabledByProfile[profileId]?[ext.id] == true &&
            repo.isInstalled(ext)) {
          return (repo: repo, extension: ext);
        }
      }
    }
    return null;
  }

  /// Identity of one installed record version: the file
  /// plus the version/code recorded for it. Two records
  /// with the same stamp are the same loaded artifact; a
  /// different stamp is a different version, however it
  /// landed.
  String _recordStamp(Map<dynamic, dynamic>? record) =>
      '${record?['path']}|${record?['version']}|${record?['code']}';

  Future<void> _ensureLoaded(EchoRepo repo, EchoExtensionInfo ext) async {
    final artifactKey = repo.artifactKey(ext);
    final record = repo.installed[ext.id];
    if (record != null &&
        _loadedArtifacts[artifactKey] == _recordStamp(record)) {
      return;
    }
    final path = record?['path'] as String?;
    if (path == null || path.isEmpty) {
      throw const EchoInstallException(EchoInstallErrorKind.notInstalled);
    }
    final capabilities = await _service.loadInstalled(
      artifactKey,
      path,
      ext.id,
      type: ext.type,
    );
    if (capabilities == null) {
      throw const EchoInstallException(EchoInstallErrorKind.couldNotBeLoaded);
    }
    // Stamp the version that was loaded, not whatever the
    // record says now: if an update replaced the record
    // during the load, the next ensure sees a stamp
    // mismatch and loads (and learns capabilities from)
    // the new version instead of trusting this mark.
    _loadedArtifacts[artifactKey] = _recordStamp(record);
    // Learn capabilities for records installed before they
    // were recorded, so browse/radio buttons can be honest
    // without another load. Best-effort device state only.
    // The merge reads the CURRENT record inside the record
    // queue and writes back only the capability keys onto
    // it: a record updated concurrently (update, reinstall)
    // is never clobbered by a stale copy read outside the
    // queue (R78 review).
    await _recordQueue.run(() async {
      final current = _storedRepo(repo.key);
      final currentRecord = current?.installed[ext.id];
      if (current == null || currentRecord == null) return;
      // Capabilities were learned from the version that was
      // loaded above. If the record was replaced meanwhile
      // (update / reinstall landed a different version),
      // the old version's capabilities must not be overlaid
      // onto the new version's record (R78 review LOW).
      bool sameVersion(Map<dynamic, dynamic> r) =>
          _recordStamp(r) == _recordStamp(record);
      if (!sameVersion(currentRecord)) return;
      final updated = Map<String, dynamic>.from(currentRecord);
      var dirty = false;
      for (final key in const [
        'hasHomeFeed',
        'hasRadio',
        'hasAlbum',
        'hasArtist',
        'hasPlaylist',
        'hasLyrics',
      ]) {
        if (capabilities[key] is bool &&
            updated[key] != capabilities[key]) {
          updated[key] = capabilities[key];
          dirty = true;
        }
      }
      if (!dirty) return;
      final map = _storedMap(current);
      final installed = Map<String, dynamic>.from(
        map['installed'] as Map? ?? const {},
      );
      if (!installed.containsKey(ext.id)) return;
      // Re-read the installed entry from the stored map so
      // fields written after `current` was decoded survive;
      // only the capability keys are overlaid.
      final storedRecord = installed[ext.id];
      if (storedRecord is Map && !sameVersion(storedRecord)) {
        return;
      }
      final merged = storedRecord is Map
          ? Map<String, dynamic>.from(storedRecord)
          : updated;
      for (final key in const [
        'hasHomeFeed',
        'hasRadio',
        'hasAlbum',
        'hasArtist',
        'hasPlaylist',
        'hasLyrics',
      ]) {
        if (capabilities[key] is bool) merged[key] = capabilities[key];
      }
      installed[ext.id] = merged;
      map['installed'] = installed;
      await _box.put(repo.key, map);
      _changed();
    });
  }

  /// Searches every active extension; one extension failing
  /// never sinks the others. Results keep extension order.
  /// Generation-guarded (a newer search supersedes this
  /// one) and captured under a context snapshot: a profile,
  /// identity, Kids/guest, incognito or 18+ change
  /// mid-search discards the whole result instead of
  /// surfacing it under the new context (R78 review).
  Future<List<EchoTrack>> search(String query) async {
    final captured = captureContext();
    final generation = ++_searchGeneration;
    bool stillCurrent() =>
        generation == _searchGeneration && contextStillValid(captured);
    final out = <EchoTrack>[];
    for (final active in activeExtensions) {
      final artifactKey = active.repo.artifactKey(active.extension);
      // A context switch mid-search must not load the next
      // extension's code under the new context.
      if (!stillCurrent()) return const [];
      if (_currentlyActive(artifactKey, captured.sourceProfileId, type: 'music') == null) {
        continue;
      }
      try {
        await _ensureLoaded(active.repo, active.extension);
        if (!stillCurrent()) return const [];
        if (_currentlyActive(artifactKey, captured.sourceProfileId, type: 'music') == null) {
          continue;
        }
        final found = await _service.search(artifactKey, query);
        // The context may have changed while the extension
        // answered: results for a stale context, or from an
        // extension that is no longer active, are dropped
        // instead of surfacing under the new context.
        if (!stillCurrent()) return const [];
        if (_currentlyActive(artifactKey, captured.sourceProfileId, type: 'music') == null) {
          continue;
        }
        // Explicit / adult-signalled tracks are shown (no
        // age gate); unknown-explicit waits for identity
        // (catalogGate).
        out.addAll(found.where((t) => echoTrackAllowed(t, catalogGate)));
      } catch (_) {
        // Isolated per extension: a broken extension yields
        // no tracks, the rest still answer.
        continue;
      }
    }
    return stillCurrent() ? out : const [];
  }

  /// Resolves a track only while its extension is still
  /// active for the profile that started playback AND that
  /// profile is still the active one, so a stale queue
  /// cannot keep resolving after disable, master-off or a
  /// profile switch (R59 review HIGH-2). Explicit and
  /// adult-signal tracks resolve like any other (no age
  /// gate); unknown-explicit waits for identity.
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
  }) async {
    final captured = profileId ?? _profileId;
    void requirePlayable() {
      if (viewerIdentity != null &&
          viewerIdentity != captureContext().viewerIdentity) {
        throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
      }
      if (captured != _profileId) {
        throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
      }
      if (track.explicitUnknown && !identityLoaded) {
        throw const EchoInstallException(EchoInstallErrorKind.trackBeforeProfile);
      }
      if (track.fromCatalog && !catalogAvailable) {
        throw const EchoInstallException(EchoInstallErrorKind.catalogNotAvailable);
      }
    }

    requirePlayable();
    // Built-in radio resolves to its direct https stream;
    // no extension code loads for it.
    if (isBuiltinRadioTrack(track)) {
      final url = builtinRadioStreamUrl(track);
      if (url == null) {
        throw const EchoInstallException(EchoInstallErrorKind.stationNoStream);
      }
      return [EchoStream(url: url, isLive: true)];
    }
    // Built-in LibriVox resolves to its direct https chapter
    // MP3; a book id without an inline chapter fetches the
    // chapter list and opens the first chapter. No
    // extension code loads for it.
    if (isBuiltinLibrivoxTrack(track)) {
      // Downloaded chapter: open the local file, no network.
      final offline = builtinLibrivoxOfflineFile(track);
      if (offline != null) {
        if (!File(offline).existsSync()) {
          throw const EchoInstallException(EchoInstallErrorKind.chapterFileMissing);
        }
        return [EchoStream(url: Uri.file(offline).toString())];
      }
      var url = builtinLibrivoxStreamUrl(track);
      if (url == null) {
        final bookId = builtinLibrivoxBookId(track);
        if (bookId != null) {
          final sections = await fetchBuiltinLibrivoxSections(bookId);
          if (sections.isNotEmpty) {
            url = builtinLibrivoxStreamUrl(sections.first);
          }
        }
      }
      if (url == null) {
        throw const EchoInstallException(EchoInstallErrorKind.audiobookNoChapter);
      }
      return [EchoStream(url: url)];
    }
    final active = _currentlyActive(track.extensionKey, captured);
    if (active == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    await _ensureLoaded(active.repo, active.extension);
    requirePlayable();
    if (_currentlyActive(track.extensionKey, captured) == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    final streams = await _service.resolveStreams(track);
    // The gate may have closed while the extension resolved:
    // re-check before the player is handed anything to open.
    requirePlayable();
    if (_currentlyActive(track.extensionKey, captured) == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    return streams;
  }

  // ---- catalog + radio (pilihan 18) ----

  /// Active extensions that may offer a catalog: capability
  /// known-true or not yet learned, never known-false.
  /// Empty while the catalog gate is shut (guest / identity
  /// not loaded). Listing never loads extension code.
  List<({EchoRepo repo, EchoExtensionInfo extension})>
  get catalogExtensions {
    if (!catalogAvailable) return const [];
    return [
      for (final active in activeExtensions)
        if (active.repo.capability(active.extension, 'hasHomeFeed') !=
            false)
          active,
    ];
  }

  // Memoised per revision: track rows ask this on every
  // build, and the uncached answer decodes every stored
  // repo. Any manager change bumps the revision and the
  // memo is rebuilt lazily.
  final Map<String, bool> _radioSupportMemo = {};
  int _radioSupportMemoRevision = -1;

  bool radioSupportedFor(String artifactKey) {
    if (_radioSupportMemoRevision != _revision) {
      _radioSupportMemo.clear();
      _radioSupportMemoRevision = _revision;
      for (final active in activeExtensions) {
        _radioSupportMemo[active.repo.artifactKey(active.extension)] =
            active.repo.capability(active.extension, 'hasRadio') !=
            false;
      }
    }
    return _radioSupportMemo[artifactKey] ?? false;
  }

  void _requireCatalogContext(EchoContextSnapshot captured) {
    if (!contextStillValid(captured) || !catalogAvailable) {
      throw const EchoInstallException(EchoInstallErrorKind.catalogNotAvailable);
    }
  }

  /// First page of one extension's home feed. Only ever
  /// called from an explicit tap on that extension — opening
  /// the Echo screen loads no catalog and no extension code.
  /// Null means the extension has no home feed.
  Future<EchoCatalogFeed?> homeFeed(String artifactKey) async {
    final captured = captureContext();
    _requireCatalogContext(captured);
    final active = _currentlyActive(artifactKey, captured.sourceProfileId);
    if (active == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    await _ensureLoaded(active.repo, active.extension);
    _requireCatalogContext(captured);
    if (_currentlyActive(artifactKey, captured.sourceProfileId) == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    final raw = await _service.homeFeed(artifactKey);
    _requireCatalogContext(captured);
    if (_currentlyActive(artifactKey, captured.sourceProfileId) == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    if (raw == null) return null;
    final shelves = raw is Map
        ? mapEchoCatalogShelves(
            raw['shelves'],
            extensionKey: artifactKey,
            gate: catalogGate,
          )
        : const <EchoCatalogShelf>[];
    return EchoCatalogFeed(extensionKey: artifactKey, shelves: shelves);
  }

  /// Opens an album/artist/playlist/radio entity in its
  /// owning extension. Unknown-explicit kinds fail closed
  /// for Kids before any extension code runs.
  Future<EchoCatalogDetail> catalogDetail(EchoCatalogEntity entity) async {
    final captured = captureContext();
    _requireCatalogContext(captured);
    if (!entity.allowedUnder(catalogGate)) {
      throw const EchoInstallException(EchoInstallErrorKind.notAvailableForProfile);
    }
    final active = _currentlyActive(
      entity.extensionKey,
      captured.sourceProfileId,
    );
    if (active == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    await _ensureLoaded(active.repo, active.extension);
    _requireCatalogContext(captured);
    if (_currentlyActive(entity.extensionKey, captured.sourceProfileId) ==
        null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    final raw = await _service.catalogDetail(entity);
    _requireCatalogContext(captured);
    if (_currentlyActive(entity.extensionKey, captured.sourceProfileId) ==
        null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    final detail = mapEchoCatalogDetail(
      raw,
      requested: entity,
      gate: catalogGate,
    );
    if (detail == null) {
      throw const EchoInstallException(EchoInstallErrorKind.couldNotBeOpened);
    }
    return detail;
  }

  /// Radio from a seed the user tapped. Radio itself is
  /// unknown-explicit, so Kids fail closed before any
  /// extension code runs; an explicit seed propagates
  /// explicit to the radio and every track under it. The
  /// seed is never taken from history — incognito or not,
  /// nothing about listening is recorded here.
  Future<EchoCatalogDetail> radio(EchoCatalogEntity seed) async {
    final captured = captureContext();
    _requireCatalogContext(captured);
    if (!seed.allowedUnder(catalogGate)) {
      throw const EchoInstallException(EchoInstallErrorKind.radioNotAvailable);
    }
    final active = _currentlyActive(seed.extensionKey, captured.sourceProfileId);
    if (active == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    await _ensureLoaded(active.repo, active.extension);
    _requireCatalogContext(captured);
    if (_currentlyActive(seed.extensionKey, captured.sourceProfileId) == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    final raw = await _service.radio(seed);
    _requireCatalogContext(captured);
    if (_currentlyActive(seed.extensionKey, captured.sourceProfileId) == null) {
      throw const EchoInstallException(EchoInstallErrorKind.noLongerActive);
    }
    final detail = mapEchoCatalogDetail(
      raw,
      requested: seed,
      gate: catalogGate,
      radioSeed: true,
    );
    if (detail == null) {
      throw const EchoInstallException(EchoInstallErrorKind.radioCouldNotStart);
    }
    return detail;
  }

  /// Synchronised lyrics for [track] from the first active
  /// lyrics extension that answers (ronde 77). Explicit
  /// tracks fetch lyrics like any other (no age gate);
  /// lyricsBlocked (incognito) still never sends a track
  /// out, and a profile switch mid-fetch discards the
  /// result. Called only on explicit user tap.
  Future<EchoLyrics?> lyricsFor(EchoTrack track) async {
    final profileId = _profileId;
    if (lyricsBlocked) return null;
    for (final active in activeLyricsExtensions) {
      if (profileId != _profileId) return null;
      final artifactKey = active.repo.artifactKey(active.extension);
      if (_currentlyActive(artifactKey, profileId, type: 'lyrics') == null) continue;
      try {
        await _ensureLoaded(active.repo, active.extension);
        if (profileId != _profileId || lyricsBlocked) return null;
        if (_currentlyActive(artifactKey, profileId, type: 'lyrics') == null) return null;
            final lyrics = await _service.lyrics(artifactKey, track);
        if (profileId != _profileId || lyricsBlocked) return null;
            if (_currentlyActive(artifactKey, profileId, type: 'lyrics') == null) return null;
        if (lyrics != null && !lyrics.isEmpty) return lyrics;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  // ---- bounded fetch (index) ----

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
      throw const EchoInstallException(EchoInstallErrorKind.onlyPublicHttps);
    }
    try {
      final result = await cache.getOrFetch(
        ecosystem: 'echo',
        url: uri,
        ttl: IndexCacheTtl.dexIndex,
        force: force,
        fetcher: _indexFetcher,
        maxBodyBytes: maxIndexBytes,
        validate: (bytes) =>
            validate(utf8.decode(bytes, allowMalformed: true)),
      );
      cache.recordRepoStatus('echo', url, result.freshness);
      return (
        text: utf8.decode(result.bytes, allowMalformed: true),
        freshness: result.freshness,
      );
    } on EchoInstallException {
      rethrow;
    } on IndexCacheException catch (e) {
      final status = e.status;
      if (status != null && status != 429) {
        throw EchoInstallException(
          EchoInstallErrorKind.hostHttp,
          status: status,
        );
      }
      throw EchoInstallException(switch (status) {
        429 => EchoInstallErrorKind.rateLimited,
        null when e.message.contains('timed out') =>
          EchoInstallErrorKind.requestTimedOut,
        null when e.message.contains('too large') =>
          EchoInstallErrorKind.fileTooLarge,
        _ => EchoInstallErrorKind.requestFailed,
      });
    } catch (_) {
      throw const EchoInstallException(EchoInstallErrorKind.requestFailed);
    }
  }

  Future<String> _fetchBoundedText(String url, int maxBytes) async {
    final deadline = DateTime.now().add(_fetchTimeout);
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const EchoInstallException(EchoInstallErrorKind.onlyPublicHttps);
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const EchoInstallException(EchoInstallErrorKind.requestTimedOut);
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
                extra: const {'hutatsu.echoExtension': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException('echo fetch');
              },
            );
      } on TimeoutException {
        throw const EchoInstallException(EchoInstallErrorKind.requestTimedOut);
      } catch (_) {
        throw const EchoInstallException(EchoInstallErrorKind.requestFailed);
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || hop >= 3) {
          throw const EchoInstallException(EchoInstallErrorKind.tooManyRedirects);
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status == 429) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw const EchoInstallException(EchoInstallErrorKind.rateLimited);
      }
      if (status != 200) {
        cancel.cancel();
        await cancelStream(response.data?.stream);
        throw EchoInstallException(EchoInstallErrorKind.hostHttp, status: status);
      }
      try {
        final bytes = await readStreamBounded(
          response.data!.stream,
          maxBytes: maxBytes,
          deadline: deadline,
          onAbandon: cancel.cancel,
        );
        return utf8.decode(bytes, allowMalformed: true);
      } on BoundedStreamException catch (e) {
        throw EchoInstallException(
          e.failure == BoundedStreamFailure.tooLarge
              ? EchoInstallErrorKind.fileTooLarge
              : EchoInstallErrorKind.requestTimedOut,
        );
      }
    }
  }

  // ---- backup ----

  /// Backup entries: `{url, enabledExtensions,
  /// enabledByProfile}`. APKs, pins and installed records
  /// never enter a backup — restore re-downloads through the
  /// DEX gate, where a first install needs explicit TOFU
  /// confirmation and therefore fails honestly in the
  /// background restore, reported per extension.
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
        failures.add('Echo repository: $url');
      }
    }
    return failures;
  }

  Future<void> _restoreEnable(
    EchoRepo repo,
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
                    .recordedOwners(ProfileSources.nsEchoRepo, repo.key)
                    .contains(profileId)));
    if (!mayEnable) {
      failures.add(
        'Echo extension: $extensionId '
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
        failures.add('Echo extension: $extensionId');
        return;
      }
      // No confirm callback on restore: a not-yet-pinned
      // extension fails TOFU honestly instead of being
      // trusted silently from a backup file.
      await _setEnabledForProfile(
        stored,
        ext,
        profileId,
        true,
        null,
        guardProfileId: restoringProfileId,
      );
    } catch (_) {
      failures.add('Echo extension: $extensionId');
    }
  }
}
