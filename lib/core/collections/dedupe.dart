/// Deduplication and merging with an explicit identity key.
///
/// Every screen used to hand-roll its own `seen` set with its own idea
/// of what makes two rows "the same": see-all keyed on id alone (the
/// same id from another source was swallowed), browse keyed on url
/// alone (a changed url token let a duplicate through, and two
/// editions sharing a url collapsed into one). These primitives make
/// the three decisions every call site owes explicit — the KEY, which
/// duplicate WINS, and where the winner SITS:
///
///  * Position and value are separate. The result order is always the
///    order of FIRST occurrence of each key, whatever [DedupeKeep]
///    says; keep only chooses which occurrence's value occupies that
///    position. (The map-comprehension idiom this replaces silently
///    did last-value-at-first-position.)
///  * A null key means "no identity", never "the same identity".
///    Null-keyed elements are always kept, each at its own position,
///    and are never merged. An empty-string key is an ordinary key
///    and does collapse — only null is special.
///  * [keyOf] (and [scoreOf]) run exactly once per element, never
///    per comparison and never as a side effect inside `where`.
///  * The input is never mutated and the result is a new list;
///    const/unmodifiable inputs are safe and surviving elements are
///    the identical objects (except [mergeBy] combine results).
///
/// Key normalisation (case, trimming, url canonicalisation) is the
/// caller's decision, expressed in [keyOf] — the helper compares keys
/// with their own `==`/`hashCode` and nothing else. A `best` score of
/// NaN is undefined, like a non-transitive comparator in stable_sort.
library;

/// Which occurrence of a duplicate key survives [dedupeBy].
enum DedupeKeep {
  /// The first occurrence wins (the pagination/display default).
  first,

  /// The last occurrence's value wins, at the first position — a
  /// refreshed copy (new headers/tokens) replaces the stale one
  /// without moving the row.
  last,

  /// The highest [dedupeBy] `scoreOf` wins, at the first position;
  /// ties go to the earliest of the maxima.
  best,
}

/// Returns a NEW list with one element per non-null key of [src], in
/// first-occurrence key order. See the library doc for the contract.
///
/// `keep: DedupeKeep.best` requires [scoreOf]; passing [scoreOf] for
/// any other keep is an [ArgumentError] — a silently ignored score
/// is a caller bug, not a default.
List<T> dedupeBy<T, K>(
  List<T> src,
  K? Function(T item) keyOf, {
  DedupeKeep keep = DedupeKeep.first,
  num Function(T item)? scoreOf,
}) {
  if (keep == DedupeKeep.best && scoreOf == null) {
    throw ArgumentError('dedupeBy keep: best requires scoreOf');
  }
  if (keep != DedupeKeep.best && scoreOf != null) {
    throw ArgumentError('dedupeBy scoreOf is only read for keep: best');
  }
  // Slot per surviving element, in first-occurrence order. A null key
  // gets its own slot that no later element can claim.
  final slots = <T>[];
  final slotOf = <K, int>{};
  final scores = <num>[];
  for (final item in src) {
    final key = keyOf(item);
    // Decorate-once: score even elements that end up dropped, so the
    // call count is exactly one per element whatever keep decides.
    final score = scoreOf?.call(item);
    if (key == null) {
      slots.add(item);
      scores.add(0);
      continue;
    }
    final slot = slotOf[key];
    if (slot == null) {
      slotOf[key] = slots.length;
      slots.add(item);
      scores.add(score ?? 0);
      continue;
    }
    switch (keep) {
      case DedupeKeep.first:
        break;
      case DedupeKeep.last:
        slots[slot] = item;
      case DedupeKeep.best:
        // Strictly greater: a tied maximum keeps the earliest.
        if (score! > scores[slot]) {
          slots[slot] = item;
          scores[slot] = score;
        }
    }
  }
  return slots;
}

/// Returns a NEW list folding duplicates of [src] together with
/// [combine], in first-occurrence key order.
///
/// Left-fold over encounter order: `combine(existing, incoming)`
/// receives the accumulated value so far and the next duplicate, so
/// a combine that fills missing fields from either side loses
/// nothing. [combine] runs exactly `src.length - uniqueKeys` times,
/// in the order duplicates are encountered (across keys too), and
/// never for a first/unique/null-keyed element.
List<T> mergeBy<T, K>(
  List<T> src,
  K? Function(T item) keyOf,
  T Function(T existing, T incoming) combine,
) {
  final slots = <T>[];
  final slotOf = <K, int>{};
  for (final item in src) {
    final key = keyOf(item);
    if (key == null) {
      slots.add(item);
      continue;
    }
    final slot = slotOf[key];
    if (slot == null) {
      slotOf[key] = slots.length;
      slots.add(item);
    } else {
      slots[slot] = combine(slots[slot], item);
    }
  }
  return slots;
}

/// The genuinely new elements of [additions] against [current], for
/// pagination: an addition survives when its key is absent from
/// [current] and from every earlier addition. Null-keyed additions
/// always survive. [current] itself is NOT deduped — a first page
/// that arrived with duplicates stays as displayed; only later pages
/// are filtered against it. `fresh.isEmpty` is the caller's
/// end-of-pages signal.
List<T> appendDeduped<T, K>(
  List<T> current,
  List<T> additions,
  K? Function(T item) keyOf,
) {
  final seen = <K>{};
  for (final item in current) {
    final key = keyOf(item);
    if (key != null) seen.add(key);
  }
  final fresh = <T>[];
  for (final item in additions) {
    final key = keyOf(item);
    if (key == null || seen.add(key)) fresh.add(item);
  }
  return fresh;
}
