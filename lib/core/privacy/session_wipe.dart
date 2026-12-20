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
class SessionWipe {
  SessionWipe(List<SessionWiper> wipers)
    : _wipers = List.unmodifiable(wipers);

  final List<SessionWiper> _wipers;

  List<String> get names => [for (final w in _wipers) w.name];

  Future<SessionWipeReport> run() async {
    final failed = <String>[];
    for (final wiper in _wipers) {
      try {
        await wiper.wipe();
      } catch (_) {
        // Keep going: one broken store must not leave the rest behind.
        failed.add(wiper.name);
      }
    }
    return SessionWipeReport(failed);
  }
}
