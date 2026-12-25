import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';

import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A chapter's stored reading record, captured before a bulk mark so the
/// bulk mark can be undone exactly. [existed] separates "no record at all"
/// from a record that merely sits at position zero.
class ReadMarkSnapshot {
  const ReadMarkSnapshot({
    required this.existed,
    required this.pos,
    required this.total,
    required this.read,
    this.sentenceIndex,
  });

  final bool existed;
  final int pos;
  final int total;

  /// The hand-set read flag, kept apart from positional finished-ness: a
  /// chapter read to 96% is finished without the flag, and restoring it
  /// with the flag set would change what later unmarking does.
  final bool read;
  final int? sentenceIndex;
}

/// Hive-backed per-(sourceId, showId, chapterId) reading positions.
///
/// The reading analogue of ResumeStore: local-only, not synced (Continue
/// Reading syncs via ReadHistory, added separately).
///
/// Convention:
///  - manga: pos = page index, total = page count.
///  - novel: pos = scroll permille (0–1000), total = 1000.

// Siklus128: box read_positions bisa sudah terbuka
// Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain, atau
// tipe asing (Box<String>/List/skalar) - Hive.box<Map> throw
// HiveError dan abort ReadStore/PageMarkStore (pola
// siklus118-127). Satu definisi bersama untuk dua store di
// box yang sama: baca/tulis lewat tipe yang benar-benar
// terbuka, nilai bukan Map dilewati; tipe asing/tutup
// fail-closed (get null, containsKey false, put/delete
/// no-op, box asing utuh).
class ReadPositionsBox {
  const ReadPositionsBox.unavailable()
    : _get = null,
      _containsKey = null,
      _put = null,
      _delete = null;

  ReadPositionsBox.of(Box<dynamic> box)
    : _get = ((dynamic k) => box.get(k)),
      _containsKey = ((dynamic k) => box.containsKey(k)),
      _put = ((dynamic k, Map v) => box.put(k, v)),
      _delete = ((dynamic k) => box.delete(k));

  static ReadPositionsBox open() {
    if (!Hive.isBoxOpen(ReadStore.boxName)) {
      return const ReadPositionsBox.unavailable();
    }
    for (final open in <ReadPositionsBox Function()>[
      () => ReadPositionsBox.of(Hive.box<Map>(ReadStore.boxName)),
      () => ReadPositionsBox.of(Hive.box<dynamic>(ReadStore.boxName)),
      () => ReadPositionsBox.of(Hive.box<Object?>(ReadStore.boxName)),
      () => ReadPositionsBox.of(Hive.box<Object>(ReadStore.boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return const ReadPositionsBox.unavailable();
  }

  final dynamic Function(dynamic)? _get;
  final bool Function(dynamic)? _containsKey;
  final Future<void> Function(dynamic, Map)? _put;
  final Future<void> Function(dynamic)? _delete;

  bool get available => _get != null;

  Map? get(dynamic key) {
    final v = _get?.call(key);
    return v is Map ? v : null;
  }

  bool containsKey(dynamic key) => _containsKey?.call(key) ?? false;

  Future<void> put(dynamic key, Map value) async {
    await _put?.call(key, value);
  }

  Future<void> delete(dynamic key) async {
    await _delete?.call(key);
  }
}

class ReadStore {
  ReadStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const String boxName = 'read_positions';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  /// Null when the box is closed or open with a foreign type
  /// (legacy/hand-edited), so every read is empty and every write
  /// is inert instead of throwing HiveError from Hive.box<Map>.
  WhitelistedBox? get _boxOrNull =>
      WhitelistedBox.openOrNull(boxName, mapFirst: true);

  // Key includes the SHOW because chapter ids can repeat across titles —
  // without it, one show's read position collides with another's.
  String _key(SourceId sourceId, ShowId showId, ChapterId chapterId) =>
      profileScopedKey(_profileId, hiveKey('$sourceId::$showId::$chapterId'));

  // Separate records keep bookmarks out of resume lookups and let library
  // backups merge them independently of reading positions.
  String _bookmarkKey(SourceId sourceId, ShowId showId, ChapterId chapterId) =>
      profileScopedKey(
        _profileId,
        'bookmark:${hiveKey('$sourceId::$showId::$chapterId', maxBytes: 0)}',
      );

  bool isBookmarked(SourceId sourceId, ShowId showId, ChapterId chapterId) =>
      _boxOrNull?.containsKey(_bookmarkKey(sourceId, showId, chapterId)) ??
      false;

  Future<void> setBookmarked(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId, {
    required bool bookmarked,
  }) {
    final box = _boxOrNull;
    if (box == null) return Future<void>.value();
    final key = _bookmarkKey(sourceId, showId, chapterId);
    return bookmarked
        ? box.put(key, const <String, dynamic>{})
        : box.delete(key);
  }

  Future<void> save(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId, {
    required int pos,
    required int total,
    int? sentenceIndex,
  }) async {
    if (IncognitoMode.on) return; // incognito: don't remember reading position
    if (!Hive.isBoxOpen(boxName)) await init();
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(sourceId, showId, chapterId);
    // Carry a hand-set read flag across. This REPLACES the record, so without
    // this, marking a chapter read and then scrolling a single pixel wiped the
    // flag on the next autosave and the chapter quietly un-marked itself.
    final prevRaw = box.get(key);
    final prev = prevRaw is Map ? prevRaw : null;
    final wasMarkedRead = prev?['read'] == true;
    final sentence = sentenceIndex ??
        (prev?['sentenceIndex'] is num
            ? (prev!['sentenceIndex'] as num).toInt()
            : null);
    await box.put(key, {
      'pos': pos,
      'total': total,
      if (wasMarkedRead) 'read': true,
      'sentenceIndex': ?sentence,
    });
  }

  ({int pos, int total})? get(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
  ) {
    final raw = _boxOrNull?.get(_key(sourceId, showId, chapterId));
    if (raw is! Map) return null;
    final m = <String, dynamic>{
      for (final e in raw.entries)
        if (e.key is String) e.key as String: e.value,
    };
    return (
      pos: (m['pos'] as num?)?.toInt() ?? 0,
      total: (m['total'] as num?)?.toInt() ?? 0,
    );
  }

  int? sentenceIndex(SourceId sourceId, ShowId showId, ChapterId chapterId) =>
      (_boxOrNull?.get(_key(sourceId, showId, chapterId))?['sentenceIndex']
              as num?)
          ?.toInt();

  /// True when the chapter is effectively done: last page (manga) or ≥95%
  /// scrolled (novel, where total is always 1000).
  /// Mark a chapter read (or not) by hand, from the chapter list's long-press
  /// menu.
  ///
  /// Stores a flag rather than faking a read position. Writing `pos == total`
  /// would make it "finished" but would also tell the reader to reopen the
  /// chapter at its last page, which is not what someone who never opened it
  /// meant. Unmarking clears the position too, or a genuinely-read chapter
  /// would still pass the 95% rule below and read as finished anyway.
  ///
  /// Runs in incognito on purpose: this is an explicit request to record
  /// something, not the passive history incognito exists to suppress.
  Future<void> setRead(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId, {
    required bool read,
  }) async {
    if (!Hive.isBoxOpen(boxName)) await init();
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(sourceId, showId, chapterId);
    final raw = box.get(key);
    final m = raw == null
        ? <String, dynamic>{}
        : raw is Map
            ? {for (final e in raw.entries) if (e.key is String) e.key as String: e.value}
            : <String, dynamic>{};
    if (read) {
      m['read'] = true;
    } else {
      m.remove('read');
      m.remove('sentenceIndex');
      m['pos'] = 0;
    }
    await box.put(key, m);
  }

  bool finished(SourceId sourceId, ShowId showId, ChapterId chapterId) {
    // The hand-set flag wins: it is the only signal for a chapter that was
    // never opened.
    final raw = _boxOrNull?.get(_key(sourceId, showId, chapterId));
    if (raw is Map && raw['read'] == true) return true;
    final mark = get(sourceId, showId, chapterId);
    if (mark == null || mark.total <= 0) return false;
    if (mark.total == 1000) return mark.pos >= 950; // novel: 95% of permille
    // Manga: 95% of the way through, not the literal last page. Vertical
    // (webtoon) position is estimated proportionally from scroll pixels, which
    // assumes uniform page heights — manhwa pages vary wildly and the reader
    // adds a next-chapter footer, so the estimate tops out short of the final
    // index. Measured on a 99-page chapter: scrolling to the visible end
    // ("To be continued") reported pos=95, so `pos >= total - 1` was
    // unreachable and the chapter could never be marked read — which also
    // meant it never scrobbled. 95% matches the novel rule above and the
    // player's 92%.
    final last = mark.total - 1;
    return mark.pos >= last || mark.pos >= last * 0.95;
  }

  /// Capture a chapter's record for a later [restoreSnapshot].
  ReadMarkSnapshot snapshot(SourceId sourceId, ShowId showId, ChapterId chapterId) {
    final raw = _boxOrNull?.get(_key(sourceId, showId, chapterId));
    if (raw is! Map) {
      return const ReadMarkSnapshot(
        existed: false,
        pos: 0,
        total: 0,
        read: false,
      );
    }
    final m = <String, dynamic>{
      for (final e in raw.entries)
        if (e.key is String) e.key as String: e.value,
    };
    return ReadMarkSnapshot(
      existed: true,
      pos: (m['pos'] as num?)?.toInt() ?? 0,
      total: (m['total'] as num?)?.toInt() ?? 0,
      read: m['read'] == true,
      sentenceIndex: (m['sentenceIndex'] as num?)?.toInt(),
    );
  }

  /// Put back a [snapshot] exactly. Undoing a bulk mark through [setRead]
  /// with `read: false` would zero a genuinely part-read chapter's
  /// position along with the hand-set flag.
  Future<void> restoreSnapshot(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
    ReadMarkSnapshot snapshot,
  ) async {
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(sourceId, showId, chapterId);
    if (!snapshot.existed) {
      await box.delete(key);
      return;
    }
    await box.put(key, {
      'pos': snapshot.pos,
      'total': snapshot.total,
      if (snapshot.read) 'read': true,
      'sentenceIndex': ?snapshot.sentenceIndex,
    });
  }
}
