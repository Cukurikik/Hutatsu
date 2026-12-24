import 'package:flutter/foundation.dart';

import 'watch_status.dart';
import 'tracker_list_item.dart';

import 'package:hutatsu/core/types/id_url_types.dart';

export 'tracker_list_item.dart';

/// Which list a tracker write/read targets. Anime covers today's anime +
/// movie/TV app unchanged. Novels map to [manga] at this boundary — AniList
/// and MyAnimeList both file light novels under their manga list (there is no
/// separate novel list to target), so a third value here would be a lie.
/// What kind of thing is being tracked.
///
/// [movie] and [tv] exist for Simkl, the only tracker with a movie/TV
/// catalogue — AniList and MAL index anime and manga only, and return nothing
/// for them rather than answering a movie query from their anime catalogue.
/// Note an ANIME film is still [anime]; these two mean a TMDB movie/series.
enum MediaKind { anime, manga, movie, tv }

/// Parse a persisted [MediaKind] name (e.g. from a Hive-stored queue entry).
/// Null/unknown → [MediaKind.anime] — the same default every kind-aware
/// method in this file already has, and what every entry written before this
/// parameter existed implicitly meant.
// S105 jarum105: nama kind kanonik satu definisi
// trackerEnumText S99 (trim + huruf kecil) di sini,
// bukan hanya di hub — baris pending lama kind
// ' Manga '/'MANGA' adalah manga yang sama, bukan
// anime bawaan yang gagal dedupe/remove/replay.
MediaKind mediaKindFromName(String? name) => MediaKind.values.firstWhere(
      (k) => k.name == trackerEnumText(name),
      orElse: () => MediaKind.anime,
    );

/// S91 jarum91: SATU definisi id entri tracker dari respons
/// server — hanya num integral positif (int / double integral
/// eksak). Pecahan TIDAK dipotong ke entri lain (12.5 bukan
/// 12), negatif/nol/String/null jadi null baris dibuang,
/// bukan cast-throw yang membunuh seluruh hasil search.
/// Dipakai search MAL/Simkl/BetaSeries (+fetchList
/// BetaSeries pola sama); pola AniList/MangaBaka S90.
// S117 jarum117: batas double yang masih eksak sebagai
// integer (2^53-1). Di atasnya double JSON/cache sudah
// terbulatkan (9007199254740993.0 jadi ...992) atau
// saturasi toInt() ke int64-max (9.223e18) — id/count
// karangan, jadi null. int/String eksak tidak dibatasi.
const _trackerMaxExactDoubleInt = 9007199254740991;

int? trackerPositiveId(Object? v) {
  if (v is int) return v > 0 ? v : null;
  // S108 jarum108: non-finite (Infinity/NaN) jadi null,
  // bukan throw UnsupportedError dari truncate()
  // (pola trackerCountText S107).
  if (v is double &&
      v.isFinite &&
      v == v.truncate() &&
      v > 0 &&
      v <= _trackerMaxExactDoubleInt) {
    return v.toInt();
  }
  return null;
}

/// S92 jarum92: varian untuk API yang NYATA mengembalikan
/// angka sebagai string digit (Simkl ids.mal "16498") dan
/// hitungan/tahun/resolve id — num integral positif ATAU
/// string digit kanonik [1-9][0-9]* saja. '-3'/'+55'/
/// '0x10'/' 55 '/pecahan/nol jadi null, bukan int.tryParse
/// stringify yang menerima semuanya jadi entri lain.
int? trackerPositiveIdText(Object? v) {
  final n = trackerPositiveId(v);
  if (n != null) return n;
  if (v is String && RegExp(r'^[1-9][0-9]*$').hasMatch(v)) {
    return int.tryParse(v);
  }
  return null;
}

/// S93 jarum93: hitungan yang sah nol (progress) — num
/// integral >=0 ATAU string digit kanonik (0 / [1-9][0-9]*)
/// saja. Negatif/pecahan/'+3'/'0x10' jadi null, bukan
/// dipotong/diterima _asInt/cast mentah.
int? trackerCountText(Object? v) {
  if (v is int) return v >= 0 ? v : null;
  // S107 jarum107: non-finite (Infinity/NaN, mis. args
  // retry ter-decode penanda nonfinite:) jadi null,
  // bukan throw UnsupportedError dari truncate().
  if (v is double &&
      v.isFinite &&
      v == v.truncate() &&
      v >= 0 &&
      v <= _trackerMaxExactDoubleInt) {
    return v.toInt();
  }
  if (v is String && RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(v)) {
    return int.tryParse(v);
  }
  return null;
}

/// S95 jarum95: SATU definisi score tampilan 0-10 —
/// hanya num finite (0,10]. Infinity/11/-3/0/String
/// jadi null, bukan score karangan di sheet/list.
/// String numerik Simkl diparse _asDouble dulu.
double? trackerScore10(Object? v) =>
    (v is num && v.isFinite && v > 0 && v <= 10) ? v.toDouble() : null;

/// S95 jarum95: judul tracker hanya String asli —
/// Map/num/null tidak di-stringify jadi judul karangan
/// ('{x: 1}'/'123') yang lalu dipakai resolve.
String trackerTitleText(Object? v, [String fallback = '']) =>
    v is String ? v : fallback;

/// S96 jarum96: SATU definisi URL http(s) tracker —
/// hanya String http/https berhost tanpa whitespace.
/// 'bukan-url'/javascript:/data:/num jadi null, bukan
/// cover/url karangan yang memblokir fallback sah.
/// Dipakai cover MAL/BetaSeries/MangaBaka + canonical
/// MangaBaka (pola _coverUrl S95, kini satu definisi).
String? trackerHttpUrlText(Object? v) {
  // S100 jarum100: spasi tepi cover sah tidak mengosongkan
  // cover — trim dulu, whitespace internal tetap ditolak.
  if (v is! String) return null;
  final t = v.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  final uri = Uri.tryParse(t);
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty) {
    return null;
  }
  return t;
}

/// S100 jarum100: SATU definisi angka desimal tracker —
/// num finite, atau String desimal polos ter-trim
/// ('8'/'8.5'/' 9 '). '8e0'/'+8'/'NaN'/'Infinity' bukan
/// rating sah server, jadi null bukan score longgar.
/// Dipakai Simkl user_rating (API string numerik sah).
double? trackerFiniteDoubleText(Object? v) {
  if (v is num) return v.isFinite ? v.toDouble() : null;
  if (v is! String) return null;
  final t = v.trim();
  if (!RegExp(r'^-?(0|[1-9][0-9]*)(\.[0-9]+)?$').hasMatch(t)) {
    return null;
  }
  final n = double.tryParse(t);
  return (n != null && n.isFinite) ? n : null;
}

/// S100 jarum100: SATU definisi bool tracker — bool asli,
/// num 1/0, atau String 'true'/'1'/'false'/'0' (enum
/// kanonik). Bentuk lain null, bukan tebakan archived.
bool? trackerBoolText(Object? v) {
  if (v is bool) return v;
  if (v is num) return v == 1 ? true : (v == 0 ? false : null);
  return switch (trackerEnumText(v)) {
    'true' || '1' => true,
    'false' || '0' => false,
    _ => null,
  };
}

/// S96 jarum96: tanggal tracker hanya String asli —
/// num 20260101 tidak di-stringify jadi tanggal
/// karangan 2026-01-01, Map tidak memblokir fallback.
/// Spasi Simkl '2026-01-01 10:00:00' tetap sah.
/// S116 jarum116: komponen overflow tidak dinormalisasi
/// jadi tanggal karangan lain (2026-13-45 bukan
/// 2027-02-14, 25:99 bukan hari berikut) — null agar
/// fallback sah (Simkl added_to_watchlist_at) menang;
/// spasi tepi tanggal sah di-trim seperti S100.
DateTime? trackerDateText(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  if (t.isEmpty) return null;
  final s = t.replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return null;
  final m = RegExp(
        r'^([+-]?\d{4,6})-(\d{2})-(\d{2})'
        r'(?:T(\d{2})(?::(\d{2}))?(?::(\d{2}))?)?',
      ).firstMatch(s) ??
      RegExp(r'^(\d{4})(\d{2})(\d{2})').firstMatch(s);
  if (m == null) return null;
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  if (month < 1 || month > 12) return null;
  final leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
  const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
  if (day < 1 || day > maxDay) return null;
  if (m.groupCount >= 4 && m.group(4) != null) {
    final hour = int.parse(m.group(4)!);
    final minute = m.group(5) == null ? 0 : int.parse(m.group(5)!);
    final second = m.group(6) == null ? 0 : int.parse(m.group(6)!);
    if (hour > 23 || minute > 59 || second > 59) return null;
  }
  final offset =
      RegExp(r'([+-])(\d{2}):?(\d{2})$').firstMatch(s);
  if (offset != null &&
      (int.parse(offset.group(2)!) > 14 ||
          int.parse(offset.group(3)!) > 59)) {
    return null;
  }
  return parsed;
}

/// S96 jarum96: pinned id kosong/spasi/bukan-String
/// jadi null (resolve otomatis), bukan EntityId('')
/// yang mengikat entri karangan. Valid di-trim.
EntityId? trackerPinnedIdText(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : EntityId(t);
}

/// S97 jarum97: judul entry hanya String asli ter-trim
/// non-kosong — ''/'   '/bukan-String jadi null, bukan
/// judul kosong yang menutupi fallback tampilan.
String? trackerEntryTitleText(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

/// S99 jarum99: SATU definisi teks enum tracker — hanya
/// String asli ter-trim huruf kecil non-kosong. ' novel '/
/// 'WATCHING' sah yang sama, bukan-String tidak
/// di-stringify jadi enum karangan.
String? trackerEnumText(Object? v) {
  if (v is! String) return null;
  final t = v.trim().toLowerCase();
  return t.isEmpty ? null : t;
}

/// A tracker write was rejected. [transient] failures (offline, timeout,
/// rate limit, server error) are worth replaying from the retry queue;
/// permanent ones (unknown title, validation, auth) would fail identically.
/// Write methods throw this instead of silently returning so callers —
/// TrackerHub above all — can report the failure honestly (audit R11).
class TrackerWriteException implements Exception {
  const TrackerWriteException(this.message, {required this.transient});

  final String message;
  final bool transient;

  @override
  String toString() => 'TrackerWriteException: $message';
}

/// One entry of the user's library read back from a tracker (AniList/MAL/Simkl).
/// [item] is a METADATA STUB — title/cover/ids only, with `url`/`sourceId` empty
/// (no provider is attached; a playable source is resolved by title on tap).

/// The user's current entry for ONE title, read back from a tracker to fill the
/// sync sheet. Any field may be null when the tracker doesn't expose it.
class TrackerEntry {
  const TrackerEntry({
    required this.trackerName,
    this.onList = false,
    this.isPrivate = false,
    this.title,
    this.status,
    this.score,
    this.progress,
    this.maxEpisodes,
    this.chapters,
    this.nextAiringEpisode,
    this.nextAiringAt,
    this.url,
  });

  /// Which tracker this came from, e.g. "AniList".
  final String trackerName;

  /// Whether the title is on the user's list at all.
  final bool onList;

  final bool isPrivate;

  /// What this tracker actually matched, so the sheet can show it and the user
  /// can tell a wrong auto-match from a right one. Null when the tracker can't
  /// supply it — the row then reads as unmatched rather than guessing.
  final String? title;

  /// This entry's page on the tracker's own site, for "Open in browser" /
  /// "Copy link". Null when the tracker didn't resolve a match (nothing to
  /// link to) — the menu greys those actions out rather than opening a
  /// half-built url.
  final WebUrl? url;

  final WatchStatus? status;

  /// User score on a 0–10 scale (null/0 = unrated).
  final double? score;

  /// Progress — episodes watched for [MediaKind.anime], chapters read for
  /// [MediaKind.manga].
  final int? progress;

  /// Total episodes (null/0 = unknown or a movie). Anime only.
  final int? maxEpisodes;

  /// Total chapters (null/0 = unknown or ongoing). Manga/novel only.
  final int? chapters;

  /// The next episode to air + when, while the show is still airing.
  final int? nextAiringEpisode;
  final DateTime? nextAiringAt;
}

/// A candidate match from a tracker's search — used by the "fix wrong match"
/// picker to rebind a show to the correct tracker entry.
class TrackerSearchResult {
  const TrackerSearchResult({
    required this.trackerName,
    required this.id,
    required this.title,
    this.cover,
    this.subtitle,
    this.maxEpisodes,
  });

  final String trackerName;

  /// The tracker-native id, as a string (AniList media id / MAL anime id /
  /// Simkl id). Persisted as a pinned binding and passed back as `pinnedId`.
  final EntityId id;
  final String title;
  final ImageUrl? cover;

  /// A short line under the title (format · year), for disambiguation.
  final String? subtitle;
  final int? maxEpisodes;
}

/// A list/progress tracker the app can sync to (AniList, MyAnimeList, Simkl).
/// All write ops are best-effort and self-gating — a disconnected tracker (or
/// one with auto-sync off, or a non-applicable content type) simply no-ops.
/// [Listenable] so settings rebuild on connect/disconnect.
abstract interface class Tracker implements Listenable {
  /// Human label, e.g. "AniList".
  String get displayName;

  /// Whether this tracker has a manga/novel library at all. False for Simkl,
  /// which is video-only — its write paths already no-op on [MediaKind.manga].
  /// The UI uses this to hide inapplicable trackers in a reading mode instead
  /// of offering an account that can never sync anything there.
  bool get supportsReading;

  bool get isConnected;
  String? get viewerName;
  ImageUrl? get viewerAvatar;

  bool get autoSync;
  set autoSync(bool value);

  /// Open the OAuth flow; resolves true once linked.
  Future<bool> connect();
  Future<void> disconnect();

  /// Mark a title as currently-watching (called when playback starts). Anime is
  /// identified by [malId]/[title]; movies/series by [tmdbId] (+ [tmdbIsTv]) or,
  /// failing that, [imdbId] (Simkl accepts an imdb id). [kind] selects which
  /// list this targets (anime vs. manga/novel); defaults to anime so every
  /// existing call site is unaffected.
  ///
  /// [kind] carries its default HERE, at the interface, unlike the equally-
  /// bare-looking [tmdbIsTv] below (no default, no `required`): every call
  /// site that reaches this method through a concrete class (TrackerHub,
  /// SimklService, ...) already passes tmdbIsTv explicitly, but
  /// tracker_entry_sheet.dart calls through a bare `Tracker`-typed variable
  /// and never passes `kind:`. `MediaKind` is non-nullable, so that call only
  /// type-checks because the interface itself supplies the default — don't
  /// "clean this up" to match tmdbIsTv, it'll stop compiling.
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  });

  /// Record that [episode] was watched (for a movie, episode is ignored). For
  /// [MediaKind.manga], [episode] is the chapter number.
  ///
  /// [novel] narrows a title-search resolution to light novels specifically —
  /// AniList files novels under [MediaKind.manga] too (`format: NOVEL`), so
  /// without this a novel with no [malId] resolves against its franchise's
  /// manga entry instead of its own. Ignored outside AniList; ignored by
  /// [malId]-based resolution (unambiguous there already).
  /// [season] is the episode's REAL season, or null when the source didn't
  /// report one — never a season guessed from an episode title. Only trackers
  /// that model a show as seasons-within-one-entry need it: on MAL and AniList
  /// every season is its own entry, so an episode number there is already
  /// unambiguous and they ignore this.
  Future<void> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  });

  /// Set an explicit library status (from the "Add to List" sheet).
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  });

  /// Remove the title from the user's list.
  ///
  /// [pinnedId] behaves as it does in [fetchEntry]: when the user has fixed a
  /// wrong match by hand, it overrides malId/title resolution. Passing it
  /// MATTERS here — without it a corrected match resolves back to the entry
  /// the app originally guessed, and the delete lands on the wrong title in
  /// the user's list.
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  });

  /// Read back the user's full library from this tracker (anime; Simkl may also
  /// include movies/TV). Best-effort: returns `[]` when disconnected or on any
  /// error — never throws. Each item is a metadata stub + its library status.
  Future<List<TrackerListItem>> fetchList();

  /// Read the user's current entry for ONE title — status/score/progress plus
  /// the title's total episodes and next airing — to populate the sync sheet.
  /// Best-effort: null when disconnected, unmatched, or on any error. When
  /// [pinnedId] is supplied (a tracker-native id chosen via the match-fixer) it
  /// overrides the malId/title/tmdb resolution. [novel] — see [scrobble].
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  });

  /// Write status/score/progress together for ONE title (the sync sheet's
  /// Apply). A null field is left unchanged. [isPrivate] is AniList-only.
  /// [score] is 0–10. Best-effort and
  /// self-gating like every other write.
  Future<void> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  });

  /// Search this tracker for candidate matches (the match-fixer). Returns `[]`
  /// when disconnected, the query is empty, or on any error — never throws.
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  });

  /// The full persisted session as a plain JSON-able map, or null if not
  /// connected. Used by the TV relay to move a session between devices.
  Map<String, dynamic>? exportSession();

  /// Write a relayed [session] (shape produced by [exportSession]) into local
  /// storage and refresh state (`notifyListeners`).
  Future<void> importSession(Map<String, dynamic> session);
}
