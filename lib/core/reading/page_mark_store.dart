import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import 'read_store.dart';

/// One page-level mark inside a chapter (UX16): a bookmark flag
/// and/or a short note. A mark exists only while at least one of
/// the two is set; clearing both deletes the record.
class PageMark {
  const PageMark({
    required this.page,
    this.bookmarked = true,
    this.note = '',
    this.updatedAtMs = 0,
  });

  /// Zero-based page index inside the chapter.
  final int page;
  final bool bookmarked;
  final String note;
  final int updatedAtMs;

  bool get isEmpty => !bookmarked && note.trim().isEmpty;

  PageMark copyWith({bool? bookmarked, String? note, int? updatedAtMs}) =>
      PageMark(
        page: page,
        bookmarked: bookmarked ?? this.bookmarked,
        note: note ?? this.note,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      );
}

/// How page marks may be used right now (UX16 gate, fail-closed).
enum PageMarkAccess {
  /// Identity loaded, not incognito: marks persist, scoped to
  /// the active profile. No age gate (owner deleted it totally
  /// 2026-12-20): every profile may bookmark pages.
  persistent,

  /// Incognito (or a peek open): marks live in memory for this
  /// reader session only and are never written to disk.
  sessionOnly,

  /// Identity not loaded yet: no marks are read,
  /// shown, or written. The scrubber thumbnail still works — it
  /// only previews pages of the chapter already on screen.
  blocked,
}

/// Gate fail-closed: identity, then incognito/peek. Gate umur
/// dihapus total (owner 20 Des): age never gates marks.
PageMarkAccess pageMarkAccess({
  required bool identityLoaded,
  required bool incognito,
  bool peek = false,
}) {
  if (!identityLoaded) return PageMarkAccess.blocked;
  if (incognito || peek) return PageMarkAccess.sessionOnly;
  return PageMarkAccess.persistent;
}

/// Longest note kept. Notes are a margin scribble, not a journal;
/// the cap also bounds what one chapter record can grow to.
const int kPageMarkNoteMaxChars = 500;

/// Normalise a note before storage/display: strip control and
/// bidi-override characters (a note must not spoof the sheet
/// layout), trim, and cap the length. Newlines survive.
String sanitizePageMarkNote(String raw) {
  final kept = String.fromCharCodes(
    raw.runes.where(
      (r) =>
          r == 0x0a ||
          !(r < 0x20 ||
              (r >= 0x7f && r <= 0x9f) ||
              r == 0x061c ||
              r == 0x200e ||
              r == 0x200f ||
              (r >= 0x202a && r <= 0x202e) ||
              (r >= 0x2066 && r <= 0x2069) ||
              r == 0xfeff),
    ),
  ).trim();
  return kept.length <= kPageMarkNoteMaxChars
      ? kept
      : kept.substring(0, kPageMarkNoteMaxChars).trimRight();
}

/// Apply a bookmark toggle to an in-memory mark list (session
/// marks in incognito/peek). Returns a new sorted list; the input
/// is not mutated. Toggling a bookmark off keeps any note.
List<PageMark> togglePageMarkInList(
  List<PageMark> marks,
  int page, {
  required int nowMs,
}) {
  final next = [...marks];
  final i = next.indexWhere((m) => m.page == page);
  if (i < 0) {
    next.add(PageMark(page: page, updatedAtMs: nowMs));
  } else {
    final updated = next[i].copyWith(
      bookmarked: !next[i].bookmarked,
      updatedAtMs: nowMs,
    );
    if (updated.isEmpty) {
      next.removeAt(i);
    } else {
      next[i] = updated;
    }
  }
  next.sort((a, b) => a.page.compareTo(b.page));
  return next;
}

/// Apply a note edit to an in-memory mark list. An empty note on
/// an unbookmarked page removes the mark; a note alone (no
/// bookmark) is a valid mark.
List<PageMark> setPageMarkNoteInList(
  List<PageMark> marks,
  int page,
  String note, {
  required int nowMs,
}) {
  final clean = sanitizePageMarkNote(note);
  final next = [...marks];
  final i = next.indexWhere((m) => m.page == page);
  if (i < 0) {
    if (clean.isEmpty) return next;
    next.add(
      PageMark(page: page, bookmarked: false, note: clean, updatedAtMs: nowMs),
    );
  } else {
    final updated = next[i].copyWith(note: clean, updatedAtMs: nowMs);
    if (updated.isEmpty) {
      next.removeAt(i);
    } else {
      next[i] = updated;
    }
  }
  next.sort((a, b) => a.page.compareTo(b.page));
  return next;
}

/// Persistent page marks, per profile, in the same Hive box as
/// [ReadStore] so profile purge/backup paths that already cover
/// reading positions cover marks too.
///
/// One record per chapter (`pagemarks:<hash>`), value a map of
/// page index to `{b: bookmarked, n: note, t: updatedAtMs}`. The
/// key is hashed and the value holds no title, cover, or page
/// URL — a mark record alone never reveals what was read, which
/// is what keeps adult titles from leaking through this store.
///
/// Incognito writes are refused here as well as in the UI, so a
/// future caller that forgets the gate still cannot persist a
/// mark from an incognito session.
class PageMarkStore {
  PageMarkStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;
  ProfileId get _profileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  /// The shared box only when it is open as Box<Map>; a closed
  /// or foreign-typed box (legacy/hand-edited) yields null so
  /// reads are empty and writes inert instead of throwing
  /// HiveError from Hive.box<Map> (mirrors ReadStore siklus110).
  Box<Map>? get _boxOrNull {
    if (!Hive.isBoxOpen(ReadStore.boxName)) return null;
    try {
      return Hive.box<Map>(ReadStore.boxName);
    } on HiveError {
      return null;
    }
  }

  String _key(SourceId sourceId, ShowId showId, ChapterId chapterId) =>
      profileScopedKey(
        _profileId,
        'pagemarks:${hiveKey('$sourceId::$showId::$chapterId', maxBytes: 0)}',
      );

  /// All marks for a chapter, sorted by page. Empty when the box
  /// is not open (early boot) rather than throwing into the reader.
  List<PageMark> marksFor(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
  ) {
    final box = _boxOrNull;
    if (box == null) return const [];
    final raw = box.get(_key(sourceId, showId, chapterId));
    if (raw == null) return const [];
    final marks = <PageMark>[];
    for (final entry in raw.entries) {
      final page = int.tryParse(entry.key.toString());
      final value = entry.value;
      if (page == null || page < 0 || value is! Map) continue;
      final mark = PageMark(
        page: page,
        bookmarked: value['b'] == true,
        note: sanitizePageMarkNote(value['n']?.toString() ?? ''),
        updatedAtMs: (value['t'] as num?)?.toInt() ?? 0,
      );
      if (!mark.isEmpty) marks.add(mark);
    }
    marks.sort((a, b) => a.page.compareTo(b.page));
    return marks;
  }

  Future<bool> _save(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
    List<PageMark> marks,
  ) async {
    if (IncognitoMode.on) return false;
    final box = _boxOrNull;
    if (box == null) return false;
    final key = _key(sourceId, showId, chapterId);
    if (marks.isEmpty) {
      await box.delete(key);
      return true;
    }
    await box.put(key, {
      for (final m in marks)
        '${m.page}': {'b': m.bookmarked, 'n': m.note, 't': m.updatedAtMs},
    });
    return true;
  }

  /// Toggle the bookmark flag on [page], keeping any note.
  /// Returns false when the write was refused (incognito).
  Future<bool> toggleBookmark(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
    int page, {
    int? nowMs,
  }) {
    if (page < 0) return Future.value(false);
    return _save(
      sourceId,
      showId,
      chapterId,
      togglePageMarkInList(
        marksFor(sourceId, showId, chapterId),
        page,
        nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  /// Set (or clear, with an empty string) the note on [page].
  Future<bool> setNote(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
    int page,
    String note, {
    int? nowMs,
  }) {
    if (page < 0) return Future.value(false);
    return _save(
      sourceId,
      showId,
      chapterId,
      setPageMarkNoteInList(
        marksFor(sourceId, showId, chapterId),
        page,
        note,
        nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  /// Remove a page's mark entirely (bookmark and note).
  Future<bool> removeMark(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
    int page,
  ) {
    return _save(
      sourceId,
      showId,
      chapterId,
      marksFor(
        sourceId,
        showId,
        chapterId,
      ).where((m) => m.page != page).toList(),
    );
  }
}
