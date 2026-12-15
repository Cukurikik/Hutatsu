/// Sticky user order: reconcile a saved key order against the items
/// that exist now.
///
/// Every reorderable surface used to hand-roll this join — source
/// priority, library tabs, home rows, categories, series members,
/// nav tabs — each with its own implicit answer for the same four
/// questions, and the answers disagreed (duplicate candidates were
/// first-wins on one path and last-wins on another; one surface
/// sorted with `indexOf` inside the comparator). This primitive makes
/// the decisions explicit, once:
///
///  * SAVED WINS EXACTLY. Items whose key is in `savedKeys` appear in
///    saved relative order, whatever order they arrived in. The saved
///    order is never re-sorted, not even by [NewItemPlacement.byRank].
///  * STALE KEYS VANISH. A saved key with no item produces nothing
///    and shifts nothing. (Whether it also leaves storage is the
///    caller's business; some surfaces keep it for another mode.)
///  * DUPLICATES COLLAPSE FIRST-WINS, both ways: a repeated saved
///    key keeps its first position, a repeated item key keeps its
///    first item (value and identity). A null key means "no
///    identity" (as in dedupe.dart): it never matches a saved key and
///    never collapses with another null — it is a new item.
///  * NEW ITEMS ARE A PER-SURFACE POLICY, never silently unified:
///    [NewItemPlacement.append] / [NewItemPlacement.prepend] keep
///    arrival relative order after/before the saved block,
///    [NewItemPlacement.byRank] slots each new item after the last
///    already-present item of lower-or-equal rank — equal so rank
///    ties keep arrival order instead of reversing (home rows: a
///    structural
///    row re-enters where the default layout puts it), and
///    [NewItemPlacement.omit] drops new items entirely (subset
///    surfaces — nav dock, series members — where absence means
///    hidden). [reconcileOrder]'s `placementOf` overrides the policy
///    per item when one surface mixes them (home rows: structural
///    byRank, sections append).
///
/// A renamed id is indistinguishable from delete+new and loses its
/// slot — there is deliberately no alias map. Key normalisation is
/// the caller's decision, expressed in `keyOf`; for media rows
/// that is the canonical `identityKey` from R63, while surfaces with
/// a stored key format (`sourceId::id`, `cat:<id>`, `section:<title>`)
/// keep that format — the helper is generic over the key type.
///
/// `keyOf` runs exactly once per item (duplicates included),
/// `placementOf` once per new item, and `rankOf` once per item in
/// the prepend/saved/byRank blocks when at least one new item is
/// placed byRank — append/omit items are never ranked, and `rankOf`
/// is not read at all when no new item resolves to byRank.
/// Inputs are never mutated,
/// const/unmodifiable inputs are safe, the result is a new list of
/// the identical elements, and reconciling the result against the
/// same saved keys returns it unchanged; against its own keys too,
/// provided every key is non-null — a null key has no identity to
/// save, so its slot cannot be sticky across save/load (it is new
/// again next time, by definition).
library;

/// Where items the saved order does not name are placed.
enum NewItemPlacement {
  /// After the saved block, in arrival relative order. The default:
  /// a newly installed source / tab / category joins the end.
  append,

  /// Before the saved block, in arrival relative order (not
  /// reversed).
  prepend,

  /// Slotted by natural rank: new items are processed in ascending
  /// rank (ties keep arrival order) and each is inserted after the
  /// last already-present item whose rank is lower or equal; with
  /// no such
  /// predecessor it goes to the front of the saved block (after any
  /// prepend block; prepend items never count as predecessors).
  /// Requires `rankOf`. Saved relative order is
  /// never disturbed — this is insertion, not a global sort.
  byRank,

  /// Dropped. For subset surfaces where not being named means
  /// hidden: a new dock tab does not auto-join the dock, an
  /// ungrouped title does not join a series card.
  omit,
}

/// Returns a NEW list reconciling [items] against [savedKeys].
/// See the library doc for the contract.
///
/// `newItems: NewItemPlacement.byRank` requires [rankOf] up front,
/// even if [placementOf] would override every new item away from
/// byRank. Passing [rankOf] when [newItems] is not byRank and no
/// [placementOf] is given is an [ArgumentError] — a silently ignored
/// rank is a caller bug, not a default (the dedupeBy scoreOf rule).
/// [placementOf], when given, is consulted on every new item and
/// overrides [newItems] for it; [rankOf] is then allowed, is
/// required iff some new item actually resolves to byRank (checked
/// after partitioning, so `placementOf` has already run), and is
/// simply never read when none does.
List<T> reconcileOrder<T, K>(
  List<T> items,
  List<K> savedKeys,
  K? Function(T item) keyOf, {
  NewItemPlacement newItems = NewItemPlacement.append,
  int Function(T item)? rankOf,
  NewItemPlacement Function(T item)? placementOf,
}) {
  if (newItems == NewItemPlacement.byRank && rankOf == null) {
    throw ArgumentError('reconcileOrder byRank requires rankOf');
  }
  if (rankOf != null &&
      newItems != NewItemPlacement.byRank &&
      placementOf == null) {
    throw ArgumentError(
      'reconcileOrder rankOf is only read for byRank placement',
    );
  }

  // Dedupe items first-wins; null keys each survive as their own
  // slot. Keys are computed once and carried alongside.
  final survivors = <(T, K?)>[];
  final byKey = <K, T>{};
  for (final item in items) {
    final key = keyOf(item);
    if (key == null) {
      survivors.add((item, null));
    } else if (!byKey.containsKey(key)) {
      byKey[key] = item;
      survivors.add((item, key));
    }
  }

  // Saved block: saved order, first occurrence of each key, stale
  // keys dropped.
  final savedSet = <K>{};
  final saved = <T>[];
  for (final key in savedKeys) {
    if (!savedSet.add(key)) continue;
    // containsKey, not a null check on the value: with a nullable T
    // the saved item may itself be null and must not vanish.
    if (byKey.containsKey(key)) saved.add(byKey[key] as T);
  }

  // New items, in arrival order, partitioned by placement.
  final prepend = <T>[];
  final append = <T>[];
  final byRank = <T>[];
  for (final (item, key) in survivors) {
    if (key != null && savedSet.contains(key)) continue;
    final placement = placementOf?.call(item) ?? newItems;
    switch (placement) {
      case NewItemPlacement.append:
        append.add(item);
      case NewItemPlacement.prepend:
        prepend.add(item);
      case NewItemPlacement.byRank:
        byRank.add(item);
      case NewItemPlacement.omit:
        break;
    }
  }
  if (byRank.isNotEmpty && rankOf == null) {
    throw ArgumentError('reconcileOrder byRank requires rankOf');
  }

  final result = [...prepend, ...saved];
  if (byRank.isNotEmpty) {
    // Rank the prepend/saved block and the byRank items once each,
    // then insert new items in stable ascending-rank order. The
    // prepend block stays at the front — byRank insertion never
    // enters it, and prepend items never count as predecessors.
    // The identity map is built by assignment, never via a map
    // literal: a literal is keyed by ==, so ==-equal items with
    // distinct identity (and distinct ranks) would collapse into
    // one entry before the identity map ever saw them.
    final rank = Map<T, int>.identity();
    for (final item in [...result, ...byRank]) {
      rank[item] = rankOf!(item);
    }
    final decorated = [
      for (var i = 0; i < byRank.length; i++) (i, byRank[i]),
    ]..sort((a, b) {
      final c = rank[a.$2]!.compareTo(rank[b.$2]!);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    for (final (_, item) in decorated) {
      var at = prepend.length;
      for (var i = result.length - 1; i >= prepend.length; i--) {
        if (rank[result[i]]! <= rank[item]!) {
          at = i + 1;
          break;
        }
      }
      result.insert(at, item);
    }
  }
  result.addAll(append);
  return result;
}
