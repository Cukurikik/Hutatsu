import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../../core/models/media_item.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/ui/home_rows_prefs.dart';
import 'because_you_prefs.dart';
import 'cubit/because_you_scorer.dart';

/// "Less like this" feedback for the "Because You…" row (UX11),
/// built on the ronde-71 scorer instead of beside it: the long-press
/// sheet quotes the pick's real reason and this store records the
/// rejection, which the scorer then honours on the next merge.
///
/// What is stored is deliberately thin: the rejected title's own
/// identities (the same identity set the adult veto uses, so a twin
/// copy under another source is hidden too) and a per-genre penalty
/// counter. No seed title, no history, no taste profile is written
/// here — a stored identity can only ever remove a pick, never name
/// one, so an adult title rejected while adult metadata was allowed
/// cannot leak into a later Kids / adult-off row through this store.
///
/// The gate is fail-closed and shared by display, write and apply:
/// a Kids profile or an identity that has not loaded for the
/// current user shows nothing and writes nothing; incognito keeps
/// feedback in memory for the session only (the row itself stays
/// absent in incognito, as ronde 71 decided — this is defence in
/// depth for any surface that could still call in, and the session
/// copy is dropped when incognito turns off so an incognito action
/// never shapes the normal session). Everything else persists per
/// profile in the home-rows prefs box under a profile-scoped key,
/// the same box and key shape as [BecauseYouPrefs], so the
/// profile-delete purge already sweeps it.
enum BecauseYouFeedbackMode {
  /// Kids profile, or identity not loaded: no reason sheet, no
  /// write, stored feedback not applied.
  blocked,

  /// Incognito: memory only, never persisted.
  sessionOnly,

  /// Normal profile: persisted per profile.
  persistent,
}

/// The one gate decision, pure so every caller (phone sheet, TV
/// sheet, inputs, store) resolves it identically.
BecauseYouFeedbackMode becauseYouFeedbackMode({
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
}) {
  if (!identityLoaded || isKids) return BecauseYouFeedbackMode.blocked;
  if (incognito) return BecauseYouFeedbackMode.sessionOnly;
  return BecauseYouFeedbackMode.persistent;
}

/// One profile's recorded rejections, as the scorer consumes them.
class BecauseYouFeedback {
  const BecauseYouFeedback({
    this.hiddenIdentities = const {},
    this.genrePenalty = const {},
    this.genrePenaltyAt = const {},
  });

  /// Identities of titles the user rejected: never picked again
  /// for this profile, under any source spelling.
  final Set<String> hiddenIdentities;

  /// Normalized genre -> accumulated penalty. Each rejection adds
  /// [BecauseYouFeedbackStore.penaltyPerRejection] to every genre
  /// the rejected title carries, so repeated rejections of one
  /// genre eventually outweigh even a finished-title seed, while a
  /// single rejection only demotes.
  final Map<String, int> genrePenalty;

  /// AY12: normalized genre -> epoch millis of its last rejection,
  /// the seam penalty decay hangs on. A genre with no stamp is a
  /// legacy (v1) penalty: its age is unknown and never invented,
  /// so it does not decay until a fresh rejection stamps it —
  /// the same undated-never-decays rule the seed scorer uses.
  final Map<String, int> genrePenaltyAt;

  /// AY12: this feedback with genre penalties decayed to [now]:
  /// one rejection's worth ([BecauseYouFeedbackStore
  /// .penaltyPerRejection]) is forgotten per
  /// [becauseYouDecayAfterDays] since the genre's last rejection,
  /// so a genre rejected years ago stops vetoing today's taste.
  /// Hidden identities never decay — rejecting a title is explicit
  /// and permanent. The stamp advances by the periods already
  /// decayed, so re-encoding this value and decoding it later
  /// cannot decay the same period twice.
  BecauseYouFeedback decayed(DateTime now) {
    if (genrePenaltyAt.isEmpty) return this;
    final penalties = <String, int>{};
    final stamps = <String, int>{};
    for (final e in genrePenalty.entries) {
      final at = genrePenaltyAt[e.key];
      if (at == null) {
        penalties[e.key] = e.value;
        continue;
      }
      final ageMs = now.millisecondsSinceEpoch - at;
      final periodMs =
          const Duration(days: becauseYouDecayAfterDays).inMilliseconds;
      final periods = ageMs <= 0 ? 0 : ageMs ~/ periodMs;
      final value =
          e.value - periods * BecauseYouFeedbackStore.penaltyPerRejection;
      if (value <= 0) continue;
      penalties[e.key] = value;
      stamps[e.key] = at + periods * periodMs;
    }
    return BecauseYouFeedback(
      hiddenIdentities: hiddenIdentities,
      genrePenalty: penalties,
      genrePenaltyAt: stamps,
    );
  }

  bool get isEmpty => hiddenIdentities.isEmpty && genrePenalty.isEmpty;

  /// Content fingerprint for the inputs memo: any recorded
  /// rejection must re-rank the row on the next merge, never serve
  /// the pre-rejection picks from the memo.
  int get fingerprint => Object.hash(
    Object.hashAllUnordered(hiddenIdentities),
    Object.hashAllUnordered([
      for (final e in genrePenalty.entries) Object.hash(e.key, e.value),
    ]),
  );
}

class BecauseYouFeedbackStore {
  const BecauseYouFeedbackStore._();

  static const String _key = 'because_you_feedback';

  /// Penalty one rejection adds to each of the title's genres.
  /// Seed weights are 3 (finished) / 2 (ledger) / 1 (following),
  /// so one rejection outweighs a following-only match and demotes
  /// a finished-title match; two outweigh the finished seed too.
  static const int penaltyPerRejection = 2;

  /// Bounds so a corrupt or runaway store can never bloat the box
  /// or veto the whole catalogue: oldest identities/penalties are
  /// dropped first when a cap is hit.
  static const int maxHiddenIdentities = 400;
  static const int maxGenres = 64;
  static const int maxPenaltyPerGenre = 12;

  static String keyFor(ProfileId profileId) =>
      profileScopedKey(profileId, _key);

  /// Session-only feedback per profile (incognito). Memory only;
  /// cleared by [clearSession] when incognito turns off.
  static final Map<ProfileId, BecauseYouFeedback> _session = {};

  static void clearSession() => _session.clear();

  /// The feedback to apply for [profileId] under [mode]. Blocked
  /// reads as empty: stored feedback is not applied to a Kids
  /// profile or before identity loads, even if it was recorded
  /// when the profile was neither.
  static BecauseYouFeedback read(
    ProfileId profileId,
    BecauseYouFeedbackMode mode, {
    DateTime? now,
  }) => switch (mode) {
    BecauseYouFeedbackMode.blocked => const BecauseYouFeedback(),
    BecauseYouFeedbackMode.sessionOnly =>
      (_session[profileId] ?? const BecauseYouFeedback())
          .decayed(now ?? DateTime.now()),
    BecauseYouFeedbackMode.persistent =>
      _readPersisted(profileId, now: now),
  };

  static BecauseYouFeedback _readPersisted(
    ProfileId profileId, {
    DateTime? now,
  }) {
    if (!Hive.isBoxOpen(HomeRowsPrefs.boxName)) {
      return const BecauseYouFeedback();
    }
    for (final open in <Object? Function() Function()>[
      () => () => Hive.box<dynamic>(HomeRowsPrefs.boxName).get(keyFor(profileId)),
      () => () => Hive.box<Object?>(HomeRowsPrefs.boxName).get(keyFor(profileId)),
      () => () => Hive.box<Object>(HomeRowsPrefs.boxName).get(keyFor(profileId)),
      () => () => Hive.box<Map>(HomeRowsPrefs.boxName).get(keyFor(profileId)),
    ]) {
      try {
        return decode(open()(), now: now);
      } catch (_) {}
    }
    return const BecauseYouFeedback();
  }

  /// Defensive decode: anything that is not exactly the shape
  /// [record] writes reads as empty, never as a partial veto.
  static BecauseYouFeedback decode(Object? raw, {DateTime? now}) {
    if (raw is! Map) return const BecauseYouFeedback();
    final hiddenRaw = raw['hidden'];
    final genresRaw = raw['genres'];
    final hidden = <String>{
      if (hiddenRaw is List)
        for (final value in hiddenRaw)
          if (value is String && value.trim().isNotEmpty)
            becauseYouNormalizeIdentityKey(value),
    };
    final penalties = <String, int>{};
    if (genresRaw is Map) {
      for (final entry in genresRaw.entries) {
        final genre = entry.key;
        final penalty = entry.value;
        if (genre is! String || penalty is! num) continue;
        final normalized = becauseYouNormalizeGenre(genre);
        if (normalized.isEmpty || normalized.length > 40) continue;
        final value = penalty.toInt();
        if (value <= 0) continue;
        penalties[normalized] = value > maxPenaltyPerGenre
            ? maxPenaltyPerGenre
            : value;
      }
    }
    final kept = Map.fromEntries(penalties.entries.take(maxGenres));
    final stampsRaw = raw['genreAt'];
    final stamps = <String, int>{
      if (stampsRaw is Map)
        for (final entry in stampsRaw.entries)
          if (entry.key is String &&
              entry.value is num &&
              kept.containsKey(
                becauseYouNormalizeGenre(entry.key as String),
              ))
            becauseYouNormalizeGenre(entry.key as String):
                (entry.value as num).toInt(),
    };
    return BecauseYouFeedback(
      hiddenIdentities: hidden.take(maxHiddenIdentities).toSet(),
      genrePenalty: kept,
      genrePenaltyAt: stamps,
    ).decayed(now ?? DateTime.now());
  }

  /// Stored shape v2: v1 plus per-genre rejection stamps
  /// (`genreAt`) for AY12 decay. A v1 reader ignores the extra
  /// key; a v2 reader treats a missing stamp as undated.
  static Map<String, Object> encode(BecauseYouFeedback feedback) => {
    'v': 2,
    'hidden': feedback.hiddenIdentities.toList(),
    'genres': feedback.genrePenalty,
    if (feedback.genrePenaltyAt.isNotEmpty)
      'genreAt': feedback.genrePenaltyAt,
  };

  /// [feedback] with [item] rejected: its identities hidden and
  /// each of its genres penalized, caps enforced oldest-first.
  static BecauseYouFeedback reject(
    BecauseYouFeedback feedback,
    MediaItem item, {
    DateTime? now,
  }) {
    final hidden = <String>{
      ...feedback.hiddenIdentities,
      ...becauseYouItemIdentities(item),
    };
    while (hidden.length > maxHiddenIdentities) {
      hidden.remove(hidden.first);
    }
    final penalties = {...feedback.genrePenalty};
    final stamps = {...feedback.genrePenaltyAt};
    final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
    for (final genre in item.genres) {
      final normalized = becauseYouNormalizeGenre(genre);
      if (normalized.isEmpty || normalized.length > 40) continue;
      final next = (penalties[normalized] ?? 0) + penaltyPerRejection;
      penalties[normalized] = next > maxPenaltyPerGenre
          ? maxPenaltyPerGenre
          : next;
      // AY12: a fresh rejection restarts this genre's decay clock.
      stamps[normalized] = stamp;
    }
    while (penalties.length > maxGenres) {
      stamps.remove(penalties.keys.first);
      penalties.remove(penalties.keys.first);
    }
    return BecauseYouFeedback(
      hiddenIdentities: hidden,
      genrePenalty: penalties,
      genrePenaltyAt: stamps,
    );
  }

  /// Record one rejection. Returns false — and writes nothing,
  /// anywhere — when [mode] is blocked. A persistent write is
  /// awaited before the revision bump, the same contract as
  /// [BecauseYouPrefs.setEnabledFor], so Home never re-merges
  /// from a value that is not stored yet.
  static Future<bool> record(
    ProfileId profileId,
    BecauseYouFeedbackMode mode,
    MediaItem item,
  ) async {
    switch (mode) {
      case BecauseYouFeedbackMode.blocked:
        return false;
      case BecauseYouFeedbackMode.sessionOnly:
        _session[profileId] = reject(read(profileId, mode), item);
        return true;
      case BecauseYouFeedbackMode.persistent:
        final put = _putter();
        if (put == null) return false;
        final next = reject(_readPersisted(profileId), item);
        await put(keyFor(profileId), encode(next));
        HomeRowsPrefs.revision.value++;
        return true;
    }
  }
  static Future<void> Function(String key, Object value)? _putter() {
    if (!Hive.isBoxOpen(HomeRowsPrefs.boxName)) return null;
    for (final open
        in <Future<void> Function(String, Object) Function()>[
          () => Hive.box<dynamic>(HomeRowsPrefs.boxName).put,
          () => Hive.box<Object?>(HomeRowsPrefs.boxName).put,
          () => Hive.box<Object>(HomeRowsPrefs.boxName).put,
          () {
            final box = Hive.box<Map>(HomeRowsPrefs.boxName);
            return (k, v) => box.put(k, v as Map);
          },
        ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

}
