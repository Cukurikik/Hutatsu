import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import '../models/media_item.dart';
import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Personal rating / note / tags for one title (Detail v2).
///
/// Local only by design: this data is never synced, never sent to a
/// tracker, never included in analytics or a Wrapped share. It lives
/// in its own Hive box under a profile-scoped key (the house scheme:
/// default profile = legacy unprefixed key, others `p:<id>::...`), so
/// one profile's notes can never surface under another — a Kids
/// profile only ever reads its own bucket.
///
/// The rating is the viewer's own 1-10 score. It is deliberately
/// separate from the tracker score (AniList/MAL/Simkl, edited in the
/// tracker sync sheet) and from the catalogue community score:
/// writing here touches neither.
class PersonalTitleEntry {
  const PersonalTitleEntry({
    this.rating,
    this.note = '',
    this.tags = const [],
    this.episodeNotes = const {},
    this.episodeLabels = const {},
    this.isAdult = false,
    this.updatedAtMs = 0,
  });

  /// Own score, 1-10. Null = not rated (never shown as zero).
  final int? rating;

  /// Free-text note for the title, sanitized and capped on write.
  final String note;

  /// Personal tags, normalized (lowercase, deduped, capped).
  final List<String> tags;

  /// Notes per episode/chapter, keyed by the episode's stable id.
  final Map<String, String> episodeNotes;

  /// Display label snapshot per episode-note key ("Episode 12"), so a
  /// note stays readable when the current episode list no longer
  /// carries that episode. A label is only ever what the episode row
  /// itself showed; nothing is invented for a missing episode.
  final Map<String, String> episodeLabels;

  /// Adult flag snapshot from the title at save time. Consumers that
  /// quote personal data outside Detail (statistics) fail closed on
  /// it for Kids / adult-metadata-off / incognito, exactly like the
  /// activity ledger's adult snapshot.
  final bool isAdult;

  final int updatedAtMs;

  bool get isEmpty =>
      rating == null && note.isEmpty && tags.isEmpty && episodeNotes.isEmpty;

  Map<String, Object?> toMap() => {
    if (rating != null) 'rating': rating,
    'note': note,
    'tags': tags,
    'episodeNotes': episodeNotes,
    'episodeLabels': episodeLabels,
    'isAdult': isAdult,
    'updatedAtMs': updatedAtMs,
  };

  /// Anti-crash read: a corrupt or hand-edited payload degrades field
  /// by field instead of throwing. Wrong-typed fields are dropped,
  /// an out-of-range rating reads as unrated, and every string goes
  /// back through the same sanitizers the write path uses, so a
  /// stored payload can never resurrect oversized or unsafe text.
  static PersonalTitleEntry? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final ratingRaw = raw['rating'];
    final rating = ratingRaw is num && ratingRaw == ratingRaw.roundToDouble()
        ? personalRatingOrNull(ratingRaw.toInt())
        : null;
    final noteRaw = raw['note'];
    final tagsRaw = raw['tags'];
    final updatedRaw = raw['updatedAtMs'];
    final entry = PersonalTitleEntry(
      rating: rating,
      note: noteRaw is String ? sanitizePersonalNote(noteRaw) : '',
      tags: tagsRaw is List
          ? sanitizePersonalTags([
              for (final t in tagsRaw)
                if (t is String) t,
            ])
          : const [],
      episodeNotes: _stringMap(raw['episodeNotes'], sanitizeEpisodeNote),
      episodeLabels: _stringMap(raw['episodeLabels'], sanitizeEpisodeLabel),
      // Only an explicit true marks adult; anything else is the
      // catalogue not having marked it, same as MediaItem.isAdult.
      isAdult: raw['isAdult'] == true,
      updatedAtMs: updatedRaw is num && updatedRaw > 0
          ? updatedRaw.toInt()
          : 0,
    );
    return entry.isEmpty ? null : entry;
  }

  static Map<String, String> _stringMap(
    Object? raw,
    String Function(String) sanitize,
  ) {
    if (raw is! Map) return const {};
    final out = <String, String>{};
    for (final e in raw.entries) {
      final key = e.key;
      final value = e.value;
      if (key is! String || value is! String) continue;
      final cleanKey = key.trim();
      if (cleanKey.isEmpty || cleanKey.runes.length > maxEpisodeKeyRunes) {
        continue;
      }
      final cleanValue = sanitize(value);
      if (cleanValue.isEmpty) continue;
      out[cleanKey] = cleanValue;
      if (out.length >= maxEpisodeNotes) break;
    }
    return out;
  }
}

const int maxPersonalNoteRunes = 2000;
const int maxEpisodeNoteRunes = 1000;
const int maxEpisodeLabelRunes = 80;
const int maxEpisodeKeyRunes = 256;
const int maxEpisodeNotes = 200;
const int maxPersonalTags = 12;
const int maxPersonalTagRunes = 32;

/// A rating inside the legal 1-10 range, else null. Used on read so
/// corrupt data reads as unrated; the editor only offers 1-10 plus
/// clear, so a write never needs clamping into a score the viewer
/// did not pick.
int? personalRatingOrNull(int? value) =>
    value != null && value >= 1 && value <= 10 ? value : null;

/// Strips control/bidi-override characters (keeping newline and tab
/// in notes), trims, and caps by runes so a cap never splits a
/// surrogate pair.
String _sanitizeText(String raw, int maxRunes, {bool multiline = false}) {
  final kept = String.fromCharCodes(
    raw.runes.where(
      (r) =>
          (multiline && (r == 0x0a || r == 0x09)) ||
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
  if (kept.runes.length <= maxRunes) return kept;
  return String.fromCharCodes(kept.runes.take(maxRunes)).trim();
}

String sanitizePersonalNote(String raw) =>
    _sanitizeText(raw, maxPersonalNoteRunes, multiline: true);

String sanitizeEpisodeNote(String raw) =>
    _sanitizeText(raw, maxEpisodeNoteRunes, multiline: true);

String sanitizeEpisodeLabel(String raw) =>
    _sanitizeText(raw.replaceAll(RegExp(r'\s+'), ' '), maxEpisodeLabelRunes);

/// Normalizes personal tags: leading `#` dropped, inner whitespace
/// collapsed, lowercased, capped per tag and in count, deduped in
/// first-seen order. "Favorite", "#favorite" and " favorite " are
/// one tag, not three.
List<String> sanitizePersonalTags(Iterable<String> raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final tag in raw) {
    var clean = _sanitizeText(
      tag.replaceAll(RegExp(r'\s+'), ' '),
      maxPersonalTagRunes,
    ).toLowerCase();
    while (clean.startsWith('#')) {
      clean = clean.substring(1).trim();
    }
    if (clean.isEmpty || !seen.add(clean)) continue;
    out.add(clean);
    if (out.length >= maxPersonalTags) break;
  }
  return out;
}

/// Splits the editor's comma-separated tag field. A tag therefore
/// cannot contain a comma; that is stated by the field hint copy
/// ("separated by commas"), never silently mangled elsewhere.
List<String> parsePersonalTags(String raw) =>
    sanitizePersonalTags(raw.split(','));

/// Fail-closed gate for personal data on an adult title — the same
/// rule as the cast/trailer gate (`adultMetadata && !Kids &&
/// !incognito`, profile not loaded yet = closed). Non-adult titles
/// still need a loaded profile (identity unknown must not read the
/// default bucket) and incognito hides personal notes entirely:
/// incognito is the "pause recording me" switch, and a private note
/// is exactly what it should not surface or write.
bool personalTitleAllowed({
  required bool isAdult,
  required bool adultMetadata,
  required bool profileLoaded,
  required bool isKids,
  required bool incognito,
}) {
  if (!profileLoaded || incognito) return false;
  if (!isAdult) return true;
  return adultMetadata && !isKids;
}

/// Aggregate over one profile's personal entries, for statistics.
/// Computed on-device from the local box only. Adult entries are
/// excluded unless [includeAdult] — the caller passes the same
/// fail-closed adult gate Detail uses, so a Kids profile (or
/// incognito, or the adult toggle off) never sees adult personal
/// data counted, even if the same profile rated it before flipping.
class PersonalTitleSummary {
  const PersonalTitleSummary({
    this.ratedCount = 0,
    this.averageRating,
    this.noteCount = 0,
    this.episodeNoteCount = 0,
    this.topTags = const [],
  });

  final int ratedCount;

  /// Mean of the viewer's own ratings, null when nothing is rated —
  /// never a fabricated zero.
  final double? averageRating;
  final int noteCount;
  final int episodeNoteCount;

  /// Most-used tags, count descending then name, at most five.
  final List<({String tag, int count})> topTags;

  bool get isEmpty =>
      ratedCount == 0 && noteCount == 0 && episodeNoteCount == 0;
}

PersonalTitleSummary summarizePersonalTitles(
  Iterable<PersonalTitleEntry> entries, {
  required bool includeAdult,
}) {
  var rated = 0;
  var ratingSum = 0;
  var notes = 0;
  var episodeNotes = 0;
  final tagCounts = <String, int>{};
  for (final entry in entries) {
    if (entry.isAdult && !includeAdult) continue;
    final rating = entry.rating;
    if (rating != null) {
      rated++;
      ratingSum += rating;
    }
    if (entry.note.isNotEmpty) notes++;
    episodeNotes += entry.episodeNotes.length;
    for (final tag in entry.tags) {
      tagCounts[tag] = (tagCounts[tag] ?? 0) + 1;
    }
  }
  final top = tagCounts.entries.toList()
    ..sort((a, b) {
      final byCount = b.value.compareTo(a.value);
      return byCount != 0 ? byCount : a.key.compareTo(b.key);
    });
  return PersonalTitleSummary(
    ratedCount: rated,
    averageRating: rated == 0 ? null : ratingSum / rated,
    noteCount: notes,
    episodeNoteCount: episodeNotes,
    topTags: [
      for (final e in top.take(5)) (tag: e.key, count: e.value),
    ],
  );
}

/// Per-profile local store for [PersonalTitleEntry]. Own Hive box,
/// beside the status/category stores and for the same reason: a
/// cloud pull clears the list box, and a personal note must not be
/// collateral damage. Nothing here syncs anywhere.
class PersonalTitleStore {
  PersonalTitleStore({
    ProfileId Function()? currentProfileId,
    int Function()? nowMs,
  }) : _currentProfileId = currentProfileId,
       _nowMs = nowMs;

  final ProfileId Function()? _currentProfileId;
  final int Function()? _nowMs;

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  static const String boxName = 'personal_titles';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box? get _boxOrNull => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  /// Bumped on every mutation so Detail/statistics rebuild.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  String _keyFor(ProfileId profileId, SourceId sourceId, EntityId id) =>
      profileScopedKey(profileId, hiveKey('$sourceId::$id'));

  /// The active profile's entry for one title, or null when there is
  /// none (or the box is not open yet — build must never throw).
  PersonalTitleEntry? entryFor(MediaItem item) =>
      entryForIds(item.sourceId, item.id);

  PersonalTitleEntry? entryForIds(SourceId sourceId, EntityId id) {
    final box = _boxOrNull;
    if (box == null) return null;
    return PersonalTitleEntry.fromMap(
      box.get(_keyFor(_profileId, sourceId, id)),
    );
  }

  /// Every entry belonging to the active profile — and only that
  /// profile. Corrupt rows are skipped, never thrown on.
  List<PersonalTitleEntry> all() {
    final box = _boxOrNull;
    if (box == null) return const [];
    final profileId = _profileId;
    return [
      for (final key in box.keys)
        if (profileOwnsKey(key, profileId))
          PersonalTitleEntry.fromMap(box.get(key)),
    ].whereType<PersonalTitleEntry>().toList();
  }

  /// Saves [entry] for the profile active at call time. Everything
  /// is re-sanitized here, so no caller can persist an out-of-range
  /// rating or an oversized note. An empty entry deletes the row.
  ///
  /// [stillAllowed] is the caller's live privacy gate (profile
  /// loaded, incognito off, adult gate open, same profile): it is
  /// checked before the write and again after, and a gate that
  /// closed mid-write rolls the previous value back, so a flip to
  /// Kids/incognito during the save cannot leave a persistent write
  /// behind. Returns false when nothing was kept.
  Future<bool> save(
    MediaItem item,
    PersonalTitleEntry entry, {
    required bool Function() stillAllowed,
  }) async {
    final box = _boxOrNull;
    if (box == null || !stillAllowed()) return false;
    final profileId = _profileId;
    final key = _keyFor(profileId, item.sourceId, item.id);
    final episodeNotes = PersonalTitleEntry._stringMap(
      entry.episodeNotes,
      sanitizeEpisodeNote,
    );
    final clean = PersonalTitleEntry(
      rating: personalRatingOrNull(entry.rating),
      note: sanitizePersonalNote(entry.note),
      tags: sanitizePersonalTags(entry.tags),
      episodeNotes: episodeNotes,
      // Labels only for notes that survive sanitizing.
      episodeLabels: {
        for (final e in PersonalTitleEntry._stringMap(
          entry.episodeLabels,
          sanitizeEpisodeLabel,
        ).entries)
          if (episodeNotes.containsKey(e.key)) e.key: e.value,
      },
      isAdult: entry.isAdult,
      updatedAtMs: _nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch,
    );
    final previous = box.get(key);
    if (clean.isEmpty) {
      await box.delete(key);
    } else {
      await box.put(key, clean.toMap());
    }
    if (!stillAllowed() || _profileId != profileId) {
      // The gate closed (or the profile switched) while Hive was
      // writing: restore exactly what was there before.
      if (previous == null) {
        await box.delete(key);
      } else {
        await box.put(key, previous);
      }
      revision.value++;
      return false;
    }
    revision.value++;
    return true;
  }

  /// Deletes the active profile's entry for one title. Same live
  /// gate contract as [save]: a closed gate deletes nothing.
  Future<bool> delete(
    MediaItem item, {
    required bool Function() stillAllowed,
  }) async {
    final box = _boxOrNull;
    if (box == null || !stillAllowed()) return false;
    final profileId = _profileId;
    final key = _keyFor(profileId, item.sourceId, item.id);
    final previous = box.get(key);
    await box.delete(key);
    if (!stillAllowed() || _profileId != profileId) {
      if (previous != null) await box.put(key, previous);
      revision.value++;
      return false;
    }
    revision.value++;
    return true;
  }
}
