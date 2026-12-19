import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

/// Login providers Hutatsu offers through Supabase Auth (S4).
///
/// This registry is the ONLY source of provider buttons: a provider
/// the server reports as enabled but that is not listed here never
/// renders and can never be launched, and a listed provider renders
/// only while the Supabase project reports it enabled (see
/// [fetchEnabledLoginProviders]). Client IDs and secrets live solely
/// in the Supabase dashboard, entered by the owner; nothing secret
/// ships in the app, so a provider stays invisible until the owner
/// configures it there. Adding a provider means adding one entry
/// here after verifying Supabase Auth supports it.
enum LoginProvider {
  apple('apple', 'Apple', OAuthProvider.apple),
  discord('discord', 'Discord', OAuthProvider.discord),
  github('github', 'GitHub', OAuthProvider.github),
  twitch('twitch', 'Twitch', OAuthProvider.twitch),

  /// X through its OAuth 2.0 provider (`x`), not the legacy
  /// OAuth 1.0a `twitter` provider.
  x('x', 'X', OAuthProvider.x);

  const LoginProvider(this.id, this.displayName, this.oauthProvider);

  /// Provider identifier Supabase Auth uses in `/auth/v1/settings`
  /// and in the authorize request.
  final String id;

  /// Brand name shown on the button; not localized.
  final String displayName;

  final OAuthProvider oauthProvider;
}

/// Where Supabase sends the browser after a provider sign-in. Fixed
/// in code, never derived from input. The owner must allowlist this
/// exact URL in the Supabase dashboard (Authentication > URL
/// Configuration) for the redirect to be honored. The Android
/// manifest registers the `auth-callback` host and iOS registers
/// the `hutatsu` scheme; supabase_flutter's session-in-URI
/// detection (PKCE) completes the sign-in from this link.
const String loginProviderRedirectTo = 'hutatsu://auth-callback';

/// Loads the providers the Supabase project currently has enabled.
typedef EnabledLoginProvidersLoader = Future<List<LoginProvider>> Function();

/// Parses a GoTrue `GET /auth/v1/settings` payload into the enabled
/// registry providers, in registry order. Anything unexpected —
/// non-map payload, missing `external`, non-bool values, providers
/// outside the registry — is ignored, so a malformed or hostile
/// payload can only ever hide buttons, never add one.
List<LoginProvider> parseEnabledLoginProviders(Object? settings) {
  if (settings is! Map) return const [];
  final external = settings['external'];
  if (external is! Map) return const [];
  return [
    for (final provider in LoginProvider.values)
      if (external[provider.id] == true) provider,
  ];
}

/// Asks the Supabase project which external providers are enabled.
///
/// Fail-closed: any error, timeout, non-200 answer, oversized or
/// undecodable body returns an empty list, which hides every
/// provider button and leaves email/password sign-in untouched.
/// The publishable key sent here is the same public key the app
/// already uses for every Supabase request.
Future<List<LoginProvider>> fetchEnabledLoginProviders({
  required String authBaseUrl,
  required String publishableKey,
  http.Client? client,
}) async {
  final ownClient = client == null;
  final effectiveClient = client ?? http.Client();
  try {
    final response = await effectiveClient
        .get(
          Uri.parse('$authBaseUrl/auth/v1/settings'),
          headers: {'apikey': publishableKey},
        )
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200 || response.body.length > 65536) {
      return const [];
    }
    return parseEnabledLoginProviders(jsonDecode(response.body));
  } catch (_) {
    return const [];
  } finally {
    if (ownClient) effectiveClient.close();
  }
}
