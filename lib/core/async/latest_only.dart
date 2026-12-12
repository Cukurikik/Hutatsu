/// Generation guard for asynchronous work where only the latest run may
/// apply its result, replacing the hand-copied integer-token pattern
/// (`final generation = ++_generation; ... if (generation != _generation)
/// return;`) that used to be re-implemented per call site.
///
/// This differs from `SerialQueue`: work guarded by [LatestOnly] still
/// runs concurrently, and superseded work is not cancelled — it may run
/// to completion, but its result (and any progress callbacks) must be
/// discarded by checking [isCurrent] at exactly the points the integer
/// token was checked before. What a stale result does — return silently,
/// return null, throw — stays the caller's decision, as do any extra
/// conditions (`mounted`, `isClosed`, disposed, account owner): the guard
/// deliberately does not merge them in.
///
/// The three ways a token is obtained mirror the three shapes the manual
/// pattern had:
///
/// * [next] starts a new generation, superseding every earlier token,
///   and returns the token for the new work (`++_generation`).
/// * [current] captures the generation already in effect without
///   superseding anything (`final generation = _generation;`), for work
///   that must be discarded only if something else invalidates or
///   supersedes it while it runs.
/// * [invalidate] supersedes every outstanding token without starting
///   new work (`_generation++;` on dispose/close/cancel). Work started
///   afterwards captures the new generation via [current] or [next] and
///   is unaffected; old tokens never become current again.
final class LatestOnly {
  int _generation = 0;

  /// Starts a new generation and returns its token. Every token obtained
  /// earlier — from [next] or [current] — stops being current.
  LatestOnlyToken next() => LatestOnlyToken._(this, ++_generation);

  /// The token for the generation currently in effect, without starting
  /// a new one. Capturing it twice yields equal tokens, so it can key a
  /// map of in-flight work per generation like the integer could.
  LatestOnlyToken get current => LatestOnlyToken._(this, _generation);

  /// Supersedes every outstanding token without starting new work.
  void invalidate() {
    _generation++;
  }

  /// Whether [token] is still the latest generation of this guard.
  /// A token from a different [LatestOnly] is never current here.
  bool isCurrent(LatestOnlyToken token) =>
      identical(token._owner, this) && token._generation == _generation;
}

/// Opaque token identifying one generation of a [LatestOnly] guard.
///
/// Tokens compare by guard identity plus generation, so two captures of
/// the same generation are equal (and hash equally) while tokens from
/// different guards or generations never collide.
final class LatestOnlyToken {
  const LatestOnlyToken._(this._owner, this._generation);

  final LatestOnly _owner;
  final int _generation;

  @override
  bool operator ==(Object other) =>
      other is LatestOnlyToken &&
      identical(other._owner, _owner) &&
      other._generation == _generation;

  @override
  int get hashCode => Object.hash(identityHashCode(_owner), _generation);
}
