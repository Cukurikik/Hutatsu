import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/hive/safe_box.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/provider/provider_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Offline Detail cache: the last successfully loaded Detail page, kept on
/// disk so metadata, the episode/chapter list and the viewer's progress
/// stay readable with no network at all.
///
/// Fail-closed by construction, same shape as the other Detail gates:
/// - identity-scoped: an entry belongs to one owner+profile and is never
///   read back under another (profile switch = re-gate, not a leak);
/// - incognito never reads or writes it (no trace, either direction);
/// - an adult title (flagged, seeded adult by the tapped row, carrying an
///   adult genre/tag, or served by an NSFW-flagged source) is only
///   stored/read while the adult gate is open: profile loaded, not Kids,
///   adult metadata allowed, NSFW toggle on. The gate is re-read after
///   every await on both paths, so a flip mid-write deletes the entry
///   rather than leaving it behind;
/// - nothing that can play or authenticate is stored: cover headers are
///   dropped whole, credential-shaped keys and signed-URL parameters
///   (query, fragment, matrix `;` params) are stripped recursively,
///   stream URLs are blanked wherever they appear, and episode rows keep
///   their page URL only. The lookup URL itself is never persisted — the
///   Hive key and the envelope carry only its SHA-256, so a signed page
///   URL cannot leak its token through the key. Entries written by the
///   v1 format (verbatim URL) are purged on first contact;
/// - bounded per identity: per-entry and total byte caps (keys counted)
///   plus an entry-count cap, with oldest-first eviction inside the
///   owner's own entries only; an entry too big to keep is not kept;
/// - corruption is a cache miss, never a crash: anything that does not
///   decode exactly as written is deleted and reported as absent, and a
///   decoded payload is re-sanitized before it is served, so a tampered
///   entry cannot smuggle back what the writer stripped;
/// - the Hive file is excluded from Android Auto Backup and device
///   transfer (companion_backup_rules / companion_extraction_rules), so a
///   snapshot cannot ride a backup onto another device or profile.
class DetailOfflineGate {
  const DetailOfflineGate({
    required this.identity,
    required this.profileLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultMetadataAllowed,
    required this.nsfwAllowed,
  });

  /// Closed gate: no identity, nothing may be read or written.
  static const DetailOfflineGate closed = DetailOfflineGate(
    identity: '',
    profileLoaded: false,
    isKids: true,
    incognito: true,
    adultMetadataAllowed: false,
    nsfwAllowed: false,
  );

  /// Owner+profile the entry belongs to. Empty when unknown.
  final String identity;
  final bool profileLoaded;
  final bool isKids;
  final bool incognito;
  final bool adultMetadataAllowed;
  final bool nsfwAllowed;

  bool get _baseOpen => profileLoaded && identity.isNotEmpty && !incognito;

  bool get adultOpen =>
      _baseOpen && !isKids && adultMetadataAllowed && nsfwAllowed;

  /// Whether a title classified [adult] may cross the cache boundary now.
  bool allows({required bool adult}) => adult ? adultOpen : _baseOpen;
}

/// Genre/tag spellings that classify a title adult for cache purposes,
/// compared trimmed, lower-cased and space-free (`18 +` counts too).
const Set<String> _adultGenres = {
  'hentai',
  'adult',
  'adultonly',
  'adultsonly',
  'nsfw',
  '18+',
  'r18',
  'r18+',
  'erotica',
  'erotic',
  'porn',
  'pornographic',
  'pornography',
  'mature',
  'mature18+',
  'maturecontent',
  'xxx',
  'xrated',
};

bool _isAdultGenre(String genre) => _adultGenres.contains(
  genre
      .trim()
      .toLowerCase()
      .replaceAll(' ', '')
      .replaceAll('-', '')
      .replaceAll('_', ''),
);

/// Adult classification for cache purposes. The tapped row's flag and the
/// source's own NSFW flag count too: a source that drops `isAdult` on the
/// detail fetch must not launder an adult title into the general bucket,
/// and a title served by an NSFW-flagged source is adult whatever its
/// own metadata claims.
bool detailOfflineIsAdult(
  MediaDetail detail, {
  bool seedAdult = false,
  bool sourceAdult = false,
}) =>
    seedAdult ||
    sourceAdult ||
    detail.isAdult ||
    detail.genres.any(_isAdultGenre) ||
    detail.tags.any((t) => _isAdultGenre(t.name));

/// Whether [sourceId] is advertised NSFW by a cached repo manifest.
/// Ecosystems without a central id→flag lookup (CloudStream, Mihon, …)
/// rely on the row seed, `isAdult` and the genre check instead. A lookup
/// that throws classifies adult: unknown is not clean.
bool currentDetailOfflineSourceIsAdult(String sourceId) {
  if (sourceId.isEmpty) return false;
  try {
    if (!sl.isRegistered<ProviderRegistry>()) return false;
    return sl<ProviderRegistry>().nsfwSourceIds().contains(
      SourceId(sourceId),
    );
  } catch (_) {
    return true;
  }
}

/// One persisted Detail snapshot.
class DetailOfflineSnapshot {
  const DetailOfflineSnapshot({
    required this.detail,
    required this.savedAt,
    required this.category,
    required this.selectedSeason,
    required this.adult,
    this.progress,
    this.identity = '',
  });

  final MediaDetail detail;
  final DateTime savedAt;
  final String category;
  final int selectedSeason;
  final bool adult;

  /// Tracker progress (episodes/chapters completed) as last known online.
  /// Local resume/read progress lives in its own stores and is already
  /// readable offline; this covers the tracker count, which is not.
  final int? progress;

  /// Identity the snapshot was read under. The screen re-gates against
  /// this before showing it: a flip between the cache read and the paint
  /// must not display one identity's snapshot under another. Empty (a
  /// hand-built snapshot) never matches a live identity — fail-closed.
  final String identity;

  Duration ageAt(DateTime now) => now.difference(savedAt);
}

/// Storage seam so tests can run against memory and the app against Hive.
abstract interface class DetailOfflineStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<Map<String, String>> readAll();
  Future<List<String>> keys();
}

class HiveDetailOfflineStore implements DetailOfflineStore {
  static const String boxName = 'detail_offline_cache';

  Future<Box<String>> _box() async => Hive.isBoxOpen(boxName)
      ? Hive.box<String>(boxName)
      : openBoxSafely<String>(boxName);

  @override
  Future<String?> read(String key) async => (await _box()).get(key);

  @override
  Future<void> write(String key, String value) async =>
      (await _box()).put(key, value);

  @override
  Future<void> delete(String key) async => (await _box()).delete(key);

  @override
  Future<Map<String, String>> readAll() async {
    final box = await _box();
    return {
      for (final k in box.keys)
        if (k is String) k: box.get(k) ?? '',
    };
  }

  @override
  Future<List<String>> keys() async => [
    for (final k in (await _box()).keys)
      if (k is String) k,
  ];
}

class DetailOfflineCache {
  DetailOfflineCache({
    DetailOfflineStore? store,
    DetailOfflineGate Function()? gate,
    DateTime Function()? now,
    bool Function(String sourceId)? sourceIsAdult,
    this.maxEntries = 60,
    this.maxTotalBytes = 8 * 1024 * 1024,
    this.maxEntryBytes = 512 * 1024,
    this.maxAge = const Duration(days: 90),
  }) : _store = store ?? HiveDetailOfflineStore(),
       _gate = gate ?? currentDetailOfflineGate,
       _now = now ?? DateTime.now,
       _sourceIsAdult = sourceIsAdult ?? currentDetailOfflineSourceIsAdult;

  final DetailOfflineStore _store;
  final DetailOfflineGate Function() _gate;
  final DateTime Function() _now;
  final bool Function(String sourceId) _sourceIsAdult;
  final int maxEntries;
  final int maxTotalBytes;
  final int maxEntryBytes;
  final Duration maxAge;

  DetailOfflineGate get gate => _gate();

  /// The cache clock, so callers stamp fetched content on the same clock
  /// the cache validates stamps against.
  DateTime clockNow() => _now();

  /// Serializes persists inside this instance: enrichment, progress and
  /// season writes race each other, and an older payload landing last
  /// must not overwrite a newer one. Across instances (every Detail
  /// cubit builds its own cache over the same Hive box) the atomic
  /// stamp claim below is the wall — a global queue would let one
  /// stuck store write block every later persist in the app.
  Future<void> _persistChain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() body) {
    final run = _persistChain.then((_) => body());
    _persistChain = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Newest payload claimed per key, across all cache instances. The
  /// claim is taken synchronously (no await between check and claim),
  /// so it is atomic in Dart's single isolate: a payload older than
  /// the claim never writes, and a payload that lands after a newer
  /// claim restores the newer encoded payload instead of leaving its
  /// own stale bytes on disk. Bounded; evicting the oldest claims only
  /// reopens the race for keys idle long enough to fall out.
  static final Map<String, ({int stampMs, String encoded})> _latestClaim =
      {};

  /// Claims are scoped to the underlying box: Hive-backed instances
  /// share one scope, an injected store is its own scope.
  String _claimKey(String key) => _store is HiveDetailOfflineStore
      ? 'hive|$key'
      : '${identityHashCode(_store)}|$key';

  void _claim(String key, int stampMs, String encoded) {
    final claimKey = _claimKey(key);
    _latestClaim.remove(claimKey);
    _latestClaim[claimKey] = (stampMs: stampMs, encoded: encoded);
    while (_latestClaim.length > 1000) {
      _latestClaim.remove(_latestClaim.keys.first);
    }
  }

  /// After writing a payload stamped [stampMs] under [key], restore a
  /// newer claimed payload if one was claimed while our write was in
  /// flight (it may have landed and been overwritten by us). Returns
  /// whether we were superseded.
  Future<bool> _restoreIfSuperseded(String key, int stampMs) async {
    var superseded = false;
    while (true) {
      final latest = _latestClaim[_claimKey(key)];
      if (latest == null || latest.stampMs <= stampMs) return superseded;
      superseded = true;
      final existing = await _store.read(key);
      if (existing != null && _savedAtMsOf(existing) >= latest.stampMs) {
        return superseded;
      }
      await _store.write(key, latest.encoded);
      if (_latestClaim[_claimKey(key)]?.stampMs == latest.stampMs) {
        return superseded;
      }
    }
  }

  static String _urlHash(String url) =>
      sha256.convert(utf8.encode(url)).toString();

  /// The lookup URL is hashed, never stored: a signed page URL in the key
  /// or the envelope would persist its token verbatim.
  static String _key(
    String identity,
    String sourceId,
    String url,
    String category,
  ) =>
      'v2|${Uri.encodeComponent(identity)}|${Uri.encodeComponent(sourceId)}'
      '|${Uri.encodeComponent(category)}|${_urlHash(url)}';

  /// v1 entries keyed (and enveloped) the raw URL. Delete them on sight,
  /// whichever identity they belong to — the token in the key is the leak.
  Future<void> _purgeLegacy() async {
    for (final k in await _store.keys()) {
      if (k.startsWith('v1|')) await _store.delete(k);
    }
  }

  /// Reads the snapshot for this title/category, or null when absent,
  /// gated out, expired or corrupt. Never throws.
  Future<DetailOfflineSnapshot?> read({
    required String sourceId,
    required String url,
    required String category,
  }) async {
    try {
      final g = gate;
      // Even under incognito/Kids: deleting a legacy entry that carries
      // a raw URL is removing a trace, not reading one. Skipped only
      // before a profile loads, when storage may not be ready at all.
      if (g.profileLoaded) await _purgeLegacy();
      if (!g.allows(adult: false)) return null;
      final key = _key(g.identity, sourceId, url, category);
      final raw = await _store.read(key);
      if (raw == null) return null;
      final snap = _decode(raw, sourceId, url, category, g.identity);
      if (snap == null) {
        await _store.delete(key);
        return null;
      }
      // Re-gate on the decoded classification, and re-read the gate: a
      // profile/incognito/NSFW flip during the await must not let an
      // adult title (or another profile's entry) through.
      final g2 = gate;
      if (g2.identity != g.identity || !g2.allows(adult: snap.adult)) {
        return null;
      }
      return snap;
    } catch (_) {
      return null;
    }
  }

  /// Persists [detail] under the current identity. Returns false when the
  /// gate is closed for this title, the entry exceeds the size cap, a
  /// newer-stamped entry already sits under the key, or the gate flipped
  /// shut while the write was in flight (the entry is then deleted).
  /// [savedAt] is when the content was fetched, not when this persist
  /// happens — season/progress/enrichment re-persists pass the fetch
  /// stamp so stale content never looks fresh. Never throws.
  Future<bool> write({
    required MediaDetail detail,
    required String category,
    String? keySourceId,
    String? keyUrl,
    required int selectedSeason,
    bool seedAdult = false,
    bool? sourceAdult,
    int? progress,
    DateTime? savedAt,
    String? expectedIdentity,
  }) {
    return _serialized(() async {
      try {
        final g0 = gate;
        if (g0.profileLoaded) await _purgeLegacy();
        final srcId = keySourceId ?? detail.sourceId;
        // Both spellings of the source are checked: keySourceId='' (the
        // title was opened without a source id) must not skip the NSFW
        // check for detail.sourceId, the source that served it. An
        // explicit sourceAdult:false cannot downgrade a flagged source.
        final srcAdult =
            (sourceAdult ?? false) ||
            _sourceIsAdult(srcId) ||
            _sourceIsAdult(detail.sourceId);
        final adult = detailOfflineIsAdult(
          detail,
          seedAdult: seedAdult,
          sourceAdult: srcAdult,
        );
        final g = gate;
        // Bound to the identity the fetch started under: a flip while
        // the fetch (or this queued persist) was in flight must not
        // write the content into the new identity's bucket.
        if (expectedIdentity != null && g.identity != expectedIdentity) {
          return false;
        }
        if (!g.allows(adult: adult)) return false;
        // A fetch stamp ahead of the clock (clock moved back between
        // fetch and persist) would decode as corrupt; clamp to now.
        final fetchedAt = savedAt ?? _now();
        final stamp = fetchedAt.isAfter(_now()) ? _now() : fetchedAt;
        final encoded = _encode(
          detail: detail,
          category: category,
          selectedSeason: selectedSeason,
          adult: adult,
          seedAdult: seedAdult,
          sourceAdult: srcAdult,
          progress: progress == null ? null : (progress < 0 ? 0 : progress),
          savedAt: stamp,
          keySourceId: srcId,
          keyUrl: keyUrl ?? detail.url,
        );
        if (utf8.encode(encoded).length > maxEntryBytes) return false;
        final key = _key(g.identity, srcId, keyUrl ?? detail.url, category);
        final stampMs = stamp.millisecondsSinceEpoch;
        // Atomic stamp claim across instances: an older payload must
        // not overwrite a newer snapshot (raced persists, a slow
        // enrichment landing after a refresh), even when the newer
        // payload has claimed but not yet landed.
        final claimed = _latestClaim[_claimKey(key)];
        if (claimed != null && claimed.stampMs > stampMs) return false;
        _claim(key, stampMs, encoded);
        final existing = await _store.read(key);
        if (existing != null && _savedAtMsOf(existing) > stampMs) {
          return false;
        }
        await _store.write(key, encoded);
        if (await _restoreIfSuperseded(key, stampMs)) return false;
        final kept = await _evict(keepKey: key);
        if (!kept) return false;
        // Re-gate after the awaits: a profile/Kids/incognito/NSFW flip
        // mid-write must not leave this entry behind for the next read.
        final g2 = gate;
        if (g2.identity != g.identity || !g2.allows(adult: adult)) {
          await _store.delete(key);
          return false;
        }
        return true;
      } catch (_) {
        return false;
      }
    });
  }

  /// Updates only the view progress (season / tracker count) of an
  /// existing entry, keeping its original save stamp — moving through a
  /// cached page must not make stale data look fresh. A gate flip during
  /// the update deletes the entry instead of leaving it written.
  Future<void> updateProgress({
    required String sourceId,
    required String url,
    required String category,
    int? selectedSeason,
    int? progress,
    bool clearProgress = false,
  }) async {
    try {
      // Identity of origin, captured before the read: the update may sit
      // in the persist queue while the profile/Kids/incognito/NSFW gate
      // flips, and writing then would file this identity's snapshot
      // under the new identity's key.
      final originIdentity = gate.identity;
      final snap = await read(sourceId: sourceId, url: url, category: category);
      if (snap == null) return;
      await _serialized(() async {
        final key = _key(originIdentity, sourceId, url, category);
        final g = gate;
        if (g.identity != originIdentity || !g.allows(adult: snap.adult)) {
          // Flip while queued: cancel, and delete the origin entry
          // rather than leave it written under a gate that just closed
          // (same fail-closed shape as a flip mid-write). Only the exact
          // snapshot we read is deleted — a newer entry that replaced
          // it while we queued is not ours to remove.
          final existing = await _store.read(key);
          if (existing != null &&
              _savedAtMsOf(existing) == snap.savedAt.millisecondsSinceEpoch) {
            await _store.delete(key);
          }
          return;
        }
        // A newer snapshot landed (or claimed) while we queued: our
        // stale copy must not overwrite it with only the progress
        // field moved.
        final snapStampMs = snap.savedAt.millisecondsSinceEpoch;
        final claimed = _latestClaim[_claimKey(key)];
        if (claimed != null && claimed.stampMs > snapStampMs) return;
        final existing = await _store.read(key);
        if (existing != null && _savedAtMsOf(existing) > snapStampMs) {
          return;
        }
        final encoded = _encode(
          detail: snap.detail,
          category: category,
          selectedSeason: selectedSeason ?? snap.selectedSeason,
          adult: snap.adult,
          // The snapshot's classification already folds seed/source in;
          // re-assert it so the redundant flags cannot be downgraded by
          // a progress-only rewrite.
          seedAdult: snap.adult,
          sourceAdult: snap.adult,
          progress: clearProgress
              ? null
              : progress == null
              ? snap.progress
              : (progress < 0 ? 0 : progress),
          savedAt: snap.savedAt,
          keySourceId: sourceId,
          keyUrl: url,
        );
        if (utf8.encode(encoded).length > maxEntryBytes) return;
        // Same stamp, newer progress: refresh the claim so a superseded
        // older write restores this version, not the pre-progress one.
        _claim(key, snapStampMs, encoded);
        await _store.write(key, encoded);
        if (await _restoreIfSuperseded(key, snapStampMs)) return;
        final g2 = gate;
        if (g2.identity != originIdentity || !g2.allows(adult: snap.adult)) {
          await _store.delete(key);
        }
      });
    } catch (_) {
      // Best-effort: progress still lives in its own stores.
    }
  }

  /// Eviction is per identity: one profile's browsing must not evict
  /// another's snapshots, and the caps bound each identity separately.
  /// Future-stamped, expired and unparseable entries are deleted outright
  /// — their stamps cannot be honestly labelled or ordered. Key bytes
  /// count toward the total cap.
  /// Returns whether [keepKey] survived: eviction is strictly
  /// oldest-first, so a just-written entry carrying an old fetch stamp
  /// is itself the eviction candidate — newer entries are never
  /// sacrificed to keep the oldest one.
  Future<bool> _evict({required String keepKey}) async {
    final all = await _store.readAll();
    final nowMs = _now().millisecondsSinceEpoch;
    final futureLimitMs = nowMs + const Duration(minutes: 5).inMilliseconds;
    final oldestLimitMs = nowMs - maxAge.inMilliseconds;
    final byIdentity =
        <String, List<({String key, int bytes, int savedAtMs})>>{};
    for (final e in all.entries) {
      final parts = e.key.split('|');
      final savedAtMs = _savedAtMsOf(e.value);
      if (parts.length != 5 ||
          parts.first != 'v2' ||
          savedAtMs <= 0 ||
          savedAtMs > futureLimitMs ||
          savedAtMs < oldestLimitMs) {
        await _store.delete(e.key);
        continue;
      }
      final bytes =
          utf8.encode(e.key).length + utf8.encode(e.value).length;
      byIdentity
          .putIfAbsent(parts[1], () => [])
          .add((key: e.key, bytes: bytes, savedAtMs: savedAtMs));
    }
    var keepSurvives = false;
    for (final entries in byIdentity.values) {
      entries.sort((a, b) => a.savedAtMs.compareTo(b.savedAtMs));
      var count = entries.length;
      var total = entries.fold<int>(0, (sum, e) => sum + e.bytes);
      for (final e in entries) {
        if (count <= maxEntries && total <= maxTotalBytes) {
          if (e.key == keepKey) keepSurvives = true;
          continue;
        }
        await _store.delete(e.key);
        count--;
        total -= e.bytes;
      }
    }
    return keepSurvives;
  }

  int _savedAtMsOf(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['savedAtMs'] is int) {
        return decoded['savedAtMs'] as int;
      }
    } catch (_) {
      // Corrupt entries report 0 and are deleted by eviction.
    }
    return 0;
  }

  String _encode({
    required MediaDetail detail,
    required String category,
    required int selectedSeason,
    required bool adult,
    required bool seedAdult,
    required bool sourceAdult,
    required int? progress,
    required DateTime savedAt,
    required String keySourceId,
    required String keyUrl,
  }) {
    final map = detail.toJson();
    // Headers can carry Authorization/Cookie — never persisted.
    map.remove('coverHeaders');
    map['episodes'] = [for (final e in detail.episodes) _episodeToJson(e)];
    return jsonEncode({
      'v': 2,
      'keySourceId': keySourceId,
      'keyUrlHash': _urlHash(keyUrl),
      'savedAtMs': savedAt.millisecondsSinceEpoch,
      'category': category,
      'selectedSeason': selectedSeason,
      'adult': adult,
      // Redundant with `adult` on purpose: decode re-derives the
      // classification from all three, so flipping one flag in the file
      // cannot downgrade an adult entry into the general bucket.
      'seedAdult': seedAdult,
      'sourceAdult': sourceAdult,
      'progress': progress,
      'detail': _sanitize(map),
    });
  }

  Map<String, dynamic> _episodeToJson(Episode e) => {
    'id': e.id,
    'title': e.title,
    'number': e.number,
    'url': e.url,
    'date': e.date,
    'thumbnail': e.thumbnail,
    'filler': e.filler,
    'season': e.season,
    'description': e.description,
    'metaTitle': e.metaTitle,
    'scanlator': e.scanlator,
    'rating': e.rating,
    'runtimeMinutes': e.runtimeMinutes,
    'unavailable': e.unavailable,
  };

  DetailOfflineSnapshot? _decode(
    String raw,
    String sourceId,
    String url,
    String category,
    String identity,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['v'] != 2) return null;
    final savedAtMs = decoded['savedAtMs'];
    final cat = decoded['category'];
    final season = decoded['selectedSeason'];
    final adult = decoded['adult'];
    final seedAdult = decoded['seedAdult'];
    final sourceAdult = decoded['sourceAdult'];
    final progress = decoded['progress'];
    final detailRaw = decoded['detail'];
    if (savedAtMs is! int ||
        cat is! String ||
        cat != category ||
        season is! int ||
        season < 1 ||
        adult is! bool ||
        seedAdult is! bool ||
        sourceAdult is! bool ||
        (progress != null && (progress is! int || progress < 0)) ||
        detailRaw is! Map<String, dynamic>) {
      return null;
    }
    final savedAt = DateTime.fromMillisecondsSinceEpoch(savedAtMs);
    final now = _now();
    // A stamp from the future or past the retention cap is not data we
    // can honestly label — treat it as corrupt/expired.
    if (savedAt.isAfter(now.add(const Duration(minutes: 5))) ||
        now.difference(savedAt) > maxAge) {
      return null;
    }
    // Re-sanitize on the way out: the file is not trusted, so a tampered
    // or half-written entry cannot serve back a stream URL, a signed
    // parameter or cover headers the writer would have stripped.
    final detailMap = _sanitize(detailRaw) as Map<String, dynamic>;
    final MediaDetail detail;
    try {
      final episodesRaw = detailMap['episodes'];
      final episodes = <Episode>[];
      if (episodesRaw is List) {
        for (final e in episodesRaw) {
          if (e is! Map<String, dynamic>) return null;
          episodes.add(_episodeFromJson(e));
        }
      } else if (episodesRaw != null) {
        return null;
      }
      final base = Map<String, dynamic>.from(detailMap)
        ..['episodes'] = const []
        ..remove('coverHeaders');
      detail = MediaDetail.fromJson(base).copyWith(episodes: episodes);
    } catch (_) {
      return null;
    }
    // The envelope key must match the lookup: the detail's own url/source
    // may legitimately differ (matched source), the key may not. The URL
    // is compared by hash — it is never stored.
    if (detail.title.isEmpty ||
        decoded['keyUrlHash'] != _urlHash(url) ||
        decoded['keySourceId'] != sourceId) {
      return null;
    }
    // Re-derive the classification from content, the redundant envelope
    // flags and the source's CURRENT NSFW flag (a source flagged since
    // the write reclassifies its entries). The stored `adult` flag alone
    // is never trusted downward.
    final effectiveAdult =
        adult ||
        detailOfflineIsAdult(
          detail,
          seedAdult: seedAdult,
          // The detail's own source counts too: an entry keyed under ''
          // (opened without a source id) must not skip the NSFW check
          // for the source that actually served it.
          sourceAdult:
              sourceAdult ||
              _sourceIsAdult(sourceId) ||
              _sourceIsAdult(detail.sourceId),
        );
    return DetailOfflineSnapshot(
      detail: detail,
      savedAt: savedAt,
      category: cat,
      selectedSeason: season,
      adult: effectiveAdult,
      progress: progress as int?,
      identity: identity,
    );
  }

  Episode _episodeFromJson(Map<String, dynamic> e) => Episode(
    id: EntityId(e['id'] as String),
    title: e['title'] as String,
    number: (e['number'] as num?)?.toDouble(),
    url: WebUrl(e['url'] as String),
    date: e['date'] as String?,
    thumbnail: e['thumbnail'] == null
        ? null
        : ImageUrl(e['thumbnail'] as String),
    filler: e['filler'] as bool? ?? false,
    season: (e['season'] as num?)?.toInt(),
    description: e['description'] as String?,
    metaTitle: e['metaTitle'] as String?,
    scanlator: e['scanlator'] as String?,
    rating: (e['rating'] as num?)?.toDouble(),
    runtimeMinutes: (e['runtimeMinutes'] as num?)?.toInt(),
    unavailable: e['unavailable'] as String?,
  );
}

final _credentialKey = RegExp(
  r'(token|secret|password|passwd|credential|authorization|cookie|api[_-]?key|access[_-]?key|private[_-]?key|key[_-]?pair|hdntl|hdnea|hdnts|session|bearer|jwt|signature|signed[_-]?url)',
  caseSensitive: false,
);

/// Query/matrix parameter names that authenticate or sign a URL, compared
/// normalized (camelCase split, lower-case, `-`/`.`→`_`, trailing `[]`
/// dropped, so `accessToken`, `auth-token` and `token[]` all count).
/// Prefixes cover the cloud signers; suffixes cover the long tail of
/// `*_token` / `*_secret` / `*_signature` spellings.
const Set<String> _signedParams = {
  'token',
  'auth_token',
  'access_token',
  'refresh_token',
  'id_token',
  'session_token',
  'jwt',
  'sign',
  'signature',
  'sig',
  'exp',
  'expires',
  'expires_at',
  'expiry',
  'expiration',
  'policy',
  'auth',
  'auth_key',
  'key',
  'api_key',
  'apikey',
  'access_key',
  'access_key_id',
  'aws_access_key_id',
  'secret_key',
  'key_pair_id',
  'password',
  'passwd',
  'secret',
  'client_secret',
  'session',
  'sessionid',
  'cookie',
  'bearer',
  'credential',
  'credentials',
  'hmac',
  'hash',
  'digest',
  'csrf',
  'token_id',
  'session_id',
  'auth_id',
  'access_id',
  'key_id',
  'code_verifier',
  'code_challenge',
  'otp',
  'hdnea',
  'hdntl',
  'hdnts',
};

bool _isSignedParam(String name) {
  // camelCase → snake_case before lower-casing: accessToken must land on
  // access_token, Key-Pair-Id on key_pair_id.
  var n = name
      .trim()
      // Acronym boundary first: AWSAccessKeyId → AWS_Access_Key_Id.
      .replaceAllMapped(
        RegExp(r'([A-Z]+)([A-Z][a-z])'),
        (m) => '${m.group(1)}_${m.group(2)}',
      )
      .replaceAllMapped(
        RegExp(r'(?<=[a-z0-9])(?=[A-Z])'),
        (_) => '_',
      )
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll('.', '_');
  if (n.endsWith('[]')) n = n.substring(0, n.length - 2);
  return _signedParams.contains(n) ||
      n.startsWith('x_amz_') ||
      n.startsWith('x_goog_') ||
      n.startsWith('x_oss_') ||
      n.endsWith('_token') ||
      n.endsWith('_secret') ||
      n.endsWith('_signature') ||
      n.endsWith('_credential') ||
      n.endsWith('_credentials') ||
      n.endsWith('_key');
}

/// Playable-stream extensions. A URL ending in one of these is never
/// persisted, wherever a source chose to put it.
const List<String> _streamExtensions = [
  '.m3u8',
  '.mpd',
  '.mp4',
  '.m4v',
  '.mkv',
  '.webm',
  '.ts',
  '.m2ts',
  '.avi',
  '.mov',
  '.flv',
  '.wmv',
  '.3gp',
  '.mp3',
  '.aac',
  '.ogg',
  '.opus',
  '.flac',
  '.wav',
];

bool _isStreamPath(String path) {
  // Trailing slashes do not launder a stream: /live.m3u8/ is still one.
  var p = path.toLowerCase();
  while (p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return _streamExtensions.any(p.endsWith);
}

/// Whether a query VALUE smuggles a stream (`?file=video.mp4`,
/// `?url=https://cdn.example/live.m3u8`, percent-encoded or not).
bool _valueIsStream(String value) {
  var v = value;
  for (var i = 0; i < 2; i++) {
    try {
      final decoded = Uri.decodeComponent(v);
      if (decoded == v) break;
      v = decoded;
    } catch (_) {
      break;
    }
  }
  final lower = v.toLowerCase();
  if (lower.startsWith('magnet:')) return true;
  return _streamExtensions.any(
    (ext) => RegExp('${RegExp.escape(ext)}' r'($|[/?#&])').hasMatch(lower),
  );
}

/// Recursive sanitizer: drops credential-shaped keys anywhere in the
/// payload and strips signed/credential parameters (query, fragment and
/// matrix `;` params) plus any userinfo from every URL-shaped string.
/// Stream URLs never enter the snapshot in the first place; this is the
/// second wall.
Object? _sanitize(Object? value) {
  if (value is Map) {
    return {
      for (final e in value.entries)
        if (!_credentialKey.hasMatch('${e.key}'))
          '${e.key}': _sanitize(e.value),
    };
  }
  if (value is List) return [for (final v in value) _sanitize(v)];
  if (value is String) return _sanitizeString(value);
  return value;
}

/// Embedded links in prose: absolute, protocol-relative and magnet
/// (any case), plus bare relative stream paths.
final _embeddedUrl = RegExp(
  r'(?:https?://|//|magnet:)\S+'
  r'|(?:\.{1,2}/|/)?[\w\-~%][\w\-./%~]*\.(?:m3u8|mpd|mp4|m4v|mkv|webm|m2ts|ts|avi|mov|flv|wmv|3gp|mp3|aac|ogg|opus|flac|wav)(?:[/?#]\S*)?'
  r'|(?:\.{1,2}/|/)[\w\-./%~]*(?:[?#]\S*)?'
  r'|[\w\-~%]+/[\w\-./%~]*[?#]\S+',
  caseSensitive: false,
);

String _sanitizeString(String value) {
  final trimmed = value.trim();
  // A single token is URL-shaped until proven prose: absolute,
  // protocol-relative (//cdn/…), root-relative (/watch/1?token=…) and
  // plain relative (watch/1?token=…, ../live.m3u8) all go through the
  // same wall. Plain words survive it unchanged.
  if (trimmed.isNotEmpty && !trimmed.contains(RegExp(r'\s'))) {
    if (trimmed.toLowerCase().startsWith('magnet:')) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return value;
    // Only URL-shaped tokens enter the wall. A bare title/genre/date
    // ('Re:Zero', '18+', '2026-12-18') is prose, not an address, and
    // rebuilding it as a Uri would corrupt it.
    final pathPart = trimmed.split(RegExp(r'[?#]')).first;
    final urlShaped =
        uri.host.isNotEmpty ||
        uri.scheme == 'http' ||
        uri.scheme == 'https' ||
        trimmed.startsWith('//') ||
        trimmed.startsWith('/') ||
        trimmed.startsWith('./') ||
        trimmed.startsWith('../') ||
        trimmed.contains('?') ||
        trimmed.contains('#') ||
        (trimmed.contains(';') && trimmed.contains('=')) ||
        _isStreamPath(pathPart);
    if (!urlShaped) return value;
    return _sanitizeUrl(uri, original: trimmed);
  }
  // Prose (synopses, descriptions): every embedded link goes through the
  // same wall — stream links blank out, signed parameters strip.
  final lower = value.toLowerCase();
  if (!lower.contains('://') &&
      !lower.contains('magnet:') &&
      !lower.contains('//') &&
      !lower.contains('?') &&
      !lower.contains('#') &&
      !_streamExtensions.any(lower.contains)) {
    return value;
  }
  return value.replaceAllMapped(_embeddedUrl, (m) {
    final link = m.group(0)!;
    // Trailing sentence punctuation is not part of the link.
    final trail = RegExp(r'[).,;!?]+$').firstMatch(link);
    final core = trail == null ? link : link.substring(0, trail.start);
    final suffix = trail == null ? '' : link.substring(trail.start);
    if (core.isEmpty) return suffix;
    final parsed = Uri.tryParse(core);
    if (parsed == null) return suffix;
    return '${_sanitizeUrl(parsed, original: core)}$suffix';
  });
}

String _sanitizeUrl(Uri uri, {required String original}) {
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'magnet') return '';
  // Opaque non-hierarchical URIs (urn:, mailto:) carry no host/query to
  // strip and are not playable addresses here.
  if (scheme.isNotEmpty && uri.host.isEmpty && !original.contains('//')) {
    return _isStreamPath(uri.path) ? '' : original;
  }
  // Streaming schemes are playable by definition, extension or not.
  if (scheme == 'rtsp' || scheme == 'rtmp' || scheme == 'rtmps') return '';
  // Matrix parameters (`/watch;token=…/1`) ride in the path; the segment
  // before the first `;` is the address, the rest can authenticate.
  final segments = [
    for (final s in uri.pathSegments) s.split(';').first,
  ];
  final path = '/${segments.join('/')}';
  // A playable stream (or torrent magnet) is never persisted, wherever a
  // source chose to put it — episode rows keep page URLs only. Relative
  // and protocol-relative spellings count exactly like absolute ones.
  if (_isStreamPath(path)) return '';
  // Query pairs split on `;` as well as `&`: `?a=1;token=…` is one pair
  // to Uri.queryParameters and would smuggle the token through as a value.
  final kept = <String, String>{};
  for (final pair in uri.query.split(RegExp(r'[&;]'))) {
    if (pair.isEmpty) continue;
    final eq = pair.indexOf('=');
    final name = eq < 0 ? pair : pair.substring(0, eq);
    final decodedName = Uri.decodeQueryComponent(name);
    if (_isSignedParam(decodedName)) continue;
    final val = eq < 0
        ? ''
        : Uri.decodeQueryComponent(pair.substring(eq + 1));
    // `?file=video.mp4` is a stream wearing a page URL's clothes.
    if (_valueIsStream(val)) continue;
    kept[decodedName] = val;
  }
  final cleanPath = uri.pathSegments.isEmpty ? uri.path : path;
  if (kept.length == uri.queryParameters.length &&
      uri.userInfo.isEmpty &&
      uri.fragment.isEmpty &&
      cleanPath == uri.path &&
      !uri.query.contains(';') &&
      !_valueIsStream(uri.query)) {
    return original;
  }
  // Built fresh rather than replace(): replace(fragment: '') leaves a
  // trailing '#', and the fragment is exactly where tokens hide. A
  // protocol-relative URL keeps its `//host` (no scheme is invented);
  // a root-relative path keeps its leading slash.
  final rebuilt = Uri(
    scheme: scheme.isEmpty ? null : scheme,
    host: uri.host.isEmpty ? null : uri.host,
    port: uri.hasPort ? uri.port : null,
    pathSegments: segments.isEmpty ? null : segments,
    queryParameters: kept.isEmpty ? null : kept,
  ).toString();
  if (uri.host.isEmpty && uri.path.startsWith('/') && !rebuilt.startsWith('/')) {
    return '/$rebuilt';
  }
  return rebuilt;
}

/// The live gate, read fresh on every cache access so a profile switch,
/// Kids toggle or incognito flip re-gates immediately. Any unreadable
/// piece closes the gate rather than guessing.
DetailOfflineGate currentDetailOfflineGate() {
  try {
    if (!sl.isRegistered<ViewerProfileStore>()) {
      return DetailOfflineGate.closed;
    }
    final profiles = sl<ViewerProfileStore>();
    var nsfw = false;
    try {
      if (sl.isRegistered<PlaybackPrefs>()) {
        nsfw = sl<PlaybackPrefs>().nsfwSources;
      }
    } catch (_) {
      nsfw = false;
    }
    return DetailOfflineGate(
      identity: '${profiles.ownerKey}:${profiles.dataProfileId}',
      profileLoaded: profiles.isLoadedForCurrentUser,
      isKids: profiles.activeProfile.isKids,
      incognito: IncognitoMode.on,
      adultMetadataAllowed: profiles.adultMetadataAllowed,
      nsfwAllowed: nsfw,
    );
  } catch (_) {
    return DetailOfflineGate.closed;
  }
}
