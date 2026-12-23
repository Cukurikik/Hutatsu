import 'package:flutter/foundation.dart';
import '../repository/repo_update.dart';
import '../hive/safe_box.dart';
import 'package:hive/hive.dart';

import '../cache/index_cache.dart';
import '../messenger/global_messenger.dart';
import '../models/base_provider.dart';
import '../profiles/profile_sources.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'aniyomi_extension_service.dart';
import 'aniyomi_provider.dart';
import 'aniyomi_update.dart';

// Pindah dari core/provider/provider_manager (RB6 isi ulang 24):
// registry Aniyomi milik modul aniyomi; provider_manager
// re-export agar importir lama utuh, pasangan aniyomi<->provider
// putus (provider->aniyomi tinggal satu arah).
/// Holds all registered Aniyomi source providers — the counterpart to
/// [CloudStreamManager] for the native Aniyomi extension bridge.
///
/// Providers are added at install time via [registerAll] and reloaded on cold
/// start by the guarded boot step in [initDependencies]. All runtime state is
/// in-memory; the persistence record (pkg → apk path) lives in the
/// `'aniyomi_installed'` Hive box managed by [AniyomiExtensionService].
class AniyomiManager extends ChangeNotifier {
  AniyomiManager({this.profiles, Clock? clock, IndexCache? indexCache})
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
  static const String _optOutBox = 'update_optout_aniyomi';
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
  List<AniyomiUpdate> pendingUpdatesFor(WebUrl url) => [
        for (final u in updatesFor(url))
          if (!isUpdateOptedOut(u.pkg)) u,
      ];

  /// Whether the active profile has the extension [pkg].
  bool owns(String pkg) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsAni, pkg);

  bool _owned(BaseProvider p) => p is! AniyomiProvider || owns(p.info.pkg);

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
    final last = await p.removeOwner(ProfileSources.nsAni, pkg);
    if (!last) {
      showGlobalSnack('Removed from this profile');
      notifyListeners();
    }
    return last;
  }

  final Map<String, BaseProvider> _providers = {};

  /// Available updates keyed by repo base URL. Mirrors CloudStreamManager._updates.
  final Map<String, List<AniyomiUpdate>> _updates = {};

  /// Overridable checker (test seam). Defaults to the real service fetch.
  Future<List<AniyomiUpdate>> Function(WebUrl url, Map<String, int> codes)?
  checkerOverride;

  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  /// Installed extension packages → versionCode, derived from registered
  /// Aniyomi providers (first source per pkg wins; all sources share a code).
  Map<String, int> get installedCodes {
    final m = <String, int>{};
    for (final p in _providers.values) {
      if (p is AniyomiProvider) {
        m.putIfAbsent(p.info.pkg, () => p.info.versionCode);
      }
    }
    return m;
  }

  /// Read-only update check for a single repo; stores + notifies. Never throws.
  /// Ronde 55: failed/stale keeps previous updates + unknown mark.
  Future<List<AniyomiUpdate>> checkRepoUpdates(WebUrl url) async {
    final checker =
        checkerOverride ??
        (u, codes) => AniyomiExtensionService().checkRepoForUpdates(RepoUrl(u), codes);
    _indexCache.clearRepoStatus('aniyomi', url);
    try {
      final list = await checker(url, installedCodes);
      if (_indexCache.repoStatus('aniyomi', url) ==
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

  List<AniyomiUpdate> updatesFor(WebUrl url) => _updates[url] ?? const [];

  /// The update for [pkg] across all repos, or null.
  AniyomiUpdate? updateFor(String pkg) {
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

  /// The registered Aniyomi providers (`ani:*` source ids) the ACTIVE profile
  /// has.
  List<BaseProvider> get all => _providers.values.where(_owned).toList();

  /// Every registered provider on the device, whoever has it.
  List<BaseProvider> get allInstalled => _providers.values.toList();

  /// Resolves a provider by its `ani:<sourceId>` identifier, or null when not
  /// installed.
  BaseProvider? get(SourceId sourceId) => _providers[sourceId];

  /// Register [provider] under its [BaseProvider.sourceId]. Replaces any
  /// existing entry with the same id.
  void register(BaseProvider provider) {
    _providers[provider.sourceId] = provider;
    notifyListeners();
  }

  /// Batch-register [providers]; notifies listeners once when non-empty.
  void registerAll(List<BaseProvider> providers) {
    for (final p in providers) {
      _providers[p.sourceId] = p;
    }
    if (providers.isNotEmpty) notifyListeners();
  }

  /// Removes all providers that match [predicate] and notifies listeners when
  /// at least one was removed.  Used by the uninstall flow to remove all
  /// sources that belong to a given extension package.
  void removeWhere(bool Function(BaseProvider provider) predicate) {
    final toRemove = _providers.entries
        .where((e) => predicate(e.value))
        .map((e) => e.key)
        .toList();
    for (final k in toRemove) {
      _providers.remove(k);
    }
    if (toRemove.isNotEmpty) notifyListeners();
  }
}
