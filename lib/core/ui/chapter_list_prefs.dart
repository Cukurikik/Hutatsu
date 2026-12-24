import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Per-title chapter/episode list preferences (AY30): sort direction,
/// bookmarked-only, unfinished-only and the selected scanlation group.
///
/// Before AY30 these were visit state on the detail screen, seeded from
/// the global [DetailPrefs] default, so a reader who always hides one
/// scanlator or reads newest-first had to redo it on every visit. They
/// are now persisted per (profile, source, title) in the ui_prefs box.
///
/// Fail-closed: incognito neither reads nor writes (a private session
/// must not leak which titles it opened, nor inherit stored filters),
/// and blank/padded identities never write.
class ChapterListPrefs {
  const ChapterListPrefs({
    this.reverse,
    this.bookmarkedOnly = false,
    this.unfinishedOnly = false,
    this.scanlator,
  });

  /// Null means "no per-title choice yet" — the caller falls back to
  /// the global default instead of a baked-in direction.
  final bool? reverse;
  final bool bookmarkedOnly;
  final bool unfinishedOnly;
  final String? scanlator;

  @override
  bool operator ==(Object other) =>
      other is ChapterListPrefs &&
      other.reverse == reverse &&
      other.bookmarkedOnly == bookmarkedOnly &&
      other.unfinishedOnly == unfinishedOnly &&
      other.scanlator == scanlator;

  @override
  int get hashCode =>
      Object.hash(reverse, bookmarkedOnly, unfinishedOnly, scanlator);
}

class ChapterListPrefsStore {
  ChapterListPrefsStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;
  ProfileId get _profileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const String boxName = 'ui_prefs';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  // A foreign-typed ui_prefs box (opened Box<int>/Box<String> by a
  // bad restore or another build) must fail closed — load null,
  // save inert zero-write — instead of crashing the detail screen
  // with HiveError on a plain Hive.box call. The foreign box is
  // left untouched and never reopened here; boot owns opening.
  // Compatible typings (dynamic/Object?/Object/Map) read and write
  // the same Map payload exactly as before.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Foreign-typed: fall through to the whitelist.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Not Object?-typed either.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      // Not Object-typed either.
    }
    try {
      return Hive.box<Map<dynamic, dynamic>>(boxName);
    } on HiveError {
      return null;
    }
  }

  bool _valid(SourceId sourceId, ShowId showId) =>
      sourceId.trim().isNotEmpty &&
      sourceId == sourceId.trim() &&
      showId.trim().isNotEmpty &&
      showId == showId.trim();

  String _key(SourceId sourceId, ShowId showId) => profileScopedKey(
    _profileId,
    hiveKey('chapterListPrefs:$sourceId::$showId'),
  );

  ChapterListPrefs? load(SourceId sourceId, ShowId showId) {
    if (IncognitoMode.on || !_valid(sourceId, showId)) return null;
    final box = _boxOrNull;
    if (box == null) return null;
    final Object? raw;
    try {
      raw = box.get(_key(sourceId, showId));
    } on HiveError {
      return null;
    }
    if (raw is! Map) return null;
    final scanlator = raw['scanlator'];
    return ChapterListPrefs(
      reverse: raw['reverse'] is bool ? raw['reverse'] as bool : null,
      bookmarkedOnly: raw['bookmarkedOnly'] == true,
      unfinishedOnly: raw['unfinishedOnly'] == true,
      scanlator: scanlator is String && scanlator.trim().isNotEmpty
          ? scanlator
          : null,
    );
  }

  Future<void> save(
    SourceId sourceId,
    ShowId showId,
    ChapterListPrefs prefs,
  ) async {
    if (IncognitoMode.on || !_valid(sourceId, showId)) return;
    await init();
    final box = _boxOrNull;
    if (box == null) return;
    try {
      await box.put(_key(sourceId, showId), {
        if (prefs.reverse != null) 'reverse': prefs.reverse,
        'bookmarkedOnly': prefs.bookmarkedOnly,
        'unfinishedOnly': prefs.unfinishedOnly,
        if (prefs.scanlator != null && prefs.scanlator!.trim().isNotEmpty)
          'scanlator': prefs.scanlator,
      });
    } on HiveError {
      // Foreign box raced in after the check: fail closed.
      return;
    }
  }
}
