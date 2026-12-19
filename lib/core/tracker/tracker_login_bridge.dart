/// Hardened state machine for tracker OAuth deep-link callbacks
/// (Audit Skills B19).
///
/// The login flow itself is unchanged: the provider consent page opens in
/// the external browser and the authorization code returns through an
/// `app_links` deep link. What this bridge adds is everything that used to
/// be missing around that callback:
///
/// * A redirect is only honoured while a login attempt the user actually
///   started is pending, and only inside a bounded window. An unsolicited
///   deep link fired by another app (or a stale link replayed days later)
///   can no longer store a token.
/// * Each attempt is single-use. The same redirect delivered twice — the
///   initial link plus the link stream, which `app_links` does on cold
///   start — is accepted once and ignored afterwards, instead of running
///   the token exchange twice.
/// * When the provider echoes an OAuth `state`, it must match the state
///   issued for this attempt (constant-time compare). MAL always sends
///   one; a mismatch consumes the attempt so it cannot be probed.
/// * The callback target (scheme/host/path) must match exactly, the code
///   must be a single bounded value, and a provider `error` (the user
///   pressed deny) ends the attempt cleanly.
/// * A persisted attempt marker lets a login survive the app being killed
///   while the browser is open: on relaunch the redirect is still
///   accepted inside the window, exactly once ([restore]).
///
/// Pure Dart with an injectable clock so the whole policy is unit-testable
/// without Hive, Dio, or a platform channel. The bridge never logs and
/// never sees tokens; the authorization code is handed back to the caller
/// exactly once and is not retained.
library;

/// Why a redirect was not accepted. [wrongTarget] and
/// [noPendingAttempt] are "not ours / already handled" and must be
/// ignored silently by the caller; every other value ends the attempt.
enum TrackerLoginReject {
  /// Scheme/host/path is not this tracker's callback. Attempt untouched,
  /// so other trackers' links cannot kill a pending login.
  wrongTarget,

  /// No login attempt is pending (unsolicited link, or the duplicate
  /// second delivery of an already-consumed redirect).
  noPendingAttempt,

  /// The pending attempt is older than the allowed window.
  expiredAttempt,

  /// The echoed OAuth `state` does not match this attempt.
  stateMismatch,

  /// The provider returned `error=...` (user denied, or provider-side
  /// failure). The error value itself is never surfaced or logged.
  providerError,

  /// No `code` parameter at all.
  missingCode,

  /// Code present but unusable: duplicated parameter, over the length
  /// cap, whitespace/control characters, or smuggled in the fragment /
  /// user-info instead of the query.
  malformedCode,
}

/// Outcome of evaluating one redirect URI against the pending attempt.
class TrackerLoginDecision {
  const TrackerLoginDecision._({this.code, this.reject});

  const TrackerLoginDecision.accepted(String code) : this._(code: code);

  const TrackerLoginDecision.rejected(TrackerLoginReject reject)
    : this._(reject: reject);

  /// The single-use authorization code, when accepted.
  final String? code;

  /// Why the redirect was rejected, when it was.
  final TrackerLoginReject? reject;

  bool get accepted => code != null;

  /// True when the caller should resolve its pending connect future as
  /// failed: the attempt is over. False for links that are not ours or
  /// were already handled — those must not fail a login in progress.
  bool get endsAttempt =>
      reject != null &&
      reject != TrackerLoginReject.wrongTarget &&
      reject != TrackerLoginReject.noPendingAttempt;

  @override
  String toString() =>
      accepted ? 'TrackerLoginDecision.accepted' : 'TrackerLoginDecision.$reject';
}

/// Tracks the single pending login attempt for one tracker service.
class TrackerLoginBridge {
  TrackerLoginBridge({
    this.window = const Duration(minutes: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// How long a started attempt stays valid. Long enough for a slow
  /// browser login (password + 2FA) and for the app to be killed and
  /// relaunched by the redirect; short enough that a leaked redirect
  /// link is useless soon after.
  final Duration window;

  /// Authorization codes are short opaque strings; anything longer is
  /// not a code we should hand to a token endpoint.
  static const int maxCodeLength = 512;

  final DateTime Function() _clock;

  String? _state;
  DateTime? _startedAt;

  bool get hasPendingAttempt => _startedAt != null;

  bool get _expired {
    final started = _startedAt;
    if (started == null) return false;
    return _clock().difference(started) > window;
  }

  /// Start a new attempt. Returns false when an unexpired attempt is
  /// already pending, so a double-tap (or a second caller) cannot
  /// silently replace the state/verifier of the login in progress.
  /// An expired attempt is replaced.
  bool begin({String? state}) {
    if (hasPendingAttempt && !_expired) return false;
    _state = state;
    _startedAt = _clock();
    return true;
  }

  /// Re-arm an attempt persisted before the process died, so the
  /// redirect that relaunched the app can still complete the login.
  /// Refuses when an attempt is already pending, when the marker is
  /// older than [window], or when it is implausibly in the future
  /// (clock moved backwards — fail closed rather than extend trust).
  bool restore({required DateTime startedAt, String? state}) {
    if (hasPendingAttempt) return false;
    final age = _clock().difference(startedAt);
    if (age > window || age < const Duration(minutes: -1)) return false;
    _state = state;
    _startedAt = startedAt;
    return true;
  }

  /// Abandon the pending attempt (timeout, launch failure, disconnect).
  /// A redirect arriving afterwards is treated as unsolicited.
  void cancel() {
    _state = null;
    _startedAt = null;
  }

  /// Evaluate [uri] as this tracker's OAuth callback.
  ///
  /// [scheme]/[host]/[path] are the exact registered redirect target.
  /// A host-style redirect (empty [path]) also accepts `/`, which some
  /// browsers append; a path-style redirect must match byte-for-byte.
  /// With [requireState], the callback must echo the attempt's state.
  ///
  /// Any outcome other than [TrackerLoginReject.wrongTarget] consumes
  /// the attempt: success, denial, and probing all end it.
  TrackerLoginDecision evaluate(
    Uri uri, {
    required String scheme,
    required String host,
    String path = '',
    bool requireState = false,
  }) {
    if (uri.scheme != scheme ||
        uri.host != host ||
        !_pathMatches(uri.path, path)) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.wrongTarget,
      );
    }
    if (!hasPendingAttempt) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.noPendingAttempt,
      );
    }
    final expectedState = _state;
    final wasExpired = _expired;
    cancel();
    if (wasExpired) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.expiredAttempt,
      );
    }
    if (uri.userInfo.isNotEmpty || uri.fragment.isNotEmpty) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.malformedCode,
      );
    }
    final params = uri.queryParametersAll;
    if (params.containsKey('error')) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.providerError,
      );
    }
    if (requireState) {
      final states = params['state'];
      if (states == null ||
          states.length != 1 ||
          expectedState == null ||
          !_constantTimeEquals(states.single, expectedState)) {
        return const TrackerLoginDecision.rejected(
          TrackerLoginReject.stateMismatch,
        );
      }
    }
    final codes = params['code'];
    if (codes == null || codes.isEmpty) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.missingCode,
      );
    }
    if (codes.length != 1 || !_isWellFormedCode(codes.single)) {
      return const TrackerLoginDecision.rejected(
        TrackerLoginReject.malformedCode,
      );
    }
    return TrackerLoginDecision.accepted(codes.single);
  }

  static bool _pathMatches(String actual, String expected) {
    if (expected.isEmpty) return actual.isEmpty || actual == '/';
    return actual == expected;
  }

  static bool _isWellFormedCode(String code) {
    if (code.isEmpty || code.length > maxCodeLength) return false;
    for (final unit in code.codeUnits) {
      if (unit <= 0x20 || unit == 0x7f) return false;
    }
    return true;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
