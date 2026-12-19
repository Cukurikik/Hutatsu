import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

/// One third-party sign-in provider the app can offer.
///
/// [id] is the key the Supabase Auth settings endpoint reports under
/// `external` (for X that key is `twitter`); [oauth] is what
/// `signInWithOAuth` sends. They are the same string for every entry
/// today, but keeping both makes the settings contract explicit.
class LoginProvider {
  const LoginProvider({
    required this.id,
    required this.label,
    required this.oauth,
  });

  final String id;
  final String label;
  final OAuthProvider oauth;

  @override
  bool operator ==(Object other) => other is LoginProvider && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'LoginProvider($id)';
}

/// Every provider this app may ever offer, in display order.
///
/// A provider only becomes a button when the Supabase project the app
/// actually signs in to reports it enabled in `/auth/v1/settings`
/// (see [parseEnabledLoginProviders]) — registering a provider here
/// never shows a dead button, and enabling one in the dashboard is
/// enough to surface it without an app update. Providers the owner
/// has not approved for this app are deliberately absent from this
/// list, so they cannot appear even if the project enables them.
const List<LoginProvider> loginProviderRegistry = [
  LoginProvider(id: 'apple', label: 'Apple', oauth: OAuthProvider.apple),
  LoginProvider(id: 'discord', label: 'Discord', oauth: OAuthProvider.discord),
  LoginProvider(id: 'github', label: 'GitHub', oauth: OAuthProvider.github),
  LoginProvider(id: 'gitlab', label: 'GitLab', oauth: OAuthProvider.gitlab),
  LoginProvider(id: 'kakao', label: 'Kakao', oauth: OAuthProvider.kakao),
  LoginProvider(id: 'spotify', label: 'Spotify', oauth: OAuthProvider.spotify),
  LoginProvider(id: 'twitch', label: 'Twitch', oauth: OAuthProvider.twitch),
  LoginProvider(id: 'twitter', label: 'X', oauth: OAuthProvider.twitter),
];

/// Deep link the OAuth browser flow returns to. Must stay in the
/// Supabase project's redirect allowlist and in the Android manifest
/// (`hutatsu` scheme, `auth-callback` host).
const String loginProviderRedirect = 'hutatsu://auth-callback';

/// The registry entries the settings payload reports enabled.
///
/// Throws [FormatException] when the payload has no usable `external`
/// map: a malformed answer is a load failure, not "no providers".
List<LoginProvider> parseEnabledLoginProviders(Object? settingsJson) {
  if (settingsJson is! Map) {
    throw const FormatException('Auth settings is not an object');
  }
  final external = settingsJson['external'];
  if (external is! Map) {
    throw const FormatException('Auth settings has no external map');
  }
  return [
    for (final provider in loginProviderRegistry)
      if (external[provider.id] == true) provider,
  ];
}

/// Outcome of asking the project which providers are enabled.
///
/// [failure] distinguishes "the project answered and enabled none of
/// ours" (empty [providers], no failure — the section simply stays
/// hidden) from "we could not find out" (failure set — the UI must
/// say so and offer a retry instead of silently hiding every button).
class LoginProvidersResult {
  const LoginProvidersResult({required this.providers, this.failure});

  final List<LoginProvider> providers;
  final Object? failure;

  bool get failed => failure != null;
}

typedef LoginProvidersFetch = Future<LoginProvidersResult> Function();

/// Fetch `GET <base>/auth/v1/settings` with the project's publishable
/// key and map it through [parseEnabledLoginProviders]. Any transport
/// error, non-200 answer, or malformed body becomes a failed result —
/// never an empty success.
Future<LoginProvidersResult> fetchLoginProviders({
  required Uri base,
  required String anonKey,
  http.Client? client,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final owned = client == null;
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient
        .get(
          base.resolve('/auth/v1/settings'),
          headers: {'apikey': anonKey},
        )
        .timeout(timeout);
    if (response.statusCode != 200) {
      return LoginProvidersResult(
        providers: const [],
        failure: 'Auth settings answered ${response.statusCode}',
      );
    }
    return LoginProvidersResult(
      providers: parseEnabledLoginProviders(jsonDecode(response.body)),
    );
  } catch (e) {
    return LoginProvidersResult(providers: const [], failure: e);
  } finally {
    if (owned) httpClient.close();
  }
}

/// Loads the enabled providers once per launch, caching only success.
///
/// A failed load is deliberately NOT cached: the retry the UI offers
/// must hit the network again, not replay the failure until relaunch.
class LoginProvidersLoader {
  LoginProvidersLoader(this._fetch);

  final LoginProvidersFetch _fetch;
  LoginProvidersResult? _cachedSuccess;
  Future<LoginProvidersResult>? _inFlight;

  Future<LoginProvidersResult> load({bool force = false}) {
    if (!force && _cachedSuccess != null) {
      return Future.value(_cachedSuccess);
    }
    return _inFlight ??= () async {
      try {
        final result = await _fetch();
        if (!result.failed) _cachedSuccess = result;
        return result;
      } finally {
        _inFlight = null;
      }
    }();
  }
}
