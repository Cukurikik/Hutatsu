import 'package:hutatsu/core/types/id_url_types.dart';
/// Single source of truth for the product name. Hutatsu is ANDIKA's app;
/// the Dart package is `hutatsu` and the Android Kotlin package is
/// `com.hutatsu.app`. A few legacy calls stay by doctrine (class C):
/// `kAppId`, MethodChannel names and the companion protocol. The
/// tracker scheme, backend URLs and the source bridge are Hutatsu.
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
/// Legacy-call note: this id stays on purpose. Provider-repo
/// manifests in the wild declare this id, so renaming it would make existing
/// repos fail the guard. Renaming it breaks existing provider repos.
const AppId kAppId = AppId('hutatsu');

/// Manifest schema version this app speaks. Repos below this are rejected.
const int kManifestSchemaVersion = 2;

/// Where "Send report" posts the diagnostic log. No Hutatsu log-intake
/// Worker is deployed yet, so this stays empty: the report button
/// falls back to the share sheet and avatar upload/delete report
/// unavailable honestly instead of posting to the previous backend.
///
/// Empty means "not set up" — the report button falls back to the share sheet
/// rather than failing, so a fork with no Worker of its own still works.
///
/// Only the public URL lives here. The Discord webhook stays on the Worker:
/// this app is open source and its APK is public, so anything put in the app
/// can be read straight back out of it.
const ApiUrl kLogIntakeUrl = ApiUrl('https://hutatsu-logs.log-intake.workers.dev');

/// Manifest for the rotating profile-picker backdrops (up to three
/// image filenames stored beside it). No Hutatsu artwork bucket is
/// published yet and the hutatsu-assets Worker allowlist has no
/// profile-picker/ prefix, so this stays empty: the picker shows no
/// rotating backdrop instead of fetching a host that can never
/// resolve. Point this at the real manifest URL when one is
/// published; ProfilePickerArtwork treats empty as honestly off.
const WebUrl kProfilePickerArtworkManifestUrl = WebUrl('');

/// Developer announcements feed (a plain JSON file in the public app repo).
/// The app READS this on launch to show in-app announcements — never writes.
/// Edit + push that file to broadcast a message to every user.
///
/// Points at the Hutatsu repo (Cukurikik/Hutatsu).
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

/// Public Downloads folder new downloads/backups/chapters are written to.
const String kDownloadsFolder = 'Hutatsu';

/// Legacy public Downloads folder (class C): still scanned/read so old
/// downloads and backups keep working; never written to by new code.
const String kLegacyDownloadsFolder = 'Hutatsu';

/// Whether [segment] is one safe path segment: non-empty, not a dot
/// segment, and carrying no separator or drive colon. A title of '..'
/// survives the caller's filename sanitising (dots are kept), so this
/// is the last line before the segment is joined into a real path.
bool _isSafeSubDirSegment(String segment) =>
    segment.isNotEmpty &&
    segment != '.' &&
    segment != '..' &&
    !segment.contains('/') &&
    !segment.contains(r'\') &&
    !segment.contains(':');

/// Public Downloads sub-directory for [showTitle] (new writes).
/// A title that is not one safe segment fails closed to the plain
/// folder instead of escaping it ('Hutatsu/..').
String publicDownloadsSubDir(String showTitle) =>
    _isSafeSubDirSegment(showTitle)
        ? '$kDownloadsFolder/$showTitle'
        : kDownloadsFolder;

/// Map a stored public-Downloads sub-directory to the current folder:
/// a legacy-folder path (e.g. from an in-flight job journal) becomes the
/// Hutatsu folder; a legitimate relative path is returned untouched.
/// Anything that could escape the folder it is joined under — absolute
/// paths, dot/empty segments, backslashes, drive colons — fails closed
/// to the plain folder: the journal value is stored data, not trusted.
String normalizePublicDownloadsSubDir(String? subDir) {
  if (subDir == null || subDir.isEmpty) return kDownloadsFolder;
  final segments = subDir.split('/');
  if (!segments.every(_isSafeSubDirSegment)) return kDownloadsFolder;
  if (subDir == kLegacyDownloadsFolder) return kDownloadsFolder;
  final prefix = '$kLegacyDownloadsFolder/';
  if (subDir.startsWith(prefix)) {
    return '$kDownloadsFolder/${subDir.substring(prefix.length)}';
  }
  return subDir;
}
