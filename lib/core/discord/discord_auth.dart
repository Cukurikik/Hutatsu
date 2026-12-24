import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Pure Discord OAuth helpers (PKCE S256, no client secret). The flow itself
/// lives in [DiscordRpc]: [discordAuthorizeUri] is opened in the browser,
/// the `discord-<appId>:/authorize/callback` redirect comes back through
/// app_links, and the code is exchanged at the token endpoint.
///
/// Mirrors the MAL tracker login in this repo; parameters mirror ArchiveTune:
/// scopes `identify sdk.social_layer_presence` — the last one is what lets an
/// OAuth access token drive presence over the gateway.
class DiscordAuth {
  DiscordAuth._();

  static const ApiUrl authorizeEndpoint =
      ApiUrl('https://discord.com/oauth2/authorize');
  static const ApiUrl tokenEndpoint = ApiUrl('https://discord.com/api/oauth2/token');
  static const ApiUrl meEndpoint = ApiUrl('https://discord.com/api/v10/users/@me');
  static const String scopes = 'identify sdk.social_layer_presence';

  /// Custom-scheme redirect registered in the Discord portal (OAuth2 panel)
  /// and in the Android manifest / iOS plist.
  static AuthUrl redirectUri(AppId applicationId) =>
      AuthUrl('discord-$applicationId:/authorize/callback');

  static Uri nativeAuthorizeUri(Uri browserUri) =>
      browserUri.replace(scheme: 'discord', host: 'action');

  static bool isCallback(Uri uri, AppId applicationId) =>
      uri.scheme == 'discord-$applicationId' &&
      !uri.hasAuthority &&
      uri.path == '/authorize/callback';

  /// S256 code challenge for [verifier] (RFC 7636: base64url(sha256), no pad).
  static String codeChallenge(String verifier) => base64Url
      .encode(sha256.convert(utf8.encode(verifier)).bytes)
      .replaceAll('=', '');

  /// The browser URL that starts the login.
  static Uri authorizeUri({
    required AppId applicationId,
    required String state,
    required String challenge,
  }) {
    return Uri.parse(
      '$authorizeEndpoint?response_type=code'
      '&client_id=$applicationId'
      '&redirect_uri=${Uri.encodeComponent(redirectUri(applicationId))}'
      '&scope=${Uri.encodeComponent(scopes)}'
      '&state=$state'
      '&code_challenge=$challenge'
      '&code_challenge_method=S256',
    );
  }

  /// Avatar URL for a `/users/@me` payload (`a_`-prefixed hashes animate).
  ///
  /// S72 (jarum72): canonical shapes only, fail-closed to null.
  /// The id mirrors the S56 snowflake rule (digits, positive,
  /// no leading zero, at most 20) and the hash must be
  /// alphanumeric/underscore with an optional `a_` prefix —
  /// the caller only
  /// trim-cleaned the hash, so traversal/query shapes such as
  /// `../../x` or `h?size=4096` flowed verbatim into the stored
  /// CDN avatar URL.
  static ImageUrl? avatarUrl(UserId userId, String? hash) {
    if (hash == null || hash.isEmpty) return null;
    final id = userId.toString();
    final idOk = id.isNotEmpty &&
        id.length <= 20 &&
        id.codeUnits.first != 0x30 &&
        id.codeUnits.every((c) => c >= 0x30 && c <= 0x39);
    if (!idOk) return null;
    final body = hash.startsWith('a_') ? hash.substring(2) : hash;
    final hashOk = body.isNotEmpty &&
        body.codeUnits.every(
          (c) =>
              (c >= 0x30 && c <= 0x39) ||
              (c >= 0x41 && c <= 0x5a) ||
              (c >= 0x61 && c <= 0x7a) ||
              c == 0x5f,
        );
    if (!hashOk) return null;
    final ext = hash.startsWith('a_') ? 'gif' : 'png';
    return ImageUrl('https://cdn.discordapp.com/avatars/$id/$hash.$ext?size=256');
  }
}
