import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import '../models/media_item.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Personal rating / note / tags for one title (Detail v2).
///
/// Local only by design: this data is never synced, never sent to a
/// tracker, never included in analytics or a Wrapped share. It lives
/// in its own Hive box under an owner+profile-scoped key
/// (`o:<owner>:<profile>::...`, the torrentIdentity scheme), so one
/// account's notes can never surface under another — not even via
/// the default profile, whose id every account shares. Rows written
/// before owner scoping (legacy unprefixed / `p:<id>::` keys) carry
/// no owner and cannot be attributed safely, so they are never
/// shown to any account (fail-closed) and never deleted silently.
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
    this.sourceId,
    this.titleId,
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

  /// Title identity snapshot, written by the store on save. Lets
  /// statistics re-check the adult classification against the
  /// current catalogue/My List flag instead of trusting only the
  /// save-time [isAdult] snapshot. Null on rows written before
  /// this field existed; those keep the snapshot rule.
  final SourceId? sourceId;
  final EntityId? titleId;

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
    if (sourceId != null) 'sourceId': '$sourceId',
    if (titleId != null) 'titleId': '$titleId',
  };

  /// Anti-crash read: a corrupt or hand-edited payload degrades field
  /// by field instead of throwing. Wrong-typed fields are dropped,
  /// an out-of-range rating reads as unrated, and every string goes
  /// back through the same sanitizers the write path uses, so a
  /// stored payload can never resurrect oversized or unsafe text.
  static PersonalTitleEntry? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final ratingRaw = raw['rating'];
    // isFinite first: Infinity.roundToDouble()/toInt() throw, and a
    // corrupt payload must degrade per-field, never crash a read.
    final rating =
        ratingRaw is num &&
            ratingRaw.isFinite &&
            ratingRaw == ratingRaw.roundToDouble()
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
      // Finite and inside DateTime's representable range; an
      // extreme corrupt value degrades to unknown, never throws
      // or saturates into a fake far-future timestamp.
      updatedAtMs:
          updatedRaw is num &&
              updatedRaw.isFinite &&
              updatedRaw > 0 &&
              updatedRaw <= 8640000000000000
          ? updatedRaw.toInt()
          : 0,
      sourceId: _idSnapshot<SourceId>(raw['sourceId'], SourceId.new),
      titleId: _idSnapshot<EntityId>(raw['titleId'], EntityId.new),
    );
    return entry.isEmpty ? null : entry;
  }

  static T? _idSnapshot<T>(Object? raw, T Function(String) wrap) {
    if (raw is! String) return null;
    final clean = raw.trim();
    if (clean.isEmpty || clean.runes.length > maxEpisodeKeyRunes) {
      return null;
    }
    return wrap(clean);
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
      final cleanKey = personalEpisodeKey(key);
      if (cleanKey.isEmpty) continue;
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
              r == 0x00ad ||
              r == 0x061c ||
              r == 0x180e ||
              r == 0x200b ||
              r == 0x200c ||
              // 0x200d (ZWJ) stays: emoji sequences need it.
              r == 0x200e ||
              r == 0x200f ||
              (r >= 0x202a && r <= 0x202e) ||
              r == 0x2060 ||
              (r >= 0x2066 && r <= 0x2069) ||
              (r >= 0x206a && r <= 0x206f) ||
              r == 0xfeff),
    ),
  ).trim();
  if (kept.runes.length <= maxRunes) return kept;
  return String.fromCharCodes(kept.runes.take(maxRunes)).trim();
}

/// Canonical key for one episode/chapter note. Episode keys are
/// ids, never display text: strip the same control/bidi/zero-width
/// set as note text so a spoofed key cannot shadow or split a real
/// episode's note. An id longer than [maxEpisodeKeyRunes] is NOT
/// truncated — two long ids sharing a 256-rune prefix would collide
/// and one note would silently overwrite the other — it keeps a
/// readable prefix plus a hash of the full sanitized id, so distinct
/// long ids stay distinct. Idempotent: a canonical key maps to
/// itself, so the editor and the store agree on the same key.
String personalEpisodeKey(String raw) {
  final clean = _sanitizeText(raw, raw.runes.length);
  if (clean.runes.length <= maxEpisodeKeyRunes) return clean;
  final prefix = String.fromCharCodes(clean.runes.take(200));
  return '$prefix#${md5.convert(utf8.encode(clean))}';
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
    // Strip ASCII and fullwidth hash prefixes before dedupe, so
    // "#fav", "＃fav" and "fav" are one tag, not three.
    while (clean.startsWith('#') || clean.startsWith('＃')) {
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

  /// Current adult classification, when the caller can look the
  /// title up (statistics checks My List). OR-ed with the entry's
  /// save-time snapshot: a title marked adult after the note was
  /// saved still fails closed, never the reverse.
  bool Function(PersonalTitleEntry entry)? isAdultNow,
}) {
  var rated = 0;
  var ratingSum = 0;
  var notes = 0;
  var episodeNotes = 0;
  final tagCounts = <String, int>{};
  for (final entry in entries) {
    if ((entry.isAdult || (isAdultNow?.call(entry) ?? false)) &&
        !includeAdult) {
      continue;
    }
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

/// Owner+profile local store for [PersonalTitleEntry]. Own Hive box,
/// beside the status/category stores and for the same reason: a
/// cloud pull clears the list box, and a personal note must not be
/// collateral damage. Nothing here syncs anywhere.
///
/// Identity is the owner-scoped `<owner>:<dataProfileId>` string
/// (ViewerProfileStore.torrentIdentity): profile ids alone collide
/// across accounts — account A's `default` profile and account B's
/// `default` profile are different people. A null identity (profile
/// not loaded for the current user yet) reads and writes nothing:
/// identity unknown must never fall back to a shared bucket.
class PersonalTitleStore {
  PersonalTitleStore({
    String? Function()? currentIdentity,
    int Function()? nowMs,
  }) : _currentIdentity = currentIdentity,
       _nowMs = nowMs;

  final String? Function()? _currentIdentity;
  final int Function()? _nowMs;

  /// The live owner+profile identity, or null when it is not known
  /// yet. Editors bind to the value at open time and refuse to save
  /// or delete once it changes, so a draft written under profile A
  /// can never land in profile B's bucket.
  String? get currentIdentity {
    final identity = _currentIdentity?.call()?.trim();
    return identity == null || identity.isEmpty ? null : identity;
  }

  static const String boxName = 'personal_titles';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box? get _boxOrNull => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  /// Bumped on every mutation so Detail/statistics rebuild.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Per-key write generation. A rollback (gate closed mid-write)
  /// only restores its own previous value while it is still the
  /// newest write for that key; if a newer save/delete for the same
  /// title already landed, the rollback must not clobber it.
  final Map<String, int> _keyGenerations = {};

  int _nextGeneration(String key) =>
      _keyGenerations[key] = (_keyGenerations[key] ?? 0) + 1;

  /// Per-key write queue. Save/delete for one title run strictly
  /// one at a time, rollback included: with two concurrent writes
  /// whose gates both close mid-write, generation alone leaks —
  /// the first rollback is skipped as superseded and the second
  /// restores the first write as its "previous", leaving a write
  /// behind that no gate ever approved. Serialized, the second
  /// write only starts after the first has fully rolled back, so
  /// its previous value is the pre-write state and the final row
  /// is exactly what was there before both. Different keys (and
  /// different identities) never block each other.
  final Map<String, Future<void>> _keyQueues = {};

  Future<bool> _serialized(String key, Future<bool> Function() op) {
    final previous = _keyQueues[key] ?? Future<void>.value();
    final result = previous.then((_) => op());
    // The queue tail swallows errors so one failed write cannot
    // poison every later write for the key; the caller still sees
    // the error on [result] itself.
    final tail = result.then<void>((_) {}, onError: (_) {});
    _keyQueues[key] = tail;
    tail.whenComplete(() {
      if (identical(_keyQueues[key], tail)) _keyQueues.remove(key);
    });
    return result;
  }

  String _prefixFor(String identity) =>
      'o:${hiveKey(identity, maxBytes: 96)}::';

  /// Profile-deletion purge (AY15): every personal-title row of
  /// the deleted owner+profile identity dies with the profile, so
  /// a reused profile id never resurrects its titles. Runs
  /// through the per-key queue (and bumps each key generation) so
  /// a save queued before deletion cannot land after the purge.
  /// Other profiles, other owners sharing the profile id, and
  /// legacy ownerless rows are untouched.
  Future<void> forgetProfile(String owner, String profileId) async {
    final box = _boxOrNull;
    if (box == null || owner.isEmpty || profileId.isEmpty) return;
    final prefix = _prefixFor('$owner:$profileId');
    final doomed = [
      for (final key in box.keys)
        if (key is String && key.startsWith(prefix)) key,
    ];
    for (final key in doomed) {
      await _serialized(key, () async {
        _nextGeneration(key);
        await box.delete(key);
        return true;
      });
    }
    if (doomed.isNotEmpty) revision.value++;
  }

  String _keyFor(String identity, SourceId sourceId, EntityId id) {
    final prefix = _prefixFor(identity);
    return '$prefix${hiveKey('$sourceId::$id', maxBytes: 255 - utf8.encode(prefix).length)}';
  }

  /// The active identity's entry for one title, or null when there
  /// is none (or the box/identity is not ready — build must never
  /// throw and unknown identity must never read a shared bucket).
  PersonalTitleEntry? entryFor(MediaItem item) =>
      entryForIds(item.sourceId, item.id);

  PersonalTitleEntry? entryForIds(SourceId sourceId, EntityId id) {
    final box = _boxOrNull;
    final identity = currentIdentity;
    if (box == null || identity == null) return null;
    return PersonalTitleEntry.fromMap(
      box.get(_keyFor(identity, sourceId, id)),
    );
  }

  /// Every entry belonging to the active owner+profile — and only
  /// that identity. Legacy rows without an owner in the key match
  /// no prefix and are never returned (fail-closed, not deleted).
  /// Corrupt rows are skipped, never thrown on.
  List<PersonalTitleEntry> all() {
    final box = _boxOrNull;
    final identity = currentIdentity;
    if (box == null || identity == null) return const [];
    final prefix = _prefixFor(identity);
    return [
      for (final key in box.keys)
        if (key is String && key.startsWith(prefix))
          PersonalTitleEntry.fromMap(box.get(key)),
    ].whereType<PersonalTitleEntry>().toList();
  }

  /// Saves [entry] for the identity active at call time. Everything
  /// is re-sanitized here, so no caller can persist an out-of-range
  /// rating or an oversized note. An empty entry deletes the row.
  ///
  /// [stillAllowed] is the caller's live privacy gate (profile
  /// loaded, incognito off, adult gate open, same owner+profile as
  /// when the editor opened): it is checked before the write and
  /// again after, and a gate that closed mid-write rolls the
  /// previous value back, so a flip to Kids/incognito or another
  /// profile during the save cannot leave a persistent write
  /// behind. Returns false when nothing was kept.
  Future<bool> save(
    MediaItem item,
    PersonalTitleEntry entry, {
    required bool Function() stillAllowed,
  }) {
    final identity = currentIdentity;
    if (identity == null) return Future<bool>.value(false);
    final key = _keyFor(identity, item.sourceId, item.id);
    return _serialized(
      key,
      () => _saveLocked(item, entry, identity, key, stillAllowed),
    );
  }

  Future<bool> _saveLocked(
    MediaItem item,
    PersonalTitleEntry entry,
    String identity,
    String key,
    bool Function() stillAllowed,
  ) async {
    final box = _boxOrNull;
    // Re-checked at execution time, not call time: a write queued
    // behind another for this key must not land if the gate closed
    // (or the identity switched) while it waited.
    if (box == null || currentIdentity != identity || !stillAllowed()) {
      return false;
    }
    final generation = _nextGeneration(key);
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
      // OR, never downgrade: either surface marking the title
      // adult keeps the entry behind the adult gate.
      isAdult: entry.isAdult || item.isAdult,
      updatedAtMs: _nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch,
      sourceId: item.sourceId,
      titleId: item.id,
    );
    final previous = box.get(key);
    if (clean.isEmpty) {
      await box.delete(key);
    } else {
      await box.put(key, clean.toMap());
    }
    if (!stillAllowed() || currentIdentity != identity) {
      // The gate closed (or the identity switched) while Hive was
      // writing: restore exactly what was there before, unless a
      // newer write for this key has already superseded this one.
      if (_keyGenerations[key] == generation) {
        if (previous == null) {
          await box.delete(key);
        } else {
          await box.put(key, previous);
        }
      }
      revision.value++;
      return false;
    }
    revision.value++;
    return true;
  }

  /// Deletes the active identity's entry for one title. Same live
  /// gate contract as [save]: a closed gate deletes nothing, and a
  /// gate closing mid-delete restores the row.
  Future<bool> delete(
    MediaItem item, {
    required bool Function() stillAllowed,
  }) {
    final identity = currentIdentity;
    if (identity == null) return Future<bool>.value(false);
    final key = _keyFor(identity, item.sourceId, item.id);
    return _serialized(
      key,
      () => _deleteLocked(item, identity, key, stillAllowed),
    );
  }

  Future<bool> _deleteLocked(
    MediaItem item,
    String identity,
    String key,
    bool Function() stillAllowed,
  ) async {
    final box = _boxOrNull;
    if (box == null || currentIdentity != identity || !stillAllowed()) {
      return false;
    }
    final generation = _nextGeneration(key);
    final previous = box.get(key);
    await box.delete(key);
    if (!stillAllowed() || currentIdentity != identity) {
      if (previous != null && _keyGenerations[key] == generation) {
        await box.put(key, previous);
      }
      revision.value++;
      return false;
    }
    revision.value++;
    return true;
  }
}
