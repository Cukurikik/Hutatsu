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
