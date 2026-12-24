import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';

import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A saved playback position for one episode.
class ResumeMark {
  ResumeMark({
    required this.position,
    required this.duration,
    this.markedWatched = false,
  });
  final Duration position;
  final Duration duration;

  /// Set by hand from the episode list rather than inferred from playback.
  /// Stored separately instead of faking a position: a made-up duration would
  /// report a bogus progress fraction, and there'd be no way to tell a manual
  /// mark from a genuinely finished episode when unmarking.
  final bool markedWatched;

  /// Treat as watched when within the last ~8% of the runtime.
  bool get finished =>
      markedWatched ||
      (duration.inMilliseconds > 0 &&
          position.inMilliseconds >= duration.inMilliseconds * 0.92);
}

/// Hive-backed per-(sourceId, episodeId) resume positions.
class ResumeStore {
  ResumeStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const String boxName = 'resume_positions';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  // Null saat box tertutup ATAU terbuka tipe asing (penulis
  // lain membuka dynamic/Object? lebih dulu): Hive.box<Map>
  // melempar HiveError pada keduanya.
  Box<Map>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<Map>(boxName);
    } on HiveError {
      return null;
    }
  }

  // Siklus86 RB2 lime: junk + box tertutup fail-closed.
  // get() dulu cast `as num?` crash pada junk non-num/NaN di
  // box (korup/penulis asing/backup-transfer), Map.from crash
  // kunci non-string, Hive.box<Map> polos crash HiveError saat
  // box tertutup (boot race) di detail episode list/player,
  // dan save() menyimpan posisi negatif apa adanya. Baca:
  // box tertutup -> null, junk -> 0. Tulis box tertutup ->
  // inert, nilai lama utuh saat box dibuka lagi. Preseden
  // search_prefs siklus85 + list_status siklus84.
  // Cap 30 hari: durasi sah tidak pernah mendekati ini, junk
  // huge tidak boleh jadi posisi/durasi absurd.
  static const int _maxMs = 2592000000;

  static int _ms(Object? raw) {
    if (raw is! num || !raw.isFinite || raw <= 0) return 0;
    return raw > _maxMs ? _maxMs : raw.toInt();
  }

  static Map<String, Object?> _fields(Map raw) => <String, Object?>{
        for (final e in raw.entries)
          if (e.key is String) e.key as String: e.value,
      };

  // Key includes the SHOW because providers like 4khdhub reuse episode ids
  // ('S1E3', …) across every title — without it, one show's resume position
  // collides with another's.
  String _key(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      profileScopedKey(_profileId, hiveKey('$sourceId::$showId::$episodeId'));

  Future<void> save(
    SourceId sourceId,
    ShowId showId,
    EpisodeId episodeId,
    Duration position,
    Duration duration,
  ) async {
    if (IncognitoMode.on) return; // incognito: don't remember playback position
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(sourceId, showId, episodeId);
    final manuallyWatched = box.get(key)?['markedWatched'] == true;
    await box.put(key, {
      'positionMs': _ms(position.inMilliseconds),
      'durationMs': _ms(duration.inMilliseconds),
      if (manuallyWatched) 'markedWatched': true,
    });
    // Logged because its ABSENCE is the interesting case. The flush runs from
    // the player's dispose(), so when Android kills the app straight out of
    // picture-in-picture it never happens and the position is silently lost —
    // a complaint that could not be checked in a shared log, because a write
    // that did happen left no more trace than one that did not.
    ErrorReporting.debug(
      '[resume] saved ${position.inSeconds}s/${duration.inSeconds}s '
      '· $sourceId $episodeId',
    );
  }

  ResumeMark? get(SourceId sourceId, ShowId showId, EpisodeId episodeId) {
    final box = _boxOrNull;
    if (box == null) return null;
    final raw = box.get(_key(sourceId, showId, episodeId));
    if (raw == null) return null;
    final m = _fields(raw);
    return ResumeMark(
      position: Duration(milliseconds: _ms(m['positionMs'])),
      duration: Duration(milliseconds: _ms(m['durationMs'])),
      // Absent on every mark written before this existed, which is the whole
      // point of defaulting it: an old mark keeps being judged by position.
      markedWatched: m['markedWatched'] == true,
    );
  }

  /// Mark an episode watched (or not) by hand, from the episode list.
  ///
  /// Unmarking drops the row entirely rather than clearing the flag: "not
  /// watched" and "watched 4 minutes in" are different states, and keeping a
  /// stale position would leave the episode showing a progress bar it no
  /// longer deserves.
  Future<void> setWatched(
    SourceId sourceId,
    ShowId showId,
    EpisodeId episodeId, {
    required bool watched,
  }) async {
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(sourceId, showId, episodeId);
    if (!watched) {
      await box.delete(key);
      return;
    }
    final raw = box.get(key);
    final m = raw == null ? <String, Object?>{} : _fields(raw);
    await box.put(key, {
      // Position and duration are left as they were — a half-watched episode
      // marked watched keeps its real numbers, so unmarking it later doesn't
      // invent a position it never had.
      'positionMs': _ms(m['positionMs']),
      'durationMs': _ms(m['durationMs']),
      'markedWatched': true,
    });
  }

  /// Put back a mark captured with [get] before a bulk mark, exactly as it
  /// was — including "there was no mark" ([mark] null deletes the row).
  /// Undoing a bulk mark through [setWatched] with `watched: false` would
  /// delete a genuinely half-watched episode's position along with the
  /// hand-set flag, which is data loss dressed as an undo.
  Future<void> restoreMark(
    SourceId sourceId,
    ShowId showId,
    EpisodeId episodeId,
    ResumeMark? mark,
  ) async {
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(sourceId, showId, episodeId);
    if (mark == null) {
      await box.delete(key);
      return;
    }
    await box.put(key, {
      'positionMs': _ms(mark.position.inMilliseconds),
      'durationMs': _ms(mark.duration.inMilliseconds),
      if (mark.markedWatched) 'markedWatched': true,
    });
  }
}
