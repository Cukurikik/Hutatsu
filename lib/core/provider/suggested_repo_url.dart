/// Format tag + URL-equivalence keys for suggested repositories.
///
/// Extracted from features/sources/suggested_repos.dart (audit R19):
/// core managers (mangayomi, cloudstream, provider registry) need the
/// equivalence check on their add paths, and core must not import
/// features. The curated catalogue itself stays in features; it
/// re-exports this file so existing callers are unchanged.
library;

import '../aniyomi/aniyomi_repo.dart';
import '../echo/echo_repo_url.dart';
import '../network/canonical_repo_url.dart';
import '../network/hayase_repo_url.dart';
import '../network/nuvio_repo_url.dart';
import '../network/seanime_repo_url.dart';
import '../network/shosetsu_repo_url.dart';
import '../network/stremio_addon_url.dart';
import 'cs_repo_url.dart';

/// Curated one-tap repository suggestions for the extension formats Hutatsu
/// already loads (owner decision, ronde 45: suggestions, never active by
/// default — nothing here is fetched, added, or downloaded until the user
/// taps Add in a format's add-repo dialog, and that tap goes through the
/// exact same add-repo path as a manually pasted URL for the format).
/// Ronde-48 exception, explicit and narrow: the section's "Check
/// availability" button fetches index/manifest files only, only when
/// the user taps it — opening a dialog still fetches nothing, and a
/// health check never adds, downloads, or executes anything.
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
///
/// Stremio addons (ronde 47) are stricter still: no NSFW toggle applies
/// to Stremio at all, so an addon whose manifest declares `adult: true`
/// or `configurationRequired: true` never enters this list (and
/// [suggestedReposFor] filters such an entry out defensively), and no
/// Stremio entry claims [SuggestedRepoNsfw.clean] or
/// [SuggestedRepoNsfw.mixed] — server-side content can change without
/// the manifest changing, so every one is
/// [SuggestedRepoNsfw.unverified].
///
/// Nuvio plugin repos (ronde 49) follow the same rule: manifests
/// carry no NSFW flag at all, so no entry claims clean or mixed —
/// every one is [SuggestedRepoNsfw.unverified] and the tile says
/// 18+ is unmarked. Adding a repo enables no scraper; the user
/// turns each one on in the Nuvio screen.
///
/// Shosetsu repositories (ronde 56) carry no NSFW flag at
/// all, so every entry is [SuggestedRepoNsfw.unverified],
/// never clean, and the tile says 18+ is unmarked. Adding a
/// repo enables no extension and downloads no Lua; the user
/// turns each extension on in the Shosetsu screen.
///
/// Hayase indexes (ronde 58) carry no NSFW flag at all, so the
/// sub/dub/multi entries are [SuggestedRepoNsfw.unverified],
/// never clean, and the tile says 18+ is unmarked. The adult
/// index is [SuggestedRepoNsfw.mixed] and its tile is hidden
/// while the 18+ toggle is off (the Hayase screen filters it);
/// the NZB index is deliberately absent — NZB needs a Usenet
/// client Hutatsu does not have. Adding an index enables no
/// extension, downloads no code, and contacts no peer.
///
/// Echo indexes (ronde 59) are JSON arrays of music/lyrics/
/// tracker/misc extensions with no NSFW, hash or login marking,
/// so the entry is [SuggestedRepoNsfw.unverified], never clean,
/// and the tile says 18+ is unmarked. Only music extensions are
/// offered; lyrics/tracker/misc and non-music entries are
/// filtered out and counted. Adding an index enables nothing
/// and downloads no APK; enabling one extension installs it
/// through the DEX trust gate. No login is performed.
///
/// Seanime marketplaces (ronde 51) list five extension types;
/// Hutatsu supports only online-stream and manga providers, so
/// torrent/plugin/custom-source entries are filtered out and
/// counted. Adding a marketplace enables no extension and
/// downloads no code. Entries are [SuggestedRepoNsfw.mixed] only
/// where the fetched index proved explicitly adult extensions
/// in the supported subset; otherwise unverified, never clean.

enum SuggestedRepoFormat {
  hutatsu,
  mangayomi,
  aniyomi,
  mihon,
  lnreader,
  cloudstream,
  stremio,
  nuvio,
  seanime,
  tsundoku,
  ireader,
  kotatsu,
  shosetsu,
  hayase,
  echo,
}

String suggestedRepoUrlKey(SuggestedRepoFormat format, String url) {
  if (format == SuggestedRepoFormat.stremio) {
    // The manual install normalisation with the scheme forced to
    // https, so http/https/stremio:// spellings, a trailing
    // /manifest.json, slashes, and fragments key alike — while a
    // different host (mirror/www included), configuration segment,
    // path capitalisation, query, or non-default port stays a
    // different addon. No CDN-mirror mapping: that equivalence is
    // not claimed for Stremio hosts. This key is for data uniqueness
    // only; the tile compares urlDigests, never a stored URL.
    try {
      return normalizeStremioAddonUrl(url, allowHttp: true)
          .replace(scheme: 'https')
          .toString();
    } on StremioInstallException {
      return url.trim();
    }
  }
  if (format == SuggestedRepoFormat.cloudstream) {
    return cloudStreamRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.nuvio) {
    return nuvioRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.seanime) {
    return seanimeRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.shosetsu) {
    return shosetsuRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.hayase) {
    return hayaseRepoUrlKey(url);
  }
  if (format == SuggestedRepoFormat.echo) {
    return echoRepoUrlKey(url);
  }
  final canonical = canonicalRepoUrl(url);
  if (format == SuggestedRepoFormat.aniyomi ||
      format == SuggestedRepoFormat.mihon ||
      format == SuggestedRepoFormat.tsundoku ||
      format == SuggestedRepoFormat.kotatsu ||
      format == SuggestedRepoFormat.ireader) {
    // Ronde 54: the official IReader base spells the branch as
    // refs/heads/repov2; mirror spellings drop that segment.
    return AniyomiRepo.normalizeBase(
      canonical,
    ).replaceFirst('/refs/heads/', '/');
  }
  var key = canonical;
  while (key.endsWith('/')) {
    key = key.substring(0, key.length - 1);
  }
  return key;
}

/// Comparison key for CloudStream repositories, so every spelling of
/// the same repo.json compares equal — in the suggestion tile AND in
/// the manager's add path, which must agree or a variant spelling
/// stored by another profile (or by a mega-repo plugin) duplicates
/// the catalogue on tap:
///
/// * the paste wrappers `cloudstreamrepo://` / `https://cs.repo/?`
///   (via [normalizeCsRepoUrl], the same normalisation addRepo runs);
/// * CDN mirrors and `github.com/<owner>/<repo>/raw/...`
///   (via [canonicalRepoUrl]);
/// * `/refs/heads/<branch>/` vs the short `/<branch>/` GitHub raw
///   spelling (13 of the documented URLs use the long form);
/// * `http://` vs `https://`, host/owner/repo capitalisation, a
///   trailing slash, and query/fragment cache-busters;
/// * GitLab `/-/raw/` vs `/raw/` and Codeberg `raw/branch/` vs
///   `media/branch/` on the same host;
/// * one proven cross-forge mirror: the CakesTwix Codeberg repo.json
///   serves the identical pluginLists URL as the documented GitHub
///   one (verified by fetch, ronde 46), so the two spellings are the
///   same repository. No other cross-host equivalence is claimed.
String cloudStreamRepoUrlKey(String url) {
  final normalized = normalizeCsRepoUrl(url);
  final canonical = canonicalRepoUrl(normalized);
  final uri = Uri.tryParse(canonical);
  if (uri == null || uri.host.isEmpty) return canonical;
  final host = uri.host.toLowerCase();
  var segs = List<String>.of(uri.pathSegments);
  // Drop empty segments (leading/trailing/double slashes).
  segs.removeWhere((seg) => seg.isEmpty);
  if (host == 'codeberg.org' &&
      segs.length >= 2 &&
      segs[0].toLowerCase() == 'cakestwix' &&
      segs[1].toLowerCase() == 'cloudstream-extensions-uk') {
    return 'https://raw.githubusercontent.com/cakestwix/'
        'cloudstream-extensions-uk/master/repo.json';
  }
  if (host == 'raw.githubusercontent.com' && segs.length >= 3) {
    // Owner/repo are case-insensitive on GitHub; branch and path are not.
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
    if (segs.length >= 5 && segs[2] == 'refs' && segs[3] == 'heads') {
      segs.removeRange(2, 4);
    }
  } else if (host == 'github.com' && segs.length >= 2) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
  } else if (host == 'gitlab.com') {
    // <owner>/<repo>/-/raw/<branch>/<path> == <owner>/<repo>/raw/...
    final dash = segs.indexOf('-');
    if (dash >= 2 && dash + 1 < segs.length && segs[dash + 1] == 'raw') {
      segs.removeAt(dash);
    }
  } else if (host == 'codeberg.org' && segs.length >= 4) {
    // raw/branch/<branch>/<path> == media/branch/<branch>/<path>.
    if ((segs[2] == 'raw' || segs[2] == 'media') && segs[3] == 'branch') {
      segs[2] = 'raw';
    }
  }
  return 'https://$host/${segs.join('/')}';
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

