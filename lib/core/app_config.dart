import 'package:hutatsu/core/types/id_url_types.dart';
/// Single source of truth for the product name. Final rename = one
/// find/replace on the token `WATCH_APP` across the repo, plus a bundle-id
/// rename (`flutter pub run rename` or manual android/ios edits).
///
/// Hutatsu is a fork of upstream Zangetsu (Spyou/Zangetsu). The display name
/// is rebranded here; the Dart package name is now (`hutatsu`) and the Android
/// Kotlin package is (`com.hutatsu.app`) — renamed 9 Des 2026 (Tugas 5).
/// What stays Zangetsu by doctrine is only the calls: `kAppId`, the tracker
/// redirect scheme, backend URLs, MethodChannel names, the companion protocol
/// and the source bridge — see Hutatsu-exploration/REBRAND.md.
const String kAppName = 'Hutatsu';

/// Running app version shown in Settings/About. Populated from the real build
/// (PackageInfo) at boot so it never goes stale; this literal is just the
/// pre-boot fallback.
String kAppVersion = '1.0.0';

/// Build number behind [kAppVersion], e.g. `13108`. Kept separate because
/// [kAppVersion] is user-facing (Settings shows `v2.0.0`) and goes out as the
/// Simkl `app-version` header, and neither wants a build number. A log report
/// does: "2.0.0" spans every build of a release, and knowing which one a
/// report came from is the whole point.
String kAppBuild = '';

/// Stable application id embedded in default provider-repo manifests and
/// checked by the repo guard so a manga-only (Sozo) repo can't be added.
///
/// Hutatsu rebrand note: this stays `watch_app` on purpose. Provider-repo
/// manifests in the wild declare this id, so renaming it would make existing
/// repos fail the guard. See Hutatsu-exploration/REBRAND.md (rebrand debt).
const AppId kAppId = AppId('watch_app');

/// Manifest schema version this app speaks. Repos below this are rejected.
const int kManifestSchemaVersion = 2;

/// Community Discord invite. Lived in two places (the launch community sheet
/// and Settings → About) and drifted — the sheet's copy went stale and expired.
/// One const now, so refreshing the invite is a single edit here.
const WebUrl kDiscordInviteUrl = WebUrl('https://discord.gg/hey6vz9kg6');

/// Where "Send report" posts the diagnostic log — the Cloudflare Worker in
/// `cloudflare/log-intake/` (see its README to deploy). No path, no trailing
/// slash.
///
/// Empty means "not set up" — the report button falls back to the share sheet
/// rather than failing, so a fork with no Worker of its own still works.
///
/// Only the public URL lives here. The Discord webhook stays on the Worker:
/// this app is open source and its APK is public, so anything put in the app
/// can be read straight back out of it.
const ApiUrl kLogIntakeUrl = ApiUrl('https://zangetsu-logs.log-intake.workers.dev');

/// Public R2 manifest for the rotating profile-picker backdrops. The manifest
/// contains up to three image filenames stored beside it in this bucket.
const WebUrl kProfilePickerArtworkManifestUrl =
    WebUrl('https://avatars.zangetsu.online/profile-picker/manifest.json');

/// Developer announcements feed (a plain JSON file in the public app repo).
/// The app READS this on launch to show in-app announcements — never writes.
/// Edit + push that file to broadcast a message to every user.
///
/// Hutatsu fork: points at this repo (Cukurikik/Hutatsu), not upstream.
const ApiUrl kAnnouncementsUrl =
    ApiUrl('https://raw.githubusercontent.com/Cukurikik/Hutatsu/main/announcements.json');

/// TMDB API key for movie/TV trailer lookups (TrailerService). Anime trailers
/// use AniList and need no key. Supply via `--dart-define=TMDB_API_KEY=...`,
/// or paste a literal default below. When empty, movie/TV trailers are
/// gracefully disabled (the Trailer button simply never appears for them).
const String kTmdbApiKey = String.fromEnvironment(
  'TMDB_API_KEY',
  defaultValue: '',
);
