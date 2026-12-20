import '../profiles/profile_scope.dart';
import '../profiles/profile_sources.dart';
import 'dart:async';
import 'dart:io';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';

import 'package:dio/dio.dart';

import '../cache/index_cache.dart';
import '../dexgate/dex_install.dart';
import '../time/clock.dart';
import '../dexgate/dex_trust.dart';
import '../di/injector.dart';
import '../platform/platform_info.dart';
import 'base_provider.dart';
import 'cf_solve_needed.dart';
import 'cs_repo_url.dart';
import '../../features/sources/suggested_repos.dart'
    show SuggestedRepoFormat, equivalentStoredRepoUrl;
import '../app_mode.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'cloudstream_channel.dart';
import 'cloudstream_models.dart';
import 'cloudstream_repo_groups.dart';
import 'cloudstream_source.dart';
/// Owns the set of installed CloudStream sources and the channel calls that
/// build them. Android-only: every method is a no-op (returns empty) elsewhere.
///
/// Repos added via [addRepo] are persisted to a small Hive box ([boxName]) so
/// the owner/repo grouping survives a restart even though the loaded sources
/// themselves are rebuilt from the native host each launch.
class CloudStreamManager extends ChangeNotifier {
  CloudStreamManager({
    this.profiles,
    PlatformInfo? platform,
    DexTrustPinStore? pinStore,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    Directory? cs3Directory,
    Clock? clock,
    IndexCache? indexCache,
    Future<Map<dynamic, dynamic>?> Function(WebUrl url)? checkChannel,
  }) : _platform = platform ?? PlatformInfo.system(),
       _pinStore = pinStore,
       _downloader = downloader,
       _cs3Directory = cs3Directory,
       _clock = clock ?? const SystemClock(),
       _indexCache = indexCache,
       _checkChannel = checkChannel {
    // Switching profile or editing a list changes what every CS screen shows.
    profiles?.revision.addListener(notifyListeners);
  }

  /// Which profile has which plugin and repo. Null = one shared list (tests).
  /// The plugin files are installed once on the device; this only decides what
  /// each profile sees, has switched on, and may add or remove.
  final ProfileSources? profiles;

  final PlatformInfo _platform;
  final DexTrustPinStore? _pinStore;
  final Future<void> Function(WebUrl url, String savePath)? _downloader;
  final Directory? _cs3Directory;
  final Clock _clock;

  /// Ronde 55: host 429 cooldowns shared with the index cache.
  /// The catalogue fetch itself stays native (java.net) and so
  /// has no ETag — TTL/negative/cooldown gates in Dart are the
  /// compensation, stated honestly in the ronde report.
  final IndexCache? _indexCache;

  /// Test seam for the native check channel.
  final Future<Map<dynamic, dynamic>?> Function(WebUrl url)? _checkChannel;

  final Set<String> _checkFailed = {};
  bool checkFailedFor(WebUrl url) => _checkFailed.contains(url);

  DexTrustPinStore get _store => _pinStore ?? DexTrustPinStore.shared();

  /// Updates deferred by the trust gate (need explicit confirmation).
  final List<CsUpdate> _pendingTrust = [];
  List<CsUpdate> get pendingTrustConfirmations =>
      List.unmodifiable(_pendingTrust);

  static String pluginKey(String sourcePlugin) => csPluginKey(sourcePlugin);

  String _ownKey(CloudStreamProvider p) =>
      (p.sourcePlugin != null && p.sourcePlugin!.isNotEmpty)
      ? pluginKey(p.sourcePlugin!)
      : p.sourceId;

  bool _owned(CloudStreamProvider p) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsCs, _ownKey(p));

  bool _repoVisible(WebUrl url) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsCsRepo, url);

  /// A profile on the main profile's list can look but not change it.
  void _requireOwnList() {
    if (profiles?.isLocked ?? false) throw const SourcesLockedException();
  }

  /// Hive box name for the persisted repo list.
  static const String boxName = 'cs_repos';
  static const String _reposKey = 'repos';
  static const String _disabledKey = 'disabled';
  static const String _notifyUpdatesKey = 'notifyUpdates';

  /// Opens the persisted-repo box. Safe on every platform (only the channel
  /// calls are Android-gated). Must be called before constructing the manager.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  final Map<String, CloudStreamProvider> _providers = {};

  /// In-memory mirror of the persisted repo list: each entry is
  /// `{url, name, files:[...]}`. Loaded on [loadInstalled], upserted on
  /// [addRepo].
  final List<Map<String, dynamic>> _repos = [];

  /// sourceIds the user has toggled off. Persisted under [_disabledKey].
  final Set<String> _disabled = {};

  /// Repo url → its currently-known available plugin updates (from the last
  /// [checkRepoUpdates] / [checkAllUpdates]). Drives the "update available"
  /// badges and counts; cleared per-repo after a successful update.
  /// Persisted inside each repo record (`updates`/`pendingTrust`)
  /// and restored by [_loadRepos]: `checkedAtMs` was already
  /// persistent, so an in-memory-only list made the 12h TTL gate
  /// answer a false "up to date" after every restart and let a
  /// background run inside that window skip the day's update.
  final Map<String, List<CsUpdate>> _updates = {};

  /// When [checkAllUpdates] last ran, to debounce repeat checks (launch +
  /// manual taps) within [_updatesTtl].
  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  /// Total installed plugins (across all repos) with an available update.
  int get updateCount => _updates.entries
      .where((e) => _repoVisible(WebUrl(e.key)))
      .fold(0, (sum, e) => sum + e.value.length);

  /// Whether any installed plugin has an available update.
  bool get hasUpdates => updateCount > 0;

  /// The known available updates for a repo (empty when none / unchecked).
  List<CsUpdate> updatesFor(RepoUrl repoUrl) =>
      List.unmodifiable(_updates[repoUrl] ?? const []);

  /// The available update for a specific installed plugin, or null.
  CsUpdate? updateFor(String internalName, RepoUrl repoUrl) {
    for (final u in _updates[repoUrl] ?? const <CsUpdate>[]) {
      if (u.internalName == internalName) return u;
    }
    return null;
  }

  /// Writes this repo's in-memory update/pending state back into
  /// its persisted record. Pending entries belong to the repo
  /// when they are in its update list or were already recorded
  /// for it (a partial check must not orphan a deferral).
  void _syncUpdateState(String url) {
    for (final repo in _repos) {
      if ((repo['url'] ?? '').toString() != url) continue;
      final updates = _updates[url] ?? const <CsUpdate>[];
      final storedPending = csParseStoredUpdates(repo['pendingTrust']);
      repo['updates'] = [for (final u in updates) u.toMap()];
      repo['pendingTrust'] = [
        for (final u in _pendingTrust)
          if (updates.any(u.sameUpdateAs) ||
              storedPending.any(u.sameUpdateAs))
            u.toMap(),
      ];
    }
    _persistRepos();
  }

  /// Drops available/pending updates for [internalName] that an
  /// install of [installedVersion] satisfies (or every one when
  /// [installedVersion] is null — uninstall), repo-scoped unless
  /// [repoUrl] is empty. Keeps persisted state from resurrecting
  /// an update that is already installed or gone.
  void _dropUpdatesFor(
    String internalName, {
    required RepoUrl repoUrl,
    int? installedVersion,
  }) {
    final urls = repoUrl.isEmpty
        ? _updates.keys.toList()
        : <String>[repoUrl.toString()];
    final dropped = <CsUpdate>[];
    for (final url in urls) {
      final list = _updates[url];
      if (list == null) continue;
      final before = list.length;
      list.removeWhere((u) {
        final hit =
            u.internalName == internalName &&
            (installedVersion == null ||
                installedVersion >= u.onlineVersion);
        if (hit) dropped.add(u);
        return hit;
      });
      if (list.length != before) {
        if (list.isEmpty) _updates.remove(url);
        _syncUpdateState(url);
      }
    }
    if (dropped.isNotEmpty) {
      _pendingTrust.removeWhere((u) => dropped.any(u.sameUpdateAs));
      for (final url in urls) {
        _syncUpdateState(url);
      }
    }
  }

  /// Whether to post a system notification when installed sources have updates
  /// (the launch check). Default true. Persisted in [boxName].
  bool get notifyUpdates =>
      _box?.get(_notifyUpdatesKey, defaultValue: true) as bool? ?? true;

  /// Toggle the launch "source updates available" notification (persisted).
  Future<void> setNotifyUpdates(bool value) async {
    await _box?.put(_notifyUpdatesKey, value);
    notifyListeners();
  }

  /// All installed CloudStream providers (enabled + disabled — for the
  /// Providers management UI).
  List<CloudStreamProvider> get all => _providers.values.toList();

  /// Only the enabled providers — for the home / active-source pickers.
  List<CloudStreamProvider> get enabled => _providers.values
      .where((p) => _owned(p) && isEnabled(p.sourceId))
      .toList();

  /// Provider for a `cs:<name>` source id, or null when not installed.
  BaseProvider? get(SourceId sourceId) => _providers[sourceId];

  /// Whether a repo equivalent to [url] has already been added and is
  /// visible to the active profile (used to show an "Added" state for
  /// recommended repos instead of a duplicate "Add", and to skip
  /// backup restores of a repo already present in another spelling).
  bool hasRepo(WebUrl url) => _repos.any((r) {
    final stored = (r['url'] ?? '').toString();
    return stored.isNotEmpty &&
        _repoVisible(WebUrl(stored)) &&
        equivalentStoredRepoUrl(
              SuggestedRepoFormat.cloudstream,
              url,
              [stored],
            ) !=
            null;
  });

  /// Resolve a provider for [sourceId], falling back to the provider's
  /// repo/version-agnostic IDENTITY (its internalName / name, ignoring the
  /// `@version@repoTag` suffix) when the exact tagged id isn't installed. Lets a
  /// Watch Together room created on one install resolve on another that has the
  /// SAME provider from a different repo or version. Exact match runs first, so
  /// normal playback is unaffected — the name fallback only triggers when the
  /// exact id is missing.
  BaseProvider? resolveCompatible(SourceId sourceId) {
    final exact = _providers[sourceId];
    if (exact != null) return exact;
    final wanted = csSourceIdentity(sourceId);
    if (wanted.isEmpty) return null;
    CloudStreamProvider? fallback;
    for (final p in _providers.values) {
      final ids = <String>{
        csSourceIdentity(p.sourceId),
        if (p.sourcePlugin != null && p.sourcePlugin!.isNotEmpty)
          p.sourcePlugin!.split('@').first.toLowerCase(),
        p.name.toLowerCase(),
      };
      if (!ids.contains(wanted)) continue;
      if (isEnabled(p.sourceId)) return p; // prefer an enabled match
      fallback ??= p;
    }
    return fallback;
  }

  /// The origin repo's display name for an installed CS source, or null when it
  /// isn't attributable to a persisted repo (e.g. the synthetic "Other" group).
  /// Used to show "which repo" a source came from (detail screen, etc.).
  String? repoNameForSourceId(SourceId sourceId) {
    for (final g in repoGroupsAll) {
      if (g.name.isEmpty) continue;
      if (g.sources.any((s) => s.sourceId == sourceId)) return g.name;
    }
    return null;
  }

  /// Whether a source is enabled (not toggled off by the user). The main
  /// profile's switches are the legacy [_disabled] set; another profile with
  /// its own list keeps its own.
  bool isEnabled(SourceId sourceId) {
    final p = profiles;
    if (p == null || p.effective() == kDefaultProfileId) {
      return !_disabled.contains(sourceId);
    }
    return !p.isOff(ProfileSources.nsCs, sourceId);
  }

  /// Toggle a source on/off (persisted). Disabled sources stay listed in the
  /// Providers screen but are hidden from the source pickers.
  Future<void> setEnabled(SourceId sourceId, bool value) async {
    final p = profiles;
    if (p != null && p.isLocked) return; // the main profile's to change
    if (p != null && p.effective() != kDefaultProfileId) {
      await p.setOff(ProfileSources.nsCs, sourceId, !value);
      notifyListeners();
      return;
    }
    if (value) {
      _disabled.remove(sourceId);
    } else {
      _disabled.add(sourceId);
    }
    _box?.put(_disabledKey, _disabled.toList());
    notifyListeners();
  }

  /// Remove a repo entirely: unregister + delete its cached `.cs3`s natively,
  /// drop the persisted record, and rebuild. No-op channel on non-Android.
  Future<void> deleteRepo(WebUrl url) async {
    _requireOwnList();
    final repo = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == url,
      orElse: () => const {},
    );
    var files = <String>[
      for (final f in (repo['files'] as List? ?? const [])) '$f',
    ];
    var dropRecord = true;
    final p = profiles;
    if (p != null) {
      // Only this profile's copy goes; a file is deleted from the device only
      // when no profile has that plugin, and the repo record only when no
      // profile has the repo.
      final deletable = <String>[];
      for (final f in files) {
        if (await p.removeOwner(ProfileSources.nsCs, pluginKey(f))) {
          deletable.add(f);
        }
      }
      files = deletable;
      dropRecord = await p.removeOwner(ProfileSources.nsCsRepo, url);
    }
    if (_platform.isAndroid && files.isNotEmpty) {
      try {
        final raw = await csChannel.invokeMethod<List<dynamic>>('deleteRepo', {
          'files': files,
        });
        _rebuildFrom(raw);
        for (final f in files) {
          final identity = cloudStreamIdentity('$f.cs3');
          await _store.removePin(identity);
          DexQuarantine.remove(identity);
        }
      } catch (e) {
        ErrorReporting.debug('[cloudstream] deleteRepo failed: $e');
      }
    }
    if (dropRecord) {
      final gone = <CsUpdate>[
        ...?_updates[url],
        ...csParseStoredUpdates(repo['pendingTrust']),
      ];
      _updates.remove(url);
      _pendingTrust.removeWhere((u) => gone.any(u.sameUpdateAs));
      _checkFailed.remove(url);
      _repos.removeWhere((r) => (r['url'] ?? '').toString() == url);
      _persistRepos();
    }
    notifyListeners();
  }

  /// Update a repo: re-fetch its manifest and re-download + load ONLY the
  /// installed plugins whose version changed (already-current ones are skipped
  /// natively). Updates the persisted record + rebuilds. Returns the number of
  /// plugins ACTUALLY updated (0 = already up to date). No-op on non-Android.
  Future<int> updateRepo(
    WebUrl url, {
    DexTrustConfirm? confirm,
    bool forceCheck = false,
  }) async {
    if (!_platform.isAndroid) return 0;
    final outdated = await checkRepoUpdates(url, force: forceCheck);
    var updated = 0;
    final remaining = <CsUpdate>[];
    for (final update in outdated) {
      // Ronde 55: an identical update already deferred by the
      // gate is not downloaded again on every background run;
      // it stays pending for explicit confirmation in Sources.
      if (confirm == null &&
          _pendingTrust.any(
            (u) =>
                u.internalName == update.internalName &&
                u.onlineVersion == update.onlineVersion &&
                u.url == update.url,
          )) {
        remaining.add(update);
        continue;
      }
      final meta = csMetaForUpdate(_repos, update, url);
      try {
        await installPlugin(meta, repoUrl: RepoUrl(url), confirm: confirm);
        updated++;
        _pendingTrust.removeWhere(
          (u) => u.internalName == update.internalName,
        );
      } on DexTrustRefused {
        // Deferred, never installed silently: the update stays pending
        // until the user confirms it in the sources UI.
        remaining.add(update);
        if (!_pendingTrust.any(
          (u) => u.internalName == update.internalName,
        )) {
          _pendingTrust.add(update);
        }
      } catch (e) {
        ErrorReporting.debug('[cloudstream] updateRepo plugin failed: $e');
        remaining.add(update);
      }
    }
    if (remaining.isEmpty) {
      _updates.remove(url);
    } else {
      _updates[url] = remaining;
    }
    _syncUpdateState(url);
    notifyListeners();
    return updated;
  }

  /// READ-ONLY: re-fetch [url]'s catalog natively and record which installed
  /// plugins have a newer version online — WITHOUT downloading anything (no disk
  /// or plugin-state mutation). Updates [_updates] for this repo + notifies.
  /// Returns the outdated list (empty off Android or on any error — never throws).
  Future<List<CsUpdate>> checkRepoUpdates(
    WebUrl url, {
    bool force = false,
  }) async {
    if (!_platform.isAndroid || url.isEmpty) return const [];
    final now = _clock.now();
    final record = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == url,
      orElse: () => const {},
    );
    final checkedMs = record['checkedAtMs'] is num
        ? (record['checkedAtMs'] as num).toInt()
        : null;
    final failedMs = record['failedAtMs'] is num
        ? (record['failedAtMs'] as num).toInt()
        : null;
    // A failure NEWER than the last complete check owns the
    // status: inside its negative hour the answer is the
    // restored updates PLUS unknown, never a clean bill; once
    // the hour passes the check runs again instead of hiding
    // behind the older complete stamp's TTL.
    if (!force &&
        failedMs != null &&
        (checkedMs == null || failedMs > checkedMs)) {
      final age = now.difference(
        DateTime.fromMillisecondsSinceEpoch(failedMs),
      );
      if (!age.isNegative && age < const Duration(hours: 1)) {
        if (_checkFailed.add(url)) notifyListeners();
        return updatesFor(RepoUrl(url));
      }
    } else if (!force && checkedMs != null) {
      final age = now.difference(
        DateTime.fromMillisecondsSinceEpoch(checkedMs),
      );
      if (!age.isNegative && age < IndexCacheTtl.dexIndex) {
        // Proven complete inside the TTL; the update list was
        // restored from the record, so this is the real answer
        // (and a background update run consumes it) — not an
        // empty in-memory guess after a restart.
        if (_checkFailed.remove(url)) notifyListeners();
        return updatesFor(RepoUrl(url));
      }
    }
    final host = Uri.tryParse(url)?.host ?? '';
    final cooldown = _indexCache?.hostCooldownUntil(host);
    if (cooldown != null && now.isBefore(cooldown)) {
      _checkFailed.add(url);
      return updatesFor(RepoUrl(url));
    }
    try {
      final res = _checkChannel != null
          ? await _checkChannel(url)
          : await csChannel.invokeMethod<Map<dynamic, dynamic>>(
              'checkRepoUpdates',
              {'url': url},
            );
      final raw = res?['outdated'];
      final list = <CsUpdate>[
        if (raw is List)
          for (final m in raw)
            if (m is Map) CsUpdate.fromMap(m),
      ];
      final failedLists = (res?['failedLists'] as num?)?.toInt() ?? 0;
      final plugins = res?['plugins'];
      final complete = failedLists == 0 && plugins is List && plugins.isNotEmpty;
      if (complete) {
        // Fresh proven catalogue replaces the persisted one
        // (hash included); a partial/empty one never does.
        _upsertRepo(
          {
            'name': res?['name'],
            'url': url,
            'plugins': plugins,
          },
          fallbackUrl: url,
          forceUrl: url,
          checkedAtMs: now.millisecondsSinceEpoch,
        );
        _checkFailed.remove(url);
      } else {
        // Partial catalogue: updates from the lists that DID
        // load are still real, but the check is not proven
        // complete — keep the old catalogue and say unknown.
        _checkFailed.add(url);
        _stampRepo(url, failedAtMs: now.millisecondsSinceEpoch);
      }
      if (complete) {
        // A deferral the fresh complete catalogue no longer
        // lists (installed meanwhile, withdrawn) is not pending
        // any more; a partial check keeps it (unknown, not gone).
        final old = _updates[url] ?? const <CsUpdate>[];
        _pendingTrust.removeWhere(
          (p) => old.any(p.sameUpdateAs) && !list.any(p.sameUpdateAs),
        );
      }
      if (list.isEmpty) {
        if (complete) _updates.remove(url);
      } else {
        _updates[url] = list;
      }
      _syncUpdateState(url);
      notifyListeners();
      return list;
    } catch (e) {
      // Failure keeps the previous updates + catalogue and is
      // reported as unknown, never as up-to-date. A native 429
      // records the shared host cooldown.
      if (e is PlatformException && e.details is Map) {
        final details = e.details as Map;
        if (details['status'] == 429) {
          final retry = (details['retryAfterSeconds'] as num?)?.toInt();
          await _indexCache?.recordHostRateLimited(
            host,
            retryAfter: retry == null ? null : Duration(seconds: retry),
          );
        }
      }
      _checkFailed.add(url);
      _stampRepo(url, failedAtMs: now.millisecondsSinceEpoch);
      _syncUpdateState(url);
      notifyListeners();
      return updatesFor(RepoUrl(url));
    }
  }

  void _stampRepo(String url, {int? checkedAtMs, int? failedAtMs}) {
    for (final repo in _repos) {
      if ((repo['url'] ?? '').toString() != url) continue;
      if (checkedAtMs != null) {
        repo['checkedAtMs'] = checkedAtMs;
        repo.remove('failedAtMs');
      }
      if (failedAtMs != null) repo['failedAtMs'] = failedAtMs;
    }
    _persistRepos();
  }

  /// Checks every repo VISIBLE to the active profile (ronde 55:
  /// boot/background never fetches another profile's repos).
  /// Debounced by the injected clock; the debounce only advances
  /// after at least one repo check was proven.
  Future<int> checkAllUpdates({bool force = false}) async {
    if (!_platform.isAndroid) return 0;
    final now = _clock.now();
    final last = _lastUpdateCheck;
    if (!force && last != null && now.difference(last) < _updatesTtl) {
      return updateCount;
    }
    final urls = <String>[
      for (final r in _repos)
        if ((r['url'] ?? '').toString().isNotEmpty &&
            _repoVisible(WebUrl((r['url']).toString())))
          (r['url']).toString(),
    ];
    var proven = urls.isEmpty;
    for (final url in urls) {
      await checkRepoUpdates(WebUrl(url), force: force);
      if (!_checkFailed.contains(url)) proven = true;
    }
    if (proven) _lastUpdateCheck = _clock.now();
    return updateCount;
  }

  /// Update ONE installed plugin to its available newer version (download + load
  /// the new `.cs3`, repo-scoped via [repoUrl]). On success the plugin is dropped
  /// from [_updates]. Rebuilds + notifies. No-op off Android; rethrows on failure.
  Future<void> updatePlugin(
    CsUpdate update, {
    required RepoUrl repoUrl,
    DexTrustConfirm? confirm,
  }) async {
    if (!_platform.isAndroid) return;
    await installPlugin(
      csMetaForUpdate(_repos, update, WebUrl(repoUrl)),
      repoUrl: repoUrl,
      confirm: confirm,
    );
    final list = _updates[repoUrl];
    if (list != null) {
      list.removeWhere((u) => u.internalName == update.internalName);
      if (list.isEmpty) _updates.remove(repoUrl);
    }
    _pendingTrust.removeWhere((u) => u.internalName == update.internalName);
    _syncUpdateState(repoUrl);
    notifyListeners();
  }

  /// The loaded sources grouped by their origin repo (for the grouped UI).
  ///
  /// For each persisted repo, [CsRepoGroup.sources] are the loaded providers
  /// whose `sourcePlugin` file id is in that repo's `files`
  /// (case-insensitive). Any loaded providers not matched to a persisted repo
  /// are collected into a trailing synthetic "Other" group (only when present)
  /// — this covers sources loaded from the host cache before persistence.
  List<CsRepoGroup> get repoGroups => csRepoGroups(
        repos: _repos,
        providers: _providers.values,
        all: false,
        repoVisible: _repoVisible,
        owned: _owned,
      );

  /// Every repo and plugin on the device, whoever has it (for a backup).
  List<CsRepoGroup> get repoGroupsAll => csRepoGroups(
        repos: _repos,
        providers: _providers.values,
        all: true,
        repoVisible: _repoVisible,
        owned: _owned,
      );
  /// Source ids whose plugin advertises the NSFW TvType, loaded or
  /// only catalogued (ported from the pre-split manager at merge).
  Set<SourceId> nsfwSourceIds() {
    final ids = <SourceId>{
      for (final p in _providers.values)
        if (p.isNsfw) p.sourceId,
    };
    final groups = repoGroupsAll;
    final knownTags = <String>{
      for (final group in groups)
        if (group.url.isNotEmpty) csRepoTag(RepoUrl(group.url)),
    };
    for (final group in groups) {
      final flagged = {
        for (final m in group.catalog)
          if (m.isNsfw) m.internalName.toLowerCase(),
      };
      if (flagged.isEmpty) continue;
      final repoTag =
          group.url.isEmpty ? null : csRepoTag(RepoUrl(group.url));
      for (final p in _providers.values) {
        final sp = p.sourcePlugin;
        if (sp == null) continue;
        if (!flagged.contains(sp.split('@').first.toLowerCase())) continue;
        final tagged = '@'.allMatches(sp).length >= 2;
        final tagKnown = tagged && knownTags.contains(sp.split('@').last);
        if (tagKnown && (repoTag == null || !sp.endsWith('@$repoTag'))) {
          continue;
        }
        ids.add(p.sourceId);
      }
    }
    return ids;
  }


  /// Whether [internalName] from the repo at [repoUrl] is installed. With
  /// [repoUrl] the check is REPO-SCOPED — this repo's tagged `.cs3` file or a
  /// legacy un-tagged one — so a same-named plugin in ANOTHER repo stays its own
  /// separately (un)installable entry (that's what lets you install the second
  /// copy). Without [repoUrl] it's the legacy name-only check.
  bool isPluginInstalled(
    String internalName, {
    RepoUrl? repoUrl,
    bool anyProfile = false,
  }) => _matching(internalName, repoUrl).any((p) => anyProfile || _owned(p));

  /// Loaded providers that came from [internalName]'s plugin file for this repo
  /// (see [isPluginInstalled] for the legacy un-tagged rule).
  Iterable<CloudStreamProvider> _matching(
    String internalName,
    RepoUrl? repoUrl,
  ) {
    final tag = (repoUrl != null && repoUrl.isNotEmpty)
        ? csRepoTag(repoUrl)
        : null;
    return _providers.values.where((p) {
      final sp = p.sourcePlugin;
      if (sp == null || sp.split('@').first != internalName) return false;
      if (tag == null) return true; // legacy: any same-name install counts
      // this repo's tagged id, or a legacy un-tagged "name@version" (one '@')
      return sp.endsWith('@$tag') || '@'.allMatches(sp).length == 1;
    });
  }

  /// Installs one plugin from a repo's catalog (download + load). [repoUrl] is
  /// the repository the user added — the cache file is tagged with it so the
  /// SAME plugin installed from two repos lands in two files. Rebuilds. No-op
  /// off Android.
  Future<void> installPlugin(
    CsPluginMeta plugin, {
    RepoUrl repoUrl = const RepoUrl(''),
    DexTrustConfirm? confirm,
  }) async {
    if (!_platform.isAndroid) return;
    _requireOwnList();
    if (!isSafeDexIdentityPart(plugin.internalName)) {
      throw DexTrustRefused(
        DexTrustReason.unreadable,
        displayName: plugin.name,
      );
    }
    final tag = repoUrl.isEmpty ? 'legacy' : csRepoTag(repoUrl);
    final identity = dexIdentity(
      DexEcosystem.cloudstream,
      plugin.internalName,
      tag: tag,
    );
    await DexTrustLocks.run(identity, () async {
      final p = profiles;
      if (p != null) {
        final onDevice = _matching(plugin.internalName, repoUrl).toList();
        if (onDevice.isNotEmpty && !onDevice.any(_owned)) {
          // Already on the device for another profile: no download, but a
          // quarantined file must not slip in through the claim path.
          final quarantined = DexQuarantine.entriesFor(
            DexEcosystem.cloudstream,
          ).where((e) => e.identity == identity).firstOrNull;
          if (quarantined != null) {
            if (quarantined.reason == DexTrustReason.unreadable) {
              throw DexTrustRefused(
                quarantined.reason,
                displayName: plugin.name,
              );
            }
            final challenge = DexTrustChallenge(
              identity: identity,
              ecosystem: DexEcosystem.cloudstream,
              displayName: plugin.name,
              reason: quarantined.reason,
              oldCode: 0,
              newCode: quarantined.code,
              hash: quarantined.hash,
              signers: const [],
              permissions: const [],
            );
            if (confirm == null || !await confirm(challenge)) {
              throw DexTrustRefused(
                quarantined.reason,
                displayName: plugin.name,
              );
            }
            await acceptQuarantined(quarantined);
          }
          for (final provider in _matching(plugin.internalName, repoUrl)) {
            await p.addOwner(
              ProfileSources.nsCs,
              _ownKey(provider),
              alreadyOnDevice: true,
            );
          }
          notifyListeners();
          return;
        }
      }
      if (!plugin.url.startsWith('https://')) {
        throw DexTrustRefused(
          DexTrustReason.unreadable,
          displayName: plugin.name,
        );
      }
      final dir = await _cs3Dir();
      await dir.create(recursive: true);
      final fileName = '${plugin.internalName}@${plugin.version}@$tag.cs3';
      final finalFile = File('${dir.path}/$fileName');
      final staging = File('${finalFile.path}.part');
      if (await staging.exists()) {
        try {
          await staging.delete();
        } catch (_) {}
      }
      try {
        if (_downloader != null) {
          await _downloader(WebUrl(plugin.url), staging.path);
        } else {
          await _downloadCs3(WebUrl(plugin.url), staging.path);
        }
        final oldPin = await _store.pinFor(identity);
        final pin = await verifyStagedCs3(
          identity: identity,
          displayName: plugin.name,
          version: plugin.version,
          indexHash: plugin.integrityHash,
          staging: staging,
          store: _store,
          confirm: confirm,
          repoLabel: Uri.tryParse(repoUrl)?.host ?? '',
        );
        // Back up any previous version file of this identity, swap the
        // verified staging file in, pin, then load (native gate re-checks).
        final backups = <(File, File)>[]; // (backup, original)
        await for (final entity in dir.list()) {
          if (entity is! File || !entity.path.endsWith('.cs3')) continue;
          final name = entity.path.split('/').last;
          if (name == fileName) continue;
          if (cloudStreamIdentity(name) != identity) continue;
          final bak = File('${entity.path}.bak');
          if (await bak.exists()) await bak.delete();
          await entity.rename(bak.path);
          backups.add((bak, entity));
        }
        File? sameNameBackup;
        try {
          sameNameBackup = await swapStagedIntoPlace(staging, finalFile);
          await _store.putPin(pin);
          final raw = await csChannel.invokeMethod<List<dynamic>>(
            'loadPluginFile',
            {'path': finalFile.path},
          );
          _rebuildFrom(raw);
          if (!_matching(plugin.internalName, repoUrl).isNotEmpty &&
              _providers.isEmpty) {
            // Load reported success but registered nothing we can see;
            // keep the file/pin (bundle plugins register lazily) — the
            // native gate already verified the exact bytes.
          }
        } catch (e) {
          await restoreAfterFailedLoad(finalFile, sameNameBackup);
          for (final (bak, original) in backups) {
            try {
              if (await bak.exists()) await bak.rename(original.path);
            } catch (_) {}
          }
          if (oldPin != null) {
            await _store.putPin(oldPin);
          } else {
            await _store.removePin(identity);
          }
          if (e is DexTrustRefused) rethrow;
          ErrorReporting.debug('[cloudstream] installPlugin failed: $e');
          rethrow;
        }
        await discardBackup(sameNameBackup);
        for (final (bak, _) in backups) {
          await discardBackup(bak);
        }
        DexQuarantine.remove(identity);
        _dropUpdatesFor(
          plugin.internalName,
          repoUrl: repoUrl,
          installedVersion: plugin.version,
        );
        if (p != null) {
          final keys = {
            for (final provider in _matching(plugin.internalName, repoUrl))
              _ownKey(provider),
          };
          for (final key in keys) {
            await p.addOwner(ProfileSources.nsCs, key, alreadyOnDevice: false);
          }
        }
        notifyListeners();
      } finally {
        try {
          if (await staging.exists()) await staging.delete();
        } catch (_) {}
      }
    });
  }

  Future<Directory> _cs3Dir() async {
    if (_cs3Directory != null) return _cs3Directory;
    final path = await csChannel.invokeMethod<String>('cs3Dir');
    if (path == null || path.isEmpty) {
      throw StateError('cs3 directory unavailable');
    }
    return Directory(path);
  }

  Future<void> _downloadCs3(WebUrl url, String savePath) async {
    final dio = sl.get<Dio>();
    await downloadDexFileCapped(
      dio,
      url,
      savePath,
      options: Options(
        receiveTimeout: const Duration(minutes: 3),
        sendTimeout: const Duration(minutes: 3),
        connectTimeout: const Duration(seconds: 30),
      ),
    );
  }

  /// Explicit acceptance of a quarantined .cs3: pin as legacy-origin and
  /// load it. Rolls the pin back when the load fails.
  Future<void> acceptQuarantined(DexQuarantineEntry entry) async {
    if (entry.reason == DexTrustReason.unreadable || entry.hash.isEmpty) {
      throw DexTrustRefused(
        DexTrustReason.unreadable,
        displayName: entry.displayName,
      );
    }
    final oldPin = await _store.pinFor(entry.identity);
    await _store.putPin(
      DexTrustPin(
        identity: entry.identity,
        hash: entry.hash,
        signers: const [],
        code: entry.code,
        origin: entry.reason == DexTrustReason.legacyUnpinned ||
                entry.reason == DexTrustReason.pinStoreCorrupt
            ? DexTrustOrigin.legacy
            : DexTrustOrigin.userConfirmed,
        pinnedAtMs: _store.clock.now().millisecondsSinceEpoch,
      ),
    );
    try {
      final raw = await csChannel.invokeMethod<List<dynamic>>(
        'loadPluginFile',
        {'path': entry.filePath},
      );
      _rebuildFrom(raw);
      DexQuarantine.remove(entry.identity);
      notifyListeners();
    } catch (e) {
      if (oldPin != null) {
        await _store.putPin(oldPin);
      } else {
        await _store.removePin(entry.identity);
      }
      rethrow;
    }
  }

  /// Uninstalls one plugin and its sources — repo-scoped via [repoUrl], so a
  /// same-named plugin from another repo is left intact. Rebuilds.
  Future<void> uninstallPlugin(
    CsPluginMeta plugin, {
    RepoUrl repoUrl = const RepoUrl(''),
  }) async {
    if (!_platform.isAndroid) return;
    _requireOwnList();
    final p = profiles;
    if (p != null) {
      // Take it off this profile; delete the file only when nobody has it left.
      final keys = {
        for (final provider in _matching(plugin.internalName, repoUrl))
          if (_owned(provider)) _ownKey(provider),
      };
      var lastOwner = keys.isEmpty;
      for (final key in keys) {
        if (await p.removeOwner(ProfileSources.nsCs, key)) lastOwner = true;
      }
      if (!lastOwner) {
        notifyListeners();
        return;
      }
    }
    try {
      final raw = await csChannel.invokeMethod<List<dynamic>>(
        'uninstallPlugin',
        {
          'internalName': plugin.internalName,
          'url': plugin.url,
          'repoUrl': repoUrl,
        },
      );
      _rebuildFrom(raw);
      final tag = repoUrl.isEmpty ? 'legacy' : csRepoTag(repoUrl);
      final identity = dexIdentity(
        DexEcosystem.cloudstream,
        plugin.internalName,
        tag: tag,
      );
      await _store.removePin(identity);
      DexQuarantine.remove(identity);
      _dropUpdatesFor(plugin.internalName, repoUrl: repoUrl);
      notifyListeners();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] uninstallPlugin failed: $e');
      rethrow;
    }
  }

  /// Lazily fetches a repo's catalog if it isn't loaded yet (e.g. a repo added
  /// before per-plugin install existed). Best-effort; safe to call repeatedly.
  Future<void> ensureCatalog(WebUrl url) async {
    if (!_platform.isAndroid || url.isEmpty) return;
    final repo = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == url,
      orElse: () => const {},
    );
    if (repo.isEmpty) return;
    if (csCatalogOf(Map<String, dynamic>.from(repo)).isNotEmpty) return;
    try {
      final info = await csChannel.invokeMethod<Map<dynamic, dynamic>>(
        'addRepo',
        {'url': url},
      );
      _upsertRepo(info, fallbackUrl: url);
      notifyListeners();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] ensureCatalog failed: $e');
    }
  }

  /// Adds a CloudStream repo by [url], fetching + persisting its catalog. Does
  /// NOT install anything — the user installs plugins one by one via
  /// [installPlugin]. Returns the number of installable plugins the repo
  /// advertises. No-op on non-Android.
  Future<int> addRepo(WebUrl rawUrl, {bool claim = true}) async {
    if (!_platform.isAndroid) return 0;
    // [claim] false is the mega-repo bridge: a plugin registering more repos
    // while it loads must not hand them to whoever is signed in.
    if (claim) _requireOwnList();
    // Tidy the paste first: a link copied out of chat or a browser arrives
    // wrapped in <>/quotes, with a trailing full stop, or with no scheme at
    // all — and the native fetch rejects anything java.net.URL won't parse.
    // A bare short code is resolved here too, so the URL that gets stored and
    // looked up below is the real repo URL (and an already-installed repo is
    // caught as a duplicate).
    final url = await resolveCsRepoUrl(rawUrl);
    try {
      // Equivalence-aware (ronde 46, the ronde-45 MEDIUM-2 lesson): the
      // same repository stored in another spelling — refs/heads vs
      // short branch, a CDN mirror, a wrapper, another profile's or a
      // mega-repo plugin's entry — is claimed under its STORED
      // spelling instead of fetching and storing a second catalogue.
      // An exact-spelling re-add keeps the old behaviour (refetch and
      // refresh the catalogue).
      final stored = equivalentStoredRepoUrl(
        SuggestedRepoFormat.cloudstream,
        url,
        [for (final r in _repos) (r['url'] ?? '').toString()],
      );
      if (stored != null && stored != url) {
        final existing = _repos.firstWhere(
          (r) => (r['url'] ?? '').toString() == stored,
          orElse: () => const {},
        );
        final known = csCatalogOf(Map<String, dynamic>.from(existing));
        if (known.isNotEmpty) {
          if (claim) {
            await profiles?.addOwner(
              ProfileSources.nsCsRepo,
              stored,
              alreadyOnDevice: true,
            );
          }
          notifyListeners();
          return known.length;
        }
        // Stored but catalogue unknown (e.g. a mega-repo entry whose
        // fetch came back empty): fetch now, but upsert under the
        // stored spelling so the entry is not duplicated.
        final repo = await csChannel.invokeMethod<Map<dynamic, dynamic>>(
          'addRepo',
          {'url': url},
        );
        _upsertRepo(repo, fallbackUrl: WebUrl(stored), forceUrl: stored);
        if (claim) {
          await profiles?.addOwner(
            ProfileSources.nsCsRepo,
            stored,
            alreadyOnDevice: true,
          );
        }
        notifyListeners();
        final added = _repos.firstWhere(
          (r) => (r['url'] ?? '').toString() == stored,
          orElse: () => const {},
        );
        return csCatalogOf(Map<String, dynamic>.from(added)).length;
      }
      final repo = await csChannel.invokeMethod<Map<dynamic, dynamic>>(
        'addRepo',
        {'url': url},
      );
      final existed = csRepoUrlIsInstalled(_repos, WebUrl(url));
      _upsertRepo(repo, fallbackUrl: WebUrl(url));
      if (claim) {
        await profiles?.addOwner(
          ProfileSources.nsCsRepo,
          url,
          alreadyOnDevice: existed,
        );
      }
      notifyListeners();
      final added = _repos.firstWhere(
        (r) => (r['url'] ?? '').toString() == url,
        orElse: () => const {},
      );
      return csCatalogOf(Map<String, dynamic>.from(added)).length;
    } catch (e) {
      ErrorReporting.debug('[cloudstream] addRepo failed: $e');
      rethrow;
    }
  }

  /// Upserts a `{name, url, plugins}` repo map (the native catalog response) into
  /// the persisted list, replacing any existing entry with the same url. Keeps
  /// `files` as the UNION of any legacy file ids and the catalog's file ids so
  /// grouping/delete keep working across the migration. Tolerant of missing keys.
  void _upsertRepo(
    Map<dynamic, dynamic>? repo, {
    required WebUrl fallbackUrl,
    String? forceUrl,
    int? checkedAtMs,
  }) {
    final m = repo == null ? const {} : Map<String, dynamic>.from(repo);
    final repoUrl = forceUrl ?? (m['url'] ?? fallbackUrl).toString();

    final catalog = <Map<String, dynamic>>[];
    final rawPlugins = m['plugins'];
    if (rawPlugins is List) {
      for (final p in rawPlugins) {
        if (p is Map) catalog.add(CsPluginMeta.fromMap(p).toJson());
      }
    }

    // Preserve any legacy/installed file ids from the existing record, then add
    // the catalog's current file ids.
    final files = <String>{};
    final existing = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == repoUrl,
      orElse: () => const {},
    );
    final exFiles = existing['files'];
    if (exFiles is List) {
      for (final f in exFiles) {
        files.add('$f');
      }
    }
    final repoTag = csRepoTag(RepoUrl(repoUrl)); // tag derived from THIS repo's url
    for (final p in catalog) {
      final base = '${p['internalName']}@${p['version']}';
      files.add(
        base,
      ); // legacy un-tagged id (installs from before per-repo tagging)
      files.add('$base@$repoTag'); // current tagged id (this repo's copy)
    }
    // If the native response carried explicit file ids (legacy), keep them too.
    final rawFiles = m['files'];
    if (rawFiles is List) {
      for (final f in rawFiles) {
        files.add('$f');
      }
    }

    final entry = <String, dynamic>{
      'url': repoUrl,
      'name': (m['name'] ?? existing['name'] ?? '').toString(),
      'files': files.toList(),
      // Keep the prior catalog if the new response has none (defensive).
      'catalog': catalog.isNotEmpty
          ? catalog
          : (existing['catalog'] ?? const []),
      if (checkedAtMs != null || existing['checkedAtMs'] != null)
        'checkedAtMs': checkedAtMs ?? existing['checkedAtMs'],
      if (checkedAtMs == null && existing['failedAtMs'] != null)
        'failedAtMs': existing['failedAtMs'],
      if (existing['updates'] is List) 'updates': existing['updates'],
      if (existing['pendingTrust'] is List)
        'pendingTrust': existing['pendingTrust'],
    };
    _repos.removeWhere((r) => (r['url'] ?? '').toString() == repoUrl);
    _repos.add(entry);
    _persistRepos();
  }

  void _persistRepos() {
    _box?.put(
      _reposKey,
      _repos.map((r) => Map<String, dynamic>.from(r)).toList(),
    );
  }

  /// Reads the persisted repo list into [_repos]. Each entry is normalized to
  /// `{url, name, files:[String...]}`.
  void _loadRepos() {
    _repos.clear();
    _disabled.clear();
    _updates.clear();
    _pendingTrust.clear();
    final dis = _box?.get(_disabledKey);
    if (dis is List) {
      for (final d in dis) {
        _disabled.add('$d');
      }
    }
    final raw = _box?.get(_reposKey);
    if (raw is! List) return;
    for (final r in raw) {
      if (r is! Map) continue;
      final m = Map<String, dynamic>.from(r);
      final files = <String>[];
      final rawFiles = m['files'];
      if (rawFiles is List) {
        for (final f in rawFiles) {
          files.add('$f');
        }
      }
      final catalog = <Map<String, dynamic>>[];
      final rawCatalog = m['catalog'];
      if (rawCatalog is List) {
        for (final c in rawCatalog) {
          if (c is Map) catalog.add(Map<String, dynamic>.from(c));
        }
      }
      final repoUrl = (m['url'] ?? '').toString();
      final updates = csParseStoredUpdates(m['updates']);
      final pending = csParseStoredUpdates(m['pendingTrust']);
      _repos.add({
        'url': repoUrl,
        'name': (m['name'] ?? '').toString(),
        'files': files,
        'catalog': catalog,
        if (m['checkedAtMs'] is num) 'checkedAtMs': m['checkedAtMs'],
        if (m['failedAtMs'] is num) 'failedAtMs': m['failedAtMs'],
        'updates': [for (final u in updates) u.toMap()],
        'pendingTrust': [for (final u in pending) u.toMap()],
      });
      if (repoUrl.isNotEmpty && updates.isNotEmpty) {
        _updates[repoUrl] = updates;
      }
      for (final u in pending) {
        if (!_pendingTrust.any(u.sameUpdateAs)) _pendingTrust.add(u);
      }
    }
  }

  bool _bridgeWired = false;

  /// "Mega repo" plugins add a batch of repositories by calling the native
  /// RepositoryManager.addRepository during their load(); the native side
  /// forwards each URL here so it goes through the real [addRepo] (which
  /// dedupes, so re-adds on later boots are harmless).
  ///
  /// Also carries the Cloudflare-challenge push from PluginHost's shared-
  /// client interceptor (see `cfChallengeInterceptor` in PluginHost.kt): a CS
  /// source's HTTP runs through native OkHttp, invisible to the JS-provider
  /// `_looksLikeCfChallenge` check, so a CF-gated CS source used to just
  /// vanish from Z Mode matching with no icon and no way to solve. Feeding it
  /// into the SAME `CfSolveNeeded` latch that path uses means every UI that
  /// already reads that latch (Detail's blocked screen, the source picker's
  /// row shield, Z Mode's `cfBlockedUrl`) picks CS sources up for free.
  void _wireRepoAddedBridge() {
    if (_bridgeWired) return;
    _bridgeWired = true;
    csChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onRepoAdded':
          final url = call.arguments as String?;
          if (url != null && url.isNotEmpty) {
            try {
              await addRepo(WebUrl(url), claim: false);
            } catch (e) {
              ErrorReporting.debug('[cloudstream] mega-repo addRepo failed: $e');
            }
          }
          break;
        case 'onCfChallenge':
          final args = call.arguments;
          if (args is Map) handleCfChallenge(args);
          break;
      }
      return null;
    });
  }

  /// Handles PluginHost's native → Dart Cloudflare-challenge push (the
  /// `onCfChallenge` case above) — pulled out so a test can call it directly
  /// instead of simulating a full platform-channel round trip. Flags [args]'s
  /// host in the SAME `CfSolveNeeded` latch the JS-provider path uses, once
  /// its best-effort `sourceId` (PluginHost's native resolution key) is
  /// translated to the `cs:`-prefixed id Z Mode actually keys everything on.
  @visibleForTesting
  void handleCfChallenge(Map<dynamic, dynamic> args) {
    final host = args['host'] as String?;
    final url = args['url'] as String?;
    final apiKey = args['sourceId'] as String?;
    if (host == null || host.isEmpty || url == null || url.isEmpty) return;
    CfSolveNeeded.needsSolve(
      HostName(host),
      WebUrl(url),
      sourceId: SourceId.fromNullable(apiKey == null ? null : _sourceIdForHostKey(apiKey)),
    );
  }

  /// Reverses [CloudStreamProvider.hostKey] back to the `cs:`-prefixed
  /// [CloudStreamProvider.sourceId] Z Mode actually keys everything on.
  /// PluginHost.kt's `search()` only knows the native resolution key (the
  /// `hostKey` it was called with); it has no way to know the Dart-side id
  /// built from it. Null when nothing installed matches (source since
  /// uninstalled, or the challenge came from a call this bridge doesn't tag).
  String? _sourceIdForHostKey(String hostKey) {
    for (final p in _providers.values) {
      if (p.hostKey == hostKey) return p.sourceId;
    }
    return null;
  }

  /// Loads any cached/installed plugins into the provider set AND reads the
  /// persisted repo list into memory. No-op (channel) on non-Android; failures
  /// are swallowed so a missing native channel can't break startup.
  Future<void> loadInstalled() async {
    _loadRepos();
    if (!_platform.isAndroid) {
      notifyListeners();
      return;
    }
    _wireRepoAddedBridge();
    try {
      // DEX trust gate (ronde 52): verify every cached .cs3 against its
      // pin; legacy/mismatched files are quarantined, not loaded.
      final dir = await _cs3Dir();
      final verified = await verifyInstalledCs3Dir(dir: dir, store: _store);
      final raw = await csChannel.invokeMethod<List<dynamic>>('listSources', {
        'files': [for (final f in verified) f.path.split('/').last],
      });
      _rebuildFrom(raw);
      _migrateLegacyRepo();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] listSources failed: $e');
    }
    notifyListeners();
  }

  /// One-time migration for repos saved before file-based attribution existed:
  /// if there's exactly one persisted repo and it has no `files`, attribute all
  /// loaded sources to it (so they group under the real repo + get the ⋮ menu
  /// instead of falling into "Other"). Multi-repo legacy installs re-add to fix.
  void _migrateLegacyRepo() {
    if (_repos.length != 1) return;
    final files = _repos[0]['files'];
    if (files is List && files.isNotEmpty) return;
    final stamped = _providers.values
        .map((p) => p.sourcePlugin)
        .whereType<String>()
        .toList();
    if (stamped.isEmpty) return;
    _repos[0]['files'] = stamped;
    _persistRepos();
  }

  /// Rebuilds the provider set from a raw native `listSources`-shaped payload
  /// — pulled out so a test can call it directly instead of a full
  /// platform-channel round trip (native isn't reachable from a test host).
  @visibleForTesting
  void rebuildFromForTest(List<dynamic>? raw) => _rebuildFrom(raw);

  void _rebuildFrom(List<dynamic>? raw) {
    _providers.clear();
    final all = <Map<String, dynamic>>[
      for (final e in raw ?? const [])
        if (e is Map) Map<String, dynamic>.from(e),
    ];
    // Collapse stale duplicates: the same plugin (same internalName + same repo
    // tag) left on disk at multiple versions — e.g. an update whose old `.cs3`
    // wasn't cleaned up — would otherwise load twice and show as identical twins
    // in the picker. Keep only the HIGHEST version per (internalName, tag).
    // Entries without a file id (unique `cs:<name>` sources) pass through
    // untouched; a different repo (different tag) keeps its own copy, so
    // genuinely-distinct same-named sources from different repos still both show.
    final byIdentity = <String, Map<String, dynamic>>{};
    final entries = <Map<String, dynamic>>[];
    for (final m in all) {
      final sp = (m['sourcePlugin'] as String?) ?? '';
      if (sp.isEmpty) {
        entries.add(m);
        continue;
      }
      final parts = sp.split('@');
      final internal = parts.isNotEmpty ? parts[0] : sp;
      final ver = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
      final tag = parts.length > 2 ? parts.sublist(2).join('@') : '';
      // Group by the RESOLVED repo (what the user sees as the label), so two
      // copies that both read e.g. "(Phisher Repo)" collapse even when a past
      // update left them under slightly different file tags. Falls back to the
      // raw tag when no persisted repo claims the file — a genuinely different
      // repo resolves to a different label and is kept separately.
      final repo = _repoLabelFor(sp) ?? tag;
      // Include the source NAME in the key. A "bundle" plugin registers MANY
      // MainAPIs under ONE file id (e.g. CNC Verse → Netflix, Disney, Hotstar…);
      // keying by (internalName, repo) alone collapsed all of them to a single
      // entry. Keying by (internalName, repo, name) still collapses genuine
      // stale-version twins (same plugin file left on disk twice registers the
      // SAME names, so they still merge to the newest) while keeping a bundle's
      // distinct sources apart.
      final name = (m['name'] as String?) ?? '';
      final key = '$internal|$repo|$name';
      final existing = byIdentity[key];
      if (existing == null) {
        byIdentity[key] = m;
      } else {
        final eParts = ((existing['sourcePlugin'] as String?) ?? '').split('@');
        final eVer = eParts.length > 1 ? (int.tryParse(eParts[1]) ?? 0) : 0;
        if (ver > eVer) byIdentity[key] = m; // keep the newer of the two
      }
    }
    entries.addAll(byIdentity.values);
    // Count display-name occurrences first, so ONLY genuine collisions get the
    // file-id identity. Unique-named sources keep their `cs:<name>` id (and their
    // persisted enable/health/history state) completely untouched.
    final nameCounts = <String, int>{};
    for (final m in entries) {
      final n = (m['name'] ?? '').toString();
      if (n.isNotEmpty) nameCounts[n] = (nameCounts[n] ?? 0) + 1;
    }
    final isTv =
        sl.isRegistered<AppMode>() &&
        sl<AppMode>().isTv;
    for (final m in entries) {
      final name = (m['name'] ?? '').toString();
      if (name.isEmpty) continue;
      // The TV only plays video. Comic-site plugins that call themselves
      // Anime would otherwise be tried by Auto Resolve and open a comic page.
      if (isTv && csIsComicSite(WebUrl((m['mainUrl'] ?? '').toString()))) continue;
      final types = <String>[];
      final rawTypes = m['types'];
      if (rawTypes is List) {
        for (final t in rawTypes) {
          types.add('$t');
        }
      }
      final sourcePlugin = (m['sourcePlugin'] as String?);
      // Disambiguate only when another installed source shares this name AND we
      // have a unique file id to identify it by.
      final dup =
          (nameCounts[name] ?? 0) > 1 &&
          sourcePlugin != null &&
          sourcePlugin.isNotEmpty;
      final provider = CloudStreamProvider(
        name: name,
        lang: (m['lang'] ?? '').toString(),
        types: types,
        sourcePlugin: sourcePlugin,
        disambiguate: dup,
        repoLabel: dup ? _repoLabelFor(sourcePlugin) : null,
        // Absent on an older native build (pre this field) → '', same as a
        // plugin that genuinely declares no mainUrl.
        mainUrl: WebUrl((m['mainUrl'] ?? '').toString()),
      );
      _providers[provider.sourceId] = provider;
    }
  }

  /// A short label for the repo owning [sourcePlugin] (matched via the persisted
  /// repo records' file ids), shown to tell same-named sources apart. Null when
  /// no persisted repo claims it — the UI then falls back to the file tag.
  String? _repoLabelFor(String? sourcePlugin) {
    if (sourcePlugin == null || sourcePlugin.isEmpty) return null;
    // Tagged file id ("name@version@tag"): the owning repo is the ONE whose url
    // hashes to that tag — not just any repo that lists the name. This is what
    // makes a phisher install read "Phisher", not whichever repo sorts first.
    if ('@'.allMatches(sourcePlugin).length >= 2) {
      final tag = sourcePlugin.substring(sourcePlugin.lastIndexOf('@') + 1);
      for (final r in _repos) {
        if (csRepoTag(RepoUrl((r['url'] ?? '').toString())) == tag) {
          final nm = (r['name'] ?? '').toString();
          if (nm.isNotEmpty) return nm;
        }
      }
      return null;
    }
    // Legacy un-tagged id: best-effort first repo that lists it.
    for (final r in _repos) {
      final files = r['files'];
      if (files is List && files.any((f) => '$f' == sourcePlugin)) {
        final nm = (r['name'] ?? '').toString();
        if (nm.isNotEmpty) return nm;
      }
    }
    return null;
  }
}
