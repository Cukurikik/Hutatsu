import 'package:flutter/foundation.dart';

import '../cache/index_cache.dart';
import '../profiles/profile_sources.dart';
import '../time/clock.dart';
import '../ui/global_messenger.dart';

import 'ireader_extension_service.dart'; // also re-exports ireader_source_info.dart
import 'ireader_provider.dart';
import 'ireader_update.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Holds all registered IReader novel sources — the novel twin of
/// `AniyomiManager` (`lib/core/provider/provider_manager.dart:837`).
///
/// Deliberately duplicated rather than shared (spec Decision 3) so the
/// (frozen) anime path never has to change for a novel change. Lives in its
/// own file under `lib/core/ireader/` rather than inside
/// `provider_manager.dart` — that file is a 960-line shared file the anime
/// path depends on, and this manager needs none of its library-private
/// members, so there is no technical reason to risk touching it.
///
/// Stores fully-wired [IReaderProvider] instances, exactly like [AniyomiManager]
/// stores `AniyomiProvider`s — [IReaderSourceInfo] was only a placeholder value
/// type until `IReaderProvider` (M6) existed. The `iread:<id>` id prefix (spec
/// Decision 1 — not `ani:`, which `sourceTypeOf` hardcodes to anime) is
/// [IReaderProvider.sourceId] itself, so [register]/[registerAll] key by that
/// directly, same as `AniyomiManager` keys by `AniyomiProvider.sourceId`.
/// [idFor] remains as the standalone namespacing helper (still used by
/// `installFromRepo`-adjacent tests and any caller that only has a raw id).
class IReaderManager extends ChangeNotifier {
  IReaderManager({this.profiles, Clock? clock, IndexCache? indexCache})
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
  final Set<String> _checkFailed = {};

  /// Ronde 55: true when the last check for [url] failed or was
  /// served stale, so "no updates" must not be read as up to date.
  bool checkFailedFor(WebUrl url) => _checkFailed.contains(url);

  /// Whether the active profile has the extension [pkg].
  bool owns(String pkg) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsIReader, pkg);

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
    final last = await p.removeOwner(ProfileSources.nsIReader, pkg);
    if (!last) {
      showGlobalSnack('Removed from this profile');
      notifyListeners();
    }
    return last;
  }

  final Map<String, IReaderProvider> _sources = {};

  /// Available updates keyed by repo base URL. Mirrors AniyomiManager._updates.
  final Map<String, List<IReaderUpdate>> _updates = {};

  /// Overridable checker (test seam). Defaults to the real service fetch.
  Future<List<IReaderUpdate>> Function(WebUrl url, Map<String, int> codes)?
  checkerOverride;

  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  /// Namespaces a native `Source.id` as `iread:<id>` (spec Decision 1).
  static String idFor(SourceNumericId sourceId) => 'iread:$sourceId';

  /// Installed extension packages → versionCode, derived from registered
  /// IReader sources (first source per pkg wins; all sources share a code).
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
  Future<List<IReaderUpdate>> checkRepoUpdates(WebUrl url) async {
    final checker =
        checkerOverride ??
        (u, codes) => IReaderExtensionService().checkRepoForUpdates(RepoUrl(u), codes);
    _indexCache.clearRepoStatus('ireader', url);
    try {
      final list = await checker(url, installedCodes);
      if (_indexCache.repoStatus('ireader', url) ==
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

  List<IReaderUpdate> updatesFor(WebUrl url) => _updates[url] ?? const [];

  /// The update for [pkg] across all repos, or null.
  IReaderUpdate? updateFor(String pkg) {
    for (final list in _updates.values) {
      for (final u in list) {
        if (u.pkg == pkg) return u;
      }
    }
    return null;
  }

  int get updateCount => _updates.values.fold(0, (a, l) => a + l.length);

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

  /// The registered IReader providers (`iread:*` source ids) the ACTIVE profile
  /// has.
  List<IReaderProvider> get all =>
      _sources.values.where((p) => owns(p.pkg)).toList();

  /// Every registered provider on the device, whoever has it.
  List<IReaderProvider> get allInstalled => _sources.values.toList();

  /// Resolves a provider by its `iread:<sourceId>` identifier, or null when
  /// not installed.
  IReaderProvider? get(SourceId sourceId) => _sources[sourceId];

  /// Register [provider] under its [IReaderProvider.sourceId]. Replaces any
  /// existing entry with the same id.
  void register(IReaderProvider provider) {
    _sources[provider.sourceId] = provider;
    notifyListeners();
  }

  /// Batch-register [providers]; notifies listeners once when non-empty.
  void registerAll(List<IReaderProvider> providers) {
    for (final p in providers) {
      _sources[p.sourceId] = p;
    }
    if (providers.isNotEmpty) notifyListeners();
  }

  /// Removes all providers that match [predicate] and notifies listeners when
  /// at least one was removed. Used by the uninstall flow to remove all
  /// sources that belong to a given extension package.
  void removeWhere(bool Function(IReaderProvider provider) predicate) {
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
