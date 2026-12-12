import 'package:hive/hive.dart';

import '../../core/aniyomi/aniyomi_repo.dart';
import '../../core/profiles/profile_sources.dart';

/// Curated one-tap repository suggestions for the extension formats Hutatsu
/// already loads (owner decision, ronde 45: suggestions, never active by
/// default — nothing here is fetched, added, or downloaded until the user
/// taps Add in a format's add-repo dialog, and that tap goes through the
/// exact same add-repo path as a manually pasted URL for the format).
///
/// Every URL comes from the owner's repository documentation. Index shapes
/// were verified live before inclusion by fetching the index file only —
/// no extension was downloaded or executed. Aniyomi/Mihon entries store
/// the repo BASE directory, the same value their add-repo dialogs ask
/// for, derived by stripping the documented index filename (which
/// [AniyomiRepo.normalizeBase] also does for a pasted index URL).
///
/// Adult-only repositories are deliberately absent from this list; adding
/// one stays a manual paste. Mixed repositories stay listed with a badge:
/// the per-extension NSFW filter (Privacy toggles, off by default) is what
/// hides their flagged catalogue entries.
enum SuggestedRepoFormat { hutatsu, mangayomi, aniyomi, mihon, lnreader }

/// What the repo's catalogue mostly holds, for the tile subtitle. Mangayomi
/// suggestions are also keyed by this: its add flow validates the index
/// filename per type, so an anime tile only appears in the anime dialog.
enum SuggestedRepoKind { streaming, anime, manga, novel }

/// Repo-level NSFW class, from index metadata at verification time.
///
/// [clean] is only claimed where a sampled index proved every entry
/// unflagged. [mixed] means flagged entries sit beside unflagged ones, so
/// the tile badges it. [unverified] means no clean claim is made — the
/// per-extension filter still applies once the repo is added (LNReader
/// has no per-plugin NSFW metadata at all, so it can never leave this
/// class).
enum SuggestedRepoNsfw { clean, mixed, unverified }

class SuggestedRepo {
  const SuggestedRepo({
    required this.name,
    required this.format,
    required this.kind,
    required this.url,
    required this.nsfw,
  });

  /// Proper name of the repository (not translated).
  final String name;
  final SuggestedRepoFormat format;
  final SuggestedRepoKind kind;

  /// The exact value handed to the format's manual add-repo path.
  final String url;
  final SuggestedRepoNsfw nsfw;
}

/// The curated list: 11 entries, 9 unique repositories (Swakshan and
/// Mallyd11 each publish separate anime/manga indexes). CloudStream and
/// Stremio suggestions are deliberately absent — later rounds.
const List<SuggestedRepo> kSuggestedRepos = [
  // Hutatsu JS providers — sampled index: 10 sources, all `nsfw: false`.
  SuggestedRepo(
    name: 'Spyou providers',
    format: SuggestedRepoFormat.hutatsu,
    kind: SuggestedRepoKind.streaming,
    url:
        'https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json',
    nsfw: SuggestedRepoNsfw.clean,
  ),
  // Mangayomi — Swakshan anime sampled index: 15 entries, all
  // `isNsfw: false`. The manga index makes no clean claim here.
  SuggestedRepo(
    name: 'Swakshan (anime)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.anime,
    url:
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/anime_index.json',
    nsfw: SuggestedRepoNsfw.clean,
  ),
  SuggestedRepo(
    name: 'Swakshan (manga)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.manga,
    url:
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Mallyd11 — index verified live for this round: the anime index mixes
  // `isNsfw: true` entries in; the manga index makes no clean claim here.
  SuggestedRepo(
    name: 'Mallyd11 (anime)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.anime,
    url:
        'https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/anime_index.json',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  SuggestedRepo(
    name: 'Mallyd11 (manga)',
    format: SuggestedRepoFormat.mangayomi,
    kind: SuggestedRepoKind.manga,
    url:
        'https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/index.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // Aniyomi — yuzono mixes `nsfw: 1` entries into the general index;
  // Secozzi carries mixed content warnings (its legacy index.min.json is
  // a stub, which is why the stored value is the base directory).
  SuggestedRepo(
    name: 'yuzono',
    format: SuggestedRepoFormat.aniyomi,
    kind: SuggestedRepoKind.anime,
    url: 'https://raw.githubusercontent.com/yuzono/anime-repo/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  SuggestedRepo(
    name: 'Secozzi',
    format: SuggestedRepoFormat.aniyomi,
    kind: SuggestedRepoKind.anime,
    url:
        'https://raw.githubusercontent.com/Secozzi/aniyomi-extensions/refs/heads/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  // Mihon — keiyoushi mixes NSFW/mixed content warnings into the general
  // index; Kareadita (Kavita) and Suwayomi make no clean claim here.
  SuggestedRepo(
    name: 'keiyoushi',
    format: SuggestedRepoFormat.mihon,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/keiyoushi/extensions/repo',
    nsfw: SuggestedRepoNsfw.mixed,
  ),
  SuggestedRepo(
    name: 'Kareadita (Kavita)',
    format: SuggestedRepoFormat.mihon,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/Kareadita/tach-extension/repo',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  SuggestedRepo(
    name: 'Suwayomi',
    format: SuggestedRepoFormat.mihon,
    kind: SuggestedRepoKind.manga,
    url: 'https://raw.githubusercontent.com/Suwayomi/tachiyomi-extension/repo',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
  // LNReader — the index carries no per-plugin NSFW metadata, so entries
  // cannot be flagged or filtered individually; the tile says so.
  SuggestedRepo(
    name: 'LNReader plugins',
    format: SuggestedRepoFormat.lnreader,
    kind: SuggestedRepoKind.novel,
    url:
        'https://raw.githubusercontent.com/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json',
    nsfw: SuggestedRepoNsfw.unverified,
  ),
];

/// Suggestions for one format, optionally narrowed to one catalogue kind
/// (the Mangayomi add flow is per-type).
List<SuggestedRepo> suggestedReposFor(
  SuggestedRepoFormat format, {
  SuggestedRepoKind? kind,
  List<SuggestedRepo> repos = kSuggestedRepos,
}) => [
  for (final repo in repos)
    if (repo.format == format && (kind == null || repo.kind == kind)) repo,
];

/// Maps a known CDN-mirror spelling of a GitHub raw URL back to the
/// canonical raw URL, so a mirror the user added by hand is recognised as
/// the same repository instead of a second catalogue:
/// `cdn.jsdelivr.net/gh/<owner>/<repo>@<branch>/<path>` and the
/// `gcore.jsdelivr.net` twin, plus `github.com/<owner>/<repo>/raw/...`.
String canonicalRepoUrl(String url) {
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return trimmed;
  final segs = uri.pathSegments;
  if ((uri.host == 'cdn.jsdelivr.net' || uri.host == 'gcore.jsdelivr.net') &&
      segs.length >= 3 &&
      segs[0] == 'gh') {
    final repoAtBranch = segs[2].split('@');
    if (repoAtBranch.length == 2 && repoAtBranch.every((s) => s.isNotEmpty)) {
      final rest = segs.skip(3).join('/');
      return 'https://raw.githubusercontent.com/${segs[1]}/'
          '${repoAtBranch[0]}/${repoAtBranch[1]}'
          '${rest.isEmpty ? '' : '/$rest'}';
    }
  }
  if (uri.host == 'github.com' && segs.length >= 4 && segs[2] == 'raw') {
    final rest = segs.skip(3).join('/');
    return 'https://raw.githubusercontent.com/${segs[0]}/${segs[1]}/$rest';
  }
  return trimmed;
}

/// Comparison key for "already added": mirror spellings canonicalise
/// first; Aniyomi/Mihon repos then compare by normalised base directory,
/// so a manually pasted `.../index.min.json` (or `index.json`/`index.pb`,
/// trailing slash) URL still matches the suggested base. Every other
/// format compares the canonical URL without a trailing slash.
String suggestedRepoUrlKey(SuggestedRepoFormat format, String url) {
  final canonical = canonicalRepoUrl(url);
  if (format == SuggestedRepoFormat.aniyomi ||
      format == SuggestedRepoFormat.mihon) {
    return AniyomiRepo.normalizeBase(canonical);
  }
  var key = canonical;
  while (key.endsWith('/')) {
    key = key.substring(0, key.length - 1);
  }
  return key;
}

/// Whether [repo] is already in the user's added list for its format, so
/// its tile can be marked Added instead of offering a duplicate. Callers
/// pass the ACTIVE profile's visible repos: a repo only another profile
/// added still offers Add, and tapping it claims it for this profile
/// through the normal add path without a second stored entry.
bool isSuggestedRepoAdded(
  SuggestedRepo repo,
  Iterable<String> addedUrlsForFormat,
) {
  final key = suggestedRepoUrlKey(repo.format, repo.url);
  return addedUrlsForFormat.any(
    (url) => suggestedRepoUrlKey(repo.format, url) == key,
  );
}

/// The stored spelling of the same repository as [url], if one is already
/// on the device — an exact match wins, otherwise the first stored URL
/// with the same [suggestedRepoUrlKey] (mirror CDN, index filename,
/// trailing slash). Null when this repo is not stored in any spelling.
String? equivalentStoredRepoUrl(
  SuggestedRepoFormat format,
  String url,
  Iterable<String> storedUrls,
) {
  final key = suggestedRepoUrlKey(format, url);
  String? equivalent;
  for (final stored in storedUrls) {
    if (stored == url) return stored;
    if (equivalent == null && suggestedRepoUrlKey(format, stored) == key) {
      equivalent = stored;
    }
  }
  return equivalent;
}

/// Add-repo persistence for the box-backed formats (Aniyomi/Mihon/
/// LNReader), equivalence-aware: when the same repository is already
/// stored in another spelling — typically added by another profile, so
/// the suggestion tile still offered Add — the stored spelling is
/// claimed for the active profile instead of storing a second entry for
/// the same catalogue. Exact-spelling behaviour is unchanged: already
/// visible is a no-op, stored-but-not-visible claims it, absent stores
/// [url] as given. Callers keep their locked-profile refusal.
Future<void> claimOrAddEquivalentRepoUrl({
  required SuggestedRepoFormat format,
  required String url,
  required Box<String> box,
  required ProfileSources? owners,
  required String namespace,
}) async {
  final stored = equivalentStoredRepoUrl(format, url, box.values);
  final existed = stored != null;
  final claimUrl = stored ?? url;
  if (existed &&
      (owners == null || owners.isVisible(namespace, claimUrl))) {
    return;
  }
  if (!existed) await box.add(url);
  await owners?.addOwner(namespace, claimUrl, alreadyOnDevice: existed);
}
