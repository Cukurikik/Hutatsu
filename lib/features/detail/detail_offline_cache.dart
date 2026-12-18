import 'dart:convert';

import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/hive/safe_box.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Offline Detail cache: the last successfully loaded Detail page, kept on
/// disk so metadata, the episode/chapter list and the viewer's progress
/// stay readable with no network at all.
///
/// Fail-closed by construction, same shape as the other Detail gates:
/// - identity-scoped: an entry belongs to one owner+profile and is never
///   read back under another (profile switch = re-gate, not a leak);
/// - incognito never reads or writes it (no trace, either direction);
/// - an adult title (flagged, seeded adult by the tapped row, or carrying
///   the adult genre) is only stored/read while the adult gate is open:
///   profile loaded, not Kids, adult metadata allowed, NSFW toggle on;
/// - nothing that can play or authenticate is stored: cover headers are
///   dropped whole, credential-shaped keys and signed-URL query parameters
///   are stripped recursively, and episode rows keep their page URL only —
///   stream URLs are resolved at play time and never reach this file;
/// - bounded: per-entry and total byte caps plus an entry-count cap, with
///   oldest-first eviction; an entry too big to keep is simply not kept;
/// - corruption is a cache miss, never a crash: anything that does not
///   decode exactly as written is deleted and reported as absent.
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

/// Adult classification for cache purposes. The tapped row's flag counts
/// too: a source that drops `isAdult` on the detail fetch must not launder
/// an adult title into the general bucket.
bool detailOfflineIsAdult(MediaDetail detail, {bool seedAdult = false}) =>
    seedAdult ||
    detail.isAdult ||
    detail.genres.any((g) => g.trim().toLowerCase() == 'hentai');

/// One persisted Detail snapshot.
class DetailOfflineSnapshot {
  const DetailOfflineSnapshot({
    required this.detail,
    required this.savedAt,
    required this.category,
    required this.selectedSeason,
    required this.adult,
    this.progress,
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

  Duration ageAt(DateTime now) => now.difference(savedAt);
}

/// Storage seam so tests can run against memory and the app against Hive.
abstract interface class DetailOfflineStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<Map<String, String>> readAll();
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
}

class DetailOfflineCache {
  DetailOfflineCache({
    DetailOfflineStore? store,
    DetailOfflineGate Function()? gate,
    DateTime Function()? now,
    this.maxEntries = 60,
    this.maxTotalBytes = 8 * 1024 * 1024,
    this.maxEntryBytes = 512 * 1024,
    this.maxAge = const Duration(days: 90),
  }) : _store = store ?? HiveDetailOfflineStore(),
       _gate = gate ?? currentDetailOfflineGate,
       _now = now ?? DateTime.now;

  final DetailOfflineStore _store;
  final DetailOfflineGate Function() _gate;
  final DateTime Function() _now;
  final int maxEntries;
  final int maxTotalBytes;
  final int maxEntryBytes;
  final Duration maxAge;

  DetailOfflineGate get gate => _gate();

  static String _key(String identity, String sourceId, String url, String category) =>
      'v1|${Uri.encodeComponent(identity)}|${Uri.encodeComponent(sourceId)}'
      '|${Uri.encodeComponent(category)}|${Uri.encodeComponent(url)}';

  /// Reads the snapshot for this title/category, or null when absent,
  /// gated out, expired or corrupt. Never throws.
  Future<DetailOfflineSnapshot?> read({
    required String sourceId,
    required String url,
    required String category,
  }) async {
    try {
      final g = gate;
      if (!g.allows(adult: false)) return null;
      final key = _key(g.identity, sourceId, url, category);
      final raw = await _store.read(key);
      if (raw == null) return null;
      final snap = _decode(raw, g, sourceId, url, category);
      if (snap == null) {
        await _store.delete(key);
        return null;
      }
      // Re-gate on the decoded classification, and re-read the gate: a
      // profile/incognito flip during the await must not let an adult
      // title (or another profile's entry) through.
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
  /// gate is closed for this title or the entry exceeds the size cap.
  /// Never throws.
  Future<bool> write({
    required MediaDetail detail,
    required String category,
    String? keySourceId,
    String? keyUrl,
    required int selectedSeason,
    bool seedAdult = false,
    int? progress,
  }) async {
    try {
      final adult = detailOfflineIsAdult(detail, seedAdult: seedAdult);
      final g = gate;
      if (!g.allows(adult: adult)) return false;
      final encoded = _encode(
        detail: detail,
        category: category,
        selectedSeason: selectedSeason,
        adult: adult,
        progress: progress,
        savedAt: _now(),
        keySourceId: keySourceId ?? detail.sourceId,
        keyUrl: keyUrl ?? detail.url,
      );
      if (utf8.encode(encoded).length > maxEntryBytes) return false;
      final key = _key(
        g.identity,
        keySourceId ?? detail.sourceId,
        keyUrl ?? detail.url,
        category,
      );
      await _store.write(key, encoded);
      await _evict(keepKey: key);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Updates only the view progress (season / tracker count) of an
  /// existing entry, keeping its original save stamp — moving through a
  /// cached page must not make stale data look fresh.
  Future<void> updateProgress({
    required String sourceId,
    required String url,
    required String category,
    int? selectedSeason,
    int? progress,
  }) async {
    try {
      final snap = await read(sourceId: sourceId, url: url, category: category);
      if (snap == null) return;
      final g = gate;
      final encoded = _encode(
        detail: snap.detail,
        category: category,
        selectedSeason: selectedSeason ?? snap.selectedSeason,
        adult: snap.adult,
        progress: progress ?? snap.progress,
        savedAt: snap.savedAt,
        keySourceId: sourceId,
        keyUrl: url,
      );
      if (utf8.encode(encoded).length > maxEntryBytes) return;
      await _store.write(_key(g.identity, sourceId, url, category), encoded);
    } catch (_) {
      // Best-effort: progress still lives in its own stores.
    }
  }

  Future<void> _evict({required String keepKey}) async {
    final all = await _store.readAll();
    final entries = <({String key, int bytes, int savedAtMs})>[];
    var total = 0;
    for (final e in all.entries) {
      final bytes = utf8.encode(e.value).length;
      total += bytes;
      entries.add((key: e.key, bytes: bytes, savedAtMs: _savedAtMsOf(e.value)));
    }
    entries.sort((a, b) => a.savedAtMs.compareTo(b.savedAtMs));
    var count = entries.length;
    for (final e in entries) {
      if (count <= maxEntries && total <= maxTotalBytes) break;
      if (e.key == keepKey) continue;
      await _store.delete(e.key);
      count--;
      total -= e.bytes;
    }
  }

  int _savedAtMsOf(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['savedAtMs'] is int) {
        return decoded['savedAtMs'] as int;
      }
    } catch (_) {
      // Corrupt entries sort oldest and are evicted first.
    }
    return 0;
  }

  String _encode({
    required MediaDetail detail,
    required String category,
    required int selectedSeason,
    required bool adult,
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
      'v': 1,
      'keySourceId': keySourceId,
      'keyUrl': keyUrl,
      'savedAtMs': savedAt.millisecondsSinceEpoch,
      'category': category,
      'selectedSeason': selectedSeason,
      'adult': adult,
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
    DetailOfflineGate g,
    String sourceId,
    String url,
    String category,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['v'] != 1) return null;
    final savedAtMs = decoded['savedAtMs'];
    final cat = decoded['category'];
    final season = decoded['selectedSeason'];
    final adult = decoded['adult'];
    final progress = decoded['progress'];
    final detailMap = decoded['detail'];
    if (savedAtMs is! int ||
        cat is! String ||
        cat != category ||
        season is! int ||
        season < 1 ||
        adult is! bool ||
        (progress != null && (progress is! int || progress < 0)) ||
        detailMap is! Map<String, dynamic>) {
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
    // may legitimately differ (matched source), the key may not.
    if (detail.title.isEmpty ||
        decoded['keyUrl'] != url ||
        decoded['keySourceId'] != sourceId) {
      return null;
    }
    // The stored adult flag must agree with the content: a tampered or
    // half-written entry that downgrades an adult title is corrupt.
    if (detailOfflineIsAdult(detail) && !adult) return null;
    return DetailOfflineSnapshot(
      detail: detail,
      savedAt: savedAt,
      category: cat,
      selectedSeason: season,
      adult: adult,
      progress: progress as int?,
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
  r'(token|secret|password|passwd|credential|authorization|cookie|api[_-]?key|access[_-]?key|private[_-]?key|session|bearer)',
  caseSensitive: false,
);

final _signedParam = RegExp(
  r'^(token|key|sig|signature|expires|expiry|policy|auth|access_token|api_key|apikey|password|secret|session|cookie|x-amz-.*|x-goog-.*)$',
  caseSensitive: false,
);

/// Recursive sanitizer: drops credential-shaped keys anywhere in the
/// payload and strips signed/credential query parameters (and any
/// userinfo) from every URL-shaped string. Stream URLs never enter the
/// snapshot in the first place; this is the second wall.
Object? _sanitize(Object? value) {
  if (value is Map) {
    return {
      for (final e in value.entries)
        if (!_credentialKey.hasMatch('${e.key}'))
          '${e.key}': _sanitize(e.value),
    };
  }
  if (value is List) return [for (final v in value) _sanitize(v)];
  if (value is String) return _sanitizeUrl(value);
  return value;
}

final _embeddedStream = RegExp(
  r'(https?://\S+\.(?:m3u8|mpd|mp4|mkv)(?:\?\S*)?|magnet:\S+)',
  caseSensitive: false,
);

String _sanitizeUrl(String value) {
  // Stream links embedded in prose (synopses) go too.
  value = value.replaceAll(_embeddedStream, '');
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme) return value;
  // A playable stream (or torrent magnet) is never persisted, wherever a
  // source chose to put it — episode rows keep page URLs only.
  final path = uri.path.toLowerCase();
  if (uri.scheme == 'magnet' ||
      path.endsWith('.m3u8') ||
      path.endsWith('.mpd') ||
      path.endsWith('.mp4') ||
      path.endsWith('.mkv')) {
    return '';
  }
  if (uri.host.isEmpty) return value;
  final kept = <String, String>{
    for (final e in uri.queryParameters.entries)
      if (!_signedParam.hasMatch(e.key)) e.key: e.value,
  };
  if (kept.length == uri.queryParameters.length && uri.userInfo.isEmpty) {
    return value;
  }
  return uri
      .replace(
        userInfo: '',
        queryParameters: kept.isEmpty ? null : kept,
      )
      .toString();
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
