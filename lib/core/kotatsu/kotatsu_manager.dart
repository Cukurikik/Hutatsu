import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../cache/index_cache.dart';
import '../hive/safe_box.dart';
import '../profiles/profile_sources.dart';
import '../time/clock.dart';
import '../notify/global_messenger.dart';
import 'kotatsu_extension_service.dart';
import 'kotatsu_provider.dart';
import 'kotatsu_update.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Registry of Kotatsu plugin sources (ronde 57).
///
/// One JAR carries hundreds of parsers, so registration is
/// per-source opt-in: [allInstalled] is every source the
/// verified JARs expose, [all] is only the ones the user
/// enabled (persisted in `kotatsu_enabled`) that the active
/// profile owns. Profile ownership is per artifact
/// (`<repoTag>@<pkg>`), never per source, so forget/release
/// cannot leave orphan source owners behind.
class KotatsuManager extends ChangeNotifier {
  KotatsuManager({this.profiles, Clock? clock, IndexCache? indexCache})
    : _clock = clock ?? const SystemClock(),
      _indexCache = indexCache ?? IndexCache.shared {
    profiles?.revision.addListener(notifyListeners);
  }

  final ProfileSources? profiles;
  final Clock _clock;
  final IndexCache _indexCache;
  final Set<String> _checkFailed = {};
  final Map<String, KotatsuProvider> _sources = {};
  final Map<String, List<KotatsuUpdate>> _updates = {};
  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  static const String enabledBoxName = 'kotatsu_enabled';

  Future<List<KotatsuUpdate>> Function(WebUrl url, Map<String, int> codes)?
  checkerOverride;

  bool checkFailedFor(WebUrl url) => _checkFailed.contains(url);

  bool owns(String artifactKey) =>
      profiles == null ||
      profiles!.isVisible(ProfileSources.nsKotatsu, artifactKey);

  Future<bool> releaseExtension(String artifactKey) async {
    final p = profiles;
    if (p == null) return true;
    if (p.isLocked) {
      showGlobalSnack("This profile uses the main profile's sources.");
      return false;
    }
    final last = await p.removeOwner(
      ProfileSources.nsKotatsu,
      artifactKey,
    );
    if (!last) {
      showGlobalSnack('Removed from this profile');
      notifyListeners();
    }
    return last;
  }

  // ── enable per source ──────────────────────────────────────

  static Future<Box<dynamic>?> _enabledBox() async {
    try {
      return Hive.isBoxOpen(enabledBoxName)
          ? Hive.box<dynamic>(enabledBoxName)
          : await openBoxSafely<dynamic>(enabledBoxName);
    } catch (_) {
      return null;
    }
  }

  static Set<String> _enabledKeys(Box<dynamic>? box, String artifactKey) {
    final raw = box?.get(artifactKey);
    if (raw is List) return raw.map((e) => '$e').toSet();
    return {};
  }

  bool isEnabled(KotatsuProvider provider) {
    if (!Hive.isBoxOpen(enabledBoxName)) return false;
    return _enabledKeys(
      Hive.box<dynamic>(enabledBoxName),
      provider.artifactKey,
    ).contains(provider.info.runtimeKey);
  }

  Future<void> setEnabled(KotatsuProvider provider, bool enabled) async {
    // A profile on the main profile's list must not change the
    // main profile's enabled set (Shosetsu _requireOwnList
    // pattern, review R57 MEDIUM-2). Guarded here, not only in
    // the switch UI, so no caller can bypass it.
    if (profiles?.isLocked ?? false) {
      throw const SourcesLockedException();
    }
    final box = await _enabledBox();
    if (box == null) return;
    final keys = _enabledKeys(box, provider.artifactKey);
    if (enabled) {
      keys.add(provider.info.runtimeKey);
    } else {
      keys.remove(provider.info.runtimeKey);
    }
    await box.put(provider.artifactKey, keys.toList()..sort());
    notifyListeners();
  }

  /// Drops the enabled set of one artifact (uninstall).
  static Future<void> forgetEnabled(String artifactKey) async {
    final box = await _enabledBox();
    await box?.delete(artifactKey);
  }

  // ── registry ───────────────────────────────────────────────

  /// Enabled sources the active profile owns: what catalogue,
  /// search and the switcher see (NSFW gate applies on top via
  /// `info.nsfw` at those surfaces).
  List<KotatsuProvider> get all => _sources.values
      .where((p) => owns(p.artifactKey) && isEnabled(p))
      .toList();

  /// Every registered source on the device, enabled or not.
  List<KotatsuProvider> get allInstalled => _sources.values.toList();

  KotatsuProvider? get(SourceId sourceId) => _sources[sourceId];

  void register(KotatsuProvider provider) {
    _sources[provider.sourceId] = provider;
    notifyListeners();
  }

  void registerAll(List<KotatsuProvider> providers) {
    for (final p in providers) {
      _sources[p.sourceId] = p;
    }
    if (providers.isNotEmpty) notifyListeners();
  }

  void removeWhere(bool Function(KotatsuProvider provider) predicate) {
    final toRemove = _sources.entries
        .where((e) => predicate(e.value))
        .map((e) => e.key)
        .toList();
    for (final k in toRemove) {
      _sources.remove(k);
    }
    if (toRemove.isNotEmpty) notifyListeners();
  }

  // ── updates ────────────────────────────────────────────────

  /// Installed artifacts -> index code, from registered sources
  /// (first source per artifact wins; all share the code).
  Map<String, int> get installedCodes {
    final m = <String, int>{};
    for (final s in _sources.values) {
      m.putIfAbsent(s.artifactKey, () => s.versionCode);
    }
    return m;
  }

  Future<List<KotatsuUpdate>> checkRepoUpdates(WebUrl url) async {
    final checker =
        checkerOverride ??
        (u, codes) =>
            KotatsuExtensionService().checkRepoForUpdates(RepoUrl(u), codes);
    _indexCache.clearRepoStatus('kotatsu', url);
    try {
      final list = await checker(url, installedCodes);
      if (_indexCache.repoStatus('kotatsu', url) ==
          IndexCacheFreshness.stale) {
        _checkFailed.add(url);
      } else {
        _checkFailed.remove(url);
      }
      if (list.isEmpty) {
        _updates.remove(url);
      } else {
        _updates[url] = list;
      }
      notifyListeners();
      return list;
    } catch (_) {
      _checkFailed.add(url);
      notifyListeners();
      return const [];
    }
  }

  List<KotatsuUpdate> updatesFor(WebUrl url) => _updates[url] ?? const [];

  KotatsuUpdate? updateFor(String artifactKey) {
    for (final list in _updates.values) {
      for (final u in list) {
        if (u.artifactKey == artifactKey) return u;
      }
    }
    return null;
  }

  int get updateCount => _updates.values.fold(0, (a, l) => a + l.length);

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

  void clearUpdatesForArtifact(String artifactKey) {
    var changed = false;
    for (final url in _updates.keys.toList()) {
      final filtered = _updates[url]!
          .where((u) => u.artifactKey != artifactKey)
          .toList();
      if (filtered.length != _updates[url]!.length) changed = true;
      if (filtered.isEmpty) {
        _updates.remove(url);
      } else {
        _updates[url] = filtered;
      }
    }
    if (changed) notifyListeners();
  }
}
