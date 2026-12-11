import 'dart:async';

import '../anilist/anilist_network_policy.dart';
import 'exceptions.dart';
import 'network_failure.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A typed catalogue failure (ronde 22): the value form of the exceptions
/// the catalogue slice used to throw across the repository boundary.
///
/// Before this module a caller that wanted to tell "offline" from "solve
/// Cloudflare" from "wait out the rate limit" had to catch three different
/// exception types and string-match a fourth ([isOfflineError]). A [Failure]
/// makes that distinction once, at the boundary, and the sealed hierarchy
/// lets every consumer switch over it exhaustively — a new subtype is a
/// compile error at each switch until it is handled, not a silent fall
/// through to a generic error screen.
///
/// Only the subtypes the first migrated slice (catalogue home/search)
/// actually branches on exist. There is deliberately no parse/not-found/
/// storage taxonomy yet: inventing subtypes no caller distinguishes would
/// be dead code wearing a design. Add one when a slice needs to branch on
/// it, and the exhaustive switches will find every consumer.
///
/// [cause] and [stackTrace] are the original error, untouched, so logging
/// through `ErrorReporting` (ronde 14) stays byte-identical to the
/// try/catch era: the same object and stack the catch block used to see.
sealed class Failure {
  const Failure({required this.cause, this.stackTrace});

  /// The original error object, exactly as thrown.
  final Object cause;

  /// The stack the error was thrown with, when the boundary captured one.
  final StackTrace? stackTrace;

  /// Maps a thrown [error] to its typed form.
  ///
  /// Precedence matches the branch order the home cubit used before the
  /// migration, so no error changes category: a direct
  /// [CloudflareRequiredException] or [TimeoutException] first, then the
  /// AniList rate limit (direct or wrapped by Dio), then the offline
  /// inference, then unknown. Wrapped forms keep their old category too —
  /// a [TimeoutException] buried inside another error was a generic
  /// failure before and still is.
  factory Failure.fromException(Object error, [StackTrace? stackTrace]) {
    if (error is CloudflareRequiredException) {
      return CloudflareFailure(
        url: error.url,
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (error is TimeoutException) {
      return TimeoutFailure(cause: error, stackTrace: stackTrace);
    }
    final limited = aniListRateLimitOf(error);
    if (limited != null) {
      return RateLimitedFailure(
        seconds: limited.seconds,
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (isOfflineError(error)) {
      return OfflineFailure(cause: error, stackTrace: stackTrace);
    }
    return UnknownFailure(cause: error, stackTrace: stackTrace);
  }
}

/// The source is behind a Cloudflare challenge only the visible solve
/// WebView can pass. [url] is the page to open, as before.
final class CloudflareFailure extends Failure {
  const CloudflareFailure({
    required this.url,
    required super.cause,
    super.stackTrace,
  });

  final WebUrl url;
}

/// Nothing came back inside the caller's deadline. Distinct from
/// [OfflineFailure]: a Dio receive-timeout is an offline inference, while
/// this is the explicit `Future.timeout` deadline a screen imposed.
final class TimeoutFailure extends Failure {
  const TimeoutFailure({required super.cause, super.stackTrace});
}

/// AniList asked us to wait. [seconds] is the clamped wait the UI shows,
/// exactly the value `aniListRateLimitOf(e)?.seconds` produced before.
final class RateLimitedFailure extends Failure {
  const RateLimitedFailure({
    required this.seconds,
    required super.cause,
    super.stackTrace,
  }) : assert(seconds >= 1 && seconds <= 3600,
            'seconds is the clamped 1..3600 wait');

  final int seconds;
}

/// The request apparently never reached anyone ([isOfflineError]).
///
/// "Apparently" matters: a dead source domain fails DNS exactly like a
/// dead network, so a screen that wants to *say* "you're offline" still
/// confirms with `isOfflineErrorConfirmed(cause)` before claiming it,
/// exactly as it did with the raw exception.
final class OfflineFailure extends Failure {
  const OfflineFailure({required super.cause, super.stackTrace});
}

/// Anything else: the source said no, the provider broke, the payload did
/// not parse. The cause is preserved for the log; the UI treatment is the
/// generic failure it always was.
final class UnknownFailure extends Failure {
  const UnknownFailure({required super.cause, super.stackTrace});
}
