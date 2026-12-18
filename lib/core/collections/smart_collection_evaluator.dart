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
/// it is simply not this profile's to see. The gate is twin-aware:
/// the same title saved twice (once from a catalogue that marks it
/// adult, once from a source that says nothing) shares an identity
/// key, and the adult evidence on one twin vetoes every twin — a
/// kids profile must not see the unmarked copy of a marked title.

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
    this.identityKeys = const [],
    this.orderAliases = const [],
    this.progress,
    this.hasHistory = false,
    this.lastActivityMs,
    this.savedAtMs,
  });

  /// Stable member identity, used for ordering. Empty when the
  /// row states no identity (blank source or id): such a row
  /// shares no identity with any other row, so it can neither
  /// veto nor be vetoed as a twin — but an adult blank row is
  /// still gated on its own evidence.
  final String key;
  final List<String> genres;
  final WatchStatus? watchStatus;
  final MediaStatus? publicationStatus;

  /// Community/catalogue score 0-100 (MediaItem.score).
  final int? catalogueScore;

  /// The user's own tracker score (MyListEntry.score). Different
  /// number, different rule; null on the own list.
  final double? userScore;

  /// Release year when actually known: the saved item's explicit
  /// catalogue/detail year. Null on titles saved before items
  /// carried one (and on sources that state none), so year rules
  /// honestly report unknown for those — a year is never invented.
  final int? year;
  final String sourceId;
  final String? savedFrom;
  final ProviderType? type;
  final bool isAdult;

  /// False for a kids profile: adult titles are gated out before
  /// any rule runs.
  final bool adultAllowed;

  /// Every identity this title is known by, for the kids gate's
  /// twin veto: the member [key] plus tracker identities
  /// (`mal:anime|manga:<id>`, `anilist:<id>`, `tmdb:tv|movie:<id>` — the TMDB
  /// namespace is part of the identity, a film and a series sharing
  /// a number are different titles — and `imdb:<id>`). Two rows
  /// sharing any one key are twins of one title. The evaluator
  /// always counts [key] itself, even when a caller leaves this
  /// empty.
  final List<String> identityKeys;

  /// Former spellings of [key] a saved member order may still
  /// hold (the pre-anti-forge `sourceId::id` join). Read ONLY
  /// for ordering reconciliation — never as veto identity, or
  /// the forgeable old join would veto twins again.
  final List<String> orderAliases;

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
      // Outside 1900..2100 is corrupt data, not a very old/new
      // title: it cannot be judged, even by a rule whose bounds
      // would contain it.
      if (v == null || v < 1900 || v > 2100) return SmartVerdict.unknown;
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
  // Facts are assembled once per title, then judged in two passes:
  // first collect every identity key adult evidence attaches to,
  // then evaluate — a twin later in the list must be vetoed by an
  // adult twin earlier in it, and vice versa.
  final allFacts = [for (final item in items) factsOf(item)];
  // A blank identity states nothing: empty/whitespace keys,
  // separator-only keys (`::`), tracker keys with a blank,
  // zero, or negative id — namespaced spellings included
  // (`mal:`, `mal:0`, `mal:anime:0`, `mal:manga:`,
  // `tmdb:tv:0`) — never union two rows into twins. A tracker
  // prefix with a blank or unknown namespace (`mal::5`,
  // `mal:foo:5`) states no namespace at all: it is malformed,
  // not a fifth namespace two rows may twin on, so it is
  // rejected outright instead of falling through as a plain
  // string identity.
  bool isIdentityKey(String k) {
    final t = k.trim();
    if (t.isEmpty) return false;
    if (t.replaceAll(RegExp(r'[:\s]'), '').isEmpty) return false;
    final lower = t.toLowerCase();
    bool trackerPrefixed(String name) =>
        lower == name || lower.startsWith('$name:');
    if (trackerPrefixed('mal') ||
        trackerPrefixed('anilist') ||
        trackerPrefixed('tmdb')) {
      // Numeric catalogues: an optional KNOWN namespace (MAL
      // anime/manga/novel, TMDB tv/movie; AniList has none) and
      // a positive numeric id, nothing else.
      final tracker = RegExp(
        r'^(mal|anilist|tmdb)'
        r'(?::(anime|manga|novel|tv|movie))?:\s*(-?\d+)$',
        caseSensitive: false,
      ).firstMatch(t);
      if (tracker == null) return false;
      final name = tracker.group(1)!.toLowerCase();
      final namespace = tracker.group(2)?.toLowerCase();
      final namespaceOk = switch (name) {
        'mal' =>
          namespace == null ||
              namespace == 'anime' ||
              namespace == 'manga' ||
              namespace == 'novel',
        'tmdb' => namespace == null || namespace == 'tv' || namespace == 'movie',
        _ => namespace == null,
      };
      if (!namespaceOk) return false;
      final n = int.tryParse(tracker.group(3)!);
      return n != null && n > 0;
    }
    if (trackerPrefixed('imdb')) {
      // IMDb ids are alphanumeric (`tt123`), not bare numbers,
      // so any single non-blank segment is a stated identity;
      // a blank or extra segment (`imdb:`, `imdb::tt1`,
      // `imdb:foo:tt1`) is malformed like the numeric ones.
      return RegExp(
        r'^imdb:\s*[^:\s]+$',
        caseSensitive: false,
      ).hasMatch(t);
    }
    return true;
  }

  Set<String> keysOf(SmartFacts f) => {
    if (isIdentityKey(f.key)) f.key,
    for (final k in f.identityKeys)
      if (isIdentityKey(k)) k,
  };
  // Transitive twin closure (union-find): A shares a key with
  // B, B shares another key with C — all three are one title,
  // so adult evidence on any of them vetoes the whole
  // component. A direct-key-only veto let C through whenever
  // the adult mark sat on A and the bridge row B was unmarked.
  final parent = List<int>.generate(items.length, (i) => i);
  int find(int i) {
    var root = i;
    while (parent[root] != root) {
      root = parent[root];
    }
    while (parent[i] != root) {
      final next = parent[i];
      parent[i] = root;
      i = next;
    }
    return root;
  }

  void union(int a, int b) {
    final ra = find(a);
    final rb = find(b);
    if (ra != rb) parent[rb] = ra;
  }

  final firstByKey = <String, int>{};
  for (var i = 0; i < items.length; i++) {
    for (final k in keysOf(allFacts[i])) {
      final first = firstByKey[k];
      if (first == null) {
        firstByKey[k] = i;
      } else {
        union(first, i);
      }
    }
  }
  final adultRoots = <int>{
    for (var i = 0; i < items.length; i++)
      if (allFacts[i].isAdult) find(i),
  };
  final matched = <T>[];
  final matchedFacts = <SmartFacts>[];
  var unknown = 0;
  var gated = 0;
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final facts = allFacts[i];
    // Kids gate, twin-aware and transitive: adult evidence
    // anywhere in this row's identity component vetoes this
    // row too. The row's own adult mark gates it even with a
    // blank key / no identity keys at all — no identity is not
    // a pass. Every vetoed row counts in gatedCount; none is
    // matched or unknown. When adult content is allowed for
    // this profile nothing is vetoed.
    if (!facts.adultAllowed &&
        (facts.isAdult || adultRoots.contains(find(i)))) {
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
        matchedFacts.add(facts);
      case SmartVerdict.unknown:
        unknown++;
      case SmartVerdict.no:
        break;
    }
  }
  // Sticky member order: saved order wins, new matches append,
  // duplicate identity keys collapse first-wins (reconcileOrder).
  // A saved order written before the anti-forge member key
  // still names rows by their legacy `sourceId::id` alias:
  // translate each saved key through the matched rows' aliases
  // (first matched row wins an ambiguous alias — the old join
  // could not tell its forge pair apart, and inventing a
  // distinction now would be a guess). Blank-key rows have no
  // sticky slot: each gets a unique synthetic ordering key so
  // reconcileOrder never collapses two distinct blank rows
  // into one.
  final keyOf = <T, String>{};
  final aliasToKey = <String, String>{};
  for (var i = 0; i < matched.length; i++) {
    final facts = matchedFacts[i];
    final orderingKey = facts.key.isEmpty ? '\u0000blank:$i' : facts.key;
    keyOf.putIfAbsent(matched[i], () => orderingKey);
    if (facts.key.isNotEmpty) {
      for (final alias in facts.orderAliases) {
        if (alias.isNotEmpty) aliasToKey.putIfAbsent(alias, () => facts.key);
      }
    }
  }
  final savedOrder = [
    for (final k in collection.memberOrder) aliasToKey[k] ?? k,
  ];
  final ordered = reconcileOrder<T, String>(
    matched,
    savedOrder,
    (item) => keyOf[item],
  );
  return SmartEvaluation(
    matched: List.unmodifiable(ordered),
    unknownCount: unknown,
    gatedCount: gated,
  );
}
