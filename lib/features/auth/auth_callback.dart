/// Parsing for the provider sign-in callback deep link
/// (`hutatsu://auth-callback`, see login_providers.dart).
///
/// supabase_flutter's session-in-URI observer is the primary
/// consumer, but its failures are only logged inside the package:
/// a callback carrying an error, or a code whose exchange failed,
/// left the user back in the app with no session and no message.
/// AuthCubit therefore also watches the link itself (see
/// AuthCubit.handleAuthCallbackUri) so every callback outcome is
/// either a session or a visible error.
library;

import 'dart:async';

import 'package:app_links/app_links.dart';

/// True when [uri] is the provider sign-in callback. Host and
/// scheme must match exactly; other hutatsu:// links (open, pair,
/// tracker auth) are not ours.
bool isAuthCallbackUri(Uri uri) =>
    uri.scheme == 'hutatsu' && uri.host == 'auth-callback';

Map<String, String> _params(Uri uri) => {
      ...uri.queryParameters,
      if (uri.fragment.isNotEmpty)
        ...Uri.splitQueryString(uri.fragment),
    };

/// True when the callback carries something exchangeable: a PKCE
/// `code` or implicit-flow tokens in the fragment.
bool authCallbackHasSessionPayload(Uri uri) {
  final params = _params(uri);
  return (params['code']?.isNotEmpty ?? false) ||
      (params['access_token']?.isNotEmpty ?? false);
}

/// The error the auth server sent back, or null when the callback
/// is not an error. Only the machine-readable `error` /
/// `error_code` values are surfaced; `error_description` is
/// server-controlled text and is never shown verbatim.
String? authCallbackError(Uri uri) {
  final params = _params(uri);
  final error = params['error_code'] ?? params['error'];
  if (error == null || error.isEmpty) return null;
  // Keep only a short token-shaped value; anything else is not a
  // code we recognise and must not reach the UI.
  if (!RegExp(r'^[a-zA-Z0-9_.-]{1,64}$').hasMatch(error)) {
    return 'unknown_error';
  }
  return error;
}

/// Raw callback link stream for the watcher, or null on tvOS
/// (app_links has no tvOS implementation; TV pairs by QR).
Stream<Uri>? authCallbackLinkStream({required bool isAppleTv}) =>
    isAppleTv ? null : AppLinks().uriLinkStream;

/// Cold-start callback link lookup, or null on tvOS (see
/// [authCallbackLinkStream]).
Future<Uri?> Function()? authCallbackInitialLink({
  required bool isAppleTv,
}) =>
    isAppleTv ? null : () => AppLinks().getInitialLink();

/// Watches the raw deep-link stream for the provider callback.
///
/// supabase_flutter's own observer stays primary; this watcher
/// exists so a callback that observer drops or fails is not
/// silent. Error callbacks are reported through [onError] with
/// the machine code only. Session callbacks give the observer
/// a short head start ([fallbackDelay]); if no session has
/// landed by then, the code/token is exchanged here directly,
/// so a dropped observer can no longer strand the user
/// signed-out with no explanation. Each distinct callback is
/// handled once (initial link + stream can both deliver it).
class AuthCallbackWatcher {
  AuthCallbackWatcher({
    required this.onCallbackSeen,
    required this.onError,
    required this.onExchangeFailed,
    required this.hasSession,
    required this.exchange,
    this.fallbackDelay = const Duration(seconds: 3),
  });

  /// Called for every distinct callback before it is handled
  /// (re-arms the owner's provider sign-in listener).
  final void Function() onCallbackSeen;

  /// Called with the machine error code of an error callback.
  final void Function(String error) onError;

  /// Called when the fallback exchange itself fails.
  final void Function() onExchangeFailed;

  /// Whether a session has already landed (observer won).
  final bool Function() hasSession;

  /// Exchanges the callback code/token for a session.
  final Future<void> Function(Uri uri) exchange;

  final Duration fallbackDelay;

  StreamSubscription<Uri>? _sub;
  final Set<String> _handled = {};

  /// Diagnosable status: the link stream or the cold-start
  /// lookup failed, so a callback may have been missed.
  bool linkStreamFailed = false;
  bool initialLinkFailed = false;

  void listen(
    Stream<Uri>? links,
    Future<Uri?> Function()? initialLink,
  ) {
    if (links != null) {
      _sub = links.listen(
        (uri) => unawaited(handle(uri)),
        onError: (_) => linkStreamFailed = true,
      );
    }
    if (initialLink != null) {
      unawaited(() async {
        try {
          final uri = await initialLink();
          if (uri != null) await handle(uri);
        } catch (_) {
          initialLinkFailed = true;
        }
      }());
    }
  }

  Future<void> handle(Uri uri) async {
    if (!isAuthCallbackUri(uri)) return;
    if (!_handled.add(uri.toString())) return;
    onCallbackSeen();
    final error = authCallbackError(uri);
    if (error != null) {
      onError(error);
      return;
    }
    if (!authCallbackHasSessionPayload(uri)) return;
    await Future<void>.delayed(fallbackDelay);
    try {
      if (hasSession()) return;
    } catch (_) {
      return;
    }
    try {
      await exchange(uri);
    } catch (_) {
      onExchangeFailed();
    }
  }

  Future<void> close() async {
    await _sub?.cancel();
  }
}
