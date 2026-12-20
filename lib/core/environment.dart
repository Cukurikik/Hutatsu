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

  // No Hutatsu VPS sync endpoint exists: the previous backend is gone
  // and its PostgREST never trusted the owner project's tokens (R61).
  // The profile PIN lock / KLIPY proxy endpoint therefore stays
  // honestly unavailable unless explicitly configured via
  // --dart-define=VPS_SYNC_URL=... pointing at a Hutatsu deployment
  // (see vpsSyncConfigured, which gates every actual VPS call).
  // Local data is unaffected.
  //
  // The default value is the live hutatsu-sync Worker, NOT a
  // placeholder host: boot probes this host to decide offline vs
  // online and the injector validates it as an HTTPS endpoint, so a
  // host that can never resolve made every default build boot as
  // "offline" and skip cloud sync. Pointing the probe at the real
  // sync Worker fixes that without enabling any VPS feature: the
  // profile-lock RPC and KLIPY proxy stay gated by
  // vpsSyncConfigured=false until VPS_SYNC_URL is set explicitly.
  static const ApiUrl vpsSyncUrl = ApiUrl(String.fromEnvironment(
    'VPS_SYNC_URL',
    defaultValue: 'https://hutatsu-sync.njirlah.workers.dev',
  ));
  static const bool vpsSyncConfigured = bool.hasEnvironment('VPS_SYNC_URL');

  /// Hutatsu web base. NOTE: hutatsu.vercel.app does not yet serve
  /// /open/, /pair/ or /tv-connect/ (404 checked 2026-12-16), so web
  /// share/pair links land on 404 until those routes exist there;
  /// the hutatsu:// deeplinks themselves work.
  static const BaseUrl siteBaseUrl = BaseUrl('https://hutatsu.vercel.app');

  /// Share links point here. The page opens the app if installed (via the
  /// [openLinkScheme] scheme below), otherwise offers the download. Its domain
  /// uses the same domain as the password-reset page.
  static const WebUrl siteOpenUrl = WebUrl('$siteBaseUrl/open/');

  /// TV pairing page on the website. Used when someone opens a shared/https
  /// pair link in a browser; the page can hand off to the app via
  /// `hutatsu://pair` (share links) — tracker redirects use
  /// [trackerRedirectScheme] (re-registration pending, see below).
  /// App-facing TV QRs encode the deeplink directly.
  static const WebUrl sitePairUrl = WebUrl('$siteBaseUrl/pair/');

  /// The "open" page redirects to hutatsu://open; an installed app
  /// catches it (see [OpenLinkService] + the Android manifest).
  /// Share/open links and tracker OAuth redirects all use hutatsu.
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
  // Owner order 2026-12-19: scheme is hutatsu. Tracker login stays
  // broken until hutatsu redirect URIs are re-registered with
  // AniList/MAL/Simkl/MangaBaka; do not silently revert.
  static const String trackerRedirectScheme = 'hutatsu';

  // AniList — implicit grant (token in URL fragment, 1-year, no secret).
  static const ClientId anilistClientId = ClientId('43052');
  static const HostName anilistRedirectHost = HostName('anilist-auth');
  static ResourceUri get anilistRedirectUri =>
      ResourceUri('$trackerRedirectScheme://$anilistRedirectHost');

  // MyAnimeList — OAuth2 PKCE (plain), no client secret. Owner-registered
  // MAL app; redirect re-registered under the hutatsu scheme, so MAL no
  // longer shares the legacy tracker scheme.
  static const String malRedirectScheme = 'hutatsu';
  static const ClientId malClientId = ClientId('9d4f4e3d4921d364a99b0bf8c284b906');
  static const HostName malRedirectHost = HostName('mal-auth');
  static ResourceUri get malRedirectUri =>
      ResourceUri('$malRedirectScheme://$malRedirectHost');

  // Simkl wants these on EVERY request (url params + a real User-Agent), or
  // the call is invisible in their debug log and they can't help when
  // something breaks. See https://api.simkl.org/conventions/headers.
  static const String simklAppName = 'hutatsu';
  static const HostName simklApiHost = HostName('api.simkl.com');
  static const HostName simklDataHost = HostName('data.simkl.in');

  // Simkl — OAuth2 authorization-code. Owner-registered Simkl app;
  // redirect registered as hutatsu://auth/simkl, so Simkl no longer
  // shares the legacy tracker scheme. The client secret is NOT shipped
  // in source: supply it at build time with
  // --dart-define=SIMKL_CLIENT_SECRET=... (empty default keeps the
  // token exchange fail-closed until a build provides it).
  static const String simklRedirectScheme = 'hutatsu';
  static const ClientId simklClientId = ClientId('4686d4b3c60b361823555ab8c45d49493259759fb9be5a2825b1e5ed094ef0c2');
  static const String simklClientSecret =
      String.fromEnvironment('SIMKL_CLIENT_SECRET', defaultValue: '');
  static const HostName simklRedirectHost = HostName('auth');
  static const String simklRedirectPath = '/simkl';
  static ResourceUri get simklRedirectUri => ResourceUri(
      '$simklRedirectScheme://$simklRedirectHost$simklRedirectPath');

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

  // BetaSeries — OAuth2 authorization-code. The API key is the public
  // client_id and arrives as a build input
  // (--dart-define=BETASERIES_API_KEY=...); empty means the tracker is
  // honestly unconfigured and fails closed. The app secret never ships in
  // the client: the code swap runs in the betaseries-oauth Edge Function.
  static const String betaSeriesApiKey =
      String.fromEnvironment('BETASERIES_API_KEY');
  static const String betaSeriesRedirectUri = 'hutatsu://auth/betaseries';

  static const String anilistRedirectScheme = trackerRedirectScheme;
}
