import '../network/canonical_repo_url.dart';

/// Source ids for Kotatsu plugin sources: `kota:<repoTag>/<runtimeKey>`.
/// Runtime keys (enum constant names) are only unique inside one
/// plugin JAR, and the same plugin package from two repos is two
/// artifacts, so the tag (a short hash of the normalised repo
/// base) keeps them apart in the registry, read history and
/// profiles (ronde 57, pattern of `shos:`).
const String kotatsuSourcePrefix = 'kota:';

bool isKotatsuSourceId(String id) => id.startsWith(kotatsuSourcePrefix);

String kotatsuRepoTag(String repoKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in repoKey.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

String kotatsuSourceId(String repoTag, String runtimeKey) =>
    '$kotatsuSourcePrefix$repoTag/$runtimeKey';

({String repoTag, String runtimeKey})? parseKotatsuSourceId(String id) {
  if (!isKotatsuSourceId(id)) return null;
  final rest = id.substring(kotatsuSourcePrefix.length);
  final slash = rest.indexOf('/');
  if (slash <= 0 || slash == rest.length - 1) return null;
  return (
    repoTag: rest.substring(0, slash),
    runtimeKey: rest.substring(slash + 1),
  );
}

/// One installed plugin artifact on this device: repo tag + index
/// package. This is the profile-ownership key, the installed-box
/// key and the file-name stem (`<artifactKey>.jar`); the DEX pin
/// identity is `kotatsu:<repoTag>:<pkg>`.
String kotatsuArtifactKey(String repoTag, String pkg) => '$repoTag@$pkg';

({String repoTag, String pkg})? parseKotatsuArtifactKey(String key) {
  final at = key.indexOf('@');
  if (at <= 0 || at == key.length - 1) return null;
  return (repoTag: key.substring(0, at), pkg: key.substring(at + 1));
}

/// Normalised repo base: no trailing slash, no `/index.min.json`
/// suffix, canonical mirror spelling, `refs/heads/` folded,
/// GitHub owner/repo lower-cased. The base, base + `/` and
/// base + `/index.min.json` spellings all key alike, in the
/// suggestion tile AND the add path.
String kotatsuRepoUrlKey(String url) {
  var canonical = canonicalRepoUrl(url.trim());
  final uri = Uri.tryParse(canonical);
  if (uri == null || uri.host.isEmpty) return canonical;
  final host = uri.host.toLowerCase();
  final segs = List<String>.of(uri.pathSegments)
    ..removeWhere((seg) => seg.isEmpty);
  if (segs.isNotEmpty && segs.last == 'index.min.json') segs.removeLast();
  if (host == 'raw.githubusercontent.com' && segs.length >= 3) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
    if (segs.length >= 5 && segs[2] == 'refs' && segs[3] == 'heads') {
      segs.removeRange(2, 4);
    }
  } else if (host == 'github.com' && segs.length >= 2) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
  }
  canonical = 'https://$host/${segs.join('/')}';
  return canonical;
}

String kotatsuRepoBaseUrl(String url) => kotatsuRepoUrlKey(url);

String kotatsuIndexUrl(String repoBaseUrl) =>
    '${kotatsuRepoUrlKey(repoBaseUrl)}/index.min.json';
