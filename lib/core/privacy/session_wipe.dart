import 'dart:async';

/// One named credential wipe step run at logout (A2 threat model, T-LOGOUT).
///
/// A wiper removes ONLY credentials/session identity for one external
/// account (tracker token, chat token, ...). It must never delete the
/// local library, downloads, or preferences — logout is an identity
/// boundary, not a data wipe.
class SessionWiper {
  const SessionWiper(this.name, this.wipe);

  /// Stable, non-sensitive label used in failure reports. Never a token.
  final String name;
  final Future<void> Function() wipe;
}

/// Result of a [SessionWipe.run]: which steps failed, by name only.
class SessionWipeReport {
  const SessionWipeReport(this.failed);

  final List<String> failed;
  bool get clean => failed.isEmpty;
}

/// Coordinates credential wiping at logout.
///
/// Threat: a shared or resold device where the next Hutatsu account
/// silently inherits the previous account's tracker/chat identities
/// because only the Supabase session was signed out. Every registered
/// wiper runs even if an earlier one throws — a half-wiped logout must
/// still wipe everything it can — and [run] itself never throws, so
/// logout always completes locally.
///
/// Each wiper is also bounded by [wiperTimeout] (siklus200): a
/// disconnect hung on the network must not block logout forever or
/// starve the wipers behind it, because the local identity boundary
/// must not depend on the network. A wiper that exceeds the bound is
/// reported failed by name and the rest still run; the hung wipe is
/// not cancelled and may still land in the background, which only
/// removes more credentials.
class SessionWipe {
  SessionWipe(
    List<SessionWiper> wipers, {
    this.wiperTimeout = const Duration(seconds: 5),
  }) : _wipers = List.unmodifiable(wipers);

  final List<SessionWiper> _wipers;

  /// Longest one wiper may hold up [run] before it is reported
  /// failed and the next wiper starts.
  final Duration wiperTimeout;

  List<String> get names => [for (final w in _wipers) w.name];

  Future<SessionWipeReport> run() async {
    // Gabungan durian200 + lemon259: semua wiper mulai bersamaan
    // (Future.wait), tiap wiper dibatasi wiperTimeout, kegagalan
    // tercatat urutan registrasi, run() tidak pernah throw.
    final outcomes = await Future.wait([
      for (final wiper in _wipers)
        () async {
          final guarded = Future<void>.sync(wiper.wipe).then(
            (_) => true,
            onError: (Object _) => false,
          );
          final landed = await guarded.timeout(
            wiperTimeout,
            onTimeout: () => false,
          );
          return landed ? null : wiper.name;
        }(),
    ]);
    return SessionWipeReport([for (final name in outcomes) ?name]);
  }
}
