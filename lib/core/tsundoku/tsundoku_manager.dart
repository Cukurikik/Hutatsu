import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../repository/repo_update.dart';

import '../cache/index_cache.dart';
import '../profiles/profile_sources.dart';
import '../time/clock.dart';
import '../notify/global_messenger.dart';

import 'tsundoku_extension_service.dart'; // also re-exports tsundoku_source_info.dart
import 'tsundoku_provider.dart';
import 'tsundoku_update.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Holds all registered Tsundoku novel sources — the manga twin of
/// `AniyomiManager` (`lib/core/provider/provider_manager.dart:837`).
///
/// Deliberately duplicated rather than shared (spec Decision 3) so the
/// (frozen) anime path never has to change for a manga change. Lives in its
/// own file under `lib/core/tsundoku/` rather than inside
/// `provider_manager.dart` — that file is a 960-line shared file the anime
/// path depends on, and this manager needs none of its library-private
/// members, so there is no technical reason to risk touching it.
///
/// Stores fully-wired [TsundokuProvider] instances, exactly like [AniyomiManager]
/// stores `AniyomiProvider`s — [TsundokuSourceInfo] was only a placeholder value
/// type until `TsundokuProvider` (M6) existed. The `tsun:<id>` id prefix (spec
/// Decision 1 — not `ani:`, which `sourceTypeOf` hardcodes to anime) is
/// [TsundokuProvider.sourceId] itself, so [register]/[registerAll] key by that
/// directly, same as `AniyomiManager` keys by `AniyomiProvider.sourceId`.
/// [idFor] remains as the standalone namespacing helper (still used by
/// `installFromRepo`-adjacent tests and any caller that only has a raw id).
class TsundokuManager extends ChangeNotifier {
  TsundokuManager({this.profiles, Clock? clock, IndexCache? indexCache})
    : _clock = clock ?? const SystemClock(),
      _indexCache = indexCache ?? IndexCache.shared {
    // Switching profile or editing a list changes what every screen shows.
    profiles?.revision.addListener(notifyListeners);
  }

  /// Which profile has which extension. Null = one shared list (tests). The
  /// extensions are installed once on the device; this only decides what each
  /// profile sees, and may add or remove.
  final ProfileSources? profiles;
  final Clock _clock;
  final IndexCache _indexCache;
  final Set<String> _checkStale = {};
  final Set<String> _checkErrored = {};

  /// Ronde 55: true when the last check for [url] failed or was
  /// served stale, so "no updates" must not be read as up to date.
  bool checkFailedFor(WebUrl url) =>
      _checkStale.contains(url) || _checkErrored.contains(url);

  /// AY25: empat keadaan cek apa adanya (mutakhir/ada/unknown/
  /// gagal) — stale dan gagal tak lagi diringkas satu unknown.
  UpdateCheckState checkStateFor(WebUrl url) => deriveUpdateCheckState(
        stale: _checkStale.contains(url),
        errored: _checkErrored.contains(url),
        updateCount: pendingUpdatesFor(url).length,
      );

  // AY25 opt-out per item: pkg yang pengguna kecualikan dari
  // update-all. Persisten Hive box-guarded (dibuka malas saat
  // toggle pertama), in-memory bila box belum bisa dibuka.
  static const String _optOutBox = 'update_optout_tsundoku';
  final Set<String> _optedOutPkgs = {};
  bool _optOutLoaded = false;

  void _loadOptOuts() {
    if (_optOutLoaded || !Hive.isBoxOpen(_optOutBox)) return;
    _optOutLoaded = true;
    final raw = Hive.box(_optOutBox).get('pkgs');
    if (raw is List) _optedOutPkgs.addAll(raw.map((e) => '$e'));
  }

  /// Buka box opt-out (UI memanggil sebelum toggle pertama).
  Future<void> ensureUpdateOptOutBox() async {
    if (!Hive.isBoxOpen(_optOutBox)) await openBoxSafely(_optOutBox);
    _loadOptOuts();
  }

  bool isUpdateOptedOut(String pkg) {
    _loadOptOuts();
    return _optedOutPkgs.contains(pkg);
  }

  Future<void> setUpdateOptedOut(String pkg, bool optedOut) async {
    _loadOptOuts();
    if (optedOut) {
      _optedOutPkgs.add(pkg);
    } else {
      _optedOutPkgs.remove(pkg);
    }
    notifyListeners();
    // Persist hanya bila box terbuka (pola LangPrefs); pembukaan
    // box lewat ensureUpdateOptOutBox dari UI saat Hive siap.
    if (Hive.isBoxOpen(_optOutBox)) {
      _optOutLoaded = true;
      await Hive.box(_optOutBox).put('pkgs', _optedOutPkgs.toList());
    }
  }

  /// Update pending sesudah opt-out per item dikeluarkan.
  List<TsundokuUpdate> pendingUpdatesFor(WebUrl url) => [
        for (final u in updatesFor(url))
          if (!isUpdateOptedOut(u.pkg)) u,
      ];

  /// Whether the active profile has the extension [pkg].
  bool owns(String pkg) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsTsundoku, pkg);

  /// Take [pkg] off the active profile's list. True when nobody has it any
  /// more, so the caller can delete the APK and drop the providers; false when
  /// another profile still has it and nothing on the device should change.
  /// While the profile is on the main profile's list it only says so and
  /// returns false.
  Future<bool> releaseExtension(String pkg) async {
    final p = profiles;
    if (p == null) return true;
    if (p.isLocked) {
      showGlobalSnack("This profile uses the main profile's sources.");
      return false;
    }
    final last = await p.removeOwner(ProfileSources.nsTsundoku, pkg);
    if (!last) {
      showGlobalSnack('Removed from this profile');
      notifyListeners();
    }
    return last;
  }

  final Map<String, TsundokuProvider> _sources = {};

  /// Available updates keyed by repo base URL. Mirrors AniyomiManager._updates.
  final Map<String, List<TsundokuUpdate>> _updates = {};

  /// Overridable checker (test seam). Defaults to the real service fetch.
  Future<List<TsundokuUpdate>> Function(WebUrl url, Map<String, int> codes)?
  checkerOverride;

  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  /// Namespaces a native `Source.id` as `tsun:<id>` (spec Decision 1).
  static String idFor(SourceNumericId sourceId) => 'tsun:$sourceId';

  /// Installed extension packages → versionCode, derived from registered
  /// Tsundoku sources (first source per pkg wins; all sources share a code).
  Map<String, int> get installedCodes {
    final m = <String, int>{};
    for (final s in _sources.values) {
      m.putIfAbsent(s.pkg, () => s.versionCode);
    }
    return m;
  }

  /// Read-only update check for a single repo; stores + notifies. Never throws.
  /// Ronde 55: a failed/stale check keeps the previous update
  /// list and marks [checkFailedFor] instead of clearing it and
  /// looking up to date.
  Future<List<TsundokuUpdate>> checkRepoUpdates(WebUrl url) async {
    final checker =
        checkerOverride ??
        (u, codes) => TsundokuExtensionService().checkRepoForUpdates(RepoUrl(u), codes);
    _indexCache.clearRepoStatus('tsundoku', url);
    try {
      final list = await checker(url, installedCodes);
      if (_indexCache.repoStatus('tsundoku', url) ==
          IndexCacheFreshness.stale) {
        _checkStale.add(url);
      } else {
        _checkStale.remove(url);
      }
      _checkErrored.remove(url);
      if (list.isEmpty) {
        _updates.remove(url);
      } else {
        _updates[url] = list;
      }
      notifyListeners();
      return list;
    } catch (_) {
      _checkErrored.add(url);
      notifyListeners();
      return const [];
    }
  }

  List<TsundokuUpdate> updatesFor(WebUrl url) => _updates[url] ?? const [];

  /// The update for [pkg] across all repos, or null.
  TsundokuUpdate? updateFor(String pkg) {
    for (final list in _updates.values) {
      for (final u in list) {
        if (u.pkg == pkg) return u;
      }
    }
    return null;
  }

  int get updateCount => _updates.keys.fold(
      0, (a, url) => a + pendingUpdatesFor(WebUrl(url)).length);

  /// Checks every repo URL. TTL-debounced (30 min) unless [force]. Returns the
  /// total update count. Never throws.
  Future<int> checkAllUpdates(
    List<RepoUrl> repoUrls, {
    bool force = false,
  }) async {
    final last = _lastUpdateCheck;
    if (!force &&
        last != null &&
        _clock.now().difference(last) < _updatesTtl) {
      return updateCount;
    }
    var proven = false;
    for (final url in repoUrls) {
      if (url.isEmpty) continue;
      await checkRepoUpdates(WebUrl(url));
      if (!checkFailedFor(WebUrl(url))) proven = true;
    }
    // Ronde 55: the debounce only advances after at least one
    // repo actually proved current; an all-failed sweep retries
    // on the next explicit check instead of hiding for 30 min.
    if (proven) _lastUpdateCheck = _clock.now();
    return updateCount;
  }

  /// Drops [pkg] from all repos' update lists (after a successful update).
  void clearUpdatesForPkg(String pkg) {
    var changed = false;
    for (final url in _updates.keys.toList()) {
      final filtered = _updates[url]!.where((u) => u.pkg != pkg).toList();
      if (filtered.length != _updates[url]!.length) changed = true;
      if (filtered.isEmpty) {
        _updates.remove(url);
      } else {
        _updates[url] = filtered;
      }
    }
    if (changed) notifyListeners();
  }

  /// The registered Tsundoku providers (`tsun:*` source ids) the ACTIVE profile
  /// has.
  List<TsundokuProvider> get all =>
      _sources.values.where((p) => owns(p.pkg)).toList();

  /// Every registered provider on the device, whoever has it.
  List<TsundokuProvider> get allInstalled => _sources.values.toList();

  /// Resolves a provider by its `tsun:<sourceId>` identifier, or null when
  /// not installed.
  TsundokuProvider? get(SourceId sourceId) => _sources[sourceId];

  /// Register [provider] under its [TsundokuProvider.sourceId]. Replaces any
  /// existing entry with the same id.
  void register(TsundokuProvider provider) {
    _sources[provider.sourceId] = provider;
    notifyListeners();
  }

  /// Batch-register [providers]; notifies listeners once when non-empty.
  void registerAll(List<TsundokuProvider> providers) {
    for (final p in providers) {
      _sources[p.sourceId] = p;
    }
    if (providers.isNotEmpty) notifyListeners();
  }

  /// Removes all providers that match [predicate] and notifies listeners when
  /// at least one was removed. Used by the uninstall flow to remove all
  /// sources that belong to a given extension package.
  void removeWhere(bool Function(TsundokuProvider provider) predicate) {
    final toRemove = _sources.entries
        .where((e) => predicate(e.value))
        .map((e) => e.key)
        .toList();
    for (final k in toRemove) {
      _sources.remove(k);
    }
    if (toRemove.isNotEmpty) notifyListeners();
  }
}
