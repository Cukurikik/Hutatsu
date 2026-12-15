/// Stable sorting with an explicit total-order tie-break chain.
///
/// Dart's [List.sort] is NOT stable: elements the comparator calls equal
/// may swap places, and the swap pattern depends on list length and the
/// VM's internal algorithm — so a list can reshuffle between refreshes
/// for no reason the user can see. [stableSorted] decorates each element
/// with its original index and uses that index as the FINAL tie-break,
/// which makes the result deterministic for every input.
///
/// The rules every call site in this round follows:
///
///  * Direction flips the KEY, never the ties. A descending comparator
///    (`b.compareTo(a)`) keeps equal elements in their original order;
///    sorting ascending and then reversing the list (the old pattern)
///    reversed the ties too, so the same rows jumped around whenever
///    the user flipped a sort direction.
///  * An explicit tie-break (see [ComparatorThenBy.thenBy]) beats the
///    original order; the original index only decides what is still
///    tied after every explicit key. A chain that ends in a unique id
///    is a total order: the output no longer depends on input order.
///  * The input list is never mutated and the result is a new list
///    (shallow copy — elements are the same objects). Callers may pass
///    unmodifiable/const lists and may mutate the result freely.
///    This mirrors `sortLibrary`'s long-standing contract.
///
/// A comparator that violates transitivity has undefined behaviour,
/// exactly as with [List.sort]; that is the caller's bug, not sorted
/// out here. Expensive keys (parsed dates, lower-cased titles) are
/// still computed per comparison unless the call site decorates them
/// itself — this helper does not promise key-once evaluation.
library;

/// Returns a NEW list holding [src]'s elements ordered by [compare]
/// (natural [Comparable] order when omitted), with ties keeping their
/// original relative order. [src] is left untouched.
List<T> stableSorted<T>(List<T> src, [Comparator<T>? compare]) {
  if (src.length < 2) return List<T>.of(src);
  final decorated = [for (var i = 0; i < src.length; i++) (i, src[i])];
  decorated.sort((a, b) {
    final c = compare != null
        ? compare(a.$2, b.$2)
        : (a.$2 as Comparable<dynamic>).compareTo(b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final e in decorated) e.$2];
}

/// Minimal tie-break chaining for comparators — deliberately NOT a
/// general comparator-composition DSL (that was tried and dropped in
/// earlier rounds). Each `thenBy` is consulted only when every key
/// before it tied, so a secondary key is never evaluated when the
/// primary already decided.
extension ComparatorThenBy<T> on Comparator<T> {
  /// Break remaining ties by [key], ascending.
  Comparator<T> thenBy<K extends Comparable<dynamic>>(
    K Function(T value) key,
  ) => (a, b) {
    final c = this(a, b);
    return c != 0 ? c : key(a).compareTo(key(b));
  };

  /// Break remaining ties by [key], descending. Implemented by
  /// swapping the key comparison — never by reversing a sorted list,
  /// which would also reverse whatever is still tied after [key].
  Comparator<T> thenByDescending<K extends Comparable<dynamic>>(
    K Function(T value) key,
  ) => (a, b) {
    final c = this(a, b);
    return c != 0 ? c : key(b).compareTo(key(a));
  };

  /// Break remaining ties with another comparator (for keys that need
  /// null handling or more than a plain [Comparable]).
  Comparator<T> thenCompare(Comparator<T> next) => (a, b) {
    final c = this(a, b);
    return c != 0 ? c : next(a, b);
  };
}
