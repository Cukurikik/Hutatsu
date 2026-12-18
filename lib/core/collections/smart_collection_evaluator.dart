import '../models/media_detail.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import 'reconcile_order.dart';
import 'smart_collection.dart';

/// Pure three-valued evaluation of smart collections (ronde 70).
///
/// Every rule answers yes / no / unknown for a title. Unknown means
/// "the data needed is not on this device" (empty genres, no year,
/// no score) — it NEVER passes a title, in either operator, and it
/// is counted separately so the preview can say how many titles
/// could not be judged instead of pretending they did not match.
///
/// Truth tables (one operator per collection):
///  * all (AND): any no -> no; else any unknown -> unknown; else yes.
///  * any (OR):  any yes -> yes; else any unknown -> unknown; else no.
///  * zero rules: no for everything (honest empty, not everything).
///
/// The adult/kids gate is applied BEFORE rules and cannot be turned
/// around by them: when [SmartFacts.adultAllowed] is false, an adult
/// title is excluded outright and is not counted as unknown either —
/// it is simply not this profile's to see.

enum SmartVerdict { yes, no, unknown }

/// Everything the evaluator may look at for one title, assembled by
/// the caller from the saved item, its list status, tracker fields
/// and the profile's own watch/read history. Keeping this a plain
/// value makes the evaluator pure and clock-injected.
final class SmartFacts {
  const SmartFacts({
    required this.key,
    this.genres = const [],
    this.watchStatus,
    this.publicationStatus,
    this.catalogueScore,
    this.userScore,
    this.year,
    this.sourceId = '',
    this.savedFrom,
    this.type,
    this.isAdult = false,
    this.adultAllowed = true,
    this.progress,
    this.hasHistory = false,
    this.lastActivityMs,
    this.savedAtMs,
  });

  /// Stable member identity (`sourceId::id`), used for ordering.
  final String key;
  final List<String> genres;
  final WatchStatus? watchStatus;
  final MediaStatus? publicationStatus;

  /// Community/catalogue score 0-100 (MediaItem.score).
  final int? catalogueScore;

  /// The user's own tracker score (MyListEntry.score). Different
  /// number, different rule; null on the own list.
  final double? userScore;

  /// Release year when actually known: the saved item's recorded
  /// year, or null for entries that never carried one. Year rules
  /// honestly report unknown for those — a year is never invented.
  final int? year;
  final String sourceId;
  final String? savedFrom;
  final ProviderType? type;
  final bool isAdult;

  /// False for a kids profile: adult titles are gated out before
  /// any rule runs.
  final bool adultAllowed;

  /// Tracker progress; null on the own list. > 0 proves started.
  final int? progress;

  /// The active profile has watch/read history for this title.
  final bool hasHistory;

  /// Latest watch/read activity of the active profile, epoch ms.
  /// Deliberately NOT the tracker entry's updatedAt: that timestamp
  /// moves for reasons that are not watching.
  final int? lastActivityMs;

  /// When the title was saved, epoch ms; the declared fallback
  /// activity for staleness when there is no history.
  final int? savedAtMs;
}

/// Outcome of evaluating one collection over a set of titles.
final class SmartEvaluation<T> {
  const SmartEvaluation({
    required this.matched,
    required this.unknownCount,
    required this.gatedCount,
  });

  /// Titles that passed, in reconcileOrder against the saved member
  /// order (known members keep relative order, new matches append,
  /// duplicate keys collapse first-wins).
  final List<T> matched;

  /// Titles that could not be judged (missing data) and therefore
  /// did not pass. Shown in the preview, never hidden.
  final int unknownCount;

  /// Adult titles removed by the kids gate before rules ran.
  final int gatedCount;
}

String _normGenre(String g) => g.trim().toLowerCase();

/// One rule against one title. Genre matching is exact after
/// trim+lowercase (the app's existing normalisation): "Action"
/// matches " action ", "Aksi" does not match "Action", and a
/// combined "Action, Adventure" string is one literal genre, never
/// silently split. A multi-value genre rule matches ANY of its
/// values (labelled as such in the editor).
SmartVerdict evaluateRule(SmartRule rule, SmartFacts f, {required int nowMs}) {
  switch (rule.kind) {
    case SmartRuleKind.genre:
      if (rule.values.isEmpty) return SmartVerdict.unknown;
      // Blank-only genre data is missing data, not a mismatch.
      final have = f.genres.map(_normGenre).where((g) => g.isNotEmpty).toSet();
      if (have.isEmpty) return SmartVerdict.unknown;
      return rule.values.any((v) => have.contains(_normGenre(v)))
          ? SmartVerdict.yes
          : SmartVerdict.no;
    case SmartRuleKind.watchStatus:
      if (rule.values.isEmpty) return SmartVerdict.unknown;
      final s = f.watchStatus;
      if (s == null) return SmartVerdict.unknown;
      return rule.values.contains(s.name)
          ? SmartVerdict.yes
          : SmartVerdict.no;
    case SmartRuleKind.publicationStatus:
      final s = f.publicationStatus;
      // Null (source said nothing) and an explicit MediaStatus.unknown
      // are both "cannot judge" for a rule naming real statuses,
      // unless the rule itself asks for unknown.
      if (rule.values.isEmpty) return SmartVerdict.unknown;
      if (s == null || s == MediaStatus.unknown) {
        return rule.values.contains(MediaStatus.unknown.name)
            ? SmartVerdict.yes
            : SmartVerdict.unknown;
      }
      return rule.values.contains(s.name)
          ? SmartVerdict.yes
          : SmartVerdict.no;
    case SmartRuleKind.catalogueScore:
      final v = f.catalogueScore;
      if (v == null) return SmartVerdict.unknown;
      return _inRange(v.toDouble(), rule);
    case SmartRuleKind.userScore:
      final v = f.userScore;
      if (v == null || !v.isFinite) return SmartVerdict.unknown;
      return _inRange(v, rule);
    case SmartRuleKind.year:
      final v = f.year;
      if (v == null) return SmartVerdict.unknown;
      return _inRange(v.toDouble(), rule);
    case SmartRuleKind.source:
      if (rule.values.isEmpty) return SmartVerdict.unknown;
      if (f.sourceId.isEmpty) return SmartVerdict.unknown;
      return rule.values.contains(f.sourceId)
          ? SmartVerdict.yes
          : SmartVerdict.no;
    case SmartRuleKind.savedFrom:
      if (rule.values.isEmpty) return SmartVerdict.unknown;
      final v = f.savedFrom;
      if (v == null || v.isEmpty) return SmartVerdict.unknown;
      return rule.values.contains(v) ? SmartVerdict.yes : SmartVerdict.no;
    case SmartRuleKind.mediaType:
      if (rule.values.isEmpty) return SmartVerdict.unknown;
      final t = f.type;
      if (t == null) return SmartVerdict.unknown;
      return rule.values.contains(t.name)
          ? SmartVerdict.yes
          : SmartVerdict.no;
    case SmartRuleKind.unwatched:
      // Started is provable three ways; none of them may be argued
      // away by a missing local history (tracker progress > 0 with
      // an empty local history is still started).
      if ((f.progress ?? 0) > 0) return SmartVerdict.no;
      if (f.hasHistory) return SmartVerdict.no;
      // Watching/paused/dropped/completed all prove the title was
      // started; only planning (or no status) can be "not started".
      if (f.watchStatus != null &&
          f.watchStatus != WatchStatus.planning) {
        return SmartVerdict.no;
      }
      return SmartVerdict.yes;
    case SmartRuleKind.staleDays:
      final days = rule.days;
      // Defense in depth: an unvalidated rule (direct construction)
      // answers unknown, never yes-for-everything via overflow.
      if (days == null ||
          days < 1 ||
          days > SmartCollectionCaps.maxStaleDays) {
        return SmartVerdict.unknown;
      }
      final activity = _latest(
        _positiveMs(f.lastActivityMs),
        _positiveMs(f.savedAtMs),
      );
      if (activity == null) return SmartVerdict.unknown;
      final threshold = days * Duration.millisecondsPerDay;
      // Inclusive: untouched for exactly N days counts.
      return nowMs - activity >= threshold
          ? SmartVerdict.yes
          : SmartVerdict.no;
  }
}

SmartVerdict _inRange(double v, SmartRule rule) {
  // No bounds, or a non-finite bound, is an unvalidated rule: it
  // cannot judge anything (unknown), it does not pass everything.
  if (rule.min == null && rule.max == null) return SmartVerdict.unknown;
  if ((rule.min != null && !rule.min!.isFinite) ||
      (rule.max != null && !rule.max!.isFinite)) {
    return SmartVerdict.unknown;
  }
  if (rule.min != null && v < rule.min!) return SmartVerdict.no;
  if (rule.max != null && v > rule.max!) return SmartVerdict.no;
  return SmartVerdict.yes;
}

/// Epoch ms at or before 0 is corrupt data, not "untouched since
/// 1970" — it must not make a title stale forever.
int? _positiveMs(int? ms) => (ms == null || ms <= 0) ? null : ms;

int? _latest(int? a, int? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a > b ? a : b;
}

/// Combine per-rule verdicts under the collection's one operator.
SmartVerdict combineVerdicts(SmartOperator op, List<SmartVerdict> verdicts) {
  if (verdicts.isEmpty) return SmartVerdict.no;
  return switch (op) {
    SmartOperator.all =>
      verdicts.contains(SmartVerdict.no)
          ? SmartVerdict.no
          : verdicts.contains(SmartVerdict.unknown)
          ? SmartVerdict.unknown
          : SmartVerdict.yes,
    SmartOperator.any =>
      verdicts.contains(SmartVerdict.yes)
          ? SmartVerdict.yes
          : verdicts.contains(SmartVerdict.unknown)
          ? SmartVerdict.unknown
          : SmartVerdict.no,
  };
}

/// Evaluate [collection] over [items]. [factsOf] assembles each
/// title's facts once; [nowMs] is injected so staleness is testable
/// and the same evaluation is reproducible. Preview and the saved
/// tab call this same function — there is no second counting path.
SmartEvaluation<T> evaluateSmartCollection<T>(
  SmartCollection collection,
  List<T> items,
  SmartFacts Function(T item) factsOf, {
  required int nowMs,
}) {
  final matched = <T>[];
  final matchedKeys = <String>[];
  var unknown = 0;
  var gated = 0;
  for (final item in items) {
    final facts = factsOf(item);
    if (facts.isAdult && !facts.adultAllowed) {
      gated++;
      continue;
    }
    final verdict = combineVerdicts(collection.operator, [
      for (final rule in collection.rules)
        evaluateRule(rule, facts, nowMs: nowMs),
    ]);
    switch (verdict) {
      case SmartVerdict.yes:
        matched.add(item);
        matchedKeys.add(facts.key);
      case SmartVerdict.unknown:
        unknown++;
      case SmartVerdict.no:
        break;
    }
  }
  // Sticky member order: saved order wins, new matches append,
  // duplicate identity keys collapse first-wins (reconcileOrder).
  final keyOf = <T, String>{};
  for (var i = 0; i < matched.length; i++) {
    keyOf.putIfAbsent(matched[i], () => matchedKeys[i]);
  }
  final ordered = reconcileOrder<T, String>(
    matched,
    collection.memberOrder,
    (item) => keyOf[item],
  );
  return SmartEvaluation(
    matched: List.unmodifiable(ordered),
    unknownCount: unknown,
    gatedCount: gated,
  );
}
