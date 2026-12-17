import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../profiles/profile_scope.dart';
import 'share_inbox.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One saved web link (ronde 75 Share Extension). Canonical URL
/// only — no fetched title/preview ever attaches to it.
class SavedLink {
  const SavedLink({required this.url, required this.savedAtMs});

  final String url;
  final int savedAtMs;

  String get host => Uri.tryParse(url)?.host ?? url;

  Map<String, Object?> toMap() => {'url': url, 'savedAtMs': savedAtMs};

  static SavedLink? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final url = raw['url'];
    final saved = raw['savedAtMs'];
    if (url is! String) return null;
    // Re-canonicalize on read: a hand-edited/corrupt payload can
    // never resurrect userinfo or tracking parameters.
    final canonical = canonicalSavedUrl(url);
    if (canonical == null) return null;
    return SavedLink(
      url: canonical,
      savedAtMs: saved is num ? saved.toInt() : 0,
    );
  }
}

/// Per-profile saved links from the Share Extension. Local only:
/// not synced, not Spotlight-indexed, never fetched. Own Hive
/// box under a profile-scoped key (default profile = legacy
/// unprefixed key, others `p:<id>::...`, the house scheme), so
/// one profile's links never surface under another. Capped,
/// deduped by canonical URL, newest first.
class SavedLinksStore {
  SavedLinksStore({ProfileId Function()? currentProfileId, int Function()? nowMs})
    : _currentProfileId = currentProfileId,
      _nowMs = nowMs;

  final ProfileId Function()? _currentProfileId;
  final int Function()? _nowMs;

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  static const String boxName = 'saved_links';
  static const String payloadKey = '__saved_links__';
  static const int maxLinks = 200;

  String _scopedKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, payloadKey);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box get _box => Hive.box(boxName);

  /// Bumped on every mutation so the Saved Links screen rebuilds.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Serializes read-modify-write mutations (fix H3): a save and
  /// a remove racing each other must not resurrect/drop entries
  /// by writing back a stale list.
  Future<void> _queue = Future<void>.value();

  Future<T> _enqueue<T>(Future<T> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  List<SavedLink> all() => _read(_profileId);

  List<SavedLink> _read(ProfileId profileId) {
    final raw = _box.get(_scopedKey(profileId));
    if (raw is! List) return const [];
    final seen = <String>{};
    final links = <SavedLink>[];
    for (final entry in raw) {
      final link = SavedLink.fromMap(entry);
      if (link == null || !seen.add(link.url)) continue;
      links.add(link);
    }
    links.sort((a, b) {
      final byTime = b.savedAtMs.compareTo(a.savedAtMs);
      return byTime != 0 ? byTime : a.url.compareTo(b.url);
    });
    return links.take(maxLinks).toList();
  }

  /// Saves [url] (canonicalized again here) for the active
  /// profile. Returns true when a new link landed; a duplicate
  /// refreshes its timestamp instead of doubling. Over-cap
  /// evicts the oldest — stated in the UI copy, never silent
  /// data invention.
  Future<bool> save(String url, {ProfileId? expectedProfileId}) =>
      _enqueue(() => _save(url, expectedProfileId: expectedProfileId));

  Future<bool> _save(String url, {ProfileId? expectedProfileId}) async {
    final canonical = canonicalSavedUrl(url);
    if (canonical == null) return false;
    final profileId = _profileId;
    // Fix H4: a pickup that started under another profile must
    // not save into whichever profile is active by the time the
    // serialized write runs.
    if (expectedProfileId != null && expectedProfileId != profileId) {
      return false;
    }
    final existing = _read(profileId);
    final isNew = existing.every((l) => l.url != canonical);
    final now = _nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final next = [
      SavedLink(url: canonical, savedAtMs: now),
      for (final link in existing)
        if (link.url != canonical) link,
    ].take(maxLinks).toList();
    await _box.put(_scopedKey(profileId), [
      for (final link in next) link.toMap(),
    ]);
    revision.value++;
    return isNew;
  }

  Future<void> remove(String url) => _enqueue(() => _remove(url));

  Future<void> _remove(String url) async {
    final profileId = _profileId;
    final next = [
      for (final link in _read(profileId))
        if (link.url != url) link,
    ];
    await _box.put(_scopedKey(profileId), [
      for (final link in next) link.toMap(),
    ]);
    revision.value++;
  }
}
