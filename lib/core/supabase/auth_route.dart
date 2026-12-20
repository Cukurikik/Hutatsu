import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../environment.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class AuthRoute {
  // Selected once during startup and shared by pairing links.
  static AuthRoute active = cloud;

  const AuthRoute({
    required this.authority,
    required this.generation,
    required this.anonKey,
  });

  final String authority;
  final int generation;
  final String anonKey;

  WebUrl get url => WebUrl(authority == 'vps'
      ? 'https://hutatsu-sb.invalid'
      : Environment.supabaseUrl);

  static const cloud = AuthRoute(
    authority: 'cloud',
    generation: 0,
    anonKey: Environment.supabaseAnonKey,
  );


  static AuthRoute parse(String value) {
    if (value.length > 16384) {
      throw const FormatException('Connection settings too large');
    }
    final data = jsonDecode(value);
    if (data is! Map<String, dynamic> ||
        data.keys.toSet().difference({
          'schema',
          'generation',
          'authority',
          'anonKey',
        }).isNotEmpty ||
        data['schema'] is! int ||
        data['schema'] != 1 ||
        data['generation'] is! int ||
        (data['generation'] as int) < 1 ||
        (data['generation'] as int) > 0x1fffffffffffff ||
        data['authority'] != 'cloud' ||
        data['anonKey'] is! String ||
        !_publicKey(data['anonKey'] as String)) {
      throw const FormatException('Invalid connection settings');
    }
    return AuthRoute(
      authority: data['authority'] as String,
      generation: data['generation'] as int,
      anonKey: data['anonKey'] as String,
    );
  }

  static bool _publicKey(String key) {
    if (key.length > 8192 || key.contains(RegExp(r'\s'))) return false;
    if (key.startsWith('sb_publishable_') && key.length > 20) return true;
    try {
      final parts = key.split('.');
      if (parts.length != 3) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }
}

class AuthRouteDecision {
  const AuthRouteDecision(this.route, {required this.changed});
  final AuthRoute route;
  final bool changed;
}

/// Resolves the login authority once per launch.
///
/// R61: sign-in lives on the owner's Supabase project ([AuthRoute.cloud],
/// whose URL/key come from [Environment] or an explicit --dart-define
/// override handled in selectLaunchAuthRoute). The previous backend steered
/// devices between its cloud and VPS authorities through a remote manifest
/// plus the `auth_route_v1` cache, and a device cached on `vps` never came
/// back. That manifest is no longer fetched or trusted for login: a legacy
/// cache entry is read once only to report the transition ([changed], which
/// drives the launch connection check), then removed. A corrupted legacy
/// cache therefore lands on the owner's project instead of locking the app
/// on a "connection settings unavailable" screen.
class AuthRouteResolver {
  AuthRouteResolver({required this.preferences});

  /// Legacy cache key written by the pre-R61 manifest resolver.
  static const cacheKey = 'auth_route_v1';
  final SharedPreferences preferences;

  Future<AuthRouteDecision> resolve() async {
    // B2: a legacy value stored under the wrong type makes getString
    // throw a cast error, not a FormatException. That is a corrupted
    // cache like any other: report the transition and land on cloud.
    String? raw;
    try {
      raw = preferences.getString(cacheKey);
    } catch (_) {
      raw = '';
    }
    if (raw == null) {
      return const AuthRouteDecision(AuthRoute.cloud, changed: false);
    }
    var changed = true;
    try {
      // A device already on the cloud slot needs no transition check; every
      // other legacy state (vps authority, unreadable cache) does.
      changed = AuthRoute.parse(raw).authority != 'cloud';
    } on FormatException {
      changed = true;
    }
    // B2: removal is housekeeping; a hung platform channel here must
    // not trap boot before the gate. The entry is re-read next launch
    // and removed then.
    try {
      await preferences
          .remove(cacheKey)
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    return AuthRouteDecision(AuthRoute.cloud, changed: changed);
  }
}
