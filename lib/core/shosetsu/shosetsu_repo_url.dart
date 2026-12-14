import '../network/canonical_repo_url.dart';
import '../network/public_https_url.dart';

/// Source ids for Shosetsu extensions: `shos:<repoTag>/<scriptId>`.
/// Script ids are only unique inside one repo, so the tag (a
/// short hash of the normalised repo base) keeps the same id
/// from two repos as two sources.
const String shosetsuSourcePrefix = 'shos:';

bool isShosetsuSourceId(String id) => id.startsWith(shosetsuSourcePrefix);

String shosetsuRepoTag(String repoKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in repoKey.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

String shosetsuSourceId(String repoTag, String scriptId) =>
    '$shosetsuSourcePrefix$repoTag/$scriptId';

({String repoTag, String scriptId})? parseShosetsuSourceId(String id) {
  if (!isShosetsuSourceId(id)) return null;
  final rest = id.substring(shosetsuSourcePrefix.length);
  final slash = rest.indexOf('/');
  if (slash <= 0 || slash == rest.length - 1) return null;
  return (
    repoTag: rest.substring(0, slash),
    scriptId: rest.substring(slash + 1),
  );
}

/// Normalised repo base: no trailing slash, no `/index.json`
/// suffix, canonical mirror spelling, `refs/heads/` folded,
/// host and GitHub owner/repo lower-cased. The base, base + `/`
/// and base + `/index.json` spellings all key alike, in the
/// suggestion tile AND the manager's add path. No cross-host
/// equivalence is claimed (the GitLab dev repo and its
/// repo.shosetsu.app mirror stay different repos).
String shosetsuRepoUrlKey(String url) {
  var canonical = canonicalRepoUrl(url.trim());
  final uri = Uri.tryParse(canonical);
  if (uri == null || uri.host.isEmpty) return canonical;
  final host = uri.host.toLowerCase();
  final segs = List<String>.of(uri.pathSegments)
    ..removeWhere((seg) => seg.isEmpty);
  if (segs.isNotEmpty && segs.last == 'index.json') segs.removeLast();
  if (host == 'raw.githubusercontent.com' && segs.length >= 3) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
    if (segs.length >= 5 && segs[2] == 'refs' && segs[3] == 'heads') {
      segs.removeRange(2, 4);
    }
  } else if (host == 'github.com' && segs.length >= 2) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
  } else if (host == 'gitlab.com' && segs.length >= 2) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
  }
  canonical = 'https://$host/${segs.join('/')}';
  return canonical;
}

/// The base URL stored for a repo: the key spelling, so every
/// later fetch (index, script, library) derives from one form.
String shosetsuRepoBaseUrl(String url) => shosetsuRepoUrlKey(url);

String shosetsuIndexUrl(String repoBaseUrl) =>
    '${shosetsuRepoUrlKey(repoBaseUrl)}/index.json';

/// `src/<lang>/<fileName>.lua` under the repo base, or null
/// when any segment would escape the base or the result leaves
/// the public-https boundary. Segments are validated by the
/// index parser; this re-checks at the URL boundary.
String? resolveShosetsuScriptUrl(
  String repoBaseUrl,
  String lang,
  String fileName,
) {
  if (lang.contains('/') ||
      lang.contains('..') ||
      fileName.contains('/') ||
      fileName.contains('..') ||
      fileName.contains(r'\')) {
    return null;
  }
  final url =
      '${shosetsuRepoUrlKey(repoBaseUrl)}/src/$lang/$fileName.lua';
  final uri = Uri.tryParse(url);
  if (uri == null || !isPublicHttpsUrl(uri)) return null;
  return url;
}

/// Candidate URLs for a shared library with no external `url`
/// in the index. The guide says libraries download from
/// `lib/<name>` without naming an extension — unverified — so
/// `lib/<name>.lua` is tried first and the bare name second,
/// both inside the same repo and boundary. `Require` traversal
/// (`../`, slashes) never resolves.
List<String> shosetsuLibraryUrlCandidates(
  String repoBaseUrl,
  String name,
) {
  if (name.contains('/') || name.contains('..') || name.contains(r'\')) {
    return const [];
  }
  final base = shosetsuRepoUrlKey(repoBaseUrl);
  return [
    for (final candidate in ['$base/lib/$name.lua', '$base/lib/$name'])
      if (Uri.tryParse(candidate) case final uri?
          when isPublicHttpsUrl(uri))
        candidate,
  ];
}
