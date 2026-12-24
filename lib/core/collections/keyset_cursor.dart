/// Keyset (cursor) pagination primitives for the cloud history tables
/// (ronde 64), replacing offset/range paging that drifted whenever a row
/// was inserted, updated, or deleted between pages.
///
/// The cloud order for both history tables is the total order
/// `updated DESC, source_id ASC, show_id ASC`: `(source_id, show_id)` is
/// the primary key inside one (user, profile) scope and every tuple
/// column is `NOT NULL`, so no two rows tie on the whole tuple and a
/// cursor is simply the tuple of the last row of the previous page.
/// The next page is the rows strictly after that tuple:
///
/// ```
/// (updated <  U)
/// OR (updated = U AND source_id >  S)
/// OR (updated = U AND source_id = S AND show_id > H)
/// ```
///
/// Mutation semantics of a paging session (deliberate, locked by tests):
/// a row inserted/updated to BEFORE the cursor does not appear in this
/// session — it appears on the next pull, which resets the cursor to
/// the end of page one. A row inserted behind the cursor appears
/// exactly once. Deleting the cursor row itself is harmless: the
/// cursor is a tuple value, not a row reference. A row that was stable
/// for the whole session is delivered exactly once, whatever other
/// rows move around it. That is the property offset paging could not
/// give: an insert at the front duplicated the boundary row and a
/// delete at the front skipped one permanently.
///
/// Wire trap found while writing the URL-capture test: the
/// `postgrest` package's `order()` defaults to `ascending: false`,
/// so the pre-ronde-64 `.order('source_id').order('show_id')` was
/// actually DESC/DESC on the wire. Every call site in this round
/// passes `ascending: true` explicitly to match the tuple above and
/// the server index; do not "simplify" it away.
///
/// This file is deliberately free of Supabase/Hive imports so the
/// encoding and state rules are unit-testable on their own; the
/// remotes only concatenate the filter strings built here.
library;

/// One position in the cloud history order
/// (`updated DESC, source_id ASC, show_id ASC`).
class HistoryCursor implements Comparable<HistoryCursor> {
  const HistoryCursor({
    required this.updated,
    required this.sourceId,
    required this.showId,
  });

  /// `updated_at` (watch) or `updated_ms` (reading), epoch milliseconds.
  /// Zero is the legacy/schema default and sorts at the tail; negative
  /// values (clock skew on another device) are accepted as-is rather
  /// than treated as corruption, because rejecting a cursor taken from
  /// a real row would reset paging to the top forever.
  final int updated;

  /// Extension-controlled ids: any string is possible, including the
  /// empty string (the columns are `NOT NULL`, not non-empty), commas,
  /// parentheses, quotes, backslashes, and unicode.
  final String sourceId;
  final String showId;

  /// Cloud order: negative when this tuple sorts before [other].
  @override
  int compareTo(HistoryCursor other) {
    final byUpdated = other.updated.compareTo(updated); // DESC
    if (byUpdated != 0) return byUpdated;
    final bySource = sourceId.compareTo(other.sourceId); // ASC
    if (bySource != 0) return bySource;
    return showId.compareTo(other.showId); // ASC
  }

  /// True when this tuple is strictly after [cursor] in cloud order —
  /// the Dart mirror of the PostgREST filter below. Production paging
  /// is evaluated by the server; this exists for tests and for any
  /// future client-side check, and must never diverge from the filter.
  bool isAfter(HistoryCursor cursor) => compareTo(cursor) > 0;

  @override
  bool operator ==(Object other) =>
      other is HistoryCursor &&
      other.updated == updated &&
      other.sourceId == sourceId &&
      other.showId == showId;

  @override
  int get hashCode => Object.hash(updated, sourceId, showId);

  @override
  String toString() => 'HistoryCursor($updated, $sourceId, $showId)';
}

/// Quote one string value for a PostgREST logical (`or=(...)`) filter.
///
/// The `postgrest` package forwards the `or` string raw; percent
/// encoding on the wire is undone before PostgREST parses the filter
/// grammar, so a comma or parenthesis inside an unquoted id would
/// split the grammar. PostgREST's rule for reserved characters
/// (`,` `.` `:` `(` `)`) inside logical filters is to wrap the value
/// in double quotes, escaping `\` and `"` with a backslash inside.
/// We quote ALWAYS, not only when a reserved character is present:
/// one code path, no per-character branch to get wrong, and ids with
/// leading/trailing spaces survive too.
String quotePostgrestValue(String value) =>
    '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

/// The `or` filter body (without the outer parentheses the builder
/// adds) selecting history rows strictly after [after], for the table
/// whose timestamp column is [updatedColumn] (`updated_at` for watch
/// history, `updated_ms` for reading history).
String historyCursorOrFilter(String updatedColumn, HistoryCursor after) {
  final u = after.updated;
  final s = quotePostgrestValue(after.sourceId);
  final h = quotePostgrestValue(after.showId);
  return '$updatedColumn.lt.$u,'
      'and($updatedColumn.eq.$u,source_id.gt.$s),'
      'and($updatedColumn.eq.$u,source_id.eq.$s,show_id.gt.$h)';
}

/// The `or` filter body selecting rows strictly after an all-ascending
/// string tuple — seed enumeration (`source_id, show_id`) and the
/// notify tables (`profile_id, id` for subscriptions, `id` alone for
/// notifications). [columns] and [values] must have the same length.
String ascTupleOrFilter(List<String> columns, List<String> values) {
  final branches = <String>[];
  for (var i = 0; i < columns.length; i++) {
    final terms = <String>[
      for (var j = 0; j < i; j++)
        '${columns[j]}.eq.${quotePostgrestValue(values[j])}',
      '${columns[i]}.gt.${quotePostgrestValue(values[i])}',
    ];
    branches.add(terms.length == 1 ? terms.single : 'and(${terms.join(',')})');
  }
  return branches.join(',');
}

/// The cursor tuple of one cloud [row], or null when the row cannot
/// name a position (missing/wrong-typed tuple fields — a foreign or
/// malformed backend row). Callers must NOT advance past a null: the
/// tuple is unknown, and inventing one (e.g. stringifying null) would
/// silently skip rows. An integral double is accepted (JSON/Hive may
/// widen ints); a fractional or non-finite number is not a timestamp.
HistoryCursor? historyCursorFromRow(
  Map<String, dynamic> row,
  String updatedColumn,
) {
  final updated = _integralOrNull(row[updatedColumn]);
  final sourceId = row['source_id'];
  final showId = row['show_id'];
  if (updated == null || sourceId is! String || showId is! String) {
    return null;
  }
  return HistoryCursor(updated: updated, sourceId: sourceId, showId: showId);
}

/// The ascending string tuple of one cloud [row] for [columns], or
/// null when any component is missing or not a string.
List<String>? ascTupleFromRow(Map<String, dynamic> row, List<String> columns) {
  final values = <String>[];
  for (final column in columns) {
    final value = row[column];
    if (value is! String) return null;
    values.add(value);
  }
  return values;
}

int? _integralOrNull(Object? value) {
  if (value is int) return value;
  if (value is double && value.isFinite && value == value.truncateToDouble()) {
    return value.toInt();
  }
  return null;
}

/// Persisted paging state for one (profile, backend, user[, type])
/// scope, as stored in the `library_sync_meta` Hive box.
///
/// Version 2 shape: `{v: 2, scope: page-state-key, cursor:
/// {u, s, h} | null, hasMore: bool}`. There is deliberately NO
/// `offset` key: a downgrade to a pre-ronde-64 build reads
/// `offset ?? 0` and simply refetches from the top, which the
/// idempotent newest-wins merge makes harmless. The `scope` marker
/// repeats the Hive key the state lives under, so a state value
/// copied (by corruption or a future bug) into another profile's,
/// user's, type's, or backend's key is detected and reset instead of
/// silently paging from a foreign position.
class KeysetPageState {
  const KeysetPageState({
    required this.cursor,
    required this.hasMore,
    required this.valid,
  });

  /// Position to continue after; null means "from the top".
  final HistoryCursor? cursor;

  /// Whether another page may exist. True whenever the truth is
  /// unknown (no state, legacy state, corrupt state): refetching a
  /// page is harmless, burying the rest of the history behind a
  /// wrong `false` is not.
  final bool hasMore;

  /// False when the stored value was legacy, corrupt, or foreign and
  /// was reset to the top. A missing state is valid (fresh scope).
  final bool valid;
}

/// Encode [cursor]/[hasMore] for storage under the key [scope].
Map<String, dynamic> encodeKeysetPageState({
  required String scope,
  required HistoryCursor? cursor,
  required bool hasMore,
}) => {
  'v': 2,
  'scope': scope,
  'cursor': cursor == null
      ? null
      : {'u': cursor.updated, 's': cursor.sourceId, 'h': cursor.showId},
  'hasMore': hasMore,
};

/// True when [value] could be an id from a real cloud row: Postgres
/// `text` cannot contain NUL, and a lone surrogate cannot arrive
/// through UTF-8 JSON. Either one in stored state is corruption, and
/// retrying such a cursor would fail the query forever, so decode
/// resets it like any other corrupt state. Paired surrogates (emoji
/// ids) are real and accepted.
bool _isStorableId(String value) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit == 0) return false;
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= units.length) return false;
      final next = units[i + 1];
      if (next < 0xDC00 || next > 0xDFFF) return false;
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return false;
    }
  }
  return true;
}

/// Decode a stored page state for the key [scope], defensively.
///
/// Anything that is not exactly a well-formed version-2 state for
/// this scope — the legacy `{offset, hasMore}` shape, a truncated or
/// hand-edited value, wrong types, a foreign scope — resets to the
/// top (`cursor: null, hasMore: true, valid: false`) instead of
/// throwing, claiming the history is exhausted, or retrying a broken
/// cursor forever. The next successful page fetch overwrites it with
/// a valid state, and the merge makes the refetch idempotent.
KeysetPageState decodeKeysetPageState(Object? raw, {required String scope}) {
  const reset = KeysetPageState(cursor: null, hasMore: true, valid: false);
  if (raw == null) {
    return const KeysetPageState(cursor: null, hasMore: true, valid: true);
  }
  if (raw is! Map) return reset;
  if (raw['v'] != 2 || raw['scope'] != scope) return reset;
  final hasMore = raw['hasMore'];
  if (hasMore is! bool) return reset;
  final rawCursor = raw['cursor'];
  if (rawCursor == null) {
    return KeysetPageState(cursor: null, hasMore: hasMore, valid: true);
  }
  if (rawCursor is! Map) return reset;
  final updated = _integralOrNull(rawCursor['u']);
  final sourceId = rawCursor['s'];
  final showId = rawCursor['h'];
  if (updated == null || sourceId is! String || showId is! String) {
    return reset;
  }
  if (!_isStorableId(sourceId) || !_isStorableId(showId)) return reset;
  return KeysetPageState(
    cursor: HistoryCursor(updated: updated, sourceId: sourceId, showId: showId),
    hasMore: hasMore,
    valid: true,
  );
}

/// What one fetched page means for the stored state.
///
/// `hasMore` keeps its long-standing meaning — the page came back
/// full (`rows.length == pageSize`) — so an exact multiple of the
/// page size costs one extra empty fetch before `hasMore` turns
/// false, exactly as offset paging behaved.
///
/// [advance] is false when progress cannot be proven: a full page
/// whose last row cannot name a cursor, a full page whose last
/// cursor does not move strictly after [previous] (the server
/// ignored the filter or repeated the page — advancing would save
/// the same cursor and refetch the same page forever), or an
/// invalid [pageSize] (no page shape can be judged against it, and
/// an empty page must not bury the history behind a wrong
/// `hasMore: false`). The caller keeps the previous state untouched
/// and lets the next scroll retry the same cursor, rather than
/// guessing a position. A short page always settles the state (the
/// end is known even if its last row is malformed, so the previous
/// cursor is kept with `hasMore: false`), and an empty page keeps
/// the cursor.
({HistoryCursor? cursor, bool hasMore, bool advance}) keysetNextState({
  required List<Map<String, dynamic>> rows,
  required int pageSize,
  required String updatedColumn,
  required HistoryCursor? previous,
}) {
  if (pageSize <= 0) {
    return (cursor: previous, hasMore: true, advance: false);
  }
  if (rows.isEmpty) {
    return (cursor: previous, hasMore: false, advance: true);
  }
  final last = historyCursorFromRow(rows.last, updatedColumn);
  if (rows.length < pageSize) {
    return (cursor: last ?? previous, hasMore: false, advance: true);
  }
  if (last == null || (previous != null && !last.isAfter(previous))) {
    return (cursor: previous, hasMore: true, advance: false);
  }
  return (cursor: last, hasMore: true, advance: true);
}

/// Element-wise equality for ascending tuples (a joined-string compare
/// would conflate `['ab', 'c']` with `['a', 'bc']`). Enumeration loops
/// use it to refuse a cursor that did not move, which would otherwise
/// refetch the same page forever.
bool sameAscTuple(List<String>? a, List<String> b) {
  if (a == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A capture of one scope's page-state generation; see
/// [KeysetPageEpochs].
typedef KeysetPageEpochToken = ({String scope, int epoch, int allEpoch});

/// Per-scope generation counter guarding persisted page state
/// against operations that finish out of order (MEDIUM-1).
///
/// The pull reset is only correct if it wins: a `loadMore` that read
/// a deep cursor before a pull, then finished after it, used to
/// overwrite the reset with that deep cursor and `hasMore: false`,
/// stranding rows the new arrivals had pushed past page one with
/// the drain stopped. The protocol both stores follow:
///
/// * `loadMore` captures the epoch together with reading the stored
///   state, and writes its next state only if the capture is still
///   current when the page lands. Its merge is always safe
///   (newest-wins, idempotent); only the state write is dropped,
///   and it reports the stored `hasMore` instead of its own.
/// * `pull` claims a new epoch before fetching, so any loadMore
///   already in flight is invalidated; it writes the reset only if
///   its claim is still current (a newer pull or a clear that
///   started meanwhile owns the state), and bumps again
///   synchronously with initiating the write, so a loadMore that
///   started during the pull and read the old deep cursor is
///   invalidated too.
/// * Clears bump their scope (or every scope, for `clearLocal`)
///   before and again at the deletion. The multi-key clears
///   (`clearLocal` and the quarantine sweep in `init`) delete meta
///   keys one by one, so they bump once more after the loop: a
///   loadMore that started mid-loop, after the at-deletion bump
///   but before its state key was deleted, captured a
///   still-current epoch and read the deep cursor, and only the
///   closing bump invalidates its late write. Either way, a page
///   landing after the clear cannot resurrect the deleted state.
///
/// Epochs are process-local and monotonic; scopes are the page-state
/// Hive keys themselves, so profiles, users, backends, and reading
/// types never invalidate each other. The check and the write it
/// guards run in one synchronous segment (the Hive `put` is
/// initiated before any `await`), so no other operation can slip
/// between them on the single UI isolate.
class KeysetPageEpochs {
  final Map<String, int> _epochs = {};
  int _allEpoch = 0;

  /// The current generation of [scope].
  KeysetPageEpochToken capture(String scope) => (
    scope: scope,
    epoch: _epochs[scope] ?? 0,
    allEpoch: _allEpoch,
  );

  /// Advance [scope] to a new generation, invalidating every earlier
  /// capture of it, and return the new generation's token.
  KeysetPageEpochToken bump(String scope) {
    _epochs[scope] = (_epochs[scope] ?? 0) + 1;
    return capture(scope);
  }

  /// Invalidate every scope at once (`clearLocal` drops all page
  /// states, including scopes this process has not paged yet).
  void bumpAll() {
    _allEpoch++;
  }

  /// True when nothing has bumped [token]'s scope (or all scopes)
  /// since it was captured.
  bool isCurrent(KeysetPageEpochToken token) =>
      token.epoch == (_epochs[token.scope] ?? 0) &&
      token.allEpoch == _allEpoch;
}
