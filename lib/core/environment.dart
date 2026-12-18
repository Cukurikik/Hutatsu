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

  // Cloud data sync (Cloudflare C5): the `hutatsu-sync` Worker
  // verifies the owner's Supabase JWT against the project JWKS and
  // forwards it to the sync_push/sync_pull RPCs. Override for
  // staging with --dart-define=SYNC_WORKER_URL=...; a staging
  // Supabase override without a matching Worker override keeps
  // sync honestly unavailable, because the production Worker only
  // trusts the owner project's tokens.
  static const ApiUrl syncWorkerUrl = ApiUrl(String.fromEnvironment(
    'SYNC_WORKER_URL',
    defaultValue: 'https://hutatsu-sync.njirlah.workers.dev',
  ));
  static const bool cloudSyncAvailable =
      !hasSupabaseOverride || bool.hasEnvironment('SYNC_WORKER_URL');

  // Public assets (Cloudflare C6): base URL of the `hutatsu-assets`
  // Worker over the private R2 bucket hutatsu-public-assets (own
  // OG/icons/ext-index/release/placeholder only; avatars/user data
  // stay in Supabase). Live since 2026-12-18 after the billing alert
  // was verified enabled; no zone yet, so workers.dev is the door
  // until the domain gate (cloudflare/r2-assets/README.md).
  // Override for staging: --dart-define=PUBLIC_ASSETS_BASE_URL=...
  // (empty value disables the seam).
  static const String publicAssetsBaseUrl = String.fromEnvironment(
    'PUBLIC_ASSETS_BASE_URL',
    defaultValue: 'https://hutatsu-assets.njirlah.workers.dev',
  );

  // The previous backend's VPS PostgREST does not trust the owner
  // project's tokens (R61). It remains only as the profile PIN
  // lock endpoint, and only when explicitly configured via
  // --dart-define=VPS_SYNC_URL=...; synced profile locks stay
  // honestly unavailable until that RPC moves to the owner
  // project. Local data is unaffected.
  static const ApiUrl vpsSyncUrl = ApiUrl(String.fromEnvironment(
    'VPS_SYNC_URL',
    defaultValue: 'https://sync.zangetsu.online',
  ));
  static const bool vpsSyncConfigured = bool.hasEnvironment('VPS_SYNC_URL');

  /// Legacy web base (class C): hutatsu.vercel.app does not yet serve
  /// /open/, /pair/ or /tv-connect/ (404 checked 2026-12-16), so
  /// share/pair links keep this host until those routes exist there;
  /// then flip this one constant.
  static const BaseUrl siteBaseUrl = BaseUrl('https://zangetsu.online');

  /// Share links point here. The page opens the app if installed (via the
  /// [openLinkScheme] scheme below), otherwise offers the download. Its domain
  /// uses the same domain as the password-reset page.
  static const WebUrl siteOpenUrl = WebUrl('$siteBaseUrl/open/');

  /// TV pairing page on the website. Used when someone opens a shared/https
  /// pair link in a browser; the page can hand off to the app via
  /// `hutatsu://pair` (share links) — tracker QR deep links still use
  /// the legacy scheme ([trackerRedirectScheme]) until re-registered.
  /// App-facing TV QRs encode the deeplink directly.
  static const WebUrl sitePairUrl = WebUrl('$siteBaseUrl/pair/');

  /// The "open" page redirects to `hutatsu://open?…`; an installed app catches
  /// it (see [OpenLinkService] + the Android manifest intent-filter).
  /// Share/open links use the `hutatsu` scheme, while tracker OAuth
  /// redirects keep the legacy scheme ([trackerRedirectScheme]) until
  /// the redirect URIs are re-registered with AniList/MAL/Simkl/
  /// MangaBaka. Do not reunite the two schemes before that.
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
  // Legacy call (class C): redirects are registered with
  // AniList/MAL/Simkl/MangaBaka under this scheme; changing it without
  // re-registering `hutatsu://` with every provider breaks tracker login.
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
