// Pure decision logic for the tracker login bridge: the external-browser
// authorize page handing control back to the app through a deep link.
//
// Tracker login deliberately does NOT use an embedded WebView. The system
// browser is the trust boundary for credentials (the app never sees the
// password, and providers may refuse embedded user agents); the deep link
// is the bridge back. That bridge is reachable by any app or web page that
// can fire the redirect scheme, so a redirect is only honoured when it
// answers a login this process actually started, inside that login's time
// window, with the expected target, state (where the provider echoes one)
// and a code that has not been consumed before. Everything else is
// ignored or fails the pending login without exchanging anything.
//
// This file is pure (no Hive, Dio, platform channels) so the whole
// decision table is unit-testable without a device or a live provider.

/// What a redirect deep link should do to the pending tracker login.
enum TrackerRedirectVerdict {
  /// Exchange [TrackerRedirectDecision.code] for a token, exactly once.
  accept,

  /// Not addressed to this tracker (scheme/host mismatch) — another
  /// tracker's link, or unrelated. Ignore; never disturb a pending login.
  ignoredWrongTarget,

  /// Addressed to this tracker but no login is pending: an unsolicited,
  /// late (post-timeout), replayed-at-cold-start or post-disconnect link.
  /// Ignore; exchanging it would let a third party log the user into an
  /// account they did not ask to connect.
  ignoredNoPendingLogin,

  /// The pending login outlived its window. Fail it; exchange nothing.
  rejectedExpired,

  /// State mismatch (or missing state where one is required). Ignore
  /// WITHOUT failing the pending login, so a forged probe cannot DoS the
  /// legitimate flow the user is completing in the browser.
  ignoredStateMismatch,

  /// The provider reported an error (e.g. the user declined consent).
  /// Fail the pending login promptly instead of waiting out the timeout.
  rejectedProviderError,

  /// No authorization code (and no provider error). Fail the pending
  /// login; there is nothing to exchange.
  rejectedMissingCode,

  /// Implausibly long code. Ignore without failing the pending login:
  /// a real provider code never looks like this, a probe might.
  ignoredCodeTooLong,

  /// This code was already consumed (initial-link + stream double
  /// delivery, intent redelivery, double tap). Ignore; the first
  /// delivery owns the exchange.
  ignoredDuplicateCode,

  /// Code smuggled via fragment/user-info, duplicated parameter, or
  /// carrying whitespace/control characters (wave10 B19 unify).
  /// Ignore without failing the pending login.
  ignoredMalformedCode,
}

/// The outcome of evaluating one redirect deep link.
class TrackerRedirectDecision {
  const TrackerRedirectDecision(this.verdict, {this.code});

  final TrackerRedirectVerdict verdict;

  /// The authorization code; non-null only for
  /// [TrackerRedirectVerdict.accept].
  final String? code;

  bool get accepted => verdict == TrackerRedirectVerdict.accept;

  /// Whether the pending login should be resolved as failed now.
  /// Ignored verdicts leave the pending login untouched.
  bool get failsPendingLogin => switch (verdict) {
    TrackerRedirectVerdict.rejectedExpired ||
    TrackerRedirectVerdict.rejectedProviderError ||
    TrackerRedirectVerdict.rejectedMissingCode => true,
    _ => false,
  };
}

/// Upper bound on an authorization code we will POST to a token endpoint.
/// Real MAL/Simkl codes are far shorter; this only stops a forged link
/// making the app ship an unbounded string.
const int trackerMaxCodeLength = 4096;

/// How long a started login stays answerable by a redirect. Matches the
/// connect() timeout: after this, a returning link is late, not valid.
const Duration trackerLoginWindow = Duration(minutes: 3);

/// S120 jarum120: penanda loginStartedAt dari box hanya
/// int epoch-ms sah tidak melampaui now+jendela — int
/// raksasa/negatif throw RangeError di
/// DateTime.fromMillisecondsSinceEpoch (tak tertangkap
/// di _handleRedirect MAL/Simkl), masa-depan jauh
/// memperpanjang jendela login tanpa batas. Rusak jadi
/// epoch: rejectedExpired fail-closed, sama seperti
/// bukan-int sebelumnya.
DateTime trackerPendingSinceOrEpoch(Object? raw, DateTime now) =>
    (raw is int &&
            raw >= 1 &&
            raw <=
                now.millisecondsSinceEpoch +
                    trackerLoginWindow.inMilliseconds)
        ? DateTime.fromMillisecondsSinceEpoch(raw)
        : DateTime.fromMillisecondsSinceEpoch(0);

/// Compare two state values without an early exit on the first differing
/// character. (Dart cannot promise machine-level constant time; this just
/// avoids the obvious prefix oracle of `==` on a secret nonce.)
bool trackerStateMatches(String? expected, String? actual) {
  if (expected == null || expected.isEmpty) return false;
  if (actual == null || actual.length != expected.length) return false;
  var diff = 0;
  for (var i = 0; i < expected.length; i++) {
    diff |= expected.codeUnitAt(i) ^ actual.codeUnitAt(i);
  }
  return diff == 0;
}

/// Build an authorize URL with every parameter percent-encoded by [Uri]
/// instead of string concatenation, so a value can never break out of its
/// parameter (parameter smuggling through a crafted client id, state or
/// redirect URI).
Uri trackerAuthorizeUri(String base, Map<String, String> queryParameters) =>
    Uri.parse(base).replace(queryParameters: queryParameters);

/// Evaluate one redirect [uri] against the pending login, if any.
///
/// Order is deliberate: target first (other trackers' links are not our
/// business), then pending/window, then state (so a forged error/code
/// cannot kill or hijack the real flow), then provider error, then code
/// presence/size, then one-shot duplicate suppression.
///
/// [expectedState] is required when [requireState] is true (MAL and,
/// since S41 per its official docs, Simkl echo state).
TrackerRedirectDecision evaluateTrackerRedirect({
  required Uri uri,
  required String expectedScheme,
  required String expectedHost,
  required bool hasPendingLogin,
  required DateTime? pendingSince,
  required DateTime now,
  required bool requireState,
  required String? expectedState,
  required Set<String> consumedCodes,
  Duration window = trackerLoginWindow,
}) {
  if (uri.scheme != expectedScheme ||
      uri.host != expectedHost ||
      uri.userInfo.isNotEmpty) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredWrongTarget,
    );
  }
  if (!hasPendingLogin || pendingSince == null) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredNoPendingLogin,
    );
  }
  if (now.isAfter(pendingSince.add(window))) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.rejectedExpired,
    );
  }
  if (requireState &&
      !trackerStateMatches(expectedState, uri.queryParameters['state'])) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredStateMismatch,
    );
  }
  final error = uri.queryParameters['error'];
  if (error != null && error.isNotEmpty) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.rejectedProviderError,
    );
  }
  final codeValues = uri.queryParametersAll['code'] ?? const <String>[];
  if (codeValues.length > 1 ||
      uri.fragment.split('&').any((p) => p.startsWith('code='))) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredMalformedCode,
    );
  }
  final code = uri.queryParameters['code'];
  if (code == null || code.isEmpty) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.rejectedMissingCode,
    );
  }
  if (code.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredMalformedCode,
    );
  }
  if (code.length > trackerMaxCodeLength) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredCodeTooLong,
    );
  }
  if (consumedCodes.contains(code)) {
    return const TrackerRedirectDecision(
      TrackerRedirectVerdict.ignoredDuplicateCode,
    );
  }
  return TrackerRedirectDecision(
    TrackerRedirectVerdict.accept,
    code: code,
  );
}
