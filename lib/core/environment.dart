import 'package:hutatsu/core/types/id_url_types.dart';
/// Public compile-time application settings.
class Environment {
  // Public Supabase configuration (R61: the owner's own project).
  // Override for staging builds with --dart-define; SUPABASE_URL and
  // SUPABASE_ANON_KEY must be provided together (see selectLaunchAuthRoute)
  // so an override URL is never silently paired with this project's key.
  static const ApiUrl supabaseUrl = ApiUrl(String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://zibmauudqtmuxfudfuyc.supabase.co',
  ));
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_aMAtR9dUicapODT9IeHAOA_neH7siYn',
  );
  static const bool hasSupabaseOverride =
      bool.hasEnvironment('SUPABASE_URL');
  static const bool hasSupabaseKeyOverride =
      bool.hasEnvironment('SUPABASE_ANON_KEY');

  // Pinned to THIS project's SDK-derived key (R61). A session saved by the
  // previous backend is deliberately not read back: the cached account
  // surfaces as needsReconnect (local library untouched) and the user
  // signs up / signs in again on the owner's project. Old accounts were
  // not migrated.
  static const String supabaseSessionStorageKey =
      'sb-zibmauudqtmuxfudfuyc-auth-token';

  // Supabase issues auth tokens; app cloud-data sync uses a VPS
  // PostgREST that must trust the token issuer. The default endpoint
  // below belongs to the previous backend and does not trust the
  // owner's project, so cloud sync stays honestly unavailable until
  // a sync server for this sign-in is configured explicitly via
  // --dart-define=VPS_SYNC_URL=... (R61). Local data is unaffected.
  static const ApiUrl vpsSyncUrl = ApiUrl(String.fromEnvironment(
    'VPS_SYNC_URL',
    defaultValue: 'https://sync.zangetsu.online',
  ));
  static const bool cloudSyncAvailable =
      bool.hasEnvironment('VPS_SYNC_URL');

  /// Password-reset landing page of the previous backend, kept for
  /// reference only. Reset is driven by the owner project's auth
  /// `site_url` (R61); not used by the AuthCubit, which calls
  /// `resetPasswordForEmail` without a redirect.
  static const AuthUrl passwordResetUrl = AuthUrl('https://zangetsu.online/');

  /// Base of the Zangetsu website (landing + reset + the share "open" page).
  static const BaseUrl siteBaseUrl = BaseUrl('https://zangetsu.online');

  /// Share links point here. The page opens the app if installed (via the
  /// [openLinkScheme] scheme below), otherwise offers the download. Its domain
  /// uses the same domain as the password-reset page.
  static const WebUrl siteOpenUrl = WebUrl('$siteBaseUrl/open/');

  /// TV pairing page on the website. Used when someone opens a shared/https
  /// pair link in a browser; the page can hand off to the app via
  /// `hutatsu://pair` (share links) — tracker/pair QR deep links still use
  /// the `zangetsu` scheme ([trackerRedirectScheme]) until re-registered.
  /// App-facing TV QRs encode the deeplink directly.
  static const WebUrl sitePairUrl = WebUrl('$siteBaseUrl/pair/');

  /// The "open" page redirects to `hutatsu://open?…`; an installed app catches
  /// it (see [OpenLinkService] + the Android manifest intent-filter).
  /// Hutatsu rebrand: share/open links use the `hutatsu` scheme, while tracker
  /// OAuth redirects keep the `zangetsu` scheme ([trackerRedirectScheme])
  /// until the redirect URIs are re-registered with AniList/MAL/Simkl/
  /// MangaBaka — see Hutatsu-exploration/REBRAND.md. Do not reunite the two
  /// schemes without doing that re-registration first.
  static const String openLinkScheme = 'hutatsu';
  static const HostName openLinkHost = HostName('open');
  static const HostName pairLinkHost = HostName('pair');

  // Provisioned backend ids (see docs / setup).
  static const DatabaseId databaseId = DatabaseId('main');
  static const CollectionId mylistCollectionId = CollectionId('mylist');
  static const CollectionId historyCollectionId = CollectionId('history');
  static const CollectionId watchRoomsCollectionId = CollectionId('watch_rooms');
  static const CollectionId roomParticipantsCollectionId = CollectionId('room_participants');
  static const CollectionId roomMessagesCollectionId = CollectionId('room_messages');
  static const BucketId avatarsBucketId = BucketId('avatars');
  static const CollectionId backupsCollectionId = CollectionId('backups');

  // ── Tracker OAuth ──────────────────────────────────────────────────────────
  // All redirects share the zangetsu:// scheme; each has its own host with a
  // matching Android intent-filter. Client secrets are embedded where the
  // provider's token exchange requires it (MAL = PKCE, no secret; Simkl needs
  // one) — standard for these APIs and low-risk.
  //
  // Hutatsu rebrand: this scheme is DELIBERATELY still `zangetsu`. The
  // redirect URIs `zangetsu://anilist-auth` etc. are registered with
  // AniList/MAL/Simkl/MangaBaka under that scheme; changing it here without
  // re-registering `hutatsu://…` with every provider breaks tracker login.
  // See Hutatsu-exploration/REBRAND.md — re-register first, then flip this.
  static const String trackerRedirectScheme = 'zangetsu';

  // AniList — implicit grant (token in URL fragment, 1-year, no secret).
  static const ClientId anilistClientId = ClientId('43052');
  static const HostName anilistRedirectHost = HostName('anilist-auth');
  static ResourceUri get anilistRedirectUri =>
      ResourceUri('$trackerRedirectScheme://$anilistRedirectHost');

  // MyAnimeList — OAuth2 PKCE (plain), no client secret.
  static const ClientId malClientId = ClientId('ac006943589381143c4c4e54eac93a89');
  static const HostName malRedirectHost = HostName('mal-auth');
  static ResourceUri get malRedirectUri =>
      ResourceUri('$trackerRedirectScheme://$malRedirectHost');

  // Simkl wants these on EVERY request (url params + a real User-Agent), or
  // the call is invisible in their debug log and they can't help when
  // something breaks. See https://api.simkl.org/conventions/headers.
  static const String simklAppName = 'hutatsu';
  static const HostName simklApiHost = HostName('api.simkl.com');
  static const HostName simklDataHost = HostName('data.simkl.in');

  // Simkl — OAuth2 authorization-code (needs the secret to exchange the code).
  static const ClientId simklClientId =
      ClientId('8b847b09206ccdb0b3de4cc1293d6dd7d355821f5c179c57315da8ba9030eb53');
  static const String simklClientSecret =
      '34ba8e5ac7c8a5c27926dfdf78205e5b913de9928361cb5a243558239298c96d';
  static const HostName simklRedirectHost = HostName('simkl-auth');
  static ResourceUri get simklRedirectUri =>
      ResourceUri('$trackerRedirectScheme://$simklRedirectHost');

  // Back-compat alias (older AniList code referenced this name).
  // ── MangaBaka ────────────────────────────────────────────────────────────
  //
  // Manga/manhwa/manhua only — no anime list, which is why `supportsReading`
  // is the one thing it answers true to.
  //
  // A PUBLIC OAuth client: no secret, PKCE (S256) instead, which is the right
  // shape for an installed app — anything shipped in the APK can be extracted.
  // Endpoints come from https://mangabaka.org/.well-known/openid-configuration
  // (the `.org` host; `api.mangabaka.org/.well-known/*` is 404). MangaBaka's
  // own API docs mention neither OAuth nor tokens, so prefer the discovery
  // document over the docs if they ever disagree.
  static const ClientId mangabakaClientId = ClientId('EkBIEASsBsfRvPKGevUZIcRLSdubVHPK');
  static const HostName mangabakaRedirectHost = HostName('mangabaka-auth');
  static ResourceUri get mangabakaRedirectUri =>
      ResourceUri('$trackerRedirectScheme://$mangabakaRedirectHost');
  static const AuthUrl mangabakaAuthorizeUrl =
      AuthUrl('https://mangabaka.org/auth/oauth2/authorize');
  static const AuthUrl mangabakaTokenUrl =
      AuthUrl('https://mangabaka.org/auth/oauth2/token');
  static const AuthUrl mangabakaRevokeUrl =
      AuthUrl('https://mangabaka.org/auth/oauth2/revoke');
  static const String mangabakaApi = 'https://api.mangabaka.org';

  /// `library.write` is an official scope — third-party writes are supported,
  /// not a workaround. `offline_access` is what returns a refresh token.
  /// `openid` is required by `/v1/my/profile`: with the other four granted it
  /// still answered `BAD_REQUEST: Missing required scope`, which is the OIDC
  /// identity scope missing rather than any library permission.
  static const String mangabakaScopes =
      'openid profile library.read library.write offline_access';

  static const String anilistRedirectScheme = trackerRedirectScheme;
}
